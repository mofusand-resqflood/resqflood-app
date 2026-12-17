// ResQFlood | Shelter Manager | Pledge: overlap check (RQF-428)
// Before a manager sends a pledge, this finds other open pledges for the same
// sector and category and recommends how to redistribute. The overlap itself
// is always found by a plain rule on the database rows (same sector, same
// category, open status). Gemini only writes the recommendation sentence. If
// the AI is unavailable, a rule-based sentence is used instead.

export interface OverlapRequest {
  sector: string;
  category: string;
  item_name?: string;
  quantity?: number;
  unit?: string;
}

export interface OpenPledge {
  id: string;
  agency_name: string;
  sector: string;
  category: string;
  item_name: string;
  quantity: number;
  unit: string;
  status: string;
  mine: boolean;
}

export interface OverlapResult {
  has_overlap: boolean;
  overlap_count: number;
  overlaps: OpenPledge[];
  recommendation: string;
  used_fallback: boolean;
}

export interface Caller {
  userId: string;
  shelterId: string | null;
}

/** Returns one or two sentences, or null when the AI is unavailable. */
export type Recommender = (
  request: OverlapRequest,
  overlaps: OpenPledge[],
) => Promise<string | null>;

export interface Dependencies {
  /** The approved shelter manager who is calling, or null. */
  authenticate: (request: Request) => Promise<Caller | null>;
  /** Open pledges of every team and agency for one category. */
  loadOpenPledges: (category: string, caller: Caller) => Promise<OpenPledge[]>;
  recommender: Recommender;
}

export const OPEN_STATUSES = new Set([
  "pledged",
  "offered",
  "in_transit",
  "open",
  "pending",
]);

const MODELS = ["gemini-3.8-flash", "gemini-3.5-flash-lite"];
const MODEL_TIMEOUT_MS = 10000;

// CORS headers are needed so the Flutter web app (Chrome) may call this function.
const HEADERS = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function normalize(value: unknown): string {
  return String(value ?? "").trim().toLowerCase().replace(/\s+/g, " ");
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: HEADERS });
}

/** The overlap rule: same sector, same category, open pledge. */
export function findOverlaps(
  request: OverlapRequest,
  pledges: OpenPledge[],
): OpenPledge[] {
  const sector = normalize(request.sector);
  const category = normalize(request.category);
  return pledges.filter((p) =>
    normalize(p.sector) === sector &&
    normalize(p.category) === category &&
    OPEN_STATUSES.has(normalize(p.status))
  );
}

function totalsByUnit(overlaps: OpenPledge[]): string {
  const totals = new Map<string, number>();
  for (const p of overlaps) {
    const unit = p.unit || "units";
    totals.set(unit, (totals.get(unit) ?? 0) + (Number(p.quantity) || 0));
  }
  return [...totals.entries()].map(([unit, qty]) => `${qty} ${unit}`).join(", ");
}

/** The sentence used when the AI is not available. */
export function ruleRecommendation(
  request: OverlapRequest,
  overlaps: OpenPledge[],
): string {
  if (overlaps.length === 0) {
    return `No other open pledges cover ${request.category} in ${request.sector}. You can submit this pledge.`;
  }
  const agencies = [...new Set(overlaps.map((p) => p.agency_name))].join(", ");
  return `${overlaps.length} open pledge(s) already cover ${request.category} in ${request.sector} ` +
    `(${totalsByUnit(overlaps)} from ${agencies}). ` +
    `Consider sending part of this pledge to another sector that still needs it.`;
}

export async function geminiRecommend(
  request: OverlapRequest,
  overlaps: OpenPledge[],
): Promise<string | null> {
  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) return null;

  const lines = overlaps
    .map((p) => `- ${p.agency_name}: ${p.item_name}, ${p.quantity} ${p.unit} (${p.status})`)
    .join("\n");
  const prompt = `You are a relief coordinator for ResQFlood in Malaysia.
A shelter manager is about to pledge ${request.quantity ?? "some"} ${request.unit ?? ""} of ${request.item_name || request.category} (${request.category}) for ${request.sector}.
Other open pledges already cover the same sector and category:
${lines}
Write at most 2 short sentences. Say that supply overlaps and recommend how to redistribute it (for example, send part of it to another sector that still needs it, or hold part for later).
Use only the facts above and do not invent any numbers or places.`;

  for (const model of MODELS) {
    try {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: { temperature: 0.2, maxOutputTokens: 120 },
          }),
          signal: AbortSignal.timeout(MODEL_TIMEOUT_MS),
        },
      );
      if (!res.ok) continue;
      const data = await res.json();
      const text = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
      if (text) return text.replace(/\s+/g, " ");
    } catch {
      // Try the next model, then fall back to the rule sentence.
    }
  }
  return null;
}

// ---- Real database access (used by the deployed function only) ----

function env(name: string): string {
  return Deno.env.get(name) ?? "";
}

async function rest(path: string): Promise<unknown> {
  const key = env("SUPABASE_SERVICE_ROLE_KEY");
  const res = await fetch(`${env("SUPABASE_URL")}/rest/v1/${path}`, {
    headers: { apikey: key, Authorization: `Bearer ${key}` },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`database_${res.status}`);
  return await res.json();
}

export async function supabaseAuthenticate(request: Request): Promise<Caller | null> {
  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.toLowerCase().startsWith("bearer ")) return null;

  const userRes = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, {
    headers: {
      apikey: env("SUPABASE_ANON_KEY"),
      Authorization: authorization,
    },
    signal: AbortSignal.timeout(8000),
  });
  if (!userRes.ok) return null;
  const user = await userRes.json();
  const userId = String(user?.id ?? "");
  if (!userId) return null;

  const rows = await rest(
    `shelter_managers?id=eq.${encodeURIComponent(userId)}` +
      `&select=shelter_id,approval_status,is_active`,
  ) as Array<Record<string, unknown>>;
  const manager = rows[0];
  if (!manager || manager.approval_status !== "approved" || manager.is_active === false) {
    return null;
  }
  return { userId, shelterId: manager.shelter_id ? String(manager.shelter_id) : null };
}

export async function supabaseLoadOpenPledges(
  category: string,
  caller: Caller,
): Promise<OpenPledge[]> {
  const rows = await rest(
    `aid_pledges?select=id,item_name,aid_type,category,target_area,quantity,unit,status,shelter_id,organisation_id` +
      `&status=in.(pledged,in_transit)&category=eq.${encodeURIComponent(category)}`,
  ) as Array<Record<string, unknown>>;
  const orgs = await rest("organisations?select=id,name") as Array<Record<string, unknown>>;
  const orgNames = new Map(orgs.map((o) => [String(o.id), String(o.name ?? "")]));

  return rows.map((r) => ({
    id: String(r.id),
    agency_name: orgNames.get(String(r.organisation_id)) || "Another team",
    sector: String(r.target_area ?? ""),
    category: String(r.category ?? ""),
    item_name: String(r.aid_type ?? r.item_name ?? ""),
    quantity: Number(r.quantity ?? 0),
    unit: String(r.unit ?? ""),
    status: String(r.status ?? ""),
    mine: !!caller.shelterId && String(r.shelter_id) === caller.shelterId,
  }));
}

export function createOverlapHandler(deps: Dependencies) {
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
      return json(
        { error: "unauthorized", message: "Sign in as an approved shelter manager." },
        401,
      );
    }

    const body = await request.json().catch(() => ({})) as Partial<OverlapRequest>;
    const sector = typeof body.sector === "string" ? body.sector.trim() : "";
    const category = typeof body.category === "string" ? body.category.trim() : "";
    if (!sector || !category) {
      return json(
        { error: "invalid_request", message: "sector and category are required." },
        400,
      );
    }
    const input: OverlapRequest = {
      sector,
      category,
      item_name: typeof body.item_name === "string" ? body.item_name.trim() : undefined,
      quantity: typeof body.quantity === "number" ? body.quantity : undefined,
      unit: typeof body.unit === "string" ? body.unit.trim() : undefined,
    };

    let overlaps: OpenPledge[];
    try {
      overlaps = findOverlaps(input, await deps.loadOpenPledges(category, caller));
    } catch {
      return json(
        { error: "pledges_unavailable", message: "Open pledges could not be loaded." },
        502,
      );
    }

    // Nothing overlaps: no AI call is needed.
    if (overlaps.length === 0) {
      return json({
        has_overlap: false,
        overlap_count: 0,
        overlaps: [],
        recommendation: ruleRecommendation(input, overlaps),
        used_fallback: true,
      } satisfies OverlapResult);
    }

    let aiText: string | null = null;
    try {
      aiText = await deps.recommender(input, overlaps);
    } catch {
      aiText = null;
    }

    return json({
      has_overlap: true,
      overlap_count: overlaps.length,
      overlaps,
      recommendation: aiText ?? ruleRecommendation(input, overlaps),
      used_fallback: aiText === null,
    } satisfies OverlapResult);
  };
}

export const handleRequest = createOverlapHandler({
  authenticate: supabaseAuthenticate,
  loadOpenPledges: supabaseLoadOpenPledges,
  recommender: geminiRecommend,
});

if (import.meta.main) {
  Deno.serve(handleRequest);
}
 