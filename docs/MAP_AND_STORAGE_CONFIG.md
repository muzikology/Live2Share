# Map, geocoding and image storage configuration

## Image storage (server)
`STORAGE_DRIVER=local` (default) writes to `UPLOAD_DIR` and serves `/uploads`. Local disk is only suitable for a single server with a persistent volume.

`STORAGE_DRIVER=s3` uses any S3-compatible service (Cloudflare R2, S3, MinIO). Required: `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`, `S3_PUBLIC_BASE_URL` (public URL the bucket/CDN is served from). Optional: `S3_ENDPOINT` (R2: `https://<account>.r2.cloudflarestorage.com`), `S3_REGION` (default `auto`), `S3_FORCE_PATH_STYLE`.

Status: the S3 driver is tested against an in-process fake S3 server only. Verify against a real bucket before relying on it.

## Map tiles (Flutter, `--dart-define`)
- `MAP_TILE_URL_TEMPLATE`: raster tile URL, e.g. a MapTiler/Stadia/self-hosted URL with `{z}/{x}/{y}`.
- `MAP_TILE_ATTRIBUTION`: attribution text (required by most providers and by OpenStreetMap data licence).

Debug builds fall back to the public OSM tile server (development only; its usage policy forbids production traffic). Release builds without a template show "map not available" and the list view keeps working. The map is built on `flutter_map`; markers and the search logic use the server's bbox filter, so switching to another map SDK only replaces `ListingsMap`.

## Geocoding (server)
`GEOCODER_PROVIDER=none` (default) or `nominatim` (any Nominatim-compatible API: self-hosted, LocationIQ, MapTiler). Needs `GEOCODER_BASE_URL`; optional `GEOCODER_API_KEY`, `GEOCODER_API_KEY_PARAM`, `GEOCODER_COUNTRY_CODES` (default `za`), `GEOCODER_USER_AGENT`.
Listings created or moved without coordinates are geocoded best-effort (failures never block saving). `GET /api/geo/status` and authenticated, rate-limited `GET /api/geo/geocode?q=` are available.

## Privacy
Public responses round coordinates to 2 decimals (~1 km) and hide the street address; spatial filters (bbox/radius) use the same rounded values so queries cannot pinpoint a property. Owners and admins see exact values.

## Search
`/api/accommodations/search` supports `city`, `area` (case-insensitive), `bbox=south,west,north,east`, and radius/distance filters.
