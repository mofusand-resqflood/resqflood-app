import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const PIN_REGEX = /^\d{6}$/;
const HEX_SALT_REGEX = /^[0-9a-f]{32}$/i;
const HEX_HASH_REGEX = /^[0-9a-f]{64}$/i;
const PBKDF2_ITERATIONS = 100_000;

type MemberRecord = {
  id: string;
  station_id: string;
  member_id: string;
  pin_salt: string;
  pin_hash: string;
  is_active: boolean;
  failed_pin_attempts: number;
  pin_locked_until: string | null;
};

function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "Pragma": "no-cache",
    },
  });
}

function normalizeIdentifier(value: unknown): string {
  return typeof value === "string"
    ? value.trim().toUpperCase()
    : "";
}

function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

// No return type on purpose: newer TypeScript versions accept the plain
// Uint8Array<ArrayBuffer> it infers for crypto.subtle, but not the wider one.
function hexToBytes(hex: string) {
  const bytes = new Uint8Array(hex.length / 2);

  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = Number.parseInt(hex.substring(i * 2, i * 2 + 2), 16);
  }

  return bytes;
}

/**
 * Matches admin_create_member.hashPin exactly:
 * PBKDF2-HMAC-SHA256, 100,000 iterations, 256-bit output.
 */
async function hashPin(
  pin: string,
  saltHex: string,
): Promise<string> {
  if (!PIN_REGEX.test(pin) || !HEX_SALT_REGEX.test(saltHex)) {
    throw new Error("Invalid PIN hash parameters.");
  }

  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(pin),
    "PBKDF2",
    false,
    ["deriveBits"],
  );

  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt: hexToBytes(saltHex),
      iterations: PBKDF2_ITERATIONS,
      hash: "SHA-256",
    },
    keyMaterial,
    256,
  );

  return bytesToHex(new Uint8Array(derivedBits));
}

/**
 * Compare equal-length hash strings without an early character mismatch exit.
 */
function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;

  let difference = 0;

  for (let i = 0; i < a.length; i++) {
    difference |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }

  return difference === 0;
}

function buildMemberAuthEmail(
  stationId: string,
  memberId: string,
): string {
  const safeStation = stationId.toLowerCase().replace(/[^a-z0-9_-]/g, "_");
  const safeMember = memberId.toLowerCase().replace(/[^a-z0-9_-]/g, "_");

  return `${safeMember}.${safeStation}@members.resqflood.internal`;
}

function isCurrentlyLocked(member: MemberRecord): boolean {
  if (!member.pin_locked_until) return false;

  const lockExpiry = Date.parse(member.pin_locked_until);

  return Number.isFinite(lockExpiry) && lockExpiry > Date.now();
}

// Tests pass their own client factory. The deployed function uses the default.
export async function handleMemberLogin(
  req: Request,
  makeClient: typeof createClient = createClient,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    console.error("Member login server configuration is incomplete.");
    return jsonResponse({ error: "server_configuration_error" }, 500);
  }

  let body: Record<string, unknown>;

  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "invalid_request" }, 400);
  }

  const stationId = normalizeIdentifier(body.station_id);
  const memberId = normalizeIdentifier(body.member_id);
  const pin = body.pin;

  if (
    !stationId ||
    !memberId ||
    typeof pin !== "string" ||
    !PIN_REGEX.test(pin)
  ) {
    return jsonResponse({
      error: "invalid_request",
      message: "Enter your Station ID, Member ID, and six-digit PIN.",
    }, 400);
  }

  const adminClient = makeClient(supabaseUrl, serviceRoleKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });

  // Look up only pre-provisioned members. Never create an account here.
  const { data: member, error: lookupError } = await adminClient
    .from("responder_members")
    .select(
      "id, station_id, member_id, pin_salt, pin_hash, is_active, failed_pin_attempts, pin_locked_until",
    )
    .eq("station_id", stationId)
    .eq("member_id", memberId)
    .maybeSingle();

  if (lookupError) {
    console.error("Member login lookup failed:", lookupError.message);
    return jsonResponse({ error: "login_unavailable" }, 503);
  }

  // Same response for an unknown member and an incorrect PIN.
  if (!member) {
    return jsonResponse({
      error: "invalid_credentials",
      message: "Station ID, Member ID, or PIN is incorrect.",
    }, 401);
  }

  const responder = member as MemberRecord;

  if (!responder.is_active) {
    return jsonResponse({
      error: "account_deactivated",
      message: "This responder account is deactivated. Contact an administrator.",
    }, 403);
  }

  if (isCurrentlyLocked(responder)) {
    return jsonResponse({
      error: "account_locked",
      message: "Too many incorrect PIN attempts. Try again after 15 minutes.",
      locked_until: responder.pin_locked_until,
    }, 423);
  }

  if (
    !HEX_SALT_REGEX.test(responder.pin_salt) ||
    !HEX_HASH_REGEX.test(responder.pin_hash)
  ) {
    console.error("Responder PIN hash configuration is invalid.");
    return jsonResponse({ error: "login_unavailable" }, 503);
  }

  let candidateHash: string;

  try {
    candidateHash = await hashPin(pin, responder.pin_salt);
  } catch (error) {
    console.error("PIN verification failed:", error);
    return jsonResponse({ error: "login_unavailable" }, 503);
  }

  if (!constantTimeEqual(candidateHash, responder.pin_hash.toLowerCase())) {
    // Atomic counter update and lockout in PostgreSQL.
    const { data: failureResult, error: failureError } =
      await adminClient.rpc("record_member_pin_failure", {
        p_member_id: responder.id,
      });

    if (failureError) {
      console.error("Failed to record PIN attempt:", failureError.message);
      return jsonResponse({ error: "login_unavailable" }, 503);
    }

    const failure = Array.isArray(failureResult)
      ? failureResult[0]
      : failureResult;

    if (failure?.is_locked === true) {
      return jsonResponse({
        error: "account_locked",
        message: "Too many incorrect PIN attempts. Try again after 15 minutes.",
        locked_until: failure.locked_until,
      }, 423);
    }

    return jsonResponse({
      error: "invalid_credentials",
      message: "Station ID, Member ID, or PIN is incorrect.",
      attempts_remaining: Math.max(
        0,
        5 - Number(failure?.failed_attempts ?? 0),
      ),
    }, 401);
  }

  // Generate a one-time token for the existing internal Auth account.
  // The random internal password is never returned to the client.
  const internalEmail = buildMemberAuthEmail(stationId, memberId);

  const { data: linkData, error: linkError } =
    await adminClient.auth.admin.generateLink({
      type: "magiclink",
      email: internalEmail,
    });

  if (linkError || !linkData?.properties?.hashed_token) {
    console.error(
      "Failed to generate responder login token:",
      linkError?.message ?? "No hashed token returned.",
    );
    return jsonResponse({ error: "login_unavailable" }, 503);
  }

  // This database operation checks the lock state atomically and resets
  // attempts only if the member is still active and not currently locked.
  const { data: completed, error: completeError } =
    await adminClient.rpc("complete_member_pin_login", {
      p_member_id: responder.id,
    });

  if (completeError) {
    console.error(
      "Failed to complete responder PIN login:",
      completeError.message,
    );
    return jsonResponse({ error: "login_unavailable" }, 503);
  }

  if (completed !== true) {
    return jsonResponse({
      error: "account_locked",
      message: "This account is currently unavailable for login.",
    }, 423);
  }

  return jsonResponse({
    success: true,
    token_hash: linkData.properties.hashed_token,
    verification_type: "magiclink",
  });
}

if (import.meta.main) {
  // Only the request is passed on, so the server's second argument can never
  // be mistaken for the client factory.
  serve((req: Request) => handleMemberLogin(req));
}
