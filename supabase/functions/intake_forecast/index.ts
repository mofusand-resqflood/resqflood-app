// ResQFlood | RQF-434: AI Intake Forecast & Overflow Suggestion
import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

interface ForecastRequest {
  shelter_id: string;
  window_hours?: number;
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const { shelter_id, window_hours = 3 }: ForecastRequest = await req.json();
    if (!shelter_id) {
      return new Response(
        JSON.stringify({ error: "shelter_id is required" }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabase = createClient(supabaseUrl, serviceKey);

    // 1. Fetch target shelter
    const { data: shelter, error: shelterErr } = await supabase
      .from("shelters")
      .select("id, name, capacity, current_occupancy, status, redirect_to")
      .eq("id", shelter_id)
      .single();

    if (shelterErr || !shelter) {
      return new Response(
        JSON.stringify({ error: "Shelter not found" }),
        {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    const capacity = Number(shelter.capacity ?? 0);
    const occupancy = Number(shelter.current_occupancy ?? 0);
    const remaining = Math.max(capacity - occupancy, 0);

    // 2. Fetch recent arrival_logs to compute trend rule (arrivals/hour)
    const sinceIso = new Date(
      Date.now() - window_hours * 3600 * 1000,
    ).toISOString();
    const { data: logs } = await supabase
      .from("arrival_logs")
      .select("people_count, arrived_at")
      .eq("shelter_id", shelter_id)
      .gte("arrived_at", sinceIso);

    const totalArrivals = (logs ?? []).reduce(
      (sum, row: { people_count?: number }) =>
        sum + Number(row.people_count ?? 1),
      0,
    );
    const arrivalsPerHour =
      window_hours > 0
        ? Number((totalArrivals / window_hours).toFixed(2))
        : 0;

    // 3. Rule-based fallback estimate for hours until full
    const ruleHoursUntilFull =
      remaining <= 0
        ? 0
        : arrivalsPerHour > 0
          ? Number((remaining / arrivalsPerHour).toFixed(1))
          : null;

    // 4. Find best open overflow shelter (most remaining capacity)
    const { data: candidates } = await supabase
      .from("shelters")
      .select("id, name, capacity, current_occupancy, status")
      .neq("id", shelter_id)
      .neq("status", "full");

    const overflow =
      (candidates ?? [])
        .map((s) => ({
          ...s,
          available: Math.max(
            Number(s.capacity ?? 0) - Number(s.current_occupancy ?? 0),
            0,
          ),
        }))
        .filter((s) => s.available > 0)
        .sort((a, b) => b.available - a.available)[0] ?? null;

    // 5. Optional AI refinement via Gemini (falls back cleanly to trend_rule)
    let hoursUntilFull = ruleHoursUntilFull;
    let source: "ai" | "trend_rule" = "trend_rule";
    let summary =
      remaining <= 0
        ? `${shelter.name} is at full capacity.`
        : arrivalsPerHour > 0
          ? `At ~${arrivalsPerHour} arrivals/hr, estimated full in ${ruleHoursUntilFull} hr(s).`
          : "Arrival rate is currently 0/hr — shelter has available capacity.";

    const geminiKey = Deno.env.get("GEMINI_API_KEY");
    if (geminiKey) {
      try {
        const prompt =
          `Shelter "${shelter.name}" has ${occupancy}/${capacity} occupants (${remaining} beds left). ` +
          `Recent arrival rate: ${arrivalsPerHour}/hour over the last ${window_hours}h. ` +
          `Trend-rule estimate: ${ruleHoursUntilFull ?? "N/A"} hours until full. ` +
          `Respond in JSON with keys: "hours_until_full" (number or null), "summary" (1 short sentence).`;

        const aiRes = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${geminiKey}`,
          {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
              contents: [{ parts: [{ text: prompt }] }],
              generationConfig: { responseMimeType: "application/json" },
            }),
          },
        );

        if (aiRes.ok) {
          const aiJson = await aiRes.json();
          const text = aiJson?.candidates?.[0]?.content?.parts?.[0]?.text;
          if (text) {
            const parsed = JSON.parse(text);
            if (
              typeof parsed.hours_until_full === "number" ||
              parsed.hours_until_full === null
            ) {
              hoursUntilFull = parsed.hours_until_full;
            }
            if (
              typeof parsed.summary === "string" &&
              parsed.summary.trim().length > 0
            ) {
              summary = parsed.summary.trim();
            }
            source = "ai";
          }
        }
      } catch (_) {
        // Fall back silently to trend_rule
      }
    }

    return new Response(
      JSON.stringify({
        shelter_id: shelter.id,
        shelter_name: shelter.name,
        capacity,
        current_occupancy: occupancy,
        remaining_capacity: remaining,
        arrivals_per_hour: arrivalsPerHour,
        hours_until_full: hoursUntilFull,
        source,
        summary,
        suggested_overflow: overflow
          ? {
              id: overflow.id,
              name: overflow.name,
              available: overflow.available,
            }
          : null,
        redirect_to: shelter.redirect_to,
      }),
      {
        status: 200,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});