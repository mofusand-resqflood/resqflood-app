// ResQFlood | Shelter Manager | AI stock forecast (RQF-419)
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization") ?? "";
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      { global: { headers: { Authorization: authHeader } } },
    );

    const { data: userData } = await supabase.auth.getUser();
    if (!userData?.user?.id) {
      return json({ error: "Not authenticated" }, 401);
    }

    const body = await req.json().catch(() => ({}));
    const shelterId: string | null = body?.shelterId ?? null;
    const windowHours: number = Number(body?.windowHours ?? 24);
    const thresholdHours: number = Number(body?.thresholdHours ?? 12);

    // 1. Stock items
    let itemsQuery = supabase
      .from("stock_items")
      .select(
        "id, name, category, quantity, minimum_threshold, unit, shelter_id, organisation_id",
      );
    if (shelterId) itemsQuery = itemsQuery.eq("shelter_id", shelterId);

    const { data: items, error: itemsErr } = await itemsQuery;
    if (itemsErr) throw itemsErr;

    // 2. Stock movements in window (real column is `delta`, not quantity_delta)
    const since = new Date(
      Date.now() - windowHours * 3600 * 1000,
    ).toISOString();

    let movQuery = supabase
      .from("stock_movements")
      .select("stock_item_id, delta, reason, created_at")
      .gte("created_at", since);
    if (shelterId) movQuery = movQuery.eq("shelter_id", shelterId);

    const { data: movements, error: movErr } = await movQuery;
    if (movErr) throw movErr;

    // 3. Consumption per item
    // Seed stores outbound as negative delta with reason 'issued'.
    // Also support positive `issued` if that convention is used elsewhere.
    const consumedByItem: Record<string, number> = {};
    for (const m of movements ?? []) {
      const id = String(m.stock_item_id ?? "");
      if (!id) continue;

      const delta = Number(m.delta ?? 0);
      const reason = String(m.reason ?? "").toLowerCase();

      if (delta < 0) {
        consumedByItem[id] = (consumedByItem[id] ?? 0) + Math.abs(delta);
      } else if (delta > 0 && reason === "issued") {
        consumedByItem[id] = (consumedByItem[id] ?? 0) + delta;
      }
    }

    // 4. burn rate / hour and hours left = quantity / burnRate
    const forecasts = (items ?? []).map((item) => {
      const id = String(item.id);
      const consumed = consumedByItem[id] ?? 0;
      const burnRatePerHour = consumed / windowHours;
      const quantity = Number(item.quantity ?? 0);

      const hoursLeft =
        burnRatePerHour > 0 ? quantity / burnRatePerHour : null;

      return {
        stock_item_id: id,
        name: item.name,
        category: item.category,
        quantity,
        minimum_threshold: Number(item.minimum_threshold ?? 0),
        unit: item.unit,
        shelter_id: item.shelter_id,
        organisation_id: item.organisation_id,
        consumed_last_window: consumed,
        burn_rate_per_hour: Number(burnRatePerHour.toFixed(2)),
        hours_left: hoursLeft === null ? null : Number(hoursLeft.toFixed(2)),
        is_low: hoursLeft !== null && hoursLeft < thresholdHours,
      };
    });

    // 5. Only items predicted to run out in under thresholdHours (12h)
    const critical = forecasts
      .filter((f) => f.is_low)
      .sort((a, b) => (a.hours_left ?? 999) - (b.hours_left ?? 999));

    return json({
      window_hours: windowHours,
      threshold_hours: thresholdHours,
      forecasts: critical,
    });
  } catch (err) {
    const message =
      err instanceof Error
        ? err.message
        : typeof err === "object"
        ? JSON.stringify(err)
        : String(err);

    return json({ error: message }, 500);
  }
});