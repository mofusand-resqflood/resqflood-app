// ResQFlood | Cross-role | Official JKR flood closures (RQF-341)
//
// An admin sends a flood-closure list (JSON or CSV) that already uses the
// field names below. It is not a live link to bencana.jkr.gov.my.
//
// Every row is checked here. Good rows are saved with the database function
// import_jkr_flood_roads, which also checks that the caller is an active
// admin. The login of the admin is used, so no service role key is needed.
//
// Only the fields in this file are read. Other columns are dropped and are
// never saved, logged or sent back.

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const MAX_ROWS = 500;
const MAX_BYTES = 1_000_000;

type FeedRow = Record<string, unknown>;

export type Closure = {
  incident_type: "flood";
  external_ref: string;
  road_name: string;
  latitude: number;
  longitude: number;
  flood_type: string | null;
  passability: string;
  water_trend: string | null;
  depth_tier: string | null;
  water_depth_cm: number | null;
  road_category: string;
  route_number: string | null;
  section_km: string | null;
  district: string | null;
  flooded_length_m: number | null;
  detour_note: string | null;
  lifecycle_stage: string;
  started_at: string | null;
  updated_at: string | null;
};

export type Rejected = { row: number; reason: string };

// The keys are the accepted words, written in lower case with "_".
const FLOOD_TYPES: Record<string, string> = {
  flash_flood: "flash_flood",
  river_overflow: "river_overflow",
  tidal_flood: "tidal_flood",
  standing_receding_water: "standing_receding_water",
};
const PASSABILITY: Record<string, string> = {
  closed_all: "closed_all",
  closed_to_all_vehicles: "closed_all",
  closed_light: "closed_light",
  closed_to_light_vehicles: "closed_light",
  closed_to_light_vehicles_4wd_only: "closed_light",
  one_lane: "one_lane",
  one_lane_flooded: "one_lane",
  one_lane_flooded_caution: "one_lane",
  passable: "passable",
  passable_receded: "passable",
};
const TRENDS: Record<string, string> = {
  rising: "rising",
  stable: "stable",
  receding: "receding",
};
const DEPTHS: Record<string, string> = {
  ankle: "ankle",
  knee: "knee",
  waist: "waist",
  above_waist: "above_waist",
};
const STAGES: Record<string, string> = {
  active_flood: "active_flood",
  monitoring: "monitoring",
  receding: "receding",
  reopened: "reopened",
};
const CATEGORIES: Record<string, string> = {
  ft: "FT",
  federal: "FT",
  federal_ft: "FT",
  j: "J",
  state: "J",
  state_j: "J",
};
const FLOOD_INCIDENTS = new Set([
  "flood",
  "banjir",
  ...Object.keys(FLOOD_TYPES),
]);

// Email, Malaysian mobile number or NRIC.
const PERSONAL_DATA =
  /\S+@\S+\.\S+|(?:\+?60|\b0)1\d[- ]?\d{3,4}[- ]?\d{4}\b|\b\d{6}-?\d{2}-?\d{4}\b/;

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

/** Reads CSV with a header row. Quoted cells may hold commas and new lines. */
export function parseCsv(text: string): FeedRow[] {
  const table: string[][] = [];
  let line: string[] = [];
  let cell = "";
  let quoted = false;
  const source = text.replace(/^\uFEFF/, "");

  for (let i = 0; i < source.length; i++) {
    const char = source[i];
    if (quoted) {
      if (char === '"' && source[i + 1] === '"') {
        cell += '"';
        i++;
      } else if (char === '"') {
        quoted = false;
      } else {
        cell += char;
      }
    } else if (char === '"') {
      quoted = true;
    } else if (char === ",") {
      line.push(cell);
      cell = "";
    } else if (char === "\n") {
      line.push(cell);
      table.push(line);
      line = [];
      cell = "";
    } else if (char !== "\r") {
      cell += char;
    }
  }
  if (quoted) throw new Error("unclosed quote");
  if (cell !== "" || line.length > 0) {
    line.push(cell);
    table.push(line);
  }

  const rows = table.filter((cells) => cells.some((c) => c.trim() !== ""));
  const header = (rows.shift() ?? []).map((name) => name.trim().toLowerCase());
  return rows.map((cells) =>
    Object.fromEntries(header.map((name, i) => [name, cells[i] ?? ""]))
  );
}

function text(row: FeedRow, field: string, max: number): string | null {
  const value = row[field];
  if (value === null || value === undefined) return null;
  if (typeof value !== "string" && typeof value !== "number") {
    throw new Error(`${field} must be text`);
  }
  const clean = String(value).trim();
  if (clean.length > max) throw new Error(`${field} is too long`);
  if (PERSONAL_DATA.test(clean)) {
    throw new Error(`${field} looks like it has personal data`);
  }
  return clean === "" ? null : clean;
}

function choice(
  row: FeedRow,
  field: string,
  allowed: Record<string, string>,
): string | null {
  const value = text(row, field, 80);
  if (value === null) return null;
  const key = value.toLowerCase().replace(/[^a-z0-9]+/g, "_")
    .replace(/^_|_$/g, "");
  if (!Object.hasOwn(allowed, key)) throw new Error(`${field} is not valid`);
  return allowed[key];
}

function number(
  row: FeedRow,
  field: string,
  min: number,
  max: number,
): number | null {
  const value = row[field];
  if (value === null || value === undefined || value === "") return null;
  const parsed = typeof value === "number"
    ? value
    : typeof value === "string" && value.trim() !== ""
    ? Number(value)
    : NaN;
  if (!Number.isFinite(parsed) || parsed < min || parsed > max) {
    throw new Error(`${field} is not valid`);
  }
  return parsed;
}

function time(row: FeedRow, field: string): string | null {
  const value = text(row, field, 40);
  if (value === null) return null;
  // The time zone is needed, or Malaysian time would be read as UTC.
  if (
    !/^\d{4}-\d{2}-\d{2}T.*(Z|[+-]\d{2}:?\d{2})$/.test(value) ||
    Number.isNaN(Date.parse(value))
  ) {
    throw new Error(`${field} needs a date, time and time zone`);
  }
  return new Date(value).toISOString();
}

function round(value: number | null): number | null {
  return value === null ? null : Math.round(value);
}

/** Same limits as DepthTier in lib/models/road_status.dart. */
export function depthTierFor(cm: number | null): string | null {
  if (cm === null || cm <= 0) return null;
  if (cm <= 15) return "ankle";
  if (cm <= 50) return "knee";
  if (cm <= 100) return "waist";
  return "above_waist";
}

/** Checks one row. Throws an Error with a reason that has no row content. */
export function toClosure(row: FeedRow): Closure {
  const incident = text(row, "incident_type", 80);
  if (incident === null) throw new Error("incident_type is missing");
  const incidentKey = incident.toLowerCase().replace(/[^a-z0-9]+/g, "_");
  if (!FLOOD_INCIDENTS.has(incidentKey)) {
    throw new Error("not a flood incident");
  }

  const externalRef = text(row, "reference_id", 100);
  if (externalRef === null) throw new Error("reference_id is missing");
  const roadName = text(row, "road_name", 160);
  if (roadName === null) throw new Error("road_name is missing");
  const passability = choice(row, "passability", PASSABILITY);
  if (passability === null) throw new Error("passability is missing");

  // Malaysia only. This also catches latitude and longitude that are swapped.
  const latitude = number(row, "latitude", 0.5, 7.6);
  const longitude = number(row, "longitude", 99, 120);
  if (latitude === null || longitude === null) {
    throw new Error("latitude or longitude is missing");
  }

  const routeNumber = text(row, "route_number", 20)?.toUpperCase() ?? null;
  const category = choice(row, "road_category", CATEGORIES) ??
    routeNumber?.match(/^(FT|J)\s*\d/)?.[1] ?? null;
  if (category === null) throw new Error("road_category must be FT or J");

  const depthCm = round(number(row, "water_depth_cm", 0, 1000));

  return {
    incident_type: "flood",
    external_ref: externalRef,
    road_name: roadName,
    latitude,
    longitude,
    flood_type: choice(row, "flood_type", FLOOD_TYPES) ??
      FLOOD_TYPES[incidentKey] ?? null,
    passability,
    water_trend: choice(row, "water_trend", TRENDS),
    depth_tier: choice(row, "depth_tier", DEPTHS) ?? depthTierFor(depthCm),
    water_depth_cm: depthCm,
    road_category: category,
    route_number: routeNumber,
    section_km: text(row, "section_km", 80),
    district: text(row, "district", 80),
    flooded_length_m: round(number(row, "flooded_length_m", 0, 100000)),
    detour_note: text(row, "detour", 500),
    lifecycle_stage: choice(row, "stage", STAGES) ??
      (passability === "passable" ? "receding" : "active_flood"),
    started_at: time(row, "started_at"),
    updated_at: time(row, "updated_at"),
  };
}

/** Good rows and rejected rows. Row 1 is the first row after the header. */
export function checkFeed(
  rows: unknown[],
): { closures: Closure[]; rejected: Rejected[] } {
  const closures = new Map<string, Closure>();
  const rejected: Rejected[] = [];
  rows.forEach((row, index) => {
    try {
      if (row === null || typeof row !== "object" || Array.isArray(row)) {
        throw new Error("row is not an object");
      }
      const closure = toClosure(row as FeedRow);
      if (closures.has(closure.external_ref)) {
        throw new Error("reference_id is used twice in this file");
      }
      closures.set(closure.external_ref, closure);
    } catch (error) {
      rejected.push({ row: index + 1, reason: (error as Error).message });
    }
  });
  return { closures: [...closures.values()], rejected };
}

async function importRows(
  authorization: string,
  rows: Closure[],
): Promise<Response> {
  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !anonKey) throw new Error("Supabase settings are missing");
  return await fetch(`${url}/rest/v1/rpc/import_jkr_flood_roads`, {
    method: "POST",
    headers: {
      Authorization: authorization,
      apikey: anonKey,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ p_rows: rows }),
  });
}

export async function handleImport(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }
  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) {
    return jsonResponse({ error: "Sign in as an admin first." }, 401);
  }

  try {
    // An empty import only checks the caller. The file is not read before.
    const access = await importRows(authorization, []);
    if (!access.ok) {
      await access.body?.cancel();
      if (access.status === 401) {
        return jsonResponse({ error: "Sign in as an admin first." }, 401);
      }
      if (access.status === 403) {
        return jsonResponse({ error: "Only an active admin can import." }, 403);
      }
      console.error("Admin check failed with status", access.status);
      return jsonResponse({ error: "Could not check the admin account." }, 502);
    }
    await access.body?.cancel();

    const body = await req.text();
    if (body.length > MAX_BYTES) {
      return jsonResponse({ error: "The file is larger than 1 MB." }, 413);
    }

    let rows: unknown;
    try {
      if ((req.headers.get("Content-Type") ?? "").includes("csv")) {
        rows = parseCsv(body);
      } else {
        const json = JSON.parse(body);
        rows = Array.isArray(json) ? json : json?.closures;
      }
    } catch {
      return jsonResponse({ error: "The file is not valid JSON or CSV." }, 400);
    }
    if (!Array.isArray(rows) || rows.length === 0) {
      return jsonResponse({ error: "The file has no closures." }, 400);
    }
    if (rows.length > MAX_ROWS) {
      return jsonResponse({ error: `Send at most ${MAX_ROWS} rows.` }, 400);
    }

    const { closures, rejected } = checkFeed(rows);
    if (closures.length === 0) {
      return jsonResponse(
        { inserted: 0, updated: 0, unchanged: 0, rejected },
        422,
      );
    }

    const saved = await importRows(authorization, closures);
    if (!saved.ok) {
      await saved.body?.cancel();
      console.error("Import failed with status", saved.status);
      return jsonResponse(
        { error: "The closures could not be saved. Nothing was changed." },
        502,
      );
    }
    return jsonResponse({ ...(await saved.json()), rejected });
  } catch (error) {
    console.error("Import error:", (error as Error).name);
    return jsonResponse({ error: "The import failed. Try again." }, 500);
  }
}

if (import.meta.main) Deno.serve(handleImport);
