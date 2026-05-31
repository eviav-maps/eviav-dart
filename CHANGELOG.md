# Changelog

## 0.2.0

- `reportTelemetry(points, {session})`: reporte de trazas GPS para la telemetría
  de tráfico (probe-data, modelo Mapbox). Anonimizada y agregada server-side.
- Flag `telemetryEnabled` (default `true`) para respetar el opt-out del usuario.

## 0.1.0

- Lanzamiento inicial del SDK `eviav` para Dart/Flutter.
- `EviavClient` con autenticación por `x-api-key`, retry exponencial honrando
  `Retry-After` en 429/5xx y `close()` para liberar el `http.Client`.
- `EviavException` con `status`, `code`, `message` y `requestId`.
- Métodos: `geocode`, `reverse`, `search`, `autofill` / `autocomplete`,
  `places`, `directions` (con `voice` y `steps`), `matrix`, `optimization`,
  `fleet`, `match`, `nearest`, `isochrone`, `elevation`, `timezone`,
  `tilequery`, `grounding`.
- Modelos tipados: `Place`, `PointOfInterest`, `PlaceDetails`,
  `DirectionsResult`, `Route`, `RouteLeg`, `RouteStep`, `MatrixResult`,
  `OptimizationResult`, `MatchResult`, `NearestResult`, `ElevationResult`,
  `TimezoneResult`.
