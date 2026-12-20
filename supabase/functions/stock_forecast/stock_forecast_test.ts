// RQF-419: tests for the stock forecast rule and handler.
// No remote imports, environment variables or database access are needed.
import {
  boundedNumber,
  computeForecasts,
  createHandler,
  type Dependencies,
  type MovementRow,
  type StockItemRow,
} from "./index.ts";

function assertEquals(actual: unknown, expected: unknown, message = ""): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(
      `${message} expected ${JSON.stringify(expected)}, got ${
        JSON.stringify(actual)
      }`,
    );
  }
}

// 5 sample items. The window is 24 hours.
const items: StockItemRow[] = [
  { id: "water", name: "Bottled Water", quantity: 100, unit: "bottles" }, // 300 issued -> 12.5/h -> 8h
  { id: "rice", name: "Rice", quantity: 50, unit: "kg" }, // 240 issued -> 10/h -> 5h
  { id: "blanket", name: "Blankets", quantity: 400, unit: "pcs" }, // 48 issued -> 2/h -> 200h
  { id: "formula", name: "Baby Formula", quantity: 20, unit: "tins" }, // 24 issued -> 1/h -> 20h
  { id: "lantern", name: "Solar Lanterns", quantity: 15, unit: "pcs" }, // nothing issued
];

const movements: MovementRow[] = [
  { stock_item_id: "water", delta: -200, reason: "issued" },
  { stock_item_id: "water", delta: -100, reason: "issued" },
  { stock_item_id: "rice", delta: -240, reason: "issued" },
  { stock_item_id: "blanket", delta: -48, reason: "issued" },
  { stock_item_id: "formula", delta: -24, reason: "issued" },
  // These must not count as use:
  { stock_item_id: "lantern", delta: -10, reason: "adjustment" },
  { stock_item_id: "water", delta: 500, reason: "received" },
];

Deno.test("5 sample items: only the ones under 12 hours are listed, soonest first", () => {
  const result = computeForecasts(items, movements, 24, 12);

  assertEquals(result.map((f) => f.stock_item_id), ["rice", "water"]);
  assertEquals(result[0].burn_rate_per_hour, 10);
  assertEquals(result[0].hours_left, 5);
  assertEquals(result[1].burn_rate_per_hour, 12.5);
  assertEquals(result[1].hours_left, 8);
  assertEquals(result[1].consumed_last_window, 300);
});

Deno.test("hours left is quantity divided by the burn rate", () => {
  const [forecast] = computeForecasts(
    [{ id: "a", name: "A", quantity: 15 }],
    [{ stock_item_id: "a", delta: -36, reason: "issued" }],
    24,
    12,
  );
  assertEquals(forecast.burn_rate_per_hour, 1.5);
  assertEquals(forecast.hours_left, 10);
});

Deno.test("an item at exactly the threshold is not listed", () => {
  const result = computeForecasts(
    [{ id: "a", name: "A", quantity: 24 }],
    [{ stock_item_id: "a", delta: -48, reason: "issued" }],
    24,
    12,
  );
  assertEquals(result.length, 0);
});

Deno.test("received stock and adjustments do not change the burn rate", () => {
  const result = computeForecasts(
    [{ id: "a", name: "A", quantity: 10 }],
    [
      { stock_item_id: "a", delta: 1000, reason: "received" },
      { stock_item_id: "a", delta: -1000, reason: "adjustment" },
    ],
    24,
    12,
  );
  assertEquals(result.length, 0);
});

Deno.test("an item with no use is never predicted to run out", () => {
  const result = computeForecasts(
    [{ id: "a", name: "A", quantity: 0 }],
    [],
    24,
    12,
  );
  assertEquals(result.length, 0);
});

Deno.test("an empty item that is still being used shows 0 hours left", () => {
  const [forecast] = computeForecasts(
    [{ id: "a", name: "A", quantity: 0 }],
    [{ stock_item_id: "a", delta: -24, reason: "issued" }],
    24,
    12,
  );
  assertEquals(forecast.hours_left, 0);
});

Deno.test("boundedNumber keeps requests inside a safe range", () => {
  assertEquals(boundedNumber(undefined, 24, 1, 168), 24);
  assertEquals(boundedNumber("abc", 24, 1, 168), 24);
  assertEquals(boundedNumber(-5, 24, 1, 168), 24);
  assertEquals(boundedNumber(100000, 24, 1, 168), 168);
  assertEquals(boundedNumber(6, 24, 1, 168), 6);
});

function deps(overrides: Partial<Dependencies> = {}): Dependencies {
  return {
    authenticate: () => Promise.resolve({ userId: "u1" }),
    loadItems: () => Promise.resolve(items),
    loadMovements: () => Promise.resolve(movements),
    ...overrides,
  };
}

function post(body: unknown = {}): Request {
  return new Request("https://example.invalid/stock_forecast", {
    method: "POST",
    headers: { Authorization: "Bearer test" },
    body: JSON.stringify(body),
  });
}

Deno.test("handler returns the forecast list for a signed-in user", async () => {
  const response = await createHandler(deps())(post({ shelterId: "s1" }));
  const body = await response.json();

  assertEquals(response.status, 200);
  assertEquals(body.window_hours, 24);
  assertEquals(body.threshold_hours, 12);
  assertEquals(body.forecasts.map((f: { name: string }) => f.name), [
    "Rice",
    "Bottled Water",
  ]);
});

Deno.test("handler refuses a caller who is not signed in", async () => {
  const response = await createHandler(
    deps({ authenticate: () => Promise.resolve(null) }),
  )(
    post(),
  );
  assertEquals(response.status, 401);
});

Deno.test("handler answers 502 when the data cannot be loaded", async () => {
  const response = await createHandler(
    deps({ loadItems: () => Promise.reject(new Error("down")) }),
  )(post());
  const body = await response.json();

  assertEquals(response.status, 502);
  assertEquals(body.error, "forecast_unavailable");
});

Deno.test("handler only accepts POST and answers OPTIONS for the web app", async () => {
  const handler = createHandler(deps());
  const get = await handler(new Request("https://example.invalid/x"));
  assertEquals(get.status, 405);
  const options = await handler(
    new Request("https://example.invalid/x", { method: "OPTIONS" }),
  );
  assertEquals(options.status, 204);
});
