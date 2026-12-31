import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const VALID_HELP_TYPES = [
  "Evacuation",
  "Walking Support",
  "Water Inside House",
] as const;

type HelpType = (typeof VALID_HELP_TYPES)[number];

interface ExtractedSosInfo {
  people_count: number;
  help_type: HelpType;
  summary: string;
}

const MODELS = ["gemini-3.8-flash", "gemini-3.5-flash-lite"];

function jsonError(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// RQF-311: only a signed-in resident may use this function, so the public
// project key alone cannot use up the Gemini quota. The app sends the
// resident's session automatically, and falls back to the manual form if this
// answers 401.
export async function requireSignedInUser(
  req: Request,
  fetchFn: typeof fetch = fetch,
): Promise<Response | null> {
  const match = /^Bearer\s+(\S+)$/i.exec(req.headers.get("Authorization") ?? "");
  if (!match) return jsonError({ error: "Sign in required." }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  let publicKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!publicKey) {
    try {
      const keys = JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") ?? "{}");
      publicKey = keys.default;
    } catch {
      // Fail closed below.
    }
  }
  if (!supabaseUrl || typeof publicKey !== "string" || !publicKey) {
    return jsonError({ error: "Authentication unavailable." }, 503);
  }

  try {
    const res = await fetchFn(`${supabaseUrl}/auth/v1/user`, {
      headers: { apikey: publicKey, Authorization: `Bearer ${match[1]}` },
    });
    if (!res.ok) {
      return res.status === 401 || res.status === 403
        ? jsonError({ error: "Sign in required." }, 401)
        : jsonError({ error: "Authentication unavailable." }, 503);
    }
    const user = await res.json();
    if (!user || typeof user.id !== "string" || !user.id || user.is_anonymous) {
      return jsonError({ error: "Sign in required." }, 401);
    }
    return null;
  } catch {
    return jsonError({ error: "Authentication unavailable." }, 503);
  }
}

const MAX_MESSAGE_CHARS = 2000;
const MODEL_TIMEOUT_MS = 15000;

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
      body: JSON.stringify({ p_function: "extract-sos-info" }),
      signal: AbortSignal.timeout(5000),
    });
    return !res.ok || (await res.json()) !== false;
  } catch {
    return true;
  }
}

export async function handleRequest(
  req: Request,
  fetchFn: typeof fetch = fetch,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const authError = await requireSignedInUser(req, fetchFn);
  if (authError) return authError;
  if (!(await withinQuota(req, fetchFn))) {
    return jsonError({ error: "Too many requests. Please try again later." }, 429);
  }

  try {
    const { message } = await req.json();

    if (!message || typeof message !== "string" || !message.trim()) {
      return new Response(
        JSON.stringify({ error: "Message text is required." }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    if (message.length > MAX_MESSAGE_CHARS) {
      return jsonError({ error: "The message is too long." }, 413);
    }

    const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
    if (!geminiApiKey) {
      console.error("GEMINI_API_KEY secret is not configured.");
      return jsonError({ error: "AI is unavailable." }, 500);
    }

    const prompt = `You are an emergency flood triage assistant for ResQFlood in Malaysia.
Analyze the resident's emergency message (which may be in Bahasa Melayu, English, or Manglish) and extract structured SOS details.

Return ONLY a valid JSON object with this exact schema:
{
  "people_count": <integer >= 1>,
  "help_type": "<one of: Evacuation | Walking Support | Water Inside House>",
  "summary": "<concise 1-sentence rescue summary in the same language as the input>"
}

Classification rules for "help_type":
- "Evacuation": People are trapped, stranded on roof/upper floor, rising fast water, boat/rescue transport needed, or urgent evacuation requested ("tolong selamatkan", "terperangkap", "pindah", "bot", "stuck", "trapped", "evacuate").
- "Walking Support": Elderly, disabled (OKU), pregnant, injured, sick, or young children who need physical assistance walking/moving out ("warga emas", "OKU", "tak boleh jalan", "sakit", "wheelchair", "elderly", "injured", "cannot walk").
- "Water Inside House": Floodwater has entered the house/ground floor, property flooding, or rising water indoors without immediate entrapment ("air masuk rumah", "banjir dalam rumah", "paras lutut", "water inside house", "flooded house").
- If unclear, default to "Evacuation".

Rules for "people_count":
- Count total people mentioned (e.g., "saya dan 3 anak" = 4; "family of 5" = 5; "2 dewasa 1 warga emas" = 3).
- If no number is mentioned, default to 1.

Resident message:
"""${message.trim()}"""`;

    let response: Response | null = null;
    let lastErrorText = "";

    for (const model of MODELS) {
      try {
        response = await fetchFn(
          `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiApiKey}`,
          {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
              contents: [{ parts: [{ text: prompt }] }],
              generationConfig: {
                temperature: 0.1,
                responseMimeType: "application/json",
              },
            }),
            signal: AbortSignal.timeout(MODEL_TIMEOUT_MS),
          },
        );
      } catch (err) {
        // Too slow or unreachable: try the next model.
        response = null;
        lastErrorText = String(err);
        continue;
      }

      if (response.ok) break;
      lastErrorText = await response.text();
    }

    if (!response || !response.ok) {
      console.error("Gemini request failed", lastErrorText);
      return jsonError({ error: "Gemini API request failed" }, 502);
    }

    const data = await response.json();
    const rawText =
      data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim() ?? "";

    const cleanedJson = rawText
      .replace(/^```json\s*/i, "")
      .replace(/^```\s*/i, "")
      .replace(/\s*```$/i, "")
      .trim();

    const parsed = JSON.parse(cleanedJson);

    const peopleCount =
      typeof parsed.people_count === "number" && parsed.people_count >= 1
        ? Math.round(parsed.people_count)
        : 1;

    const helpType: HelpType = VALID_HELP_TYPES.includes(parsed.help_type)
      ? parsed.help_type
      : "Evacuation";

    const summary =
      typeof parsed.summary === "string" && parsed.summary.trim().length > 0
        ? parsed.summary.trim()
        : message.trim();

    const result: ExtractedSosInfo = {
      people_count: peopleCount,
      help_type: helpType,
      summary,
    };

    return new Response(JSON.stringify(result), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    console.error("extract-sos-info failed", err);
    return jsonError({ error: "Failed to extract SOS information" }, 500);
  }
}

// Start the server when run directly, and also on the Supabase platform
// (SUPABASE_URL is always set there). Unit tests import this file without
// either, so they do not start a server.
if (import.meta.main || Deno.env.get("SUPABASE_URL")) {
  serve((req: Request) => handleRequest(req));
}
