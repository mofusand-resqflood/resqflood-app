// ResQFlood | Shelter Manager | Home: AI top need (RQF-411)
// Ranks field sectors by severity, unmet quantity and depot stock match, then
// asks Gemini for a one-sentence reason. If the AI is unavailable, a simple
// rule is used instead: the sector with the largest unmet need.
 
export interface SectorNeedItem {
  name: string;
  unmetQuantity: number;
  unit: string;
  availableStock: number;
}
 
export interface SectorNeed {
  area: string;
  severity: number; // 1 (low) to 5 (critical)
  items: SectorNeedItem[];
}
 
export interface TopNeedResult {
  area: string;
  severity: number;
  unmetTotal: number;
  stockMatchPercent: number;
  score: number;
  items: SectorNeedItem[];
  usedFallback: boolean;
  reason: string;
}
 
/** Returns one sentence, or null when the AI is unavailable or fails. */
export type TopNeedReasoner = (top: TopNeedResult) => Promise<string | null>;
 
const MODELS = ["gemini-3.8-flash", "gemini-3.5-flash-lite"];
const MODEL_TIMEOUT_MS = 6000;
 
// CORS headers are needed so the Flutter web app (Chrome) may call this function.
const HEADERS = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
 
export function scoreSector(sector: SectorNeed): TopNeedResult {
  const unmetTotal = sector.items.reduce(
    (sum, item) => sum + Math.max(0, item.unmetQuantity),
    0,
  );
  const coveredTotal = sector.items.reduce(
    (sum, item) =>
      sum + Math.min(Math.max(0, item.availableStock), Math.max(0, item.unmetQuantity)),
    0,
  );
  const stockMatchPercent = unmetTotal > 0
    ? Math.min(100, Math.round((coveredTotal / unmetTotal) * 100))
    : 0;
 
  const score = Math.round(
    (sector.severity * 20 + Math.min(unmetTotal, 100) * 0.5 + stockMatchPercent * 0.5) * 10,
  ) / 10;
 
  return {
    area: sector.area,
    severity: sector.severity,
    unmetTotal,
    stockMatchPercent,
    score,
    items: sector.items,
    usedFallback: false,
    reason: `Severity ${sector.severity}/5 · ${unmetTotal} unmet units · ${stockMatchPercent}% stock match`,
  };
}
 
/** Highest weighted score (severity, unmet quantity, stock match). */
export function pickTopNeed(sectors: SectorNeed[]): TopNeedResult | null {
  if (!sectors.length) return null;
  const scored = sectors.map(scoreSector);
  scored.sort((a, b) => b.score - a.score || b.unmetTotal - a.unmetTotal);
  return scored[0];
}
 
/** Simple rule used when the AI fails: the largest unmet need, then severity. */
export function pickLargestUnmetNeed(sectors: SectorNeed[]): TopNeedResult | null {
  if (!sectors.length) return null;
  const scored = sectors.map(scoreSector);
  scored.sort((a, b) => b.unmetTotal - a.unmetTotal || b.severity - a.severity);
  const top = scored[0];
  return {
    ...top,
    usedFallback: true,
    reason: `Rule-based fallback: largest unmet need (${top.unmetTotal} units)`,
  };
}
 
export async function geminiReason(top: TopNeedResult): Promise<string | null> {
  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) return null;
 
  const itemLines = top.items
    .map((i) => `- ${i.name}: ${i.unmetQuantity} ${i.unit} needed, ${i.availableStock} in depot stock`)
    .join("\n");
  const prompt = `You are a relief coordinator for ResQFlood in Malaysia.
Write ONE concise, factual sentence (max 35 words) explaining why ${top.area} is the most critical field need right now.
Use only these facts and do not invent any:
- Severity: ${top.severity} out of 5
- Total unmet quantity: ${top.unmetTotal}
- Depot stock match: ${top.stockMatchPercent}%
${itemLines}`;
 
  for (const model of MODELS) {
    try {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: { temperature: 0.2, maxOutputTokens: 100 },
          }),
          signal: AbortSignal.timeout(MODEL_TIMEOUT_MS),
        },
      );
      if (!res.ok) continue;
      const data = await res.json();
      const text = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
      if (text) return text.replace(/\s+/g, " ");
    } catch {
      // Try the next model, then fall back to the rule.
    }
  }
  return null;
}
 
function isValidSector(value: unknown): value is SectorNeed {
  const s = value as SectorNeed;
  return !!s && typeof s.area === "string" && s.area.trim().length > 0 &&
    typeof s.severity === "number" && Array.isArray(s.items) &&
    s.items.every((i) =>
      i && typeof i.name === "string" && typeof i.unmetQuantity === "number" &&
      typeof i.availableStock === "number"
    );
}
 
/** Returns the error status, or null when the caller may use the function. */
export type Authorizer = (request: Request) => Promise<401 | 403 | 429 | null>;

/** Only an approved Shelter Manager, within the hourly limit. */
export async function approvedShelterManager(
  request: Request,
  fetchFn: typeof fetch = fetch,
): Promise<401 | 403 | 429 | null> {
  const authorization = request.headers.get("Authorization") ?? "";
  const url = Deno.env.get("SUPABASE_URL");
  let key = Deno.env.get("SUPABASE_ANON_KEY");
  if (!key) {
    try {
      key = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") ?? "{}")
        .default;
    } catch {
      key = undefined;
    }
  }
  if (!/^Bearer\s+\S+$/i.test(authorization) || !url || !key) return 401;

  const rpc = (name: string, body: unknown) =>
    fetchFn(`${url}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers: {
        apikey: key!,
        Authorization: authorization,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(5000),
    });

  try {
    const res = await rpc("my_account_status", {});
    if (!res.ok) return 401;
    const account = await res.json();
    if (
      account?.role !== "shelter_manager" ||
      account?.approval_status !== "approved" || account?.is_active !== true
    ) {
      return 403;
    }
  } catch {
    return 401;
  }

  try {
    const res = await rpc("consume_ai_quota", { p_function: "dispatch_match" });
    if (res.ok && (await res.json()) === false) return 429;
  } catch {
    // The limit is a safeguard; do not fail the card when it cannot be read.
  }
  return null;
}

export function createDispatchMatchHandler(
  reasoner: TopNeedReasoner = geminiReason,
  authorize: Authorizer = (request) => approvedShelterManager(request),
) {
  return async function handleRequest(request: Request): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: HEADERS });
    }
    if (request.method !== "POST") {
      return new Response(
        JSON.stringify({ error: "method_not_allowed", message: "Use POST." }),
        { status: 405, headers: HEADERS },
      );
    }
 
    const denied = await authorize(request);
    if (denied) {
      return new Response(
        JSON.stringify({
          error: "not_allowed",
          message: denied === 429
            ? "Too many requests. Please try again later."
            : "You are not allowed to use this.",
        }),
        { status: denied, headers: HEADERS },
      );
    }

    try {
      const body = await request.json().catch(() => ({}));
      const sectors: SectorNeed[] = Array.isArray(body?.sectors)
        ? body.sectors.filter(isValidSector)
        : [];
 
      const top = pickTopNeed(sectors);
      if (!top) {
        return new Response(
          JSON.stringify({ error: "no_sectors", message: "No sector needs provided." }),
          { status: 400, headers: HEADERS },
        );
      }
 
      let aiReason: string | null = null;
      try {
        aiReason = await reasoner(top);
      } catch {
        aiReason = null;
      }
 
      // AI worked: keep the scored pick with the AI sentence.
      // AI failed: use the simple rule (largest unmet need).
      const result = aiReason
        ? { ...top, reason: aiReason, usedFallback: false }
        : pickLargestUnmetNeed(sectors)!;
 
      return new Response(JSON.stringify(result), { status: 200, headers: HEADERS });
    } catch (err) {
      console.error("dispatch_match failed", err);
      return new Response(
        JSON.stringify({
          error: "dispatch_match_failed",
          message: "Could not rank the needs.",
        }),
        { status: 500, headers: HEADERS },
      );
    }
  };
}

export const handleRequest = createDispatchMatchHandler();
 
if (import.meta.main) {
  Deno.serve((request) => handleRequest(request));
}
 