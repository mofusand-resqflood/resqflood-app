// RQF-434: three occupancy levels, overflow choice and AI fallback.
import { applyAi, handleRequest, Shelter, trendForecast } from "./index.ts";

function check(ok: boolean, message: string) {
  if (!ok) throw new Error(message);
}

function shelter(id: string, occupied: number, extra: Partial<Shelter> = {}) {
  return {
    id,
    name: id,
    capacity: 100,
    current_occupancy: occupied,
    status: occupied >= 100 ? "full" : "open",
    redirect_to: null,
    latitude: 3,
    longitude: 101,
    ...extra,
  };
}

const near = shelter("near", 80, { latitude: 3.01 });
const far = shelter("far", 0, { latitude: 3.5 });
const closed = shelter("closed", 0, { status: "closed" });

Deno.test("low, high and full occupancy", () => {
  for (
    const [occupied, hours] of [[20, 8], [90, 1], [100, 0]] as const
  ) {
    const own = shelter("own", occupied);
    const result = trendForecast(own, [own, near, far, closed], 30, 3);
    check(result.hours_until_full === hours, `hours at ${occupied}`);
    check(result.suggested_overflow?.id === "near", "nearest open shelter");
  }
});

Deno.test("no arrivals means no estimate", () => {
  const own = shelter("own", 20);
  check(trendForecast(own, [own], 0, 3).hours_until_full === null, "null");
});

Deno.test("a bad AI answer keeps the trend rule", () => {
  const own = shelter("own", 20);
  const rule = trendForecast(own, [own], 30, 3);
  check(applyAi(rule, "not json").source === "trend_rule", "text");
  check(
    applyAi(rule, '{"hours_until_full":-1,"summary":"x"}') === rule,
    "negative",
  );
  check(
    applyAi(rule, '{"hours_until_full":6,"summary":"Busy."}').source === "ai",
    "valid",
  );
});

Deno.test("a request without sign-in is refused", async () => {
  const res = await handleRequest(
    new Request("http://x", { method: "POST", body: "{}" }),
  );
  check(res.status === 401, "401");
});
