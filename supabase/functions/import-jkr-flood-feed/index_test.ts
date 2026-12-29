// RQF-341: run with
//   deno test --allow-env --allow-read supabase/functions/import-jkr-flood-feed/
import assert from "node:assert/strict";

import { checkFeed, depthTierFor, handleImport, parseCsv } from "./index.ts";

const samples = new URL("./samples/", import.meta.url);
const sampleJson = Deno.readTextFileSync(
  new URL("sample_flood_closures.json", samples),
);
const sampleCsv = Deno.readTextFileSync(
  new URL("sample_flood_closures.csv", samples),
);

const good = JSON.parse(sampleJson).closures[0];

/** Runs one request with a fake database. */
async function send(
  body: string,
  { status = 200, contentType = "application/json", login = true } = {},
) {
  Deno.env.set("SUPABASE_URL", "https://db.example.invalid");
  Deno.env.set("SUPABASE_ANON_KEY", "anon");
  const saved: Record<string, unknown>[][] = [];
  const realFetch = globalThis.fetch;
  globalThis.fetch = (_url, init) => {
    const rows = JSON.parse(String(init?.body)).p_rows;
    saved.push(rows);
    return Promise.resolve(
      new Response(
        JSON.stringify({ inserted: rows.length, updated: 0, unchanged: 0 }),
        { status },
      ),
    );
  };
  try {
    const response = await handleImport(
      new Request("https://fn.example.invalid", {
        method: "POST",
        headers: {
          "Content-Type": contentType,
          ...(login ? { Authorization: "Bearer jwt" } : {}),
        },
        body,
      }),
    );
    return { status: response.status, body: await response.json(), saved };
  } finally {
    globalThis.fetch = realFetch;
  }
}

Deno.test("sample JSON: FT and J are saved, the landslide is rejected", async () => {
  const result = await send(sampleJson);
  assert.equal(result.status, 200);
  assert.equal(result.body.inserted, 2);
  assert.deepEqual(result.body.rejected, [
    { row: 3, reason: "not a flood incident" },
  ]);
  const rows = result.saved[1];
  assert.deepEqual(rows.map((r) => r.road_category), ["FT", "J"]);
  assert.deepEqual(rows.map((r) => r.passability), [
    "closed_all",
    "closed_light",
  ]);
  assert.deepEqual(rows.map((r) => r.depth_tier), ["waist", "knee"]);
  assert.equal(rows[1].flood_type, "standing_receding_water");
});

Deno.test("sample CSV gives the same roads", async () => {
  const result = await send(sampleCsv, { contentType: "text/csv" });
  assert.equal(result.status, 200);
  assert.equal(result.saved[1].length, 2);
  assert.equal(result.saved[1][1].detour_note, "Use Jalan Kenanga, then J 3");
  assert.equal(result.body.rejected.length, 1);
});

Deno.test("a caller who is not an admin cannot import", async () => {
  assert.equal((await send(sampleJson, { login: false })).status, 401);
  const refused = await send(sampleJson, { status: 403 });
  assert.equal(refused.status, 403);
  assert.deepEqual(refused.saved, [[]]);
});

Deno.test("extra columns are dropped and not sent back", async () => {
  const result = await send(
    JSON.stringify([{ ...good, reporter_name: "Ali", phone: "0123456789" }]),
  );
  const text = JSON.stringify([result.body, result.saved]);
  assert.ok(!text.includes("Ali") && !text.includes("0123456789"));
});

Deno.test("bad rows get a reason without their content", () => {
  const { closures, rejected } = checkFeed([
    { ...good, detour: "Call Ali 012-345 6789" },
    { ...good, latitude: 103.6, longitude: 1.5 },
    { ...good, passability: "maybe" },
    { ...good, road_category: "", route_number: "E2" },
    { ...good, reference_id: "" },
    { ...good, started_at: "2026-12-29 06:00" },
    good,
    good,
    "text",
  ]);
  assert.equal(closures.length, 1);
  assert.deepEqual(rejected.map((r) => r.reason), [
    "detour looks like it has personal data",
    "latitude is not valid",
    "passability is not valid",
    "road_category must be FT or J",
    "reference_id is missing",
    "started_at needs a date, time and time zone",
    "reference_id is used twice in this file",
    "row is not an object",
  ]);
});

Deno.test("only bad rows or a broken file save nothing", async () => {
  const landslide = await send(
    JSON.stringify([{ ...good, incident_type: "landslide" }]),
  );
  assert.equal(landslide.status, 422);
  assert.equal(landslide.saved.length, 1);
  assert.equal((await send("{oops")).status, 400);
  assert.equal((await send("[]")).status, 400);
});

Deno.test("CSV with quotes, new lines and a BOM", () => {
  assert.deepEqual(parseCsv('\uFEFFa,b\r\n"x ""y"", z","1\n2"\r\n\r\n'), [
    { a: 'x "y", z', b: "1\n2" },
  ]);
  assert.throws(() => parseCsv('a\n"x'));
});

Deno.test("depth in cm gives the depth tier", () => {
  assert.deepEqual([null, 0, 15, 50, 100, 101].map(depthTierFor), [
    null,
    null,
    "ankle",
    "knee",
    "waist",
    "above_waist",
  ]);
});
