# Routing Service Decision (RQF-376)

## Context
ResQFlood needs turn-by-turn road routing, distance, and ETA from a first responder's location to either a **victim** or a **nearest PPS (relief centre)** while avoiding roads marked impassable during floods.

The public OSRM demo server (`https://router.project-osrm.org`) is rate-limited (~1 req/s), has no uptime SLA, and is explicitly **not for production**.

## Options Evaluated

| Option | Avoid Polygons / Areas | Cost / Licensing | Self-Hosting Effort | Offline / Fallback |
| :--- | :--- | :--- | :--- | :--- |
| **Public OSRM Demo** | No (requires via-waypoint workaround) | Free (demo only) | None | Poor (not reliable for production) |
| **Self-Hosted OSRM (Docker)** | No (via-waypoint workaround already implemented in `OsrmRouteService`) | Free (BSD-2-Clause, Malaysia OSM extract ~150 MB) | Low–Medium (single container) | Good |
| **OpenRouteService (ORS)** | Native `avoid_polygons` | Free tier / self-hostable | Medium | Good |
| **Google Directions API** | No native flood-polygon avoidance | Paid per request | None | External dependency |

## Decision
Use **Self-Hosted OSRM** as the production routing backend, configured via `--dart-define=OSRM_BASE_URL=https://<your-osrm-host>`, with the existing `OsrmRouteService` client.

- **Why:** Zero per-request API cost, full control over uptime and rate limits during major flood events, lightweight Malaysia OSM extract, and zero code churn because `OsrmRouteService` already implements:
    - `AvoidArea` checks against verified `BlockedRoad` coordinates
    - Alternative route querying and forced detour via-waypoints
    - Automatic fallback to the normal route (when avoidance fails) and straight-line ETA estimation (when offline)
- **Development/Demo:** Local testing continues to fall back to `https://router.project-osrm.org` only when `OSRM_BASE_URL` is not provided, and `SuggestedRoutePanel` displays a clear *"not for production"* warning whenever `isDemoServer` is true.