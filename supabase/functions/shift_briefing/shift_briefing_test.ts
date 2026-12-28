// RQF-383: run with `deno test supabase/functions/shift_briefing`.
import { createHandler, type ShiftData } from "./index.ts";

const day: ShiftData = {
  cases: [{ case_ref: "RQ-1", title: "Family", priority: "P1", status: "pending" }],
  open_issues: [],
  road_changes: [{ road_name: "Jalan A", status: "verified" }],
  equipment_problems: [{ name: "Boat 2", status: "maintenance" }],
};

function equal(actual: unknown, expected: unknown) {
  if (actual !== expected) throw new Error(`${actual} !== ${expected}`);
}

const post = () =>
  new Request("http://local/shift_briefing", {
    method: "POST",
    headers: { Authorization: "Bearer token" },
  });

Deno.test("returns the AI text with the logged data", async () => {
  const handler = createHandler({
    loadData: () => Promise.resolve(day),
    write: () => Promise.resolve("AI text"),
  });
  const body = await (await handler(post())).json();
  equal(body.summary_text, "AI text");
  equal(body.used_ai, true);
  equal(body.data.cases.length, 1);
});

Deno.test("uses the rule-based summary when the AI fails", async () => {
  const handler = createHandler({
    loadData: () => Promise.resolve(day),
    write: () => Promise.resolve(null),
  });
  const body = await (await handler(post())).json();
  equal(body.used_ai, false);
  equal(body.summary_text.includes("RQ-1"), true);
  equal(body.summary_text.includes("Boat 2: maintenance"), true);
});

Deno.test("refuses people who may not see the data", async () => {
  let asked = false;
  const handler = createHandler({
    loadData: () => Promise.resolve(null),
    write: () => {
      asked = true;
      return Promise.resolve("x");
    },
  });
  equal((await handler(post())).status, 403);
  equal(asked, false);
  equal(
    (await handler(new Request("http://local", { method: "POST" }))).status,
    401,
  );
});
