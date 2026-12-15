// RQF-372: equipment type suggestion, 10 sample cases.
import {
  classifyEquipment,
  recommendForPayload,
  suggestEquipment,
  type EquipmentInput,
  type TeamRecommendationScore,
} from "./index.ts";

function team(id: string, score: number): TeamRecommendationScore {
  return {
    team_id: id,
    team_name: id,
    score,
    distance_km: null,
    active_cases: 0,
    breakdown: {
      criticality_points: 0,
      depth_points: 0,
      distance_points: 0,
      duplicate_points: 0,
      workload_penalty: 0,
    },
  };
}

// t-boat ranks first, t-land second.
const ranked = [team("t-boat", 80), team("t-land", 70)];

const fullStock: EquipmentInput[] = [
  { team_id: "t-boat", name: "Rescue Boat", category: "boat", quantity: 1, is_available: true },
  { team_id: "t-boat", name: "Life Vests", category: "life_jackets", quantity: 10, is_available: true },
  { team_id: "t-land", name: "4x4 Truck", category: "4wd_truck", quantity: 1, is_available: true },
];

function assertEq(actual: unknown, expected: unknown, label: string) {
  if (actual !== expected) {
    throw new Error(`${label}: expected ${expected}, got ${actual}`);
  }
}

function assertIncludes(text: string, part: string, label: string) {
  if (!text.includes(part)) {
    throw new Error(`${label}: "${text}" does not include "${part}"`);
  }
}

const caseWith = (depth: number | null, people: number) => ({
  id: "c1",
  water_depth_m: depth,
  people_count: people,
  created_at: "2026-12-14T08:00:00.000Z",
});

interface Sample {
  name: string;
  depth: number | null;
  people: number;
  stock: EquipmentInput[];
  type: string;
  checked: boolean;
  available: boolean;
  teamId: string | null;
  reasonHas?: string;
}

const boatOff = fullStock.map((e) =>
  e.category === "boat" ? { ...e, is_available: false } : e
);
const truckEmpty = fullStock.map((e) =>
  e.category === "4wd_truck" ? { ...e, quantity: 0 } : e
);
const noneReady = fullStock.map((e) => ({ ...e, quantity: 0 }));

const samples: Sample[] = [
  { name: "1 deep water", depth: 1.2, people: 2, stock: fullStock, type: "Fibre Rescue Boat", checked: true, available: true, teamId: "t-boat" },
  { name: "2 exactly 0.8m", depth: 0.8, people: 1, stock: fullStock, type: "Fibre Rescue Boat", checked: true, available: true, teamId: "t-boat" },
  { name: "3 just under 0.8m", depth: 0.79, people: 1, stock: fullStock, type: "4WD Truck", checked: true, available: true, teamId: "t-land" },
  { name: "4 crowd at 0.6m", depth: 0.6, people: 6, stock: fullStock, type: "Fibre Rescue Boat", checked: true, available: true, teamId: "t-boat", reasonHas: "boat is safer" },
  { name: "5 small group at 0.6m", depth: 0.6, people: 4, stock: fullStock, type: "4WD Truck", checked: true, available: true, teamId: "t-land" },
  { name: "6 depth unknown", depth: null, people: 1, stock: fullStock, type: "4WD Truck", checked: true, available: true, teamId: "t-land", reasonHas: "unknown" },
  { name: "7 boat unavailable", depth: 1.5, people: 2, stock: boatOff, type: "4WD Truck", checked: true, available: true, teamId: "t-land", reasonHas: "not available" },
  { name: "8 truck out of stock", depth: 0.3, people: 1, stock: truckEmpty, type: "Fibre Rescue Boat", checked: true, available: true, teamId: "t-boat", reasonHas: "not available" },
  { name: "9 nothing ready", depth: 1.0, people: 3, stock: noneReady, type: "Fibre Rescue Boat", checked: true, available: false, teamId: null, reasonHas: "Confirm stock" },
  { name: "10 no inventory rows", depth: 1.0, people: 3, stock: [], type: "Fibre Rescue Boat", checked: false, available: false, teamId: null, reasonHas: "not checked" },
];

for (const s of samples) {
  Deno.test(`suggestEquipment sample ${s.name}`, () => {
    const result = suggestEquipment(caseWith(s.depth, s.people), ranked, s.stock);
    assertEq(result.equipment_type, s.type, "type");
    assertEq(result.equipment_checked, s.checked, "checked");
    assertEq(result.equipment_available, s.available, "available");
    assertEq(result.equipment_team_id, s.teamId, "team");
    if (s.reasonHas) assertIncludes(result.equipment_reason, s.reasonHas, "reason");
  });
}

Deno.test("classifyEquipment reads category first, then the name", () => {
  assertEq(classifyEquipment({ category: "boat" }), "Fibre Rescue Boat", "boat");
  assertEq(classifyEquipment({ category: "4wd_truck" }), "4WD Truck", "truck");
  assertEq(classifyEquipment({ category: "general", name: "Spare Boat" }), "Fibre Rescue Boat", "name boat");
  assertEq(classifyEquipment({ category: "life_jackets", name: "Life Vests" }), null, "other");
});

Deno.test("gear of a team that cannot be assigned is ignored", () => {
  const result = suggestEquipment(
    caseWith(1.2, 1),
    [team("t-land", 70)],
    fullStock,
  );
  // The boat belongs to a team that cannot be assigned, so it does not count.
  assertEq(result.equipment_type, "4WD Truck", "type");
  assertEq(result.equipment_team_id, "t-land", "team");
  assertIncludes(result.equipment_reason, "not available", "reason");
});

Deno.test("recommendForPayload prefers the team that owns the equipment", async () => {
  const result = await recommendForPayload(
    { ...caseWith(1.2, 2), priority: "P1" },
    [
      { id: "t-land", name: "Beta Land Team", active_cases: 0 },
      { id: "t-boat", name: "Alpha Boat Team", active_cases: 0 },
    ],
    [caseWith(1.2, 2)],
    fullStock,
  );
  assertEq(result.equipment_type, "Fibre Rescue Boat", "type");
  assertEq(result.recommended_team_id, "t-boat", "team");
  assertIncludes(result.reason, "Fibre Rescue Boat", "reason mentions the boat");
});
 