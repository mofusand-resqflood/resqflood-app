const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-push-webhook-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function response(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

function base64url(data: Uint8Array): string {
  let binary = "";
  for (const byte of data) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
}

function pemToBytes(pem: string) {
  const clean = pem.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, "");
  return Uint8Array.from(atob(clean), (c) => c.charCodeAt(0));
}

async function getFcmAccessToken(
  clientEmail: string,
  privateKey: string,
): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64url(new TextEncoder().encode(JSON.stringify({ alg: "RS256", typ: "JWT" })));
  const claim = base64url(new TextEncoder().encode(JSON.stringify({
    iss: clientEmail,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  })));

  const unsigned = `${header}.${claim}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToBytes(privateKey),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );

  const assertion = `${unsigned}.${base64url(new Uint8Array(signature))}`;
  const tokenResponse = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!tokenResponse.ok) {
    throw new Error(`FCM OAuth failed (${tokenResponse.status})`);
  }

  const tokenData = await tokenResponse.json();
  return tokenData.access_token;
}

export async function handleRequest(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return response(405, { error: "method_not_allowed" });
  }

  const webhookSecret = Deno.env.get("PUSH_WEBHOOK_SECRET");
  if (!webhookSecret || request.headers.get("x-push-webhook-secret") !== webhookSecret) {
    return response(401, { error: "unauthorized" });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const projectId = Deno.env.get("FCM_PROJECT_ID");
  const clientEmail = Deno.env.get("FCM_CLIENT_EMAIL");
  const privateKey = Deno.env.get("FCM_PRIVATE_KEY");

  if (!supabaseUrl || !serviceKey || !projectId || !clientEmail || !privateKey) {
    return response(500, { error: "server_configuration_missing" });
  }

  const headers = {
    apikey: serviceKey,
    Authorization: `Bearer ${serviceKey}`,
    "Content-Type": "application/json",
  };

  let outboxId: string | undefined;

  try {
    const payload = await request.json();
    outboxId = payload?.record?.id;

    if (typeof outboxId !== "string" || !/^[0-9a-f-]{36}$/i.test(outboxId)) {
      return response(400, { error: "invalid_outbox_record" });
    }

    const baseUrl = `${supabaseUrl}/rest/v1`;
    const itemResponse = await fetch(
      `${baseUrl}/push_notification_outbox?id=eq.${encodeURIComponent(outboxId)}&select=id,recipient_user_id,event_type,title,body,data,processed_at`,
      { headers },
    );

    if (!itemResponse.ok) throw new Error("Could not read notification outbox");

    const items = await itemResponse.json();
    const item = items[0];

    if (!item) return response(404, { error: "notification_not_found" });
    if (item.processed_at) return response(200, { status: "already_processed" });

    const claimResponse = await fetch(`${baseUrl}/rpc/claim_push_notification`, {
      method: "POST",
      headers,
      body: JSON.stringify({ p_id: outboxId }),
    });

    if (!claimResponse.ok) throw new Error("Could not claim notification");

    const claimed = await claimResponse.json();
    if (claimed !== true) {
      return response(200, { status: "already_processing" });
    }

    const deviceResponse = await fetch(
      `${baseUrl}/responder_device_tokens?user_id=eq.${encodeURIComponent(item.recipient_user_id)}&select=id,device_token`,
      { headers },
    );

    if (!deviceResponse.ok) throw new Error("Could not read recipient device tokens");

    const devices = await deviceResponse.json();

    if (devices.length === 0) {
      await fetch(`${baseUrl}/push_notification_outbox?id=eq.${encodeURIComponent(outboxId)}`, {
        method: "PATCH",
        headers: { ...headers, Prefer: "return=minimal" },
        body: JSON.stringify({ processed_at: new Date().toISOString(), processing_at: null }),
      });
      return response(200, { status: "no_registered_devices" });
    }

    const accessToken = await getFcmAccessToken(clientEmail, privateKey);
    let sent = 0;
    let failed = 0;

    let skipped = 0;

    for (const device of devices) {
      const deliveryResponse = await fetch(
        `${baseUrl}/push_notification_deliveries?outbox_id=eq.${encodeURIComponent(outboxId)}&device_token_id=eq.${encodeURIComponent(device.id)}&select=id`,
        { headers },
      );

      if (!deliveryResponse.ok) {
        throw new Error("Could not check previous device delivery");
      }

      const previousDeliveries = await deliveryResponse.json();

      if (previousDeliveries.length > 0) {
        skipped++;
        continue;
      }

      const fcmResponse = await fetch(
        `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: {
              token: device.device_token,
              notification: {
                title: item.title,
                body: item.body,
              },
              data: Object.fromEntries(
                Object.entries({
                  ...(item.data ?? {}),
                  event_type: item.event_type,
                }).map(([key, value]) => [key, String(value)]),
              ),
              android: { priority: "high" },
              apns: { headers: { "apns-priority": "10" } },
            },
          }),
        },
      );

      if (!fcmResponse.ok) {
        const reason = await fcmResponse.text();
        // The app was removed or signed out: forget this phone.
        if (fcmResponse.status === 404 || reason.includes("UNREGISTERED")) {
          await fetch(
            `${baseUrl}/responder_device_tokens?id=eq.${encodeURIComponent(device.id)}`,
            { method: "DELETE", headers },
          );
          skipped++;
          continue;
        }
        failed++;
        continue;
      }

      const recordResponse = await fetch(
        `${baseUrl}/push_notification_deliveries`,
        {
          method: "POST",
          headers: { ...headers, Prefer: "return=minimal" },
          body: JSON.stringify({
            outbox_id: outboxId,
            device_token_id: device.id,
          }),
        },
      );

      if (!recordResponse.ok) {
        failed++;
        continue;
      }

      sent++;
    }

    if (failed > 0) {
      throw new Error(`FCM delivery failed for ${failed} device(s); ${sent} sent`);
    }

    const updateResponse = await fetch(
      `${baseUrl}/push_notification_outbox?id=eq.${encodeURIComponent(outboxId)}`,
      {
        method: "PATCH",
        headers: { ...headers, Prefer: "return=minimal" },
        body: JSON.stringify({
          processed_at: new Date().toISOString(),
          last_error: null,
          processing_at: null,
        }),
      },
    );

    if (!updateResponse.ok) throw new Error("Could not mark notification as processed");

    return response(200, { status: "sent", devices: sent });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unknown processing error";

    if (outboxId) {
      await fetch(
        `${supabaseUrl}/rest/v1/push_notification_outbox?id=eq.${encodeURIComponent(outboxId)}`,
        {
          method: "PATCH",
          headers: { ...headers, Prefer: "return=minimal" },
          body: JSON.stringify({
            last_error: message.slice(0, 1000),
            processing_at: null,
          }),
        },
      ).catch(() => undefined);
    }

    return response(500, { error: "notification_processing_failed", message });
  }
}

if (import.meta.main) {
  Deno.serve(handleRequest);
}
