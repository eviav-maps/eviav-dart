# eviav

SDK oficial de [Eviav](https://eviav.com) para **Dart** y **Flutter**: un wrapper
tipado de la API REST de mapas (`api.eviav.com`). Es un paquete Dart puro, así que
funciona igual en apps Flutter (Android/iOS/web/desktop) y en backend Dart.

Geocoding, ruteo turn-by-turn (con instrucciones de voz para TTS), places con
datos OSM enriquecidos, matrices, optimización de paradas, fleet routing,
isócronas, elevación, zona horaria y grounding con IA.

## Instalación

```yaml
dependencies:
  eviav: ^0.1.0
```

```bash
dart pub add eviav
# o en Flutter:
flutter pub add eviav
```

## Uso

```dart
import 'package:eviav/eviav.dart';

Future<void> main() async {
  final eviav = EviavClient(apiKey: 'eviav_live_...');

  try {
    // Geocoding
    final hits = await eviav.geocode('Plaza Foch, Quito', limit: 5);
    final origin = hits.first;

    // Directions con navegación por voz (listo para TTS)
    final route = await eviav.directions(
      [
        [origin.lat, origin.lon],
        [-0.2105, -78.4894],
      ],
      voice: true,
      language: 'es-ES',
    );
    for (final step in route.routes.first.legs.expand((l) => l.steps)) {
      print(step.voiceInstruction);
    }
  } on EviavException catch (e) {
    print('Error ${e.status} (${e.code}): ${e.message}');
  } finally {
    eviav.close();
  }
}
```

> Las coordenadas en la API pública son **`lat, lon`** (en ese orden). Las listas
> de coordenadas se pasan como `List<List<double>>`, ej. `[[lat, lon], [lat, lon]]`.

## Autenticación

El cliente envía tu clave en el header `x-api-key`. Conseguí una clave en el
[dashboard de Eviav](https://eviav.com/dashboard/api-keys).

```dart
final eviav = EviavClient(
  apiKey: 'eviav_live_...',
  baseUrl: 'https://api.eviav.com', // override para self-hosted/staging
  maxRetries: 2,                    // reintentos en 429/5xx (3 intentos total)
  timeout: Duration(seconds: 30),
);
```

## Manejo de errores y reintentos

Cualquier respuesta con status ≥ 400 lanza `EviavException` con `status`,
`code`, `message` y `requestId` (parseados de `{ error, code, request_id }`).
El cliente reintenta automáticamente en `429` y `5xx` con backoff exponencial,
respetando el header `Retry-After`.

```dart
try {
  await eviav.places(-0.18, -78.48, 'restaurant');
} on EviavException catch (e) {
  if (e.code == 'rate_limited') {
    // ...
  }
  print('request_id: ${e.requestId}'); // reportar a support@eviav.com
}
```

## Métodos

### Search

| Método | Endpoint | Devuelve |
| --- | --- | --- |
| `geocode(q, {limit, lat, lon})` | `GET /v1/geocode` | `List<Place>` |
| `reverse(lat, lon)` | `GET /v1/reverse` | `Place?` |
| `search(text, {lat, lon, limit})` | `GET /v1/search` | `List<Place>` |
| `autofill(text, {lat, lon, limit})` | `GET /v1/autofill` | `List<Place>` |
| `autocomplete(...)` | `GET /v1/autofill` | `List<Place>` (alias) |
| `places(lat, lon, category, {radius, limit})` | `GET /v1/places` | `List<PointOfInterest>` |

`PointOfInterest.details` incluye `openingHours`, `phone`, `website`, `cuisine`,
`brand`, `wheelchair`, `shop` y `tourism` desde los tags OSM.

### Routing

| Método | Endpoint | Devuelve |
| --- | --- | --- |
| `directions(coordinates, {steps, voice, language, alternatives, overview})` | `GET /v1/directions` | `DirectionsResult` |
| `matrix(sources, destinations)` | `GET /v1/matrix` | `MatrixResult` |
| `optimization(coordinates, {roundtrip})` | `POST /v1/optimization` | `OptimizationResult` |
| `fleet(body)` | `POST /v1/fleet` | `Map<String, dynamic>` |
| `match(coordinates)` | `GET /v1/match` | `MatchResult` |
| `nearest(lat, lon, {number})` | `GET /v1/nearest` | `NearestResult` |

Con `voice: true`, cada `RouteLeg.steps[]` trae `instruction`, `voiceInstruction`,
`voiceAfter`, `type`, `streetNames`, `distanceM` y `durationS` listos para TTS.

### Data

| Método | Endpoint | Devuelve |
| --- | --- | --- |
| `isochrone(lat, lon, {contours, costing})` | `GET /v1/isochrone` | `Map<String, dynamic>` (GeoJSON) |
| `elevation(lat, lon)` | `GET /v1/elevation` | `ElevationResult` |
| `timezone(lat, lon)` | `GET /v1/timezone` | `TimezoneResult` |
| `tilequery(lat, lon, {radius, limit})` | `GET /v1/tilequery` | `Map<String, dynamic>` (features) |

### AI

| Método | Endpoint | Devuelve |
| --- | --- | --- |
| `grounding(query, {lat, lon})` | `POST /v1/grounding` | `Map<String, dynamic>` (`{ answer }`) |

## Licencia

MIT © Eviav
