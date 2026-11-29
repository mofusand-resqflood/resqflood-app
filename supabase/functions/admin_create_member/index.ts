import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const VALID_ROLES = ["first_responder", "admin"] as const;
type MemberRole = (typeof VALID_ROLES)[number];

type AdminAction = "create" | "deactivate" | "reset_pin";

const PIN_REGEX = /^\d{6}$/;
const PBKDF2_ITERATIONS = 100_000;

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/**
 * Generates a 16-byte cryptographic random salt and hashes a 6-digit PIN using
 * PBKDF2-HMAC-SHA256 (100,000 iterations). Never logs or returns the raw PIN.
 */
export async function hashPin(
  pin: string,
  providedSaltHex?: string,
): Promise<{ saltHex: string; hashHex: string }> {
  if (!PIN_REGEX.test(pin)) {
    throw new Error("PIN must be exactly 6 numeric digits.");
  }

  const saltBytes = providedSaltHex
    ? new Uint8Array(
        providedSaltHex.match(/.{1,2}/g)!.map((byte) => parseInt(byte, 16)),
      )
    : crypto.getRandomValues(new Uint8Array(16));

  const encoder = new TextEncoder();
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    encoder.encode(pin),
    "PBKDF2",
    false,
    ["deriveBits"],
  );

  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt: saltBytes,
      iterations: PBKDF2_ITERATIONS,
      hash: "SHA-256",
    },
    keyMaterial,
    256,
  );

  return {
    saltHex: bytesToHex(saltBytes),
    hashHex: bytesToHex(new Uint8Array(derivedBits)),
  };
}

export function isValidPin(pin: unknown): pin is string {
  return typeof pin === "string" && PIN_REGEX.test(pin);
}

export function normalizeIdentifier(value: unknown): string {
  return typeof value === "string" ? value.trim().toUpperCase() : "";
}

/**
 * Synthesizes a deterministic internal email for Supabase Auth so responders
 * can sign in via Station ID + Member ID + PIN without public email sign-up.
 */
function buildMemberAuthEmail(stationId: string, memberId: string): string {
  const safeStation = stationId.toLowerCase().replace(/[^a-z0-9_-]/g, "_");
  const safeMember = memberId.toLowerCase().replace(/[^a-z0-9_-]/g, "_");
  return `${safeMember}.${safeStation}@members.resqflood.internal`;
}

export async function handleAdminMemberRequest(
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

  // 2. Verify caller is an active admin in responder_members
  const { data: callerMember, error: callerLookupError } = await adminClient
    .from("responder_members")
    .select("id, role, is_active, station_id")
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
      { error: "Forbidden: only active administrators can manage members." },
      403,
    );
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON request body." }, 400);
  }

  const action = (body.action ?? "create") as AdminAction;
  if (!["create", "deactivate", "reset_pin"].includes(action)) {
    return jsonResponse(
      {
        error:
          "Invalid action. Expected 'create', 'deactivate', or 'reset_pin'.",
      },
      400,
    );
  }

  const stationId = normalizeIdentifier(body.station_id);
  const memberId = normalizeIdentifier(body.member_id);

  if (!stationId || !memberId) {
    return jsonResponse(
      { error: "Both station_id and member_id are required." },
      400,
    );
  }

  // ACTION 1: CREATE MEMBER
  if (action === "create") {
    const role = body.role as MemberRole;
    if (!VALID_ROLES.includes(role)) {
      return jsonResponse(
        { error: "Invalid role. Must be 'first_responder' or 'admin'." },
        400,
      );
    }

    if (!isValidPin(body.pin)) {
      return jsonResponse(
        { error: "PIN must be exactly 6 numeric digits." },
        400,
      );
    }

    const fullName =
      typeof body.full_name === "string" && body.full_name.trim().length > 0
        ? body.full_name.trim()
        : `${memberId} (${stationId})`;

    // Check duplicate (station_id, member_id) before creating Auth user
    const { data: existingMember } = await adminClient
      .from("responder_members")
      .select("id")
      .eq("station_id", stationId)
      .eq("member_id", memberId)
      .maybeSingle();

    if (existingMember) {
      return jsonResponse(
        {
          error: `Member ${memberId} already exists at station ${stationId}.`,
        },
        409,
      );
    }

    // Hash PIN (never log body.pin)
    const { saltHex, hashHex } = await hashPin(body.pin);
    const internalEmail = buildMemberAuthEmail(stationId, memberId);
    const internalPassword = crypto.randomUUID() + crypto.randomUUID();

    const { data: createdAuth, error: createAuthError } =
      await adminClient.auth.admin.createUser({
        email: internalEmail,
        password: internalPassword,
        email_confirm: true,
        app_metadata: {
          role: "first_responder",
          member_role: role,
          station_id: stationId,
          member_id: memberId,
        },
      });

    if (createAuthError || !createdAuth.user) {
      console.error(
        `Failed to create auth user for ${stationId}/${memberId}:`,
        createAuthError?.message,
      );
      return jsonResponse(
        { error: createAuthError?.message ?? "Failed to create auth account." },
        400,
      );
    }

    const newUserId = createdAuth.user.id;

    // Insert base profile row (profiles.role uses 'first_responder')
    const { error: profileError } = await adminClient.from("profiles").upsert({
      id: newUserId,
      role: "first_responder",
      full_name: fullName,
    });

    if (profileError) {
      await adminClient.auth.admin.deleteUser(newUserId);
      console.error(
        `Failed to create profile for ${stationId}/${memberId}:`,
        profileError.message,
      );
      return jsonResponse({ error: "Failed to create member profile." }, 500);
    }

    // Insert responder_members record with hashed PIN only
    const { data: insertedMember, error: memberInsertError } = await adminClient
      .from("responder_members")
      .insert({
        id: newUserId,
        station_id: stationId,
        member_id: memberId,
        role,
        pin_salt: saltHex,
        pin_hash: hashHex,
        is_active: true,
        created_by: callerUser.id,
      })
      .select("id, station_id, member_id, role, is_active, created_at")
      .single();

    if (memberInsertError) {
      await adminClient.auth.admin.deleteUser(newUserId);
      console.error(
        `Failed to insert responder_member for ${stationId}/${memberId}:`,
        memberInsertError.message,
      );
      return jsonResponse(
        { error: "Failed to register member credentials." },
        500,
      );
    }

    console.info(
      `Admin ${callerUser.id} created member ${stationId}/${memberId} with role=${role}.`,
    );

    return jsonResponse(
      {
        message: "Member pre-registered successfully.",
        member: insertedMember,
      },
      201,
    );
  }

  // Lookup existing target member for deactivate / reset_pin
  const { data: targetMember, error: lookupError } = await adminClient
    .from("responder_members")
    .select("id, station_id, member_id, role, is_active")
    .eq("station_id", stationId)
    .eq("member_id", memberId)
    .maybeSingle();

  if (lookupError) {
    console.error("Member lookup failed:", lookupError.message);
    return jsonResponse({ error: "Failed to look up member." }, 500);
  }

  if (!targetMember) {
    return jsonResponse(
      { error: `Member ${memberId} at station ${stationId} was not found.` },
      404,
    );
  }

  // ACTION 2: DEACTIVATE MEMBER
  if (action === "deactivate") {
    if (targetMember.id === callerUser.id) {
      return jsonResponse(
        { error: "Administrators cannot deactivate their own account." },
        400,
      );
    }

    const deactivatedAt = new Date().toISOString();

    const { data: updatedMember, error: deactivateError } = await adminClient
      .from("responder_members")
      .update({
        is_active: false,
        deactivated_at: deactivatedAt,
      })
      .eq("id", targetMember.id)
      .select("id, station_id, member_id, role, is_active, deactivated_at")
      .single();

    if (deactivateError) {
      console.error(
        `Failed to deactivate ${stationId}/${memberId}:`,
        deactivateError.message,
      );
      return jsonResponse({ error: "Failed to deactivate member." }, 500);
    }

    // Revoke Supabase Auth login access
    const { error: banError } = await adminClient.auth.admin.updateUserById(
      targetMember.id,
      { ban_duration: "876000h" },
    );

    if (banError) {
      console.error(
        `Member ${stationId}/${memberId} marked inactive, but auth ban failed:`,
        banError.message,
      );
    }

    console.info(
      `Admin ${callerUser.id} deactivated member ${stationId}/${memberId}.`,
    );

    return jsonResponse({
      message: "Member deactivated successfully.",
      member: updatedMember,
    });
  }

  // ACTION 3: RESET PIN
  if (!isValidPin(body.pin)) {
    return jsonResponse(
      { error: "New PIN must be exactly 6 numeric digits." },
      400,
    );
  }

  const { saltHex, hashHex } = await hashPin(body.pin);

  const { data: resetResult, error: resetError } = await adminClient
    .from("responder_members")
    .update({
      pin_salt: saltHex,
      pin_hash: hashHex,
    })
    .eq("id", targetMember.id)
    .select("id, station_id, member_id, role, is_active, updated_at")
    .single();

  if (resetError) {
    console.error(
      `Failed to reset PIN for ${stationId}/${memberId}:`,
      resetError.message,
    );
    return jsonResponse({ error: "Failed to reset member PIN." }, 500);
  }

  console.info(
    `Admin ${callerUser.id} reset PIN for member ${stationId}/${memberId}.`,
  );

  return jsonResponse({
    message: "Member PIN reset successfully.",
    member: resetResult,
  });
}

if (import.meta.main) {
  serve(handleAdminMemberRequest);
}