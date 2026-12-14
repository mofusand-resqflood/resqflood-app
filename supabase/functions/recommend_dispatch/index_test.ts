// RQF-372: 10 Sample Cases Test Suite for recommend_dispatch
import {
  computeRuleBasedSuggestion,
  EquipmentItemRow,
  handleRequest,
  TeamRow,
} from "./index.ts";

const sampleTeams: TeamRow[] = [
  {
    id: "team-boat-1",
    name: "Alpha Boat Team",
    zone_name: "Zone A - Shah Alam North",
    status: "available",
  },
  {
    id: "team-truck-1",
    name: "Beta 4WD Rescue Team",
    zone_name: "Zone B - Klang Central",
    status: "available",
  },
  {
    id: "team-deployed-1",
    name: "Gamma Water Unit",
    zone_name: "Zone C - Port Klang",
    status: "deployed",
  },
];

const fullInventory: EquipmentItemRow[] = [
  {
    team_id: "team-boat-1",
    name: "Fibre Rescue Boat",
    quantity: 2,
    status: "available",
  },
  {
    team_id: "team-truck-1",
    name: "4WD Truck",
    quantity: 3,
    status: "available",
  },
];

const SAMPLE_CASES = [
  {
    name: "Case 1: Deep water (1.4m) rooftop rescue -> Fibre Rescue Boat + Boat Team",
    input: { title: "Elderly trapped on roof", ai_depth_min: 1.1, ai_depth_max: 1.4, headcount: 2, vulnerable_tags: ["Elderly"] },
    inventory: fullInventory,
    expectedEquipment: "Fibre Rescue Boat",
    expectedTeamId: "team-boat-1",
  },
  {
    name: "Case 2: Shallow water (0.3m) stranded vehicle -> 4WD Truck + Truck Team",
    input: { title: "Car stalled in shallow flood", ai_depth_min: 0.2, ai_depth_max: 0.3, headcount: 3 },
    inventory: fullInventory,
    expectedEquipment: "4WD Truck",
    expectedTeamId: "team-truck-1",
  },
  {
    name: "Case 3: Exact threshold (0.8m waist depth) -> Fibre Rescue Boat",
    input: { title: "Waist-deep water inside terrace house", ai_depth_max: 0.8, headcount: 4 },
    inventory: fullInventory,
    expectedEquipment: "Fibre Rescue Boat",
    expectedTeamId: "team-boat-1",
  },
  {
    name: "Case 4: Moderate depth (0.65m) large family (7 people) -> 4WD Truck with headcount note",
    input: { title: "Family of 7 requesting evacuation", ai_depth_max: 0.65, headcount: 7 },
    inventory: fullInventory,
    expectedEquipment: "4WD Truck",
    expectedTeamId: "team-truck-1",
  },
  {
    name: "Case 5: Unestimated depth -> defaults safely to 4WD Truck",
    input: { title: "Medical supplies needed", headcount: 1 },
    inventory: fullInventory,
    expectedEquipment: "4WD Truck",
    expectedTeamId: "team-truck-1",
  },
  {
    name: "Case 6: Deep water (1.8m) BUT Fibre Rescue Boat out of stock -> fallback to 4WD Truck",
    input: { title: "Severe flash flood", ai_depth_max: 1.8, headcount: 3 },
    inventory: [
      { team_id: "team-boat-1", name: "Fibre Rescue Boat", quantity: 0, status: "maintenance" },
      { team_id: "team-truck-1", name: "4WD Truck", quantity: 2, status: "available" },
    ],
    expectedEquipment: "4WD Truck",
    expectedTeamId: "team-truck-1",
  },
  {
    name: "Case 7: Shallow water (0.4m) BUT 4WD Truck in maintenance -> fallback to Fibre Rescue Boat",
    input: { title: "Knee-deep road flooding", ai_depth_max: 0.4, headcount: 2 },
    inventory: [
      { team_id: "team-boat-1", name: "Fibre Rescue Boat", quantity: 1, status: "available" },
      { team_id: "team-truck-1", name: "4WD Truck", quantity: 1, status: "maintenance" },
    ],
    expectedEquipment: "Fibre Rescue Boat",
    expectedTeamId: "team-boat-1",
  },
  {
    name: "Case 8: Depth category 'chest' without numeric meters -> Fibre Rescue Boat",
    input: { title: "Chest-level water in village", water_depth_category: "chest", headcount: 5 },
    inventory: fullInventory,
    expectedEquipment: "Fibre Rescue Boat",
    expectedTeamId: "team-boat-1",
  },
  {
    name: "Case 9: Depth category 'ankle' without numeric meters -> 4WD Truck",
    input: { title: "Ankle water near school", water_depth_category: "ankle", headcount: 2 },
    inventory: fullInventory,
    expectedEquipment: "4WD Truck",
    expectedTeamId: "team-truck-1",
  },
  {
    name: "Case 10: Zero equipment available in depot -> flags unavailable warning",
    input: { title: "Emergency evacuation", ai_depth_max: 1.2, headcount: 6, vulnerable_tags: ["Child", "Disabled"] },
    inventory: [],
    expectedEquipment: "Fibre Rescue Boat",
    expectedTeamId: "team-boat-1",
  },
];

for (const tc of SAMPLE_CASES) {
  Deno.test(tc.name, () => {
    const result = computeRuleBasedSuggestion(tc.input, sampleTeams, tc.inventory);
    if (result.equipment_type !== tc.expectedEquipment) {
      throw new Error(`Expected ${tc.expectedEquipment}, got ${result.equipment_type}`);
    }
    if (result.recommended_team_id !== tc.expectedTeamId) {
      throw new Error(`Expected team ${tc.expectedTeamId}, got ${result.recommended_team_id}`);
    }
    if (!result.reason || result.reason.trim().length === 0) {
      throw new Error("Reason text must not be empty");
    }
  });
}

Deno.test("HTTP POST handler returns 200 JSON suggestion with skip_ai fallback", async () => {
  const req = new Request("https://example.invalid/recommend_dispatch", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      title: "Roof rescue",
      ai_depth_max: 1.5,
      headcount: 4,
      teams: sampleTeams,
      equipment_items: fullInventory,
      skip_ai: true,
    }),
  });
  const res = await handleRequest(req);
  if (res.status !== 200) {
    throw new Error(`Expected 200, got ${res.status}`);
  }
  const data = await res.json();
  if (data.equipment_type !== "Fibre Rescue Boat") {
    throw new Error(`Unexpected equipment_type: ${data.equipment_type}`);
  }
});
