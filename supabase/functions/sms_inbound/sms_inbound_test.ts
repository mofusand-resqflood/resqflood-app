// RQF-384 verification tests: validates sender, parses agreed resident SMS
// templates, creates/updates requests with source = 'sms', links duplicate
// Case IDs, and tests 5 realistic inbound SMS messages.
import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import {
  createSmsInboundHandler,
  normalizePhoneNumber,
  parseResidentSms,
} from "./index.ts";

interface MockDbState {
  profiles: Array<Record<string, unknown>>;
  stations: Array<Record<string, unknown>>;
  requests: Array<Record<string, unknown>>;
  caseUpdates: Array<Record<string, unknown>>;
  cases: Array<Record<string, unknown>>;
}

function createMockSupabase(state: MockDbState): SupabaseClient {
  let seq = 1;

  function makeQuery(table: string) {
    const filters: Array<(row: Record<string, unknown>) => boolean> = [];
    let pendingUpdate: Record<string, unknown> | null = null;
    let pendingInsert: Record<string, unknown> | null = null;
    let limitCount: number | null = null;

    const getTable = (): Array<Record<string, unknown>> => {
      if (table === "profiles") return state.profiles;
      if (table === "stations") return state.stations;
      if (table === "requests") return state.requests;
      if (table === "case_updates") return state.caseUpdates;
      if (table === "cases") return state.cases;
      return [];
    };

    const execute = async () => {
      const rows = getTable();

      if (pendingInsert) {
        const id =
          typeof pendingInsert.id === "string"
            ? pendingInsert.id
            : `00000000-0000-4000-8000-${String(seq++).padStart(12, "0")}`;
        const record = {
          id,
          created_at: new Date().toISOString(),
          ...pendingInsert,
        };
        rows.push(record);
        return { data: record, error: null };
      }

      const matched = rows.filter((row) => filters.every((fn) => fn(row)));

      if (pendingUpdate) {
        for (const row of matched) {
          Object.assign(row, pendingUpdate);
        }
        return { data: matched, error: null };
      }

      const sliced = limitCount != null ? matched.slice(0, limitCount) : matched;
      return { data: sliced, error: null };
    };

    const builder: Record<string, unknown> = {
      select(_cols?: string) {
        return builder;
      },
      insert(row: Record<string, unknown>) {
        pendingInsert = row;
        return builder;
      },
      update(patch: Record<string, unknown>) {
        pendingUpdate = patch;
        return builder;
      },
      eq(col: string, val: unknown) {
        filters.push((row) => row[col] === val);
        return builder;
      },
      ilike(col: string, pattern: string) {
        const needle = pattern.replaceAll("%", "").toLowerCase();
        filters.push((row) =>
          String(row[col] ?? "").toLowerCase().includes(needle)
        );
        return builder;
      },
      or(expr: string) {
        const parts = expr.split(",").map((part) => {
          const [, , val] = part.split(".");
          return val;
        });
        filters.push((row) => parts.includes(String(row.phone ?? "")));
        return builder;
      },
      order(_col: string, _opts?: unknown) {
        return builder;
      },
      limit(n: number) {
        limitCount = n;
        return builder;
      },
      async maybeSingle() {
        const res = await execute();
        const first = Array.isArray(res.data) ? (res.data[0] ?? null) : res.data;
        return { data: first, error: res.error };
      },
      async single() {
        const res = await execute();
        const first = Array.isArray(res.data) ? (res.data[0] ?? null) : res.data;
        return { data: first, error: res.error };
      },
      then(resolve: (value: unknown) => unknown) {
        return execute().then(resolve);
      },
    };

    return builder;
  }

  return {
    from(table: string) {
      return makeQuery(table);
    },
  } as unknown as SupabaseClient;
}

function seedState(): MockDbState {
  const existingCaseId = "11111111-1111-4111-8111-111111111111";
  return {
    profiles: [
      {
        id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
        role: "resident",
        phone: "+60123456789",
      },
    ],
    stations: [
      {
        id: "STN-JB-01",
      },
    ],
    requests: [
      {
        id: existingCaseId,
        resident_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
        status: "pending",
        source: "app",
        description: "Initial app SOS from Taman Sri Muda",
        latitude: 3.0319,
        longitude: 101.5356,
        station_id: "STN-JB-01",
        zone: "Zone A - Johor Bahru",
      },
    ],
    caseUpdates: [],
    cases: [],
  };
}

Deno.test("Phone normalization and template parser handle Malaysian SMS formats", () => {
  if (normalizePhoneNumber("012-345 6789") !== "+60123456789") {
    throw new Error("Expected local 012 number to normalize to +60123456789");
  }
  if (normalizePhoneNumber("invalid-sender") !== null) {
    throw new Error("Expected invalid sender to return null");
  }

  const parsed = parseResidentSms(
    [
      "RESQFLOOD SOS",
      "Case: RQF-8821",
      "People: 4",
      "GPS: 1.492659,103.741359",
      "Location: Jalan Skudai, Taman Tun Aminah",
      "Please coordinate using this case ID.",
    ].join("\n"),
  );

  if (parsed.caseId !== "RQF-8821" || parsed.peopleCount !== 4) {
    throw new Error("Failed to extract caseId or peopleCount");
  }
  if (!parsed.gpsAvailable || parsed.latitude !== 1.492659) {
    throw new Error("Failed to extract GPS coordinates");
  }
});

Deno.test("Sample SMS 1: New RESQFLOOD SOS creates request with source = sms and GPS", async () => {
  const state = seedState();
  const handler = createSmsInboundHandler(() => createMockSupabase(state), "secret-123");

  const sms1 = [
    "RESQFLOOD SOS",
    "Case: RQF-9001",
    "People: 5",
    "GPS: 1.492659,103.741359",
    "Location: Kampung Melayu Majidee, roof level water",
    "Please coordinate using this case ID.",
  ].join("\n");

  const res = await handler(
    new Request("https://example.invalid/sms_inbound", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-webhook-secret": "secret-123",
      },
      body: JSON.stringify({
        from: "+60123456789",
        body: sms1,
        message_id: "SM-001",
      }),
    }),
  );

  const json = await res.json();
  if (res.status !== 201 || json.action !== "created" || json.source !== "sms") {
    throw new Error(`Unexpected response for Sample SMS 1: ${JSON.stringify(json)}`);
  }

  const created = state.requests.find((r) => r.id === json.caseId);
  if (!created || created.source !== "sms" || created.people_count !== 5) {
    throw new Error("Created request missing source='sms' or people_count=5");
  }

  // The responder queue reads public.cases, so the SMS must be mirrored there.
  const queued = state.cases.find((c) => c.source === "sms");
  if (!queued || queued.priority !== "P1" || queued.is_offline_sync !== true) {
    throw new Error("SMS case was not mirrored into public.cases for the responder queue");
  }
  if (created.station_id !== "STN-JB-01") {
    throw new Error("SMS request should be routed to the first station");
  }
});

Deno.test("Sample SMS 2: RESQFLOOD EMERGENCY UPDATE links to existing UUID case ID", async () => {
  const state = seedState();
  const handler = createSmsInboundHandler(() => createMockSupabase(state), "secret-123");
  const existingId = "11111111-1111-4111-8111-111111111111";

  const sms2 = [
    "RESQFLOOD EMERGENCY UPDATE",
    `Case: ${existingId}`,
    "GPS: 3.032500,101.536100 (+/-12m, last known)",
    "Map: https://maps.google.com/?q=3.032500,101.536100",
    "Update: Water at chest level, 2 children with us.",
    "Time: 15 Dec 2026, 4:05 PM",
  ].join("\n");

  const res = await handler(
    new Request("https://example.invalid/sms_inbound", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-webhook-secret": "secret-123" },
      body: JSON.stringify({ from: "0123456789", body: sms2, message_id: "SM-002" }),
    }),
  );

  const json = await res.json();
  if (
    res.status !== 200 ||
    json.action !== "linked_update" ||
    json.caseId !== existingId ||
    json.linkedDuplicate !== true
  ) {
    throw new Error(`Sample SMS 2 did not link to existing case: ${JSON.stringify(json)}`);
  }

  if (state.requests.length !== 1 || state.caseUpdates.length !== 1) {
    throw new Error("Expected duplicate update to modify existing case and append case_update");
  }
});

Deno.test("Sample SMS 3: Duplicate SMS with matching external Case Ref links instead of duplicating", async () => {
  const state = seedState();
  const handler = createSmsInboundHandler(() => createMockSupabase(state), "secret-123");

  const firstSms = [
    "RESQFLOOD SOS",
    "Case: RQF-7744",
    "People: 3",
    "GPS: 1.510100,103.750200",
    "Location: Taman Sentosa Block B",
  ].join("\n");

  const duplicateSms = [
    "RESQFLOOD EMERGENCY UPDATE",
    "Case: RQF-7744",
    "GPS: 1.510150,103.750250",
    "Update: Resending because no signal earlier.",
  ].join("\n");

  const res1 = await handler(
    new Request("https://example.invalid/sms_inbound", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-webhook-secret": "secret-123" },
      body: JSON.stringify({ from: "+60198887766", body: firstSms, message_id: "SM-003A" }),
    }),
  );
  const body1 = await res1.json();

  const res2 = await handler(
    new Request("https://example.invalid/sms_inbound", {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-webhook-secret": "secret-123" },
      body: JSON.stringify({ from: "+60198887766", body: duplicateSms, message_id: "SM-003B" }),
    }),
  );
  const body2 = await res2.json();

  if (body2.caseId !== body1.caseId || body2.linkedDuplicate !== true) {
    throw new Error("Duplicate SMS with matching Case Ref must link to the same request ID");
  }
});

Deno.test("Sample SMS 4: Twilio form-urlencoded SMS with GPS: Unavailable returns TwiML and creates case", async () => {
  const state = seedState();
  const handler = createSmsInboundHandler(() => createMockSupabase(state), "secret-123");

  const sms4 = [
    "RESQFLOOD SOS",
    "Case: RQF-5510",
    "People: 2",
    "GPS: Unavailable",
    "Location: Near Masjid Jamek Kempas",
    "Please coordinate using this case ID.",
  ].join("\n");

  const formBody = new URLSearchParams({
    From: "+60177778888",
    Body: sms4,
    MessageSid: "SM-TWILIO-004",
  });

  const res = await handler(
    new Request("https://example.invalid/sms_inbound?secret=secret-123", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: formBody.toString(),
    }),
  );

  const xml = await res.text();
  if (
    res.status !== 200 ||
    !res.headers.get("Content-Type")?.includes("text/xml") ||
    !xml.includes("<Response><Message>")
  ) {
    throw new Error(`Expected TwiML response for Twilio webhook, got: ${xml}`);
  }

  const created = state.requests.find((r) =>
    String(r.description ?? "").includes("RQF-5510")
  );
  if (!created || created.source !== "sms" || created.latitude !== null) {
    throw new Error("Expected SMS with GPS: Unavailable to create source='sms' case with null GPS");
  }
});

Deno.test("Sample SMS 5: Rejects unauthenticated webhook or invalid sender phone", async () => {
  const state = seedState();
  const handler = createSmsInboundHandler(() => createMockSupabase(state), "top-secret");

  const unauthorized = await handler(
    new Request("https://example.invalid/sms_inbound", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ from: "+60123456789", body: "RESQFLOOD SOS\nCase: RQF-1" }),
    }),
  );
  if (unauthorized.status !== 401) {
    throw new Error(`Expected 401 for missing secret, got ${unauthorized.status}`);
  }

  const badSender = await handler(
    new Request("https://example.invalid/sms_inbound", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-webhook-secret": "top-secret",
      },
      body: JSON.stringify({ from: "not-a-phone", body: "RESQFLOOD SOS\nCase: RQF-1" }),
    }),
  );
  if (badSender.status !== 400) {
    throw new Error(`Expected 400 for invalid sender, got ${badSender.status}`);
  }
});

Deno.test("Webhook fails closed when no secret is configured", async () => {
  const state = seedState();
  const handler = createSmsInboundHandler(() => createMockSupabase(state), "   ");
  const res = await handler(
    new Request("https://example.invalid/sms_inbound", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ from: "+60123456789", body: "RESQFLOOD SOS\nCase: RQF-1" }),
    }),
  );
  if (res.status !== 500 || state.requests.length !== 1) {
    throw new Error(`Expected 500 and no new case, got ${res.status}`);
  }
});
 