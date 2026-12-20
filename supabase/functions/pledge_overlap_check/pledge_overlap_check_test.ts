// RQF-428: the overlap rule, the AI path, the rule-based fallback, and
// 3 overlapping pledges.
import {
  createOverlapHandler,
  findOverlaps,
  ruleRecommendation,
  type Caller,
  type Dependencies,
  type OpenPledge,
} from "./index.ts";
 
function pledge(
  id: string,
  agency: string,
  sector: string,
  category: string,
  quantity: number,
  unit: string,
  status = "pledged",
  mine = false,
): OpenPledge {
  return {
    id,
    agency_name: agency,
    sector,
    category,
    item_name: "Ready-to-Eat Meals",
    quantity,
    unit,
    status,
    mine,
  };
}
 
const SECTOR = "Shah Alam, Selangor";
const CATEGORY = "Food & Water";
 
const THREE_OVERLAPS: OpenPledge[] = [
  pledge("p1", "Red Crescent", SECTOR, CATEGORY, 500, "packs"),
  pledge("p2", "Mercy Malaysia", " shah alam, SELANGOR ", "food & water", 150, "packs", "in_transit"),
  pledge("p3", "Local NGO", SECTOR, CATEGORY, 80, "packs", "pledged", true),
];
 
const NOT_OVERLAPS: OpenPledge[] = [
  pledge("x1", "Other Agency", "Sector 4", CATEGORY, 50, "packs"), // other sector
  pledge("x2", "Other Agency", SECTOR, "Bedding & Shelter", 50, "pcs"), // other category
  pledge("x3", "Completed Team", SECTOR, CATEGORY, 40, "packs", "delivered"), // closed
  pledge("x4", "Cancelled Team", SECTOR, CATEGORY, 40, "packs", "cancelled"), // closed
];
 
const CALLER: Caller = { userId: "u1", shelterId: "s1" };
 
function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}
 
function post(body: unknown, auth = true): Request {
  return new Request("https://example.invalid/pledge_overlap_check", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      ...(auth ? { Authorization: "Bearer test" } : {}),
    },
    body: JSON.stringify(body),
  });
}
 
function deps(overrides: Partial<Dependencies> = {}): Dependencies {
  return {
    authenticate: async () => CALLER,
    loadOpenPledges: async () => [...THREE_OVERLAPS, ...NOT_OVERLAPS],
    recommender: async () => null,
    ...overrides,
  };
}
 
const REQUEST = { sector: SECTOR, category: CATEGORY, quantity: 100, unit: "packs" };
 
Deno.test("3 overlapping pledges are found; other sector, category and closed ones are not", () => {
  const found = findOverlaps(
    { sector: SECTOR, category: CATEGORY },
    [...THREE_OVERLAPS, ...NOT_OVERLAPS],
  );
  assert(found.length === 3, `expected 3, got ${found.length}`);
  assert(found.map((p) => p.id).join() === "p1,p2,p3", "wrong pledges matched");
});
 
Deno.test("rule sentence adds up the quantities and names the agencies", () => {
  const text = ruleRecommendation({ sector: SECTOR, category: CATEGORY }, THREE_OVERLAPS);
  assert(text.includes("3 open pledge(s)"), text);
  assert(text.includes("730 packs"), text);
  assert(text.includes("Red Crescent") && text.includes("Mercy Malaysia"), text);
  assert(text.includes("another sector"), text);
});
 
Deno.test("AI works: the AI sentence is used and used_fallback is false", async () => {
  const handler = createOverlapHandler(
    deps({ recommender: async () => "Send 200 packs to Sector 4 instead." }),
  );
  const res = await handler(post(REQUEST));
  const body = await res.json();
  assert(res.status === 200, `status ${res.status}`);
  assert(body.has_overlap === true && body.overlap_count === 3, "overlap count");
  assert(body.recommendation === "Send 200 packs to Sector 4 instead.", body.recommendation);
  assert(body.used_fallback === false, "AI result must not be marked fallback");
  assert(body.overlaps.length === 3, "overlaps listed");
});
 
Deno.test("AI fails: the rule sentence is used and used_fallback is true", async () => {
  for (const recommender of [
    async () => null,
    async () => {
      throw new Error("model down");
    },
  ]) {
    const handler = createOverlapHandler(deps({ recommender }));
    const body = await (await handler(post(REQUEST))).json();
    assert(body.has_overlap === true && body.overlap_count === 3, "overlap still found");
    assert(body.used_fallback === true, "fallback flag");
    assert(body.recommendation.includes("730 packs"), body.recommendation);
  }
});
 
Deno.test("no overlap: no AI call and a clear message", async () => {
  let aiCalls = 0;
  const handler = createOverlapHandler(
    deps({
      loadOpenPledges: async () => NOT_OVERLAPS,
      recommender: async () => {
        aiCalls++;
        return "should not be used";
      },
    }),
  );
  const body = await (await handler(post(REQUEST))).json();
  assert(body.has_overlap === false && body.overlap_count === 0, "no overlap");
  assert(aiCalls === 0, "AI must not be called without an overlap");
  assert(body.recommendation.includes("No other open pledges"), body.recommendation);
});
 
Deno.test("sign-in is required", async () => {
  const handler = createOverlapHandler(deps({ authenticate: async () => null }));
  const res = await handler(post(REQUEST, false));
  assert(res.status === 401, `status ${res.status}`);
});
 
Deno.test("a failing sign-in check is a 401, not a crash", async () => {
  const handler = createOverlapHandler(
    deps({
      authenticate: async () => {
        throw new Error("auth down");
      },
    }),
  );
  assert((await handler(post(REQUEST))).status === 401, "expected 401");
});
 
Deno.test("sector and category are required", async () => {
  const handler = createOverlapHandler(deps());
  assert((await handler(post({ category: CATEGORY }))).status === 400, "missing sector");
  assert((await handler(post({ sector: SECTOR }))).status === 400, "missing category");
  assert((await handler(post({ sector: "  ", category: CATEGORY }))).status === 400, "blank sector");
});
 
Deno.test("database failure is a clear 502", async () => {
  const handler = createOverlapHandler(
    deps({
      loadOpenPledges: async () => {
        throw new Error("db down");
      },
    }),
  );
  const res = await handler(post(REQUEST));
  assert(res.status === 502, `status ${res.status}`);
});
 
Deno.test("CORS preflight and wrong method", async () => {
  const handler = createOverlapHandler(deps());
  const options = await handler(new Request("https://example.invalid/x", { method: "OPTIONS" }));
  assert(options.status === 204, `OPTIONS ${options.status}`);
  assert(
    options.headers.get("Access-Control-Allow-Origin") === "*" &&
      (options.headers.get("Access-Control-Allow-Headers") ?? "").includes("authorization"),
    "CORS headers",
  );
  const get = await handler(new Request("https://example.invalid/x", { method: "GET" }));
  assert(get.status === 405, `GET ${get.status}`);
});
 