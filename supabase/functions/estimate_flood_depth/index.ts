// ResQFlood | Resident | SOS: AI water depth from a flood photo (RQF-313)
//
// The app sends the compressed flood photo. Gemini looks at it and picks ONE
// of five depth levels by comparing the water with things in the picture
// (ankle, knee, waist, chest, over the head). The app turns the level into a
// range in metres and lets the resident correct it.
//
// This is only an estimate. If the photo is unclear, the AI is unavailable or
// anything fails, the function says so and the app shows the manual depth list.
// Only a signed-in resident may call it, so the public project key alone
// cannot use up the Gemini quota.

export const DEPTH_LEVELS = [
  "ankle",
  "knee",
  "waist",
  "chest",
  "roof",
] as const;
export type DepthLevel = (typeof DEPTH_LEVELS)[number];

export interface DepthEstimate {
  level: DepthLevel;
  confidence: number;
}

/** What the model returns before it is checked. */
export interface RawEstimate {
  level?: unknown;
  confidence?: unknown;
}

/** Looks at one photo. Returns null when it cannot give an answer. */
export type Estimator = (
  imageBase64: string,
  mimeType: string,
) => Promise<RawEstimate | null>;

export interface Dependencies {
  /** True when the caller is a signed-in, non-anonymous resident. */
  authenticate: (request: Request) => Promise<boolean>;
  estimator: Estimator;
  /** False when the caller has used up this hour's requests. */
  withinQuota?: (request: Request) => Promise<boolean>;
}

const MODELS = ["gemini-3.8-flash", "gemini-3.5-flash-lite"];
const MODEL_TIMEOUT_MS = 20000;

/** The app compresses photos to under 5 MB. Base64 is about 4/3 larger. */
export const MAX_BASE64_LENGTH = 7_000_000;
export const MIN_CONFIDENCE = 0.4;
const ALLOWED_MIME = new Set(["image/jpeg", "image/png", "image/webp"]);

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

/**
 * Checks what the model said. Returns null for an unknown level, for a
 * missing or too-low confidence, so the resident picks the depth by hand
 * instead of getting a doubtful guess.
 */
export function validateEstimate(
  raw: RawEstimate | null,
): DepthEstimate | null {
  if (!raw) return null;
  const level = String(raw.level ?? "").trim().toLowerCase();
  if (!(DEPTH_LEVELS as readonly string[]).includes(level)) return null;
  const confidence = Number(raw.confidence);
  if (!Number.isFinite(confidence)) return null;
  const clamped = Math.min(1, Math.max(0, confidence));
  if (clamped < MIN_CONFIDENCE) return null;
  return {
    level: level as DepthLevel,
    confidence: Math.round(clamped * 100) / 100,
  };
}

const PROMPT =
  `You look at one photo of flood water in Malaysia and estimate how deep the water is.
Compare the water line with things in the picture (a person, a car, a door, a fence, steps, a house).
Choose exactly ONE level:
- ankle: water up to a person's ankle or shoes, under about 15 cm
- knee: up to the knee, about 30 to 50 cm (half a car wheel)
- waist: up to the hip or waist, about 70 to 100 cm (car doors)
- chest: up to the chest or shoulders, about 110 to 130 cm (car windows)
- roof: above head height, or cars and low houses mostly under water
If you cannot see flood water, or cannot judge the depth from this photo, answer with a low confidence.
Do not guess a high confidence. Answer ONLY with JSON: {"level": "<ankle|knee|waist|chest|roof>", "confidence": <number from 0 to 1>}`;

export async function geminiEstimate(
  imageBase64: string,
  mimeType: string,
): Promise<RawEstimate | null> {
  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) return null;

  for (const model of MODELS) {
    try {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            contents: [{
              parts: [
                { text: PROMPT },
                { inline_data: { mime_type: mimeType, data: imageBase64 } },
              ],
            }],
            generationConfig: {
              temperature: 0,
              maxOutputTokens: 60,
              responseMimeType: "application/json",
            },
          }),
          signal: AbortSignal.timeout(MODEL_TIMEOUT_MS),
        },
      );
      if (!res.ok) continue;
      const data = await res.json();
      const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (typeof text !== "string") continue;
      const parsed = JSON.parse(text.replace(/```json|```/g, "").trim());
      if (parsed && typeof parsed === "object") return parsed as RawEstimate;
    } catch {
      // Try the next model, then let the resident choose by hand.
    }
  }
  return null;
}

// ---- Sign-in check (used by the deployed function only) ----

function env(name: string): string {
  return Deno.env.get(name) ?? "";
}

export async function supabaseAuthenticate(request: Request): Promise<boolean> {
  const match = /^Bearer\s+(\S+)$/i.exec(
    request.headers.get("Authorization") ?? "",
  );
  if (!match) return false;

  let publicKey = env("SUPABASE_ANON_KEY");
  if (!publicKey) {
    try {
      publicKey =
        JSON.parse(env("SUPABASE_PUBLISHABLE_KEYS") || "{}").default ?? "";
    } catch {
      publicKey = "";
    }
  }
  const supabaseUrl = env("SUPABASE_URL");
  if (!supabaseUrl || !publicKey) return false;

  const res = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: { apikey: publicKey, Authorization: `Bearer ${match[1]}` },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) return false;
  const user = await res.json();
  return !!user && typeof user.id === "string" && !!user.id &&
    !user.is_anonymous;
}

// Hourly limit per person, counted in the database. If the count cannot be
// read, the request is allowed: an emergency must not fail because of it.
async function withinQuota(
  req: Request,
  fetchFn: typeof fetch = fetch,
): Promise<boolean> {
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
  if (!url || !key) return true;
  try {
    const res = await fetchFn(`${url}/rest/v1/rpc/consume_ai_quota`, {
      method: "POST",
      headers: {
        apikey: key,
        Authorization: req.headers.get("Authorization") ?? "",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ p_function: "estimate_flood_depth" }),
      signal: AbortSignal.timeout(5000),
    });
    return !res.ok || (await res.json()) !== false;
  } catch {
    return true;
  }
}

export function createHandler(deps: Dependencies) {
  return async function handleRequest(request: Request): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: HEADERS });
    }
    if (request.method !== "POST") {
      return json({ error: "method_not_allowed", message: "Use POST." }, 405);
    }

    let signedIn = false;
    try {
      signedIn = await deps.authenticate(request);
    } catch {
      signedIn = false;
    }
    if (!signedIn) {
      return json({ error: "unauthorized", message: "Sign in required." }, 401);
    }
    if (deps.withinQuota && !(await deps.withinQuota(request))) {
      return json({ error: "too_many_requests", message: "Too many requests. Please try again later." }, 429);
    }

    const body = await request.json().catch(() => ({})) as Record<
      string,
      unknown
    >;
    const image = typeof body.image_base64 === "string"
      ? body.image_base64.replace(/\s+/g, "")
      : "";
    const mimeType = typeof body.mime_type === "string"
      ? body.mime_type.trim().toLowerCase()
      : "image/jpeg";

    if (!image) {
      return json({
        error: "invalid_request",
        message: "image_base64 is required.",
      }, 400);
    }
    if (!ALLOWED_MIME.has(mimeType)) {
      return json({
        error: "invalid_request",
        message: "Use a JPEG, PNG or WebP photo.",
      }, 400);
    }
    if (image.length > MAX_BASE64_LENGTH) {
      return json({
        error: "payload_too_large",
        message: "The photo is too large.",
      }, 413);
    }

    let estimate: DepthEstimate | null = null;
    try {
      estimate = validateEstimate(await deps.estimator(image, mimeType));
    } catch {
      estimate = null;
    }

    // "available: false" is a normal answer: the app then shows the manual list.
    if (!estimate) return json({ available: false });
    return json({
      available: true,
      level: estimate.level,
      confidence: estimate.confidence,
    });
  };
}

export const handleRequest = createHandler({
  authenticate: supabaseAuthenticate,
  estimator: geminiEstimate,
  withinQuota: (request) => withinQuota(request),
});

if (import.meta.main) {
  Deno.serve(handleRequest);
}
