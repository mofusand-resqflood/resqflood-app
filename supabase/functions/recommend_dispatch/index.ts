// ResQFlood | First Responder | Requests: AI team and equipment recommendation (RQF-372)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

export type EquipmentType = "Fibre Rescue Boat" | "4WD Truck";

export interface EquipmentItemRow {
  id?: string;
  station_id?: string | null;
  zone?: string | null;
  team_id?: string | null;
  name: string;
  quantity: number;
  status: string;
}

export interface TeamRow {
  id: string;
  name: string;
  station_id?: string | null;
  zone_name?: string | null;
  zone?: string | null;
  status: string;
}

export interface DispatchInput {
  case_id?: string;
  case_ref?: string;
  title?: string;
  priority?: string;
  headcount?: number;
  ai_depth_min?: number | null;
  ai_depth_max?: number | null;
  water_depth_category?: string | null;
  vulnerable_tags?: string[];
  zone?: string | null;
  station_id?: string | null;
}

export interface DispatchSuggestion {
  recommended_team_id: string | null;
  recommended_team_name: string;
  recommended_team_zone: string;
  equipment_type: EquipmentType;
  equipment_available: boolean;
  available_quantity: number;
  reason: string;
  source: "ai" | "rule_fallback";
  metrics: {
    effective_depth_m: number | null;
    headcount: number;
    boat_available_qty: number;
    truck_available_qty: number;
  };
}

function classifyEquipmentName(name: string): EquipmentType | null {
  const lower = name.toLowerCase();
  if (lower.includes("boat") || lower.includes("bot")) {
    return "Fibre Rescue Boat";
  }
  if (
    lower.includes("4wd") ||
    lower.includes("4x4") ||
    lower.includes("truck") ||
    lower.includes("trak")
  ) {
    return "4WD Truck";
  }
  return null;
}

function resolveEffectiveDepth(input: DispatchInput): number | null {
  const min = typeof input.ai_depth_min === "number" && !Number.isNaN(input.ai_depth_min)
    ? input.ai_depth_min
    : null;
  const max = typeof input.ai_depth_max === "number" && !Number.isNaN(input.ai_depth_max)
    ? input.ai_depth_max
    : null;

  if (max !== null) return max;
  if (min !== null) return min;

  const cat = (input.water_depth_category ?? "").toLowerCase().trim();
  if (!cat) return null;
  if (cat.includes("roof") || cat.includes("chest") || cat.includes("deep")) return 1.5;
  if (cat.includes("waist")) return 1.0;
  if (cat.includes("knee") || cat.includes("moderate")) return 0.5;
  if (cat.includes("ankle") || cat.includes("shallow")) return 0.2;
  return null;
}

/**
 * Deterministic rule engine for RQF-372:
 * - Water depth >= 0.8m (waist-deep or higher) requires Fibre Rescue Boat.
 * - Water depth < 0.8m (or unestimated shallow/moderate urban flood) uses 4WD Truck.
 * - Checks live availability in `equipment_items`; if preferred equipment has 0 available
 *   and the alternative is available, falls back gracefully and explains why in `reason`.
 * - Accounts for headcount (>= 5 people) and vulnerable victim groups.
 */
export function computeRuleBasedSuggestion(
  input: DispatchInput,
  teams: TeamRow[],
  equipmentItems: EquipmentItemRow[],
): DispatchSuggestion {
  const headcount =
    typeof input.headcount === "number" && input.headcount >= 1
      ? Math.round(input.headcount)
      : 1;
  const effectiveDepth = resolveEffectiveDepth(input);
  const vulnerable = Array.isArray(input.vulnerable_tags) ? input.vulnerable_tags : [];

  let boatQty = 0;
  let truckQty = 0;
  const teamEquipmentMap = new Map<string, Set<EquipmentType>>();

  for (const item of equipmentItems) {
    const status = (item.status ?? "").toLowerCase();
    const isReady = status === "available" || status === "operational";
    const qty = typeof item.quantity === "number" ? item.quantity : 0;
    if (!isReady || qty <= 0) continue;

    const eqType = classifyEquipmentName(item.name ?? "");
    if (!eqType) continue;

    if (eqType === "Fibre Rescue Boat") boatQty += qty;
    if (eqType === "4WD Truck") truckQty += qty;

    if (item.team_id) {
      const set = teamEquipmentMap.get(item.team_id) ?? new Set<EquipmentType>();
      set.add(eqType);
      teamEquipmentMap.set(item.team_id, set);
    }
  }

  // Rule 1: Depth threshold (>= 0.8m requires Fibre Rescue Boat; < 0.8m or unknown prefers 4WD Truck)
  const needsBoatByDepth = effectiveDepth !== null && effectiveDepth >= 0.8;
  const preferredEquipment: EquipmentType = needsBoatByDepth
    ? "Fibre Rescue Boat"
    : "4WD Truck";

  let chosenEquipment: EquipmentType = preferredEquipment;
  let availableQty = preferredEquipment === "Fibre Rescue Boat" ? boatQty : truckQty;
  let switchedDueToStock = false;

  if (availableQty <= 0) {
    const altEquipment: EquipmentType =
      preferredEquipment === "Fibre Rescue Boat" ? "4WD Truck" : "Fibre Rescue Boat";
    const altQty = altEquipment === "Fibre Rescue Boat" ? boatQty : truckQty;
    if (altQty > 0) {
      chosenEquipment = altEquipment;
      availableQty = altQty;
      switchedDueToStock = true;
    }
  }

  const equipmentAvailable = availableQty > 0;

  // Rule 2: Pick best available unit/team
  const availableTeams = teams.filter(
    (t) => (t.status ?? "").toLowerCase() === "available",
  );
  const candidateTeams = availableTeams.length > 0 ? availableTeams : teams;

  let selectedTeam: TeamRow | null = null;
  if (candidateTeams.length > 0) {
    const scored = candidateTeams.map((team) => {
      let score = 0;
      if ((team.status ?? "").toLowerCase() === "available") score += 10;

      const ownedTypes = teamEquipmentMap.get(team.id);
      if (ownedTypes?.has(chosenEquipment)) score += 8;

      const tName = (team.name ?? "").toLowerCase();
      if (chosenEquipment === "Fibre Rescue Boat" && (tName.includes("boat") || tName.includes("water"))) {
        score += 5;
      }
      if (chosenEquipment === "4WD Truck" && (tName.includes("land") || tName.includes("4wd") || tName.includes("truck") || tName.includes("rescue"))) {
        score += 4;
      }

      const teamZone = (team.zone_name ?? team.zone ?? "").toLowerCase();
      const caseZone = (input.zone ?? "").toLowerCase();
      if (caseZone && teamZone && teamZone.includes(caseZone)) score += 3;

      return { team, score };
    });

    scored.sort((a, b) => b.score - a.score);
    selectedTeam = scored[0].team;
  }

  // Rule 3: Build clear human-readable reason
  const reasons: string[] = [];

  if (effectiveDepth !== null) {
    if (needsBoatByDepth) {
      reasons.push(
        `Water depth is ${effectiveDepth.toFixed(1)}m (>= 0.8m), requiring watercraft access.`,
      );
    } else {
      reasons.push(
        `Water depth is ${effectiveDepth.toFixed(1)}m (< 0.8m), suitable for high-clearance ground vehicle access.`,
      );
    }
  } else {
    reasons.push(
      "Water depth is not yet measured; defaulting to versatile 4WD ground response.",
    );
  }

  if (switchedDueToStock) {
    reasons.push(
      `${preferredEquipment} is currently unavailable in inventory, so ${chosenEquipment} (${availableQty} available) is recommended instead.`,
    );
  } else if (equipmentAvailable) {
    reasons.push(
      `${chosenEquipment} is in stock (${availableQty} unit${availableQty === 1 ? "" : "s"} available).`,
    );
  } else {
    reasons.push(
      `No ${chosenEquipment} units are currently marked available in inventory—verify depot readiness before dispatch.`,
    );
  }

  if (headcount >= 5) {
    reasons.push(
      `High headcount (${headcount} people) may require multi-trip shuttle or extra life vests.`,
    );
  } else {
    reasons.push(`Sized for ${headcount} ${headcount === 1 ? "person" : "people"}.`);
  }

  if (vulnerable.length > 0) {
    reasons.push(`Priority care needed for: ${vulnerable.join(", ")}.`);
  }

  return {
    recommended_team_id: selectedTeam?.id ?? null,
    recommended_team_name: selectedTeam?.name ?? "Next Available Rescue Unit",
    recommended_team_zone:
      selectedTeam?.zone_name ?? selectedTeam?.zone ?? input.zone ?? "Assigned Zone",
    equipment_type: chosenEquipment,
    equipment_available: equipmentAvailable,
    available_quantity: availableQty,
    reason: reasons.join(" "),
    source: "rule_fallback",
    metrics: {
      effective_depth_m: effectiveDepth,
      headcount,
      boat_available_qty: boatQty,
      truck_available_qty: truckQty,
    },
  };
}

async function enhanceReasonWithAi(
  input: DispatchInput,
  baseline: DispatchSuggestion,
): Promise<DispatchSuggestion> {
  const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
  if (!geminiApiKey) return baseline;

  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 4500);

    const prompt = `You are a flood rescue dispatch advisor in Malaysia.
Given the incident data and deterministic equipment check below, write a concise 1-to-2 sentence operational dispatch reason explaining why "${baseline.recommended_team_name}" with "${baseline.equipment_type}" is recommended. Keep all facts accurate and do not invent equipment that isn't available.

Incident:
- Title: ${input.title ?? "Flood Rescue"}
- Priority: ${input.priority ?? "P2"}
- Headcount: ${baseline.metrics.headcount}
- Water depth (m): ${baseline.metrics.effective_depth_m ?? "unknown"}
- Vulnerable groups: ${(input.vulnerable_tags ?? []).join(", ") || "none"}
- Selected unit: ${baseline.recommended_team_name} (${baseline.recommended_team_zone})
- Selected equipment: ${baseline.equipment_type} (Available qty: ${baseline.available_quantity}, Boats ready: ${baseline.metrics.boat_available_qty}, 4WD Trucks ready: ${baseline.metrics.truck_available_qty})
- Rule baseline note: ${baseline.reason}

Return ONLY plain text (max 45 words).`;

    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${geminiApiKey}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        signal: controller.signal,
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }] }],
          generationConfig: { temperature: 0.2, maxOutputTokens: 120 },
        }),
      },
    );
    clearTimeout(timer);

    if (!res.ok) return baseline;
    const data = await res.json();
    const aiText = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
    if (!aiText || aiText.length < 10) return baseline;

    return {
      ...baseline,
      reason: aiText.replace(/\s+/g, " ").trim(),
      source: "ai",
    };
  } catch {
    return baseline;
  }
}

export async function handleRequest(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return new Response(
      JSON.stringify({ error: "method_not_allowed", message: "Use POST." }),
      {
        status: 405,
        headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
      },
    );
  }

  try {
    const body = (await request.json().catch(() => ({}))) as DispatchInput & {
      teams?: TeamRow[];
      equipment_items?: EquipmentItemRow[];
      skip_ai?: boolean;
    };

    let teams: TeamRow[] = Array.isArray(body.teams) ? body.teams : [];
    let equipmentItems: EquipmentItemRow[] = Array.isArray(body.equipment_items)
      ? body.equipment_items
      : [];

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceKey =
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? Deno.env.get("SUPABASE_ANON_KEY");

    if (supabaseUrl && serviceKey && (teams.length === 0 || equipmentItems.length === 0)) {
      const supabase = createClient(supabaseUrl, serviceKey);

      if (teams.length === 0) {
        const { data: teamRows } = await supabase
          .from("teams")
          .select("id, name, station_id, zone_name, status");
        if (Array.isArray(teamRows)) {
          teams = teamRows as TeamRow[];
        }
      }

      if (equipmentItems.length === 0) {
        const { data: eqRows } = await supabase
          .from("equipment_items")
          .select("id, station_id, zone, team_id, name, quantity, status");

        if (Array.isArray(eqRows) && eqRows.length > 0) {
          equipmentItems = eqRows as EquipmentItemRow[];
        } else {
          // Compatibility fallback for seed data in `public.equipment`
          const { data: legacyEq } = await supabase
            .from("equipment")
            .select("id, team_id, name, quantity, status");
          if (Array.isArray(legacyEq)) {
            equipmentItems = legacyEq as EquipmentItemRow[];
          }
        }
      }

      // If case_id was passed without inline metrics, hydrate from `cases`
      if (body.case_id && body.ai_depth_max === undefined && body.headcount === undefined) {
        const { data: caseRow } = await supabase
          .from("cases")
          .select("*")
          .eq("id", body.case_id)
          .maybeSingle();

        if (caseRow) {
          body.title = body.title ?? caseRow.title;
          body.priority = body.priority ?? caseRow.priority;
          body.headcount = caseRow.people_count ?? caseRow.headcount ?? 1;
          body.ai_depth_min = caseRow.ai_depth_min ?? null;
          body.ai_depth_max = caseRow.ai_depth_max ?? null;
          body.water_depth_category = caseRow.water_depth_category ?? null;
          body.vulnerable_tags = caseRow.victim_categories ?? [];
        }
      }
    }

    const baseline = computeRuleBasedSuggestion(body, teams, equipmentItems);
    const finalSuggestion = body.skip_ai
      ? baseline
      : await enhanceReasonWithAi(body, baseline);

    return new Response(JSON.stringify(finalSuggestion), {
      status: 200,
      headers: {
        ...corsHeaders,
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": "no-store",
      },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({
        error: "recommend_dispatch_failed",
        message: err instanceof Error ? err.message : String(err),
      }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
      },
    );
  }
}

if (import.meta.main) {
  Deno.serve(handleRequest);
}
