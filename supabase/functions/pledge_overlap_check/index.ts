// ResQFlood | Shelter Manager | Pledge: Overlap check (RQF-428)

interface ExistingPledge {
  id: string;
  agency_name: string;
  sector: string;
  category: string;
  quantity: number;
  unit: string;
  status: string;
}

interface OverlapRequest {
  sector: string;
  category: string;
  quantity?: number;
  unit?: string;
  existing_pledges?: ExistingPledge[];
}

interface OverlapResult {
  has_overlap: boolean;
  overlap_count: number;
  overlaps: ExistingPledge[];
  recommendation: string;
  used_fallback: boolean;
}

const OPEN_STATUSES = new Set([
  "open",
  "pending",
  "pledged",
  "en_route",
  "in_transit",
]);

function normalize(value: string): string {
  return value.trim().toLowerCase();
}

/**
 * Deterministic SQL-equivalent overlap rule:
 * same sector + same category + open status.
 */
function findOverlapsByRule(input: OverlapRequest): ExistingPledge[] {
  const targetSector = normalize(input.sector ?? "");
  const targetCategory = normalize(input.category ?? "");
  const pledges = input.existing_pledges ?? [];

  return pledges.filter((p) => {
    const sameSector = normalize(p.sector) === targetSector;
    const sameCategory = normalize(p.category) === targetCategory;
    const isOpen = OPEN_STATUSES.has(normalize(p.status));
    return sameSector && sameCategory && isOpen;
  });
}

function buildFallbackRecommendation(
  input: OverlapRequest,
  overlaps: ExistingPledge[],
): string {
  if (overlaps.length === 0) {
    return "No overlapping open pledges found for this sector and category.";
  }

  const totalUnits = overlaps.reduce((sum, p) => sum + (p.quantity ?? 0), 0);
  const unit = input.unit ?? overlaps[0].unit ?? "units";
  const agencies = overlaps.map((p) => p.agency_name).join(", ");

  return `${overlaps.length} open pledge(s) already cover ${input.category} in ${input.sector} (${totalUnits} ${unit} from ${agencies}). Consider redistributing part of this pledge to an adjacent underserved sector.`;
}

function corsHeaders(): HeadersInit {
  return {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type",
  };
}

export async function handleRequest(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }

  if (request.method !== "POST") {
    return new Response(
      JSON.stringify({ error: "method_not_allowed" }),
      { status: 405, headers: corsHeaders() },
    );
  }

  try {
    const body = (await request.json()) as OverlapRequest;

    if (!body.sector || !body.category) {
      return new Response(
        JSON.stringify({ error: "sector and category are required" }),
        { status: 400, headers: corsHeaders() },
      );
    }

    const overlaps = findOverlapsByRule(body);
    const recommendation = buildFallbackRecommendation(body, overlaps);

    const result: OverlapResult = {
      has_overlap: overlaps.length > 0,
      overlap_count: overlaps.length,
      overlaps,
      recommendation,
      used_fallback: true, // Switch to false once an AI provider call succeeds
    };

    return new Response(JSON.stringify(result), {
      status: 200,
      headers: corsHeaders(),
    });
  } catch (err) {
    return new Response(
      JSON.stringify({
        error: "invalid_request",
        message: err instanceof Error ? err.message : String(err),
      }),
      { status: 400, headers: corsHeaders() },
    );
  }
}

if (import.meta.main) {
  Deno.serve(handleRequest);
}