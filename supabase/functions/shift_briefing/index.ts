// ResQFlood | First Responder | Reports: AI shift briefing (RQF-383)
// Generates a handover briefing using ONLY logged shift data.

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
};

interface ShiftPayload {
  shift_start?: string;
  shift_end?: string;
  cases?: Array<Record<string, unknown>>;
  open_issues?: Array<Record<string, unknown>>;
  road_changes?: Array<Record<string, unknown>>;
  equipment_problems?: string[];
}

function buildFallbackBriefing(data: ShiftPayload): string {
  const cases = data.cases ?? [];
  const openIssues = data.open_issues ?? [];
  const roadChanges = data.road_changes ?? [];
  const equipment = data.equipment_problems ?? [];

  const lines: string[] = [
    `SHIFT HANDOVER BRIEFING`,
    `Window: ${data.shift_start ?? "Last 24h"} to ${data.shift_end ?? "Now"}`,
    ``,
    `1. CASES (${cases.length} logged)`,
    ...(cases.length === 0
      ? ["- No cases logged in this shift."]
      : cases.slice(0, 10).map((c) =>
          `- [${c.priority ?? "-"}] ${c.case_ref ?? c.id ?? "Case"}: ${
            c.title ?? "Untitled"
          } (${c.status ?? "unknown"})`
        )),
    ``,
    `2. OPEN ISSUES (${openIssues.length} unresolved)`,
    ...(openIssues.length === 0
      ? ["- No open issues."]
      : openIssues.slice(0, 10).map((c) =>
          `- [${c.priority ?? "-"}] ${c.case_ref ?? c.id ?? "Case"}: ${
            c.title ?? "Untitled"
          }`
        )),
    ``,
    `3. ROAD & HAZARD CHANGES (${roadChanges.length})`,
    ...(roadChanges.length === 0
      ? ["- No road changes logged."]
      : roadChanges.slice(0, 10).map((r) =>
          `- ${r.road_name ?? r.hazard_type ?? "Road"} (${
            r.severity ?? "info"
          })${r.note ? `: ${r.note}` : ""}`
        )),
    ``,
    `4. EQUIPMENT PROBLEMS (${equipment.length})`,
    ...(equipment.length === 0
      ? ["- No equipment problems logged."]
      : equipment.map((e) => `- ${e}`)),
  ];

  return lines.join("\n");
}

async function callGemini(
  apiKey: string,
  data: ShiftPayload,
): Promise<string> {
  const prompt = [
    "You are an emergency operations handover assistant for ResQFlood.",
    "Write a concise, factual shift handover briefing for the incoming team.",
    "STRICT RULE: Use ONLY the JSON data provided below. Do NOT invent names, numbers, locations, or events.",
    "Structure it with these exact sections:",
    "1. Cases Summary",
    "2. Open Issues & Priority Actions",
    "3. Road & Hazard Changes",
    "4. Equipment Problems",
    "",
    "If a section has no entries, state 'None logged.'",
    "",
    "LOGGED SHIFT DATA:",
    JSON.stringify(data),
  ].join("\n");

  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=${apiKey}`;

  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      contents: [{ parts: [{ text: prompt }] }],
      generationConfig: { temperature: 0.2, maxOutputTokens: 800 },
    }),
  });

  if (!res.ok) {
      const errBody = await res.text();
      throw new Error(`Gemini HTTP ${res.status}: ${errBody}`);
  }

  const json = await res.json();
  const text = json?.candidates?.[0]?.content?.parts?.[0]?.text;
  if (typeof text !== "string" || text.trim().length === 0) {
    throw new Error("Empty Gemini response");
  }
  return text.trim();
}

export async function handleRequest(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return new Response(
      JSON.stringify({ error: "method_not_allowed" }),
      { status: 405, headers: corsHeaders },
    );
  }

  try {
    const payload = (await request.json()) as ShiftPayload;
    const apiKey = Deno.env.get("GEMINI_API_KEY");

    let summaryText: string;
    let usedAi = false;

    if (apiKey) {
      try {
        summaryText = await callGemini(apiKey, payload);
        usedAi = true;
      } catch (err) {
        console.error("callGemini failed:", err);
        summaryText = buildFallbackBriefing(payload);
      }
    } else {
      summaryText = buildFallbackBriefing(payload);
    }

    return new Response(
      JSON.stringify({
        summary_text: summaryText,
        used_ai: usedAi,
        generated_at: new Date().toISOString(),
      }),
      { status: 200, headers: corsHeaders },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({
        error: "invalid_request",
        message: err instanceof Error ? err.message : "Failed to parse body",
      }),
      { status: 400, headers: corsHeaders },
    );
  }
}

if (import.meta.main) {
  Deno.serve(handleRequest);
}