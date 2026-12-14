import { Router } from "express";
import { z } from "zod";
import rateLimit from "express-rate-limit";
import { authenticateToken } from "./auth";

export interface GeoResult {
  label: string;
  latitude: number;
  longitude: number;
  suburb?: string;
  city?: string;
  province?: string;
}

// Provider-independent geocoding. Search and map code never talk to a vendor directly,
// so switching to Google, Mapbox or another service means adding one class here.
export interface GeocodingProvider {
  readonly name: string;
  /** Resolves free text (an address or place) to candidate locations. */
  geocode(query: string, signal?: AbortSignal): Promise<GeoResult[]>;
}

export class GeocodingUnavailableError extends Error {}

export interface NominatimConfig {
  baseUrl: string;
  apiKey?: string;
  apiKeyParam: string;
  countryCodes: string;
  userAgent: string;
  fetchImpl?: typeof fetch;
}

// Works with any Nominatim-compatible API: self-hosted Nominatim, LocationIQ, MapTiler, etc.
// The public nominatim.openstreetmap.org is not suitable for production or autocomplete.
export class NominatimCompatibleProvider implements GeocodingProvider {
  readonly name = "nominatim";

  constructor(private config: NominatimConfig) {}

  async geocode(query: string, signal?: AbortSignal): Promise<GeoResult[]> {
    const url = new URL(`${this.config.baseUrl.replace(/\/+$/, "")}/search`);
    url.searchParams.set("q", query);
    url.searchParams.set("format", "jsonv2");
    url.searchParams.set("addressdetails", "1");
    url.searchParams.set("limit", "5");
    url.searchParams.set("countrycodes", this.config.countryCodes);
    if (this.config.apiKey) url.searchParams.set(this.config.apiKeyParam, this.config.apiKey);

    const response = await (this.config.fetchImpl ?? fetch)(url, {
      headers: { "User-Agent": this.config.userAgent, Accept: "application/json" },
      signal,
    });
    if (!response.ok) throw new Error(`Geocoder responded ${response.status}`);
    const rows = await response.json();
    if (!Array.isArray(rows)) throw new Error("Unexpected geocoder response");

    return rows.flatMap((row: any): GeoResult[] => {
      const latitude = Number(row.lat);
      const longitude = Number(row.lon);
      if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return [];
      const a = row.address ?? {};
      return [{
        label: String(row.display_name ?? query),
        latitude,
        longitude,
        suburb: a.suburb ?? a.neighbourhood ?? a.city_district,
        city: a.city ?? a.town ?? a.village ?? a.municipality,
        province: a.state,
      }];
    });
  }
}

export function createGeocoder(env: NodeJS.ProcessEnv = process.env): GeocodingProvider | null {
  const provider = (env.GEOCODER_PROVIDER || "none").toLowerCase();
  if (provider === "none") return null;
  if (provider !== "nominatim") throw new Error(`Unknown GEOCODER_PROVIDER "${provider}" (use "none" or "nominatim")`);
  if (!env.GEOCODER_BASE_URL) throw new Error("GEOCODER_PROVIDER=nominatim requires GEOCODER_BASE_URL");
  return new NominatimCompatibleProvider({
    baseUrl: env.GEOCODER_BASE_URL,
    apiKey: env.GEOCODER_API_KEY || undefined,
    apiKeyParam: env.GEOCODER_API_KEY_PARAM || "key",
    countryCodes: env.GEOCODER_COUNTRY_CODES || "za",
    userAgent: env.GEOCODER_USER_AGENT || "Live2Share/1.0",
  });
}

const geocoder = createGeocoder();

/** Best-effort lookup used when a listing is saved without coordinates; never throws. */
export async function geocodeAddress(query: string): Promise<GeoResult | null> {
  if (!geocoder) return null;
  try {
    const [first] = await geocoder.geocode(query, AbortSignal.timeout(4000));
    return first ?? null;
  } catch (error) {
    console.warn("Geocoding failed:", (error as Error).message);
    return null;
  }
}

const router = Router();
router.use(rateLimit({ windowMs: 60_000, limit: 30, standardHeaders: true, legacyHeaders: false }));

// GET /api/geo/status - lets the client hide location search when no provider is configured
router.get("/status", (_req, res) => res.json({ geocoding: geocoder !== null }));

// GET /api/geo/geocode?q=... - candidate locations for free text
router.get("/geocode", authenticateToken, async (req, res) => {
  const parsed = z.object({ q: z.string().trim().min(3).max(200) }).safeParse(req.query);
  if (!parsed.success) return res.status(400).json({ message: "q must be 3-200 characters" });
  if (!geocoder) return res.status(503).json({ message: "Location search is not available right now" });
  try {
    res.json(await geocoder.geocode(parsed.data.q, AbortSignal.timeout(4000)));
  } catch (error) {
    console.warn("Geocoding failed:", (error as Error).message);
    res.status(502).json({ message: "Location search failed. Please try again." });
  }
});

export default router;
