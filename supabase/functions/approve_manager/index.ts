import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

export function isValidUuid(value: unknown): value is string {
  return typeof value === "string" && uuidPattern.test(value.trim());
}

// Retained for compatibility. Zones never grant access.
export function sanitizeAuthorisedZones(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];

  const seen = new Set<string>();

  return raw
    .filter((item): item is string => typeof item === "string")
    .map((item) => item.trim())
    .filter((item) => {
      if (!item || seen.has(item.toLowerCase())) return false;
      seen.add(item.toLowerCase());
      return true;
    });
}

function json(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

export async function handleApproveManagerRequest(
  req: Request,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return json({ error: "Method not allowed." }, 405);
  }

  const authorization = req.headers.get("Authorization");

  if (!authorization || !/^Bearer\s+\S+$/i.test(authorization)) {
    return json(
      { error: "Missing or invalid Authorization header." },
      401,
    );
  }

  let body: Record<string, unknown>;

  try {
    const value: unknown = await req.json();

    if (
      !value ||
      typeof value !== "object" ||
      Array.isArray(value)
    ) {
      return json({ error: "Expected a JSON object." }, 400);
    }

    body = value as Record<string, unknown>;
  } catch {
    return json({ error: "Invalid JSON request body." }, 400);
  }

  if (
    !isValidUuid(body.manager_id) ||
    !["approve", "reject"].includes(String(body.action))
  ) {
    return json(
      {
        error:
          "Valid manager_id and approve/reject action required.",
      },
      400,
    );
  }

  const approving = body.action === "approve";

  if (
    approving &&
    (
      !isValidUuid(body.organisation_id) ||
      !isValidUuid(body.shelter_id)
    )
  ) {
    return json(
      {
        error:
          "Approvals require organisation_id and shelter_id UUIDs.",
      },
      400,
    );
  }

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");

  if (!url || !anonKey) {
    return json(
      { error: "Supabase server configuration missing." },
      500,
    );
  }

  try {
    // Use the caller's JWT, not service_role.
    // SQL checks active administrator membership and updates atomically.
    const client = createClient(url, anonKey, {
      global: {
        headers: { Authorization: authorization },
      },
      auth: {
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUrl: false,
      },
    });

    const {
      data: { user },
      error: authError,
    } = await client.auth.getUser();

    if (authError || !user) {
      return json({ error: "Unauthorized caller." }, 401);
    }

    const { data, error } = await client.rpc(
      "review_shelter_manager",
      {
        p_manager: body.manager_id.trim(),
        p_action: body.action,
        p_organisation: approving
          ? (body.organisation_id as string).trim()
          : null,
        p_shelter: approving
          ? (body.shelter_id as string).trim()
          : null,
        p_reason: typeof body.rejection_reason === "string"
          ? body.rejection_reason.trim()
          : null,
      },
    );

    if (error) {
      const status = error.code === "42501"
        ? 403
        : ["22023", "23503", "23514"].includes(error.code)
        ? 400
        : 500;

      return json(
        {
          error: status === 500
            ? "Manager review failed."
            : error.message,
        },
        status,
      );
    }

    return json({
      message: approving
        ? "Shelter manager approved successfully."
        : "Shelter manager rejected.",
      manager: data,
    });
  } catch {
    return json(
      {
        error:
          "Unable to contact the authentication/database service.",
      },
      503,
    );
  }
}

if (import.meta.main) {
  Deno.serve(handleApproveManagerRequest);
}
