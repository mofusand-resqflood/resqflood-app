// ResQFlood | RQF-434: intake forecast and overflow suggestion.
//
// Runs with the signed-in manager's own token, so Row Level Security applies.
// Gemini only refines the estimate. The trend rule is used when it fails.
// Secret (optional): GEMINI_API_KEY.

const MODELS = ["gemini-3.8-flash", "gemini-3.5-flash-lite"];
const MODEL_TIMEOUT_MS = 8000;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

export interface Shelter {
  id: string;
  name: string;
  capacity: number;
  current_occupancy: number;
  status: string;
  redirect_to: string | null;
  latitude: number;
  longitude: number;
}

/** The nearest other open shelter with places that is not diverting. */
export function pickOverflow(own: Shelter, all: Shelter[]) {
  const distance = (s: Shelter) =>
    (s.latitude - own.latitude) ** 2 +
    ((s.longitude - own.longitude) *
        Math.cos(own.latitude * Math.PI / 180)) ** 2;
  const best = all
    .filter((s) =>
      s.id !== own.id &&
      (s.status === "open" || s.status === "nearly_full") &&
      !s.redirect_to &&
      s.capacity - s.current_occupancy > 0
    )
    .sort((a, b) => distance(a) - distance(b))[0];
  return best
    ? {
      id: best.id,
      name: best.name,
      available: best.capacity - best.current_occupancy,
    }
    : null;
}

/** The rule: arrivals per hour over the window. */
export function trendForecast(
  own: Shelter,
  all: Shelter[],
  arrivals: number,
  windowHours: number,
) {
  const remaining = Math.max(own.capacity - own.current_occupancy, 0);
  const rate = Number((arrivals / windowHours).toFixed(2));
  const hours = remaining === 0
    ? 0
    : rate > 0
    ? Number((remaining / rate).toFixed(1))
    : null;
  return {
    shelter_id: own.id,
    capacity: own.capacity,
    current_occupancy: own.current_occupancy,
    arrivals_per_hour: rate,
    hours_until_full: hours as number | null,
    source: "trend_rule",
    summary: remaining === 0
      ? "The shelter is full."
      : hours === null
      ? `No arrivals in the last ${windowHours} hours.`
      : `At this rate the shelter is full in about ${hours} hour(s).`,
    suggested_overflow: pickOverflow(own, all),
    redirect_to: own.redirect_to,
    redirect_name: all.find((s) => s.id === own.redirect_to)?.name ?? null,
  };
}

/** Applies a valid AI answer. Anything else keeps the rule's result. */
export function applyAi(
  rule: ReturnType<typeof trendForecast>,
  text: string,
) {
  try {
    const ai = JSON.parse(text);
    const hours = ai.hours_until_full;
    const summary = typeof ai.summary === "string" ? ai.summary.trim() : "";
    // A full shelter or no arrivals is a fact, not something to estimate.
    if (!rule.hours_until_full || !summary) return rule;
    if (typeof hours !== "number" || !Number.isFinite(hours) || hours <= 0) {
      return rule;
    }
    return {
      ...rule,
      hours_until_full: Number(hours.toFixed(1)),
      summary: summary.slice(0, 200),
      source: "ai",
    };
  } catch (_) {
    return rule;
  }
}

async function askAi(rule: ReturnType<typeof trendForecast>, key: string) {
  const prompt = `A flood shelter has ${rule.current_occupancy} of ` +
    `${rule.capacity} places taken. Arrivals: ${rule.arrivals_per_hour} ` +
    `per hour. Trend estimate: ${rule.hours_until_full} hours until full. ` +
    `Reply in JSON with "hours_until_full" (number) and "summary" (one short ` +
    `sentence).`;
  for (const model of MODELS) {
    try {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": key,
          },
          body: JSON.stringify({
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: { responseMimeType: "application/json" },
          }),
          signal: AbortSignal.timeout(MODEL_TIMEOUT_MS),
        },
      );
      if (!res.ok) continue;
      const data = await res.json();
      return String(data?.candidates?.[0]?.content?.parts?.[0]?.text ?? "");
    } catch (_) {
      // Try the next model.
    }
  }
  return "";
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

export async function handleRequest(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Use POST." }, 405);
  const authorization = req.headers.get("Authorization");
  if (!authorization) return json({ error: "Sign in first." }, 401);

  const body = await req.json().catch(() => null);
  const shelterId = body?.shelter_id;
  if (typeof shelterId !== "string" || !/^[0-9a-f-]{36}$/i.test(shelterId)) {
    return json({ error: "shelter_id is required." }, 400);
  }
  const windowHours = Math.min(
    Math.max(Math.round(Number(body.window_hours)) || 3, 1),
    24,
  );

  // Reads with the caller's token.
  const rest = async (path: string) => {
    const res = await fetch(`${Deno.env.get("SUPABASE_URL")}${path}`, {
      headers: {
        apikey: Deno.env.get("SUPABASE_ANON_KEY")!,
        Authorization: authorization,
      },
    });
    if (!res.ok) throw new Error(`${res.status} ${await res.text()}`);
    return await res.json();
  };

  try {
    const user = await rest("/auth/v1/user");
    const managers = await rest(
      `/rest/v1/shelter_managers?select=shelter_id&id=eq.${user.id}` +
        `&shelter_id=eq.${shelterId}&is_active=is.true` +
        `&approval_status=eq.approved`,
    );
    if (managers.length === 0) {
      return json({ error: "Not your shelter." }, 403);
    }

    const shelters: Shelter[] = await rest(
      "/rest/v1/shelters?select=id,name,capacity,current_occupancy,status," +
        "redirect_to,latitude,longitude",
    );
    const own = shelters.find((s) => s.id === shelterId);
    if (!own) return json({ error: "Shelter not found." }, 404);

    const since = new Date(Date.now() - windowHours * 3600_000).toISOString();
    const logs: { people_count: number }[] = await rest(
      `/rest/v1/arrival_logs?select=people_count&shelter_id=eq.${shelterId}` +
        `&arrived_at=gte.${since}`,
    );
    const arrivals = logs.reduce((sum, row) => sum + row.people_count, 0);

    let forecast = trendForecast(own, shelters, arrivals, windowHours);
    const key = Deno.env.get("GEMINI_API_KEY");
    if (key && forecast.hours_until_full) {
      forecast = applyAi(forecast, await askAi(forecast, key));
    }
    return json(forecast);
  } catch (error) {
    console.log(`intake_forecast failed: ${error}`);
    return json({ error: "Forecast unavailable." }, 500);
  }
}

if (import.meta.main) {
  Deno.serve(handleRequest);
}
