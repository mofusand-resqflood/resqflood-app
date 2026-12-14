import {
  findDuplicateCluster,
  handleRequest,
  scoreTeamsForCase,
} from "./index.ts";

Deno.test("findDuplicateCluster matches cases within 75m and 3 hours", () => {
  const baseTime = "2026-12-14T08:00:00.000Z";
  const target = {
    id: "case-1",
    latitude: 1.4927,
    longitude: 103.7414,
    created_at: baseTime,
  };
  const all = [
    target,
    // ~40m away, 1 hour later -> DUPLICATE
    {
      id: "case-dup",
      latitude: 1.49305,
      longitude: 103.7414,
      created_at: "2026-12-14T09:00:00.000Z",
    },
    // ~40m away, 4 hours later -> OUTSIDE 3h window
    {
      id: "case-old",
      latitude: 1.49305,
      longitude: 103.7414,
      created_at: "2026-12-14T12:05:00.000Z",
    },
    // ~500m away, 30 min later -> OUTSIDE 75m radius
    {
      id: "case-far",
      latitude: 1.4972,
      longitude: 103.7414,
      created_at: "2026-12-14T08:30:00.000Z",
    },
  ];

  const cluster = findDuplicateCluster(target, all);
  if (cluster.length !== 1 || cluster[0] !== "case-dup") {
    throw new Error(`Expected ['case-dup'], got ${JSON.stringify(cluster)}`);
  }
});

Deno.test("handleRequest scores teams and falls back to rules when GEMINI_API_KEY is unset", async () => {
  const req = new Request("https://example.invalid/recommend_dispatch", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      target_case: {
        id: "c-101",
        priority: "critical",
        water_depth_m: 1.6,
        latitude: 1.4927,
        longitude: 103.7414,
        created_at: "2026-12-14T08:00:00.000Z",
      },
      teams: [
        {
          id: "t-far",
          name: "Bravo Boat Unit",
          latitude: 1.56,
          longitude: 103.8,
          active_cases: 1,
        },
        {
          id: "t-near",
          name: "Alpha Swift Rescue",
          latitude: 1.495,
          longitude: 103.742,
          active_cases: 0,
        },
      ],
      all_cases: [],
    }),
  });

  const res = await handleRequest(req);
  if (res.status !== 200) {
    throw new Error(`Expected 200, got ${res.status}`);
  }
  const data = await res.json();
  if (data.recommended_team_id !== "t-near") {
    throw new Error(`Expected t-near, got ${data.recommended_team_id}`);
  }
  if (data.source !== "rule_fallback") {
    throw new Error(`Expected rule_fallback, got ${data.source}`);
  }
});
