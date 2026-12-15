import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const DUPLICATE_RADIUS_M = 75;
const DUPLICATE_WINDOW_MS = 3 * 60 * 60 * 1000;
const MODELS = ["gemini-3.8-flash", "gemini-3.5-flash-lite"];

// An overloaded model can hang. Give each model this long, then try the
// next one and finally the rule-based reason.
const MODEL_TIMEOUT_MS = 10000;

export interface DispatchCaseInput {
  id: string;
  case_ref?: string;
  title?: string;
  description?: string;
  priority?: string | null; // critical | high | normal | P1..P4
  water_depth_m?: number | null;
  latitude?: number | null;
  longitude?: number | null;
  people_count?: number;
  victim_categories?: string[];
  created_at: string;
  station_id?: string | null;
  zone?: string | null;
}

export interface DispatchTeamInput {
  id: string;
  name: string;
  station_id?: string | null;
  zone?: string | null;
  status?: string;
  latitude?: number | null;
  longitude?: number | null;
  active_cases?: number;
}

export interface TeamRecommendationScore {
  team_id: string;
  team_name: string;
  score: number;
  distance_km: number | null;
  active_cases: number;
  breakdown: {
    criticality_points: number;
    depth_points: number;
    distance_points: number;
    duplicate_points: number;
    workload_penalty: number;
  };
}

export interface DispatchRecommendationResult {
  case_id: string;
  recommended_team_id: string;
  recommended_team_name: string;
  score: number;
  reason: string;
  source: "ai" | "rule_fallback";
  duplicate_cluster_ids: string[];
  duplicate_count: number;
  ranked_teams: TeamRecommendationScore[];
  // RQF-372
  equipment_type: EquipmentType;
  equipment_checked: boolean;
  equipment_available: boolean;
  equipment_quantity: number;
  equipment_team_id: string | null;
  equipment_reason: string;
}

// RQF-372: equipment type suggestion.
export type EquipmentType = "Fibre Rescue Boat" | "4WD Truck";

export const BOAT_TYPE: EquipmentType = "Fibre Rescue Boat";
export const TRUCK_TYPE: EquipmentType = "4WD Truck";

// Water this deep or deeper needs a boat. From 0.5 m a boat is also used when
// the group is large, because many people wading is unsafe.
export const BOAT_DEPTH_M = 0.8;
export const BOAT_DEPTH_WITH_CROWD_M = 0.5;
export const CROWD_HEADCOUNT = 5;

// Rows of the `equipment` table (RQF-380).
export interface EquipmentInput {
  team_id?: string | null;
  name?: string | null;
  category?: string | null;
  quantity?: number | null;
  is_available?: boolean | null;
}

export interface EquipmentSuggestion {
  equipment_type: EquipmentType;
  equipment_checked: boolean;
  equipment_available: boolean;
  equipment_quantity: number;
  equipment_team_id: string | null;
  equipment_reason: string;
}

export function classifyEquipment(item: EquipmentInput): EquipmentType | null {
  const category = (item.category ?? "").toLowerCase().trim();
  if (category === "boat") return BOAT_TYPE;
  if (category === "4wd_truck") return TRUCK_TYPE;
  const name = (item.name ?? "").toLowerCase();
  if (name.includes("boat")) return BOAT_TYPE;
  if (name.includes("4wd") || name.includes("4x4") || name.includes("truck")) {
    return TRUCK_TYPE;
  }
  return null;
}

function isReadyEquipment(item: EquipmentInput): boolean {
  return item.is_available !== false && (item.quantity ?? 0) > 0;
}

export function suggestEquipment(
  targetCase: DispatchCaseInput,
  rankedTeams: TeamRecommendationScore[],
  equipment: EquipmentInput[],
): EquipmentSuggestion {
  const headcount = Math.max(1, Math.round(targetCase.people_count ?? 1));
  const depth = targetCase.water_depth_m ?? null;

  const needsBoat = depth != null &&
    (depth >= BOAT_DEPTH_M ||
      (depth >= BOAT_DEPTH_WITH_CROWD_M && headcount >= CROWD_HEADCOUNT));
  const preferred: EquipmentType = needsBoat ? BOAT_TYPE : TRUCK_TYPE;

  let depthReason: string;
  if (depth == null) {
    depthReason = "Water depth is unknown, so a 4WD Truck is the default.";
  } else if (depth >= BOAT_DEPTH_M) {
    depthReason =
      `Water depth ${depth.toFixed(1)}m is 0.8m or more, so a boat is needed.`;
  } else if (needsBoat) {
    depthReason =
      `Water depth ${depth.toFixed(1)}m with ${headcount} people, so a boat is safer.`;
  } else {
    depthReason =
      `Water depth ${depth.toFixed(1)}m is under 0.8m, so a 4WD Truck can reach.`;
  }
  const crowdReason = headcount >= CROWD_HEADCOUNT
    ? ` ${headcount} people may need extra trips.`
    : "";

  if (equipment.length === 0) {
    return {
      equipment_type: preferred,
      equipment_checked: false,
      equipment_available: false,
      equipment_quantity: 0,
      equipment_team_id: null,
      equipment_reason: `${depthReason}${crowdReason} Stock was not checked.`,
    };
  }

  // Only gear that belongs to a team that can be assigned counts.
  const candidateIds = new Set(rankedTeams.map((t) => t.team_id));
  const stock = new Map<EquipmentType, { qty: number; teams: Set<string> }>([
    [BOAT_TYPE, { qty: 0, teams: new Set<string>() }],
    [TRUCK_TYPE, { qty: 0, teams: new Set<string>() }],
  ]);
  for (const item of equipment) {
    if (!item.team_id || !candidateIds.has(item.team_id)) continue;
    if (!isReadyEquipment(item)) continue;
    const type = classifyEquipment(item);
    if (!type) continue;
    const entry = stock.get(type)!;
    entry.qty += item.quantity ?? 0;
    entry.teams.add(item.team_id);
  }

  let chosen = preferred;
  let switched = false;
  if (stock.get(preferred)!.qty <= 0) {
    const alternative = preferred === BOAT_TYPE ? TRUCK_TYPE : BOAT_TYPE;
    if (stock.get(alternative)!.qty > 0) {
      chosen = alternative;
      switched = true;
    }
  }

  const qty = stock.get(chosen)!.qty;
  const owners = stock.get(chosen)!.teams;
  const ownerTeam = rankedTeams.find((t) => owners.has(t.team_id)) ?? null;

  let stockReason: string;
  if (switched) {
    stockReason =
      `${preferred} is not available, so ${chosen} is suggested (${qty} available).`;
  } else if (qty > 0) {
    stockReason = `${qty} ${chosen} available.`;
  } else {
    stockReason = `No ${chosen} is ready. Confirm stock before dispatch.`;
  }

  return {
    equipment_type: chosen,
    equipment_checked: true,
    equipment_available: qty > 0,
    equipment_quantity: qty,
    equipment_team_id: ownerTeam?.team_id ?? null,
    equipment_reason: `${depthReason} ${stockReason}${crowdReason}`,
  };
}

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

export function haversineMeters(
  lat1: number,
  lon1: number,
  lat2: number,
  lon2: number,
): number {
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const R = 6371000;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export function findDuplicateCluster(
  target: DispatchCaseInput,
  allCases: DispatchCaseInput[],
): string[] {
  if (target.latitude == null || target.longitude == null) {
    return [];
  }
  const targetTime = new Date(target.created_at).getTime();
  if (Number.isNaN(targetTime)) return [];

  const clusterIds: string[] = [];
  for (const other of allCases) {
    if (other.id === target.id) continue;
    if (other.latitude == null || other.longitude == null) continue;

    const otherTime = new Date(other.created_at).getTime();
    if (Number.isNaN(otherTime)) continue;

    const timeDiff = Math.abs(targetTime - otherTime);
    if (timeDiff > DUPLICATE_WINDOW_MS) continue;

    const distM = haversineMeters(
      target.latitude,
      target.longitude,
      other.latitude,
      other.longitude,
    );
    if (distM <= DUPLICATE_RADIUS_M) {
      clusterIds.push(other.id);
    }
  }
  return clusterIds;
}

function criticalityScore(priority?: string | null): number {
  const p = (priority ?? "normal").toLowerCase().trim();
  if (p === "critical" || p === "p1") return 40;
  if (p === "high" || p === "p2") return 28;
  if (p === "p3") return 18;
  return 12;
}

function waterDepthScore(depthM?: number | null): number {
  if (depthM == null || depthM <= 0) return 5;
  if (depthM >= 1.5) return 25;
  if (depthM >= 0.8) return 18;
  if (depthM >= 0.3) return 12;
  return 6;
}

export function scoreTeamsForCase(
  targetCase: DispatchCaseInput,
  teams: DispatchTeamInput[],
  allCases: DispatchCaseInput[],
): {
  duplicateClusterIds: string[];
  rankedTeams: TeamRecommendationScore[];
} {
  const duplicateClusterIds = findDuplicateCluster(targetCase, allCases);
  const critPts = criticalityScore(targetCase.priority);
  const depthPts = waterDepthScore(targetCase.water_depth_m);
  const dupPts = Math.min(duplicateClusterIds.length * 8, 24);

  const rankedTeams: TeamRecommendationScore[] = teams.map((team) => {
    let distanceKm: number | null = null;
    let distPts = 10;

    if (
      targetCase.latitude != null &&
      targetCase.longitude != null &&
      team.latitude != null &&
      team.longitude != null
    ) {
      const distM = haversineMeters(
        targetCase.latitude,
        targetCase.longitude,
        team.latitude,
        team.longitude,
      );
      distanceKm = Math.round((distM / 1000) * 10) / 10;
      if (distanceKm <= 2) distPts = 25;
      else if (distanceKm <= 5) distPts = 20;
      else if (distanceKm <= 10) distPts = 14;
      else if (distanceKm <= 20) distPts = 8;
      else distPts = 3;
    } else if (
      targetCase.station_id &&
      team.station_id &&
      targetCase.station_id === team.station_id
    ) {
      distPts = 18;
    }

    const activeCases = Math.max(0, team.active_cases ?? 0);
    const workloadPenalty = Math.min(activeCases * 12, 36);

    const rawScore = critPts + depthPts + distPts + dupPts - workloadPenalty;
    const score = Math.max(0, Math.min(100, Math.round(rawScore)));

    return {
      team_id: team.id,
      team_name: team.name,
      score,
      distance_km: distanceKm,
      active_cases: activeCases,
      breakdown: {
        criticality_points: critPts,
        depth_points: depthPts,
        distance_points: distPts,
        duplicate_points: dupPts,
        workload_penalty: workloadPenalty,
      },
    };
  });

  rankedTeams.sort((a, b) => {
    if (b.score !== a.score) return b.score - a.score;
    const distA = a.distance_km ?? 9999;
    const distB = b.distance_km ?? 9999;
    if (distA !== distB) return distA - distB;
    return a.active_cases - b.active_cases;
  });

  return { duplicateClusterIds, rankedTeams };
}

export function buildRuleBasedReason(
  targetCase: DispatchCaseInput,
  topTeam: TeamRecommendationScore,
  duplicateCount: number,
): string {
  const parts: string[] = [];
  const priorityLabel = (targetCase.priority ?? "normal").toUpperCase();
  parts.push(`${priorityLabel} priority`);

  if (targetCase.water_depth_m != null && targetCase.water_depth_m > 0) {
    parts.push(`${targetCase.water_depth_m.toFixed(1)}m water depth`);
  }

  if (topTeam.distance_km != null) {
    parts.push(`${topTeam.team_name} is ${topTeam.distance_km.toFixed(1)} km away`);
  } else {
    parts.push(`${topTeam.team_name} covers this station`);
  }

  if (duplicateCount > 0) {
    parts.push(
      `${duplicateCount} nearby duplicate report${duplicateCount > 1 ? "s" : ""} within 75m/3h`,
    );
  }

  parts.push(
    topTeam.active_cases === 0
      ? "team is currently free"
      : `${topTeam.active_cases} active mission${topTeam.active_cases > 1 ? "s" : ""}`,
  );

  return `Recommended ${topTeam.team_name}: ${parts.join(", ")}.`;
}

async function generateAiReason(
  targetCase: DispatchCaseInput,
  topTeam: TeamRecommendationScore,
  duplicateCount: number,
  fallbackReason: string,
  equipment?: EquipmentSuggestion,
): Promise<{ reason: string; source: "ai" | "rule_fallback" }> {
  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) {
    return { reason: fallbackReason, source: "rule_fallback" };
  }

  const prompt = `You are an emergency flood dispatch coordinator for ResQFlood in Malaysia.
Write ONE concise, factual 1-sentence justification (max 40 words) explaining why ${topTeam.team_name} is recommended for this rescue case${equipment ? ` and why ${equipment.equipment_type} is the suggested equipment` : ""}.
Do not invent facts; use only the metrics below:
- Case Priority: ${targetCase.priority ?? "normal"}
- Water Depth: ${targetCase.water_depth_m != null ? `${targetCase.water_depth_m}m` : "unknown"}
- People Count: ${targetCase.people_count ?? 1}
- Distance to Team: ${topTeam.distance_km != null ? `${topTeam.distance_km} km` : "same station"}
- Team Active Missions: ${topTeam.active_cases}
- Duplicate Reports (within 75m & 3h): ${duplicateCount}
${equipment ? `- Suggested Equipment: ${equipment.equipment_type} (${equipment.equipment_checked ? `${equipment.equipment_quantity} available` : "stock not checked"})\n` : ""}- Rule Summary: ${fallbackReason}`;

  for (const model of MODELS) {
    try {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            contents: [{ parts: [{ text: prompt }] }],
            generationConfig: { temperature: 0.2, maxOutputTokens: 110 },
          }),
          signal: AbortSignal.timeout(MODEL_TIMEOUT_MS),
        },
      );
      if (!res.ok) continue;
      const data = await res.json();
      const text = data?.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
      if (text && text.length > 0) {
        return { reason: text.replace(/\s+/g, " "), source: "ai" };
      }
    } catch {
      // Try next model or fall back to rule-based reason
    }
  }

  return { reason: fallbackReason, source: "rule_fallback" };
}

export async function recommendForPayload(
  targetCase: DispatchCaseInput,
  teams: DispatchTeamInput[],
  allCases: DispatchCaseInput[],
  equipment: EquipmentInput[] = [],
): Promise<DispatchRecommendationResult> {
  if (teams.length === 0) {
    throw new Error("No available teams to recommend.");
  }

  const { duplicateClusterIds, rankedTeams } = scoreTeamsForCase(
    targetCase,
    teams,
    allCases,
  );

  // RQF-372: pick the equipment first, then prefer the best-ranked team that
  // actually owns it. When no team owns it, the top-ranked team stays.
  const equipmentSuggestion = suggestEquipment(
    targetCase,
    rankedTeams,
    equipment,
  );
  const topTeam = rankedTeams.find(
    (t) => t.team_id === equipmentSuggestion.equipment_team_id,
  ) ?? rankedTeams[0];

  const ruleReason = buildRuleBasedReason(
    targetCase,
    topTeam,
    duplicateClusterIds.length,
  );
  const fallbackReason =
    `${ruleReason} ${equipmentSuggestion.equipment_reason}`;
  const { reason, source } = await generateAiReason(
    targetCase,
    topTeam,
    duplicateClusterIds.length,
    fallbackReason,
    equipmentSuggestion,
  );

  return {
    case_id: targetCase.id,
    recommended_team_id: topTeam.team_id,
    recommended_team_name: topTeam.team_name,
    score: topTeam.score,
    reason,
    source,
    duplicate_cluster_ids: duplicateClusterIds,
    duplicate_count: duplicateClusterIds.length,
    ranked_teams: rankedTeams,
    ...equipmentSuggestion,
  };
}

export async function handleRequest(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  try {
    const body = await request.json();

    // Direct payload mode (used by unit/integration callers with pre-fetched state)
    if (body?.target_case && Array.isArray(body?.teams)) {
      const result = await recommendForPayload(
        body.target_case as DispatchCaseInput,
        body.teams as DispatchTeamInput[],
        Array.isArray(body.all_cases)
          ? (body.all_cases as DispatchCaseInput[])
          : [body.target_case as DispatchCaseInput],
        Array.isArray(body.equipment)
          ? (body.equipment as EquipmentInput[])
          : [],
      );
      return jsonResponse(result as unknown as Record<string, unknown>, 200);
    }

    // Database-backed mode using caller's JWT
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const authHeader = request.headers.get("Authorization");

    if (!supabaseUrl || !supabaseAnonKey || !authHeader) {
      return jsonResponse({ error: "unauthorized" }, 401);
    }

    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const {
      data: { user },
      error: authError,
    } = await supabase.auth.getUser();
    if (authError || !user) {
      return jsonResponse({ error: "unauthorized" }, 401);
    }

    const { data: profile } = await supabase
      .from("profiles")
      .select("role")
      .eq("id", user.id)
      .maybeSingle();

    if (profile?.role !== "dispatcher" && profile?.role !== "team_lead") {
      return jsonResponse({ error: "forbidden_dispatcher_required" }, 403);
    }

    const { data: openRequests, error: reqErr } = await supabase
      .from("requests")
      .select(
        "id, description, priority, water_depth_max_m, latitude, longitude, people_count, victim_categories, created_at, station_id, status, assigned_team_id",
      )
      .in("status", ["pending", "acknowledged"])
      .is("assigned_team_id", null)
      .order("created_at", { ascending: true })
      .limit(50);

    if (reqErr) {
      return jsonResponse({ error: reqErr.message }, 500);
    }

    if (!openRequests || openRequests.length === 0) {
      return jsonResponse({ recommendation: null, message: "No unassigned requests." }, 200);
    }

    const mappedCases: DispatchCaseInput[] = openRequests.map((r) => ({
      id: r.id,
      description: r.description,
      priority: r.priority,
      water_depth_m: r.water_depth_max_m,
      latitude: r.latitude,
      longitude: r.longitude,
      people_count: r.people_count,
      victim_categories: r.victim_categories,
      created_at: r.created_at,
      station_id: r.station_id,
      zone: r.zone,
    }));

    const requestedId = typeof body?.case_id === "string" ? body.case_id : null;
    const targetCase =
      (requestedId
        ? mappedCases.find((c) => c.id === requestedId)
        : undefined) ?? mappedCases[0];

    // RQF-360: only teams with at least one On Duty member can be recommended.
    const { data: dutyTeams, error: dutyErr } = await supabase.rpc(
      "get_available_duty_teams",
    );

    if (dutyErr) {
      return jsonResponse({ error: dutyErr.message }, 500);
    }

    const dutyTeamIds = ((dutyTeams ?? []) as { id: string }[]).map((t) => t.id);

    let availableTeams: {
      id: string;
      name: string;
      station_id: string | null;
      zone_name: string | null;
      status: string;
    }[] = [];

    if (dutyTeamIds.length > 0) {
      const { data: teamRows, error: teamErr } = await supabase
        .from("teams")
        .select("id, name, station_id, zone_name, status")
        .in("id", dutyTeamIds)
        .eq("status", "available");

      if (teamErr) {
        return jsonResponse({ error: teamErr.message }, 500);
      }

      availableTeams = teamRows ?? [];
    }

    const { data: locations } = await supabase
      .from("team_locations")
      .select("team_id, latitude, longitude, updated_at")
      .order("updated_at", { ascending: false });

    const latestLocByTeam = new Map<string, { lat: number; lon: number }>();
    for (const loc of locations ?? []) {
      if (!latestLocByTeam.has(loc.team_id) && loc.latitude != null && loc.longitude != null) {
        latestLocByTeam.set(loc.team_id, { lat: loc.latitude, lon: loc.longitude });
      }
    }

    const { data: activeAssignments } = await supabase
      .from("requests")
      .select("assigned_team_id")
      .in("status", ["assigned", "on_the_way", "on_scene", "transporting"])
      .not("assigned_team_id", "is", null);

    const workloadByTeam = new Map<string, number>();
    for (const row of activeAssignments ?? []) {
      const tid = row.assigned_team_id as string;
      workloadByTeam.set(tid, (workloadByTeam.get(tid) ?? 0) + 1);
    }

    const teamInputs: DispatchTeamInput[] = availableTeams.map((t) => {
      const loc = latestLocByTeam.get(t.id);
      return {
        id: t.id,
        name: t.name,
        station_id: t.station_id,
        zone: t.zone_name,
        status: t.status,
        latitude: loc?.lat ?? null,
        longitude: loc?.lon ?? null,
        active_cases: workloadByTeam.get(t.id) ?? 0,
      };
    });

    // RQF-372: read the unit inventory (RQF-380 `equipment` table).
    const { data: equipmentRows } = await supabase
      .from("equipment")
      .select("team_id, name, category, quantity, is_available");

    const result = await recommendForPayload(
      targetCase,
      teamInputs,
      mappedCases,
      (equipmentRows ?? []) as EquipmentInput[],
    );
    return jsonResponse(result as unknown as Record<string, unknown>, 200);
  } catch (err) {
    return jsonResponse(
      {
        error: "recommend_dispatch_failed",
        message: err instanceof Error ? err.message : String(err),
      },
      500,
    );
  }
}

// Start the server when run directly, and also on the Supabase platform
// (SUPABASE_URL is always set there). Unit tests import this file without
// either, so they do not start a server.
if (import.meta.main || Deno.env.get("SUPABASE_URL")) {
  Deno.serve(handleRequest);
}
 