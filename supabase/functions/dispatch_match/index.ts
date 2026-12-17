// ResQFlood | Shelter Manager | Home: AI top need (RQF-411)

export interface SectorNeedItem {
  name: string;
  unmetQuantity: number;
  unit: string;
  availableStock: number;
}

export interface SectorNeed {
  area: string;
  severity: number; // 1 (low) to 5 (critical)
  items: SectorNeedItem[];
}

export interface TopNeedResult {
  area: string;
  severity: number;
  unmetTotal: number;
  stockMatchPercent: number;
  score: number;
  items: SectorNeedItem[];
  usedFallback: boolean;
  reason: string;
}

export function scoreSector(sector: SectorNeed): TopNeedResult {
  const unmetTotal = sector.items.reduce(
    (sum, item) => sum + Math.max(0, item.unmetQuantity),
    0,
  );
  const coveredTotal = sector.items.reduce(
    (sum, item) => sum + Math.min(Math.max(0, item.availableStock), Math.max(0, item.unmetQuantity)),
    0,
  );
  const stockMatchPercent = unmetTotal > 0
    ? Math.min(100, Math.round((coveredTotal / unmetTotal) * 100))
    : 0;

  const score = Math.round(
    (sector.severity * 20 + Math.min(unmetTotal, 100) * 0.5 + stockMatchPercent * 0.5) * 10,
  ) / 10;

  return {
    area: sector.area,
    severity: sector.severity,
    unmetTotal,
    stockMatchPercent,
    score,
    items: sector.items,
    usedFallback: false,
    reason: `Severity ${sector.severity}/5 · ${unmetTotal} unmet units · ${stockMatchPercent}% stock match`,
  };
}

export function pickTopNeed(sectors: SectorNeed[]): TopNeedResult | null {
  if (!sectors.length) return null;
  const scored = sectors.map(scoreSector);
  scored.sort((a, b) => b.score - a.score || b.unmetTotal - a.unmetTotal);
  return scored[0];
}

export async function handleRequest(request: Request): Promise<Response> {
  const headers = {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
  };

  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers });
  }

  try {
    const body = request.method === "POST" ? await request.json().catch(() => ({})) : {};
    const sectors: SectorNeed[] = Array.isArray(body?.sectors) ? body.sectors : [];
    const top = pickTopNeed(sectors);

    if (!top) {
      return new Response(
        JSON.stringify({ error: "no_sectors", message: "No sector needs provided." }),
        { status: 400, headers },
      );
    }

    return new Response(JSON.stringify(top), { status: 200, headers });
  } catch (err) {
    return new Response(
      JSON.stringify({
        error: "dispatch_match_failed",
        message: err instanceof Error ? err.message : "Unknown error",
      }),
      { status: 500, headers },
    );
  }
}

if (import.meta.main) {
  Deno.serve(handleRequest);
}