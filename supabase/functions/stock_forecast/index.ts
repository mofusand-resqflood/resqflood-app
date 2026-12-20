// ResQFlood | Shelter Manager | AI stock forecast (RQF-419)
// Finds stock items that are predicted to run out soon. The forecast is a
// plain rule on the database rows, so it works without any AI service:
//   burn rate per hour = units issued in the last window / window hours
//   hours left         = quantity / burn rate per hour
// Only movements with reason "issued" count as use. Received stock and
// manual adjustments do not change the burn rate.

export interface StockItemRow {
  id: string;
  name: string;
  category?: string | null;
  quantity: number | string | null;
  minimum_threshold?: number | string | null;
  unit?: string | null;
  shelter_id?: string | null;
  organisation_id?: string | null;
}

export interface MovementRow {
  stock_item_id: string;
  delta: number | string | null;
  reason: string | null;
  created_at?: string;
}

export interface Forecast {
  stock_item_id: string;
  name: string;
  category: string | null;
  quantity: number;
  minimum_threshold: number;
  unit: string | null;
  shelter_id: string | null;
  organisation_id: string | null;
  consumed_last_window: number;
  burn_rate_per_hour: number;
  hours_left: number;
  is_low: boolean;
}

export interface Caller {
  userId: string;
}

export interface Dependencies {
  /** The signed-in user, or null. Row access is still limited by RLS. */
  authenticate: (request: Request) => Promise<Caller | null>;
  loadItems: (
    request: Request,
    shelterId: string | null,
  ) => Promise<StockItemRow[]>;
  loadMovements: (
    request: Request,
    shelterId: string | null,
    sinceIso: string,
  ) => Promise<MovementRow[]>;
}

export const DEFAULT_WINDOW_HOURS = 24;
export const DEFAULT_THRESHOLD_HOURS = 12;

// CORS headers are needed so the Flutter web app (Chrome) may call this function.
const HEADERS = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: HEADERS });
}

function round2(value: number): number {
  return Math.round(value * 100) / 100;
}

/** Keeps a number inside a safe range, or uses the default. */
export function boundedNumber(
  value: unknown,
  fallback: number,
  min: number,
  max: number,
): number {
  const n = Number(value);
  if (!Number.isFinite(n) || n <= 0) return fallback;
  return Math.min(max, Math.max(min, n));
}

/**
 * The forecast rule. Returns only the items predicted to run out in less than
 * [thresholdHours], with the soonest first.
 */
export function computeForecasts(
  items: StockItemRow[],
  movements: MovementRow[],
  windowHours: number,
  thresholdHours: number,
): Forecast[] {
  const issuedByItem = new Map<string, number>();
  for (const m of movements) {
    if (String(m.reason ?? "").toLowerCase() !== "issued") continue;
    const id = String(m.stock_item_id ?? "");
    if (!id) continue;
    const amount = Math.abs(Number(m.delta ?? 0));
    if (!Number.isFinite(amount) || amount === 0) continue;
    issuedByItem.set(id, (issuedByItem.get(id) ?? 0) + amount);
  }

  const result: Forecast[] = [];
  for (const item of items) {
    const id = String(item.id);
    const consumed = issuedByItem.get(id) ?? 0;
    const burnRate = consumed / windowHours;
    if (burnRate <= 0) continue; // no recent use, so no prediction

    const quantity = Math.max(0, Number(item.quantity ?? 0));
    const hoursLeft = quantity / burnRate;
    if (!(hoursLeft < thresholdHours)) continue;

    result.push({
      stock_item_id: id,
      name: item.name,
      category: item.category ?? null,
      quantity,
      minimum_threshold: Number(item.minimum_threshold ?? 0),
      unit: item.unit ?? null,
      shelter_id: item.shelter_id ?? null,
      organisation_id: item.organisation_id ?? null,
      consumed_last_window: round2(consumed),
      burn_rate_per_hour: round2(burnRate),
      hours_left: round2(hoursLeft),
      is_low: true,
    });
  }
  return result.sort((a, b) => a.hours_left - b.hours_left);
}

export function createHandler(deps: Dependencies) {
  return async function handleRequest(request: Request): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: HEADERS });
    }
    if (request.method !== "POST") {
      return json({ error: "method_not_allowed", message: "Use POST." }, 405);
    }

    let caller: Caller | null = null;
    try {
      caller = await deps.authenticate(request);
    } catch {
      caller = null;
    }
    if (!caller) {
      return json({ error: "unauthorized", message: "Sign in first." }, 401);
    }

    const body = await request.json().catch(() => ({})) as Record<
      string,
      unknown
    >;
    const shelterId =
      typeof body.shelterId === "string" && body.shelterId.trim()
        ? body.shelterId.trim()
        : null;
    const windowHours = boundedNumber(
      body.windowHours,
      DEFAULT_WINDOW_HOURS,
      1,
      168,
    );
    const thresholdHours = boundedNumber(
      body.thresholdHours,
      DEFAULT_THRESHOLD_HOURS,
      1,
      72,
    );

    try {
      const sinceIso = new Date(Date.now() - windowHours * 3600 * 1000)
        .toISOString();
      const [items, movements] = await Promise.all([
        deps.loadItems(request, shelterId),
        deps.loadMovements(request, shelterId, sinceIso),
      ]);
      return json({
        window_hours: windowHours,
        threshold_hours: thresholdHours,
        forecasts: computeForecasts(
          items,
          movements,
          windowHours,
          thresholdHours,
        ),
      });
    } catch {
      return json(
        {
          error: "forecast_unavailable",
          message: "Stock data could not be loaded.",
        },
        502,
      );
    }
  };
}

// ---- Real database access (used by the deployed function only) ----
// These calls use the caller's own token, so row-level security still limits
// what each manager can read.

function env(name: string): string {
  return Deno.env.get(name) ?? "";
}

async function restGet(request: Request, path: string): Promise<unknown> {
  const res = await fetch(`${env("SUPABASE_URL")}/rest/v1/${path}`, {
    headers: {
      apikey: env("SUPABASE_ANON_KEY"),
      Authorization: request.headers.get("Authorization") ?? "",
    },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`database_${res.status}`);
  return await res.json();
}

export async function supabaseAuthenticate(
  request: Request,
): Promise<Caller | null> {
  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.toLowerCase().startsWith("bearer ")) return null;
  const res = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, {
    headers: { apikey: env("SUPABASE_ANON_KEY"), Authorization: authorization },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) return null;
  const user = await res.json();
  const userId = String(user?.id ?? "");
  return userId ? { userId } : null;
}

export async function supabaseLoadItems(
  request: Request,
  shelterId: string | null,
): Promise<StockItemRow[]> {
  const filter = shelterId
    ? `&shelter_id=eq.${encodeURIComponent(shelterId)}`
    : "";
  return await restGet(
    request,
    "stock_items?select=id,name,category,quantity,minimum_threshold,unit,shelter_id,organisation_id" +
      filter,
  ) as StockItemRow[];
}

export async function supabaseLoadMovements(
  request: Request,
  shelterId: string | null,
  sinceIso: string,
): Promise<MovementRow[]> {
  const filter = shelterId
    ? `&shelter_id=eq.${encodeURIComponent(shelterId)}`
    : "";
  return await restGet(
    request,
    "stock_movements?select=stock_item_id,delta,reason,created_at" +
      `&reason=eq.issued&created_at=gte.${encodeURIComponent(sinceIso)}` +
      filter,
  ) as MovementRow[];
}

export const handleRequest = createHandler({
  authenticate: supabaseAuthenticate,
  loadItems: supabaseLoadItems,
  loadMovements: supabaseLoadMovements,
});

if (import.meta.main) {
  Deno.serve(handleRequest);
}
