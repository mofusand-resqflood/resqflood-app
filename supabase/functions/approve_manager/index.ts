import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const VALID_ACTIONS = ["approve", "reject"] as const;
type ApprovalAction = (typeof VALID_ACTIONS)[number];

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

export function isValidUuid(value: unknown): value is string {
  return typeof value === "string" && UUID_REGEX.test(value.trim());
}

export function sanitizeAuthorisedZones(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  const seen = new Set<string>();
  const cleaned: string[] = [];

  for (const item of raw) {
    if (typeof item === "string") {
      const normalized = item.trim();
      if (normalized.length > 0 && !seen.has(normalized.toLowerCase())) {
        seen.add(normalized.toLowerCase());
        cleaned.push(normalized);
      }
    }
  }
  return cleaned;
}

export async function handleApproveManagerRequest(
  req: Request,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return jsonResponse(
      { error: "Server Supabase environment variables are not configured." },
      500,
    );
  }

  // 1. Authenticate caller via Bearer token
  const authHeader = req.headers.get("Authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return jsonResponse(
      { error: "Missing or invalid Authorization header." },
      401,
    );
  }

  const callerClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const {
    data: { user: callerUser },
    error: authError,
  } = await callerClient.auth.getUser();

  if (authError || !callerUser) {
    return jsonResponse({ error: "Unauthorized caller." }, 401);
  }

  // Service-role client stays strictly on the server
  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // 2. Verify caller is an active administrator in responder_members
  const { data: callerMember, error: callerLookupError } = await adminClient
    .from("responder_members")
    .select("id, role, is_active")
    .eq("id", callerUser.id)
    .maybeSingle();

  if (callerLookupError) {
    console.error("Admin verification query failed:", callerLookupError.message);
    return jsonResponse(
      { error: "Failed to verify administrator permissions." },
      500,
    );
  }

  if (!callerMember || !callerMember.is_active || callerMember.role !== "admin") {
    return jsonResponse(
      { error: "Forbidden: only active administrators can approve managers." },
      403,
    );
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON request body." }, 400);
  }

  const managerId = typeof body.manager_id === "string"
    ? body.manager_id.trim()
    : "";
  if (!isValidUuid(managerId)) {
    return jsonResponse(
      { error: "A valid manager_id (UUID) is required." },
      400,
    );
  }

  const action = body.action as ApprovalAction;
  if (!VALID_ACTIONS.includes(action)) {
    return jsonResponse(
      { error: "Invalid action. Expected 'approve' or 'reject'." },
      400,
    );
  }

  // Verify target profile exists
  const { data: targetProfile, error: profileLookupError } = await adminClient
    .from("profiles")
    .select("id, role, full_name, phone")
    .eq("id", managerId)
    .maybeSingle();

  if (profileLookupError) {
    console.error("Target profile lookup failed:", profileLookupError.message);
    return jsonResponse({ error: "Failed to look up manager profile." }, 500);
  }

  if (!targetProfile) {
    return jsonResponse(
      { error: `Manager account ${managerId} was not found.` },
      404,
    );
  }

  const reviewedAt = new Date().toISOString();

  if (action === "approve") {
    const organisation = typeof body.organisation === "string"
      ? body.organisation.trim()
      : "";
    if (!organisation) {
      return jsonResponse(
        { error: "organisation is required when approving a shelter manager." },
        400,
      );
    }

    const authorisedZones = sanitizeAuthorisedZones(body.authorised_zones);
    if (authorisedZones.length === 0) {
      return jsonResponse(
        {
          error:
            "At least one entry in authorised_zones is required when approving a shelter manager.",
        },
        400,
      );
    }

    // Ensure profiles.role is set to 'shelter_manager'
    if (targetProfile.role !== "shelter_manager") {
      const { error: roleUpdateError } = await adminClient
        .from("profiles")
        .update({ role: "shelter_manager" })
        .eq("id", managerId);

      if (roleUpdateError) {
        console.error(
          `Failed to update role for ${managerId}:`,
          roleUpdateError.message,
        );
        return jsonResponse(
          { error: "Failed to assign shelter_manager role." },
          500,
        );
      }
    }

    const { data: approvedRecord, error: approveError } = await adminClient
      .from("shelter_managers")
      .upsert({
        id: managerId,
        approval_status: "approved",
        organisation,
        authorised_zones: authorisedZones,
        rejection_reason: null,
        reviewed_by: callerUser.id,
        reviewed_at: reviewedAt,
      })
      .select(
        "id, approval_status, organisation, authorised_zones, reviewed_by, reviewed_at, updated_at",
      )
      .single();

    if (approveError) {
      console.error(
        `Failed to approve manager ${managerId}:`,
        approveError.message,
      );
      return jsonResponse(
        { error: "Failed to approve shelter manager account." },
        500,
      );
    }

    console.info(
      `Admin ${callerUser.id} approved shelter manager ${managerId} (${organisation}, zones=${authorisedZones.join(",")}).`,
    );

    return jsonResponse({
      message: "Shelter manager approved successfully.",
      manager: approvedRecord,
    });
  }

  // ACTION: REJECT
  const rejectionReason = typeof body.rejection_reason === "string" &&
      body.rejection_reason.trim().length > 0
    ? body.rejection_reason.trim()
    : null;

  const { data: rejectedRecord, error: rejectError } = await adminClient
    .from("shelter_managers")
    .upsert({
      id: managerId,
      approval_status: "rejected",
      authorised_zones: [],
      rejection_reason: rejectionReason,
      reviewed_by: callerUser.id,
      reviewed_at: reviewedAt,
    })
    .select(
      "id, approval_status, organisation, authorised_zones, rejection_reason, reviewed_by, reviewed_at, updated_at",
    )
    .single();

  if (rejectError) {
    console.error(
      `Failed to reject manager ${managerId}:`,
      rejectError.message,
    );
    return jsonResponse(
      { error: "Failed to reject shelter manager account." },
      500,
    );
  }

  console.info(`Admin ${callerUser.id} rejected shelter manager ${managerId}.`);

  return jsonResponse({
    message: "Shelter manager application rejected.",
    manager: rejectedRecord,
  });
}

if (import.meta.main) {
  serve(handleApproveManagerRequest);
}
