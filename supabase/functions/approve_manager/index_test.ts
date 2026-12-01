import { assertEquals } from "https://deno.land/std@0.168.0/testing/asserts.ts";
import {
  handleApproveManagerRequest,
  isValidUuid,
  sanitizeAuthorisedZones,
} from "./index.ts";

Deno.test("isValidUuid validates UUID strings strictly", () => {
  assertEquals(isValidUuid("550e8400-e29b-41d4-a716-446655440000"), true);
  assertEquals(isValidUuid("not-a-uuid"), false);
  assertEquals(isValidUuid(""), false);
  assertEquals(isValidUuid(null), false);
});

Deno.test("sanitizeAuthorisedZones trims, removes blanks, and deduplicates zones", () => {
  assertEquals(
    sanitizeAuthorisedZones([
      "  Temerloh  ",
      "Mentakab",
      "temerloh",
      "",
      "  ",
      123,
    ]),
    ["Temerloh", "Mentakab"],
  );
  assertEquals(sanitizeAuthorisedZones(null), []);
});

Deno.test("approve_manager rejects unauthenticated requests with 401", async () => {
  Deno.env.set("SUPABASE_URL", "https://example.supabase.co");
  Deno.env.set("SUPABASE_ANON_KEY", "anon-test-key");
  Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "service-role-test-key");

  const req = new Request("http://localhost/approve_manager", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      action: "approve",
      manager_id: "550e8400-e29b-41d4-a716-446655440000",
      organisation: "JKM Pahang",
      authorised_zones: ["Temerloh"],
    }),
  });

  const res = await handleApproveManagerRequest(req);
  assertEquals(res.status, 401);
});