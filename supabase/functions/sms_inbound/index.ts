// ResQFlood | First Responder | Offline: Inbound SMS to cases (RQF-384)
// Receives inbound SMS webhooks (Twilio form-urlencoded or JSON), validates the
// sender, parses the resident SMS template (RESQFLOOD SOS / EMERGENCY UPDATE),
// links duplicates when Case ID matches, and creates/updates public.requests
// with source = 'sms'.

import { createClient, type SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const JSON_HEADERS = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
};

const TWIML_HEADERS = {
  "Content-Type": "text/xml; charset=utf-8",
  "Cache-Control": "no-store",
};

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export interface ParsedSmsTemplate {
  templateType: "sos" | "update" | "generic";
  caseId: string | null;
  peopleCount: number;
  latitude: number | null;
  longitude: number | null;
  gpsAvailable: boolean;
  locationText: string;
  note: string;
  rawBody: string;
}

export interface InboundSmsPayload {
  from: string;
  body: string;
  messageSid: string | null;
  isTwilioForm: boolean;
}

export interface SmsProcessResult {
  ok: true;
  action: "created" | "linked_update";
  caseId: string;
  externalCaseRef: string | null;
  source: "sms";
  linkedDuplicate: boolean;
  senderPhone: string;
  hasGps: boolean;
}

/**
 * Normalizes Malaysian (01x -> +601x) and international phone numbers to E.164-like form.
 * Returns null when the sender is empty or invalid.
 */
export function normalizePhoneNumber(raw: string | null | undefined): string | null {
  if (!raw) return null;
  const cleaned = raw.trim().replace(/[\s\-().]/g, "");
  if (!cleaned) return null;

  if (cleaned.startsWith("00")) {
    const intl = `+${cleaned.slice(2)}`;
    return /^\+[1-9][0-9]{6,18}$/.test(intl) ? intl : null;
  }

  if (cleaned.startsWith("0") && /^01[0-9]{8,9}$/.test(cleaned)) {
    return `+60${cleaned.slice(1)}`;
  }

  if (cleaned.startsWith("60") && /^601[0-9]{8,9}$/.test(cleaned)) {
    return `+${cleaned}`;
  }

  if (/^\+[1-9][0-9]{6,18}$/.test(cleaned)) {
    return cleaned;
  }

  return null;
}

/**
 * Parses resident SMS messages matching SmsService.buildTemplate() ("RESQFLOOD SOS")
 * and SmsService.buildCoordinatorUpdate() ("RESQFLOOD EMERGENCY UPDATE").
 */
export function parseResidentSms(rawBody: string): ParsedSmsTemplate {
  const normalized = rawBody.replace(/\r\n/g, "\n").trim();
  const lines = normalized
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line.length > 0);

  let templateType: "sos" | "update" | "generic" = "generic";
  const firstLineUpper = (lines[0] ?? "").toUpperCase();
  if (firstLineUpper.includes("RESQFLOOD EMERGENCY UPDATE")) {
    templateType = "update";
  } else if (firstLineUpper.includes("RESQFLOOD SOS")) {
    templateType = "sos";
  }

  let caseId: string | null = null;
  let peopleCount = 1;
  let latitude: number | null = null;
  let longitude: number | null = null;
  let gpsAvailable = false;
  let locationText = "";
  let note = "";
  const extraLines: string[] = [];

  for (const line of lines) {
    const upper = line.toUpperCase();
    if (
      upper === "RESQFLOOD SOS" ||
      upper === "RESQFLOOD EMERGENCY UPDATE" ||
      upper === "PLEASE COORDINATE USING THIS CASE ID."
    ) {
      continue;
    }

    const match = line.match(/^([A-Za-z][A-Za-z0-9 _-]{1,24}):\s*(.*)$/);
    if (!match) {
      extraLines.push(line);
      continue;
    }

    const key = match[1].trim().toLowerCase();
    const value = match[2].trim();

    if (key === "case" || key === "case id" || key === "case_id" || key === "ref") {
      if (value.length > 0) {
        caseId = value;
      }
    } else if (key === "people" || key === "pax" || key === "victims") {
      const parsed = Number.parseInt(value, 10);
      if (Number.isFinite(parsed) && parsed >= 1) {
        peopleCount = Math.min(parsed, 500);
      }
    } else if (key === "gps" || key === "coords" || key === "coordinates") {
      if (!value.toLowerCase().startsWith("unavailable")) {
        const gpsMatch = value.match(/(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)/);
        if (gpsMatch) {
          const lat = Number.parseFloat(gpsMatch[1]);
          const lng = Number.parseFloat(gpsMatch[2]);
          if (
            Number.isFinite(lat) &&
            Number.isFinite(lng) &&
            lat >= -90 &&
            lat <= 90 &&
            lng >= -180 &&
            lng <= 180
          ) {
            latitude = lat;
            longitude = lng;
            gpsAvailable = true;
          }
        }
      }
    } else if (key === "location" || key === "loc" || key === "address") {
      locationText = value;
    } else if (key === "update" || key === "note" || key === "details" || key === "msg") {
      note = value;
    } else if (key === "map" || key === "time") {
      // Informational lines from SmsService.buildCoordinatorUpdate; ignore safely.
    } else {
      extraLines.push(line);
    }
  }

  if (!note && extraLines.length > 0) {
    note = extraLines.join(" ").trim();
  }

  return {
    templateType,
    caseId,
    peopleCount,
    latitude,
    longitude,
    gpsAvailable,
    locationText,
    note,
    rawBody: normalized,
  };
}

/**
 * Extracts sender, SMS body, and message ID from either Twilio form-urlencoded
 * webhooks or JSON payloads.
 */
export async function extractInboundPayload(
  request: Request,
): Promise<InboundSmsPayload> {
  const contentType = (request.headers.get("content-type") ?? "").toLowerCase();

  if (contentType.includes("application/x-www-form-urlencoded")) {
    const raw = await request.text();
    const params = new URLSearchParams(raw);
    return {
      from: params.get("From") ?? params.get("from") ?? "",
      body: params.get("Body") ?? params.get("body") ?? params.get("text") ?? "",
      messageSid:
        params.get("MessageSid") ??
        params.get("SmsSid") ??
        params.get("message_id") ??
        null,
      isTwilioForm: true,
    };
  }

  let data: Record<string, unknown>;
  try {
    data = (await request.json()) as Record<string, unknown>;
  } catch {
    throw new HttpError(400, "invalid_payload", "Request body must be valid JSON or form-urlencoded.");
  }

  if (!data || typeof data !== "object") {
    throw new HttpError(400, "invalid_payload", "Inbound SMS payload must be an object.");
  }

  const from = String(
    data.From ?? data.from ?? data.msisdn ?? data.sender ?? "",
  );
  const body = String(
    data.Body ?? data.body ?? data.text ?? data.message ?? "",
  );
  const rawSid = data.MessageSid ?? data.message_id ?? data.messageId ?? data.id;

  return {
    from,
    body,
    messageSid: rawSid != null && String(rawSid).trim() ? String(rawSid).trim() : null,
    isTwilioForm: false,
  };
}

export class HttpError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
  ) {
    super(message);
  }
}

function escapeXml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&apos;");
}

function formatResponse(
  result: SmsProcessResult,
  preferTwiml: boolean,
): Response {
  if (preferTwiml) {
    const shortId = result.externalCaseRef ?? result.caseId.slice(0, 8).toUpperCase();
    const replyText =
      result.action === "linked_update"
        ? `ResQFlood: Update linked to case ${shortId}. Responders notified.`
        : `ResQFlood: Emergency SMS received (Case ${shortId}). Responders alerted.`;
    const xml = `<?xml version="1.0" encoding="UTF-8"?><Response><Message>${escapeXml(replyText)}</Message></Response>`;
    return new Response(xml, { status: 200, headers: TWIML_HEADERS });
  }

  return new Response(JSON.stringify(result), {
    status: result.action === "created" ? 201 : 200,
    headers: JSON_HEADERS,
  });
}

function validateWebhookSecret(request: Request, configuredSecret: string | undefined): void {
  // Fail closed: without a secret anyone on the internet could create cases.
  if (!configuredSecret || !configuredSecret.trim()) {
    throw new HttpError(
      500,
      "server_misconfigured",
      "SMS_WEBHOOK_SECRET must be set before inbound SMS is accepted.",
    );
  }
  const expected = configuredSecret.trim();
  // Twilio cannot add custom headers, so the secret may also be in the webhook URL (?secret=...).
  let querySecret: string | null = null;
  try {
    querySecret = new URL(request.url).searchParams.get("secret")?.trim() ?? null;
  } catch {
    querySecret = null;
  }

  const headerSecret = request.headers.get("x-webhook-secret")?.trim();
  const authHeader = request.headers.get("authorization")?.trim();
  const bearerSecret = authHeader?.toLowerCase().startsWith("bearer ")
    ? authHeader.slice(7).trim()
    : null;

  if (headerSecret !== expected && bearerSecret !== expected && querySecret !== expected) {
    throw new HttpError(401, "unauthorized_sender", "Invalid SMS webhook secret.");
  }
}

function inferHelpType(parsed: ParsedSmsTemplate): string {
  const combined = `${parsed.locationText} ${parsed.note}`.toLowerCase();
  if (combined.includes("walk") || combined.includes("elderly") || combined.includes("wheelchair")) {
    return "Walking Support";
  }
  if (combined.includes("inside") || combined.includes("water rising") || combined.includes("ankle") || combined.includes("knee")) {
    return "Water Inside House";
  }
  return "Evacuation";
}

function inferPriority(parsed: ParsedSmsTemplate): "critical" | "high" | "normal" {
  const combined = `${parsed.locationText} ${parsed.note}`.toLowerCase();
  if (
    combined.includes("roof") ||
    combined.includes("trapped") ||
    combined.includes("chest") ||
    combined.includes("neck") ||
    combined.includes("medical") ||
    parsed.peopleCount >= 5
  ) {
    return "critical";
  }
  if (parsed.peopleCount >= 2 || combined.includes("children") || combined.includes("elderly")) {
    return "high";
  }
  return "normal";
}

function buildDescription(
  parsed: ParsedSmsTemplate,
  senderPhone: string,
  messageSid: string | null,
): string {
  const parts: string[] = [];
  if (parsed.caseId) {
    parts.push(`[SMS Ref: ${parsed.caseId}]`);
  }
  if (parsed.locationText) {
    parts.push(`Location: ${parsed.locationText}`);
  }
  if (parsed.note) {
    parts.push(parsed.note);
  }
  if (!parsed.locationText && !parsed.note) {
    parts.push("Emergency SOS received via SMS.");
  }
  const sidSuffix = messageSid ? ` | SID: ${messageSid}` : "";
  parts.push(`(SMS from ${senderPhone}${sidSuffix})`);
  return parts.join(" · ");
}

function smsQueueRef(requestId: string): string {
  return `SMS-${requestId.replace(/-/g, "").slice(0, 8).toUpperCase()}`;
}

/**
 * The responder Requests tab and the Offline-Origin report read public.cases,
 * so every SMS request is mirrored there with source = 'sms'.
 * A failure here must never lose the SMS, so it is logged and not thrown.
 */
async function mirrorToQueue(
  supabase: SupabaseClient,
  requestId: string,
  parsed: ParsedSmsTemplate,
  priority: "critical" | "high" | "normal",
  isUpdate: boolean,
): Promise<void> {
  try {
    const caseRef = smsQueueRef(requestId);
    const hasGps = parsed.gpsAvailable && parsed.latitude != null && parsed.longitude != null;

    if (isUpdate) {
      if (!hasGps) return;
      await supabase
        .from("cases")
        .update({ latitude: parsed.latitude, longitude: parsed.longitude })
        .eq("case_ref", caseRef);
      return;
    }

    const label = (parsed.locationText || parsed.note || "Emergency SOS").slice(0, 80);
    const priorityCode = priority === "critical" ? "P1" : priority === "high" ? "P2" : "P3";
    await supabase.from("cases").insert({
      case_ref: caseRef,
      title: `SMS SOS: ${label}`,
      priority: priorityCode,
      status: "pending",
      latitude: hasGps ? parsed.latitude : null,
      longitude: hasGps ? parsed.longitude : null,
      is_duplicate: false,
      is_offline_sync: true,
      source: "sms",
    });
  } catch (err) {
    console.error("sms_inbound: could not mirror request into cases", err);
  }
}

/**
 * Core persistence workflow:
 * 1. Matches existing request by UUID Case ID, or by `[SMS Ref: <caseId>]` in
 *    description (linking duplicate SMS reports to the original case).
 * 2. When matched, updates GPS/source='sms' on public.requests and logs an
 *    audit entry in public.case_updates.
 * 3. Otherwise creates a new request with source = 'sms' linked to the sender's
 *    resident profile and active station so it appears in the responder queue
 *    and Offline-Origin Reports.
 */
export async function processInboundSms(
  supabase: SupabaseClient,
  payload: InboundSmsPayload,
): Promise<SmsProcessResult> {
  const senderPhone = normalizePhoneNumber(payload.from);
  if (!senderPhone) {
    throw new HttpError(
      400,
      "invalid_sender",
      "A valid sender phone number is required.",
    );
  }

  const rawBody = payload.body.trim();
  if (!rawBody) {
    throw new HttpError(400, "empty_message", "SMS body cannot be empty.");
  }

  const parsed = parseResidentSms(rawBody);

  // 1. Resolve sender profile (if registered) and default routing station.
  const phoneDigits = senderPhone.replace(/^\+/, "");
  const localPhone = senderPhone.startsWith("+60")
    ? `0${senderPhone.slice(3)}`
    : senderPhone;

  const { data: matchedProfiles } = await supabase
    .from("profiles")
    .select("id, role, phone")
    .or(`phone.eq.${senderPhone},phone.eq.${phoneDigits},phone.eq.${localPhone}`)
    .limit(1);

  let residentId: string | null = matchedProfiles?.[0]?.id ?? null;

  if (!residentId) {
    const { data: fallbackProfiles, error: fallbackError } = await supabase
      .from("profiles")
      .select("id")
      .eq("role", "resident")
      .order("created_at", { ascending: true })
      .limit(1);

    if (fallbackError || !fallbackProfiles?.[0]?.id) {
      throw new HttpError(
        500,
        "missing_resident_profile",
        "No resident profile available to own inbound SMS request.",
      );
    }
    residentId = fallbackProfiles[0].id;
  }

  const { data: activeStations } = await supabase
    .from("stations")
    .select("id")
    .order("created_at", { ascending: true })
    .limit(1);

  const defaultStationId: string | null = activeStations?.[0]?.id ?? null;

  // 2. Check for an existing case matching Case ID (UUID or SMS Ref duplicate).
  let existingRequest: Record<string, unknown> | null = null;

  if (parsed.caseId) {
    if (UUID_REGEX.test(parsed.caseId)) {
      const { data } = await supabase
        .from("requests")
        .select("id, resident_id, status, description, latitude, longitude, station_id, zone, source")
        .eq("id", parsed.caseId)
        .maybeSingle();
      existingRequest = data;
    }

    if (!existingRequest) {
      const safeRef = parsed.caseId.replace(/[%_]/g, "");
      const { data } = await supabase
        .from("requests")
        .select("id, resident_id, status, description, latitude, longitude, station_id, zone, source")
        .ilike("description", `%[SMS Ref: ${safeRef}]%`)
        .order("created_at", { ascending: false })
        .limit(1);
      existingRequest = data?.[0] ?? null;
    }
  }

  const summaryLine = buildDescription(parsed, senderPhone, payload.messageSid);

  if (existingRequest && typeof existingRequest.id === "string") {
    const existingId = existingRequest.id;
    const prevDesc = String(existingRequest.description ?? "").trim();
    const alreadyContainsSid =
      payload.messageSid != null && prevDesc.includes(`SID: ${payload.messageSid}`);

    const updatedDescription = alreadyContainsSid
      ? prevDesc
      : prevDesc
        ? `${prevDesc}\n[SMS Update] ${summaryLine}`
        : summaryLine;

    const updateFields: Record<string, unknown> = {
      source: "sms",
      description: updatedDescription,
    };

    if (parsed.gpsAvailable && parsed.latitude != null && parsed.longitude != null) {
      updateFields.latitude = parsed.latitude;
      updateFields.longitude = parsed.longitude;
    }

    if (!existingRequest.station_id && defaultStationId) {
      updateFields.station_id = defaultStationId;
    }

    const { error: updateError } = await supabase
      .from("requests")
      .update(updateFields)
      .eq("id", existingId);

    if (updateError) {
      throw new HttpError(500, "request_update_failed", updateError.message);
    }

    const authorId =
      typeof existingRequest.resident_id === "string"
        ? existingRequest.resident_id
        : residentId;

    await supabase.from("case_updates").insert({
      request_id: existingId,
      author_id: authorId,
      note: `SMS update linked (${senderPhone}): ${parsed.note || parsed.locationText || parsed.rawBody}`,
    });

    await mirrorToQueue(supabase, existingId, parsed, inferPriority(parsed), true);

    return {
      ok: true,
      action: "linked_update",
      caseId: existingId,
      externalCaseRef: parsed.caseId,
      source: "sms",
      linkedDuplicate: true,
      senderPhone,
      hasGps: parsed.gpsAvailable,
    };
  }

  // 3. Create a brand-new case with source = 'sms'.
  const insertRow: Record<string, unknown> = {
    resident_id: residentId,
    status: "pending",
    source: "sms",
    help_type: inferHelpType(parsed),
    priority: inferPriority(parsed),
    people_count: parsed.peopleCount,
    description: summaryLine,
    latitude: parsed.gpsAvailable ? parsed.latitude : null,
    longitude: parsed.gpsAvailable ? parsed.longitude : null,
    station_id: defaultStationId,
  };

  const { data: created, error: insertError } = await supabase
    .from("requests")
    .insert(insertRow)
    .select("id")
    .single();

  if (insertError || !created?.id) {
    throw new HttpError(
      500,
      "request_insert_failed",
      insertError?.message ?? "Failed to insert SMS request.",
    );
  }

  await mirrorToQueue(supabase, String(created.id), parsed, inferPriority(parsed), false);

  return {
    ok: true,
    action: "created",
    caseId: String(created.id),
    externalCaseRef: parsed.caseId,
    source: "sms",
    linkedDuplicate: false,
    senderPhone,
    hasGps: parsed.gpsAvailable,
  };
}

export function createSmsInboundHandler(
  supabaseFactory?: () => SupabaseClient,
  webhookSecretOverride?: string,
) {
  return async function handleRequest(request: Request): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response("ok", {
        status: 200,
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Headers":
            "authorization, x-client-info, apikey, content-type, x-webhook-secret",
          "Cache-Control": "no-store",
        },
      });
    }

    if (request.method !== "POST") {
      return new Response(
        JSON.stringify({
          error: "method_not_allowed",
          message: "Use POST to submit inbound SMS webhooks.",
        }),
        { status: 405, headers: JSON_HEADERS },
      );
    }

    try {
      const secret = webhookSecretOverride ?? Deno.env.get("SMS_WEBHOOK_SECRET");
      validateWebhookSecret(request, secret);

      const payload = await extractInboundPayload(request);

      const supabase = supabaseFactory
        ? supabaseFactory()
        : (() => {
            const url = Deno.env.get("SUPABASE_URL");
            const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
            if (!url || !serviceKey) {
              throw new HttpError(
                500,
                "server_misconfigured",
                "SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set.",
              );
            }
            return createClient(url, serviceKey, {
              auth: { persistSession: false, autoRefreshToken: false },
            });
          })();

      const result = await processInboundSms(supabase, payload);
      const acceptHeader = (request.headers.get("accept") ?? "").toLowerCase();
      const preferTwiml =
        payload.isTwilioForm || acceptHeader.includes("text/xml") || acceptHeader.includes("application/xml");

      return formatResponse(result, preferTwiml);
    } catch (err) {
      if (err instanceof HttpError) {
        return new Response(
          JSON.stringify({ error: err.code, message: err.message }),
          { status: err.status, headers: JSON_HEADERS },
        );
      }
      const message = err instanceof Error ? err.message : "Unexpected error.";
      return new Response(
        JSON.stringify({ error: "internal_error", message }),
        { status: 500, headers: JSON_HEADERS },
      );
    }
  };
}

export const handleRequest = createSmsInboundHandler();

if (import.meta.main) {
  Deno.serve(handleRequest);
}
 