import {
  assertEquals,
  assertNotEquals,
  assertRejects,
} from "https://deno.land/std@0.168.0/testing/asserts.ts";
import {
  handleAdminMemberRequest,
  hashPin,
  isValidPin,
  normalizeIdentifier,
} from "./index.ts";

Deno.test("PIN validation accepts only 6 numeric digits", () => {
  assertEquals(isValidPin("000000"), true);
  assertEquals(isValidPin("482910"), true);
  assertEquals(isValidPin("12345"), false);
  assertEquals(isValidPin("1234567"), false);
  assertEquals(isValidPin("12ab56"), false);
  assertEquals(isValidPin(482910), false);
});

Deno.test("hashPin produces salted PBKDF2-SHA256 hash without exposing PIN", async () => {
  const first = await hashPin("482910");
  const second = await hashPin("482910");
  const reproduced = await hashPin("482910", first.saltHex);

  assertEquals(first.saltHex.length, 32);
  assertEquals(first.hashHex.length, 64);
  assertNotEquals(first.hashHex, "482910");
  assertNotEquals(first.saltHex, second.saltHex);
  assertNotEquals(first.hashHex, second.hashHex);
  assertEquals(reproduced.hashHex, first.hashHex);

  await assertRejects(() => hashPin("1234"), Error);
});

Deno.test("normalizeIdentifier trims and uppercases station and member IDs", () => {
  assertEquals(normalizeIdentifier("  bbp-shah-alam "), "BBP-SHAH-ALAM");
  assertEquals(normalizeIdentifier("fr-104"), "FR-104");
  assertEquals(normalizeIdentifier(null), "");
});

Deno.test("Edge Function rejects unauthenticated requests with 401", async () => {
  Deno.env.set("SUPABASE_URL", "https://example.supabase.co");
  Deno.env.set("SUPABASE_ANON_KEY", "anon-test-key");
  Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "service-role-test-key");

  const req = new Request("http://localhost/admin_create_member", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      action: "create",
      station_id: "BBP-SHAH-ALAM",
      member_id: "FR-104",
      role: "first_responder",
      pin: "482910",
    }),
  });

  const res = await handleAdminMemberRequest(req);
  assertEquals(res.status, 401);
});