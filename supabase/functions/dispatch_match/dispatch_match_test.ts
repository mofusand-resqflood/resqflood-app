// RQF-411: scoring, AI path, rule-based fallback, and 5 sample sectors.
import {
  createDispatchMatchHandler,
  pickLargestUnmetNeed,
  pickTopNeed,
  type SectorNeed,
} from "./index.ts";
 
const SAMPLE_SECTORS: SectorNeed[] = [
  { area: "Sector 1", severity: 2, items: [{ name: "Blankets", unmetQuantity: 40, unit: "pcs", availableStock: 25 }] },
  { area: "Sector 2", severity: 3, items: [{ name: "Rice Packs", unmetQuantity: 60, unit: "kg", availableStock: 40 }] },
  { area: "Sector 3", severity: 4, items: [{ name: "Hygiene Kits", unmetQuantity: 55, unit: "kits", availableStock: 20 }] },
  {
    area: "Sector 4",
    severity: 5,
    items: [
      { name: "Drinking Water", unmetQuantity: 120, unit: "bottles", availableStock: 100 },
      { name: "Infant Nutrition", unmetQuantity: 45, unit: "packs", availableStock: 35 },
    ],
  },
  { area: "Sector 5", severity: 3, items: [{ name: "Flashlights", unmetQuantity: 30, unit: "pcs", availableStock: 30 }] },
];
 
function post(body: unknown): Request {
  return new Request("https://example.invalid/dispatch_match", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}
 
const allow = async () => null;

function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}
 
Deno.test("5 sample sectors: Sector 4 has the highest score and a stock match", () => {
  const top = pickTopNeed(SAMPLE_SECTORS)!;
  assert(top.area === "Sector 4", `expected Sector 4, got ${top.area}`);
  assert(top.unmetTotal === 165, `unmet total ${top.unmetTotal}`);
  assert(top.stockMatchPercent === 82, `stock match ${top.stockMatchPercent}`);
});
 
Deno.test("Rule fallback picks the largest unmet need, not the highest score", () => {
  const sectors: SectorNeed[] = [
    { area: "Critical but small", severity: 5, items: [{ name: "Water", unmetQuantity: 10, unit: "pcs", availableStock: 10 }] },
    { area: "Big gap", severity: 2, items: [{ name: "Rice", unmetQuantity: 300, unit: "kg", availableStock: 0 }] },
  ];
  const rule = pickLargestUnmetNeed(sectors)!;
  assert(rule.area === "Big gap" && rule.usedFallback, "rule must pick the largest unmet need");
});
 
Deno.test("AI works: returns the scored sector with the AI sentence", async () => {
  const handler = createDispatchMatchHandler(
    async () => "Sector 4 lacks drinking water for many families.",
    allow,
  );
  const res = await handler(post({ sectors: SAMPLE_SECTORS }));
  const json = await res.json();
  assert(res.status === 200, `status ${res.status}`);
  assert(json.area === "Sector 4" && json.usedFallback === false, JSON.stringify(json));
  assert(json.reason.includes("drinking water"), "AI sentence missing");
});
 
Deno.test("AI returns nothing: the rule-based fallback is used", async () => {
  const handler = createDispatchMatchHandler(
    async () => null,
    allow,
  );
  const json = await (await handler(post({ sectors: SAMPLE_SECTORS }))).json();
  assert(json.usedFallback === true && json.area === "Sector 4", JSON.stringify(json));
  assert(json.reason.startsWith("Rule-based fallback"), json.reason);
});
 
Deno.test("AI throws: the rule-based fallback is used", async () => {
  const handler = createDispatchMatchHandler(
    async () => {
    throw new Error("Gemini down");
  }, allow);
  const res = await handler(post({ sectors: SAMPLE_SECTORS }));
  const json = await res.json();
  assert(res.status === 200 && json.usedFallback === true, JSON.stringify(json));
});
 
Deno.test("No sectors gives 400, GET gives 405, bad sectors are ignored", async () => {
  const handler = createDispatchMatchHandler(
    async () => null,
    allow,
  );
  assert((await handler(post({ sectors: [] }))).status === 400, "empty must be 400");
  assert((await handler(post({ sectors: [{ nope: true }] }))).status === 400, "bad sector must be 400");
  assert((await handler(new Request("https://example.invalid/x"))).status === 405, "GET must be 405");
});
 
Deno.test("CORS: the browser preflight is allowed and answers carry CORS headers", async () => {
  const handler = createDispatchMatchHandler(
    async () => null,
    allow,
  );
  const preflight = await handler(
    new Request("https://example.invalid/dispatch_match", { method: "OPTIONS" }),
  );
  assert(preflight.status === 204, `preflight status ${preflight.status}`);
  assert(preflight.headers.get("Access-Control-Allow-Origin") === "*", "missing allow-origin");
  assert(
    (preflight.headers.get("Access-Control-Allow-Headers") ?? "").includes("authorization"),
    "missing allow-headers",
  );
  const res = await handler(post({ sectors: SAMPLE_SECTORS }));
  assert(res.headers.get("Access-Control-Allow-Origin") === "*", "answer missing allow-origin");
});
 
Deno.test("Only an allowed caller reaches the ranking", async () => {
  const handler = createDispatchMatchHandler(async () => null, async () => 403);
  const res = await handler(post({ sectors: SAMPLE_SECTORS }));
  assert(res.status === 403, `status ${res.status}`);
});
