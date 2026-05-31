/// Modelos tipados de las respuestas de la API de Eviav.
///
/// Las formas replican exactamente lo que devuelve el gateway en `/v1/*`.
/// Donde el upstream devuelve formas libres o passthrough (fleet, isochrone
/// GeoJSON, grounding, tilequery features) los métodos del [EviavClient]
/// devuelven `Map<String, dynamic>` en crudo y no se modela aquí.
library;

/// Helpers internos de coerción defensiva de JSON.
double _toDouble(Object? v) =>
    v is num ? v.toDouble() : double.parse(v.toString());

double? _toDoubleN(Object? v) => v == null ? null : _toDouble(v);

int _toInt(Object? v) => v is num ? v.toInt() : int.parse(v.toString());

int? _toIntN(Object? v) => v == null ? null : _toInt(v);

String? _toStrN(Object? v) => v?.toString();

List<String> _toStrList(Object? v) =>
    v is List ? v.map((e) => e.toString()).toList() : const <String>[];

/// Un lugar devuelto por geocode / reverse / search / autofill.
///
/// El gateway puede incluir campos adicionales (passthrough), accesibles vía
/// [extra].
class Place {
  /// Nombre o etiqueta del lugar (`display_name` en geocoding).
  final String name;

  /// Latitud en grados decimales.
  final double lat;

  /// Longitud en grados decimales.
  final double lon;

  /// Tipo del lugar (ej. `address`, `venue`) cuando viene de Nominatim.
  final String? type;

  /// Capa Pelias (ej. `street`, `venue`, `locality`) cuando aplica.
  final String? layer;

  /// Campos extra no modelados que el gateway haya incluido.
  final Map<String, dynamic> extra;

  const Place({
    required this.name,
    required this.lat,
    required this.lon,
    this.type,
    this.layer,
    this.extra = const {},
  });

  factory Place.fromJson(Map<String, dynamic> json) {
    const known = {'name', 'lat', 'lon', 'type', 'layer'};
    return Place(
      name: (json['name'] ?? '').toString(),
      lat: _toDouble(json['lat']),
      lon: _toDouble(json['lon']),
      type: _toStrN(json['type']),
      layer: _toStrN(json['layer']),
      extra: {
        for (final e in json.entries)
          if (!known.contains(e.key)) e.key: e.value,
      },
    );
  }
}

/// Datos enriquecidos de un POI desde los tags OSM (campos `null` si el POI
/// no los tiene).
class PlaceDetails {
  final String? openingHours;
  final String? phone;
  final String? website;
  final String? cuisine;
  final String? brand;
  final String? wheelchair;
  final String? shop;
  final String? tourism;

  const PlaceDetails({
    this.openingHours,
    this.phone,
    this.website,
    this.cuisine,
    this.brand,
    this.wheelchair,
    this.shop,
    this.tourism,
  });

  factory PlaceDetails.fromJson(Map<String, dynamic> json) => PlaceDetails(
        openingHours: _toStrN(json['opening_hours']),
        phone: _toStrN(json['phone']),
        website: _toStrN(json['website']),
        cuisine: _toStrN(json['cuisine']),
        brand: _toStrN(json['brand']),
        wheelchair: _toStrN(json['wheelchair']),
        shop: _toStrN(json['shop']),
        tourism: _toStrN(json['tourism']),
      );
}

/// Un POI devuelto por `/v1/places`.
class PointOfInterest {
  final String? name;
  final String? category;
  final double lat;
  final double lon;

  /// Distancia al punto de consulta en metros.
  final int distanceM;

  /// Datos enriquecidos desde los tags OSM.
  final PlaceDetails details;

  const PointOfInterest({
    required this.name,
    required this.category,
    required this.lat,
    required this.lon,
    required this.distanceM,
    required this.details,
  });

  factory PointOfInterest.fromJson(Map<String, dynamic> json) =>
      PointOfInterest(
        name: _toStrN(json['name']),
        category: _toStrN(json['category']),
        lat: _toDouble(json['lat']),
        lon: _toDouble(json['lon']),
        distanceM: _toInt(json['distance_m'] ?? 0),
        details: PlaceDetails.fromJson(
          (json['details'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
      );
}

/// Un step turn-by-turn de una ruta. Cuando se pide `voice: true` incluye las
/// instrucciones de voz listas para TTS; con `steps: true` (OSRM) el step llega
/// en crudo dentro de [raw].
class RouteStep {
  /// Instrucción legible (ej. "Gira a la derecha en Av. Amazonas").
  final String instruction;

  /// Texto pensado para TTS (pre-transición).
  final String voiceInstruction;

  /// Texto de voz post-maniobra (ej. "Continúa 200 m"), puede ser `null`.
  final String? voiceAfter;

  /// Tipo de maniobra Valhalla (entero), `null` si no aplica.
  final int? type;

  /// Nombres de las vías involucradas.
  final List<String> streetNames;

  /// Distancia del step en metros.
  final int distanceM;

  /// Duración del step en segundos.
  final int durationS;

  /// Forma cruda del step (útil con `steps: true` de OSRM).
  final Map<String, dynamic> raw;

  const RouteStep({
    required this.instruction,
    required this.voiceInstruction,
    this.voiceAfter,
    this.type,
    this.streetNames = const [],
    this.distanceM = 0,
    this.durationS = 0,
    this.raw = const {},
  });

  factory RouteStep.fromJson(Map<String, dynamic> json) => RouteStep(
        instruction: (json['instruction'] ?? '').toString(),
        voiceInstruction: (json['voice_instruction'] ?? '').toString(),
        voiceAfter: _toStrN(json['voice_after']),
        type: _toIntN(json['type']),
        streetNames: _toStrList(json['street_names']),
        distanceM: _toInt(json['distance_m'] ?? 0),
        durationS: _toInt(json['duration_s'] ?? 0),
        raw: json,
      );
}

/// Un tramo de una ruta entre dos waypoints.
class RouteLeg {
  final int distanceM;
  final int durationS;

  /// Steps turn-by-turn (presentes con `steps: true` o `voice: true`).
  final List<RouteStep> steps;

  const RouteLeg({
    required this.distanceM,
    required this.durationS,
    this.steps = const [],
  });

  factory RouteLeg.fromJson(Map<String, dynamic> json) => RouteLeg(
        distanceM: _toInt(json['distance_m'] ?? 0),
        durationS: _toInt(json['duration_s'] ?? 0),
        steps: (json['steps'] as List?)
                ?.map((e) =>
                    RouteStep.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
      );
}

/// Una ruta devuelta por `/v1/directions`.
class Route {
  final num distanceM;
  final num durationS;

  /// Geometría GeoJSON (`LineString`) en crudo, `null` si `overview: false`.
  final Map<String, dynamic>? geometry;

  final List<RouteLeg> legs;

  const Route({
    required this.distanceM,
    required this.durationS,
    this.geometry,
    this.legs = const [],
  });

  factory Route.fromJson(Map<String, dynamic> json) => Route(
        distanceM: (json['distance_m'] as num?) ?? 0,
        durationS: (json['duration_s'] as num?) ?? 0,
        geometry: (json['geometry'] as Map?)?.cast<String, dynamic>(),
        legs: (json['legs'] as List?)
                ?.map(
                    (e) => RouteLeg.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
      );
}

/// Respuesta de `/v1/directions`: una o más rutas.
class DirectionsResult {
  final List<Route> routes;

  const DirectionsResult({required this.routes});

  factory DirectionsResult.fromJson(Map<String, dynamic> json) =>
      DirectionsResult(
        routes: (json['routes'] as List?)
                ?.map(
                    (e) => Route.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
      );
}

/// Respuesta de `/v1/matrix`: matrices NxM de duraciones y distancias.
///
/// Cada celda puede ser `null` si no hay ruta entre ese origen y destino.
class MatrixResult {
  /// `durations_s[i][j]` = segundos del origen `i` al destino `j`.
  final List<List<double?>> durationsS;

  /// `distances_m[i][j]` = metros del origen `i` al destino `j`.
  final List<List<double?>> distancesM;

  const MatrixResult({required this.durationsS, required this.distancesM});

  static List<List<double?>> _grid(Object? v) => (v as List?)
          ?.map((row) =>
              (row as List).map((c) => _toDoubleN(c)).toList())
          .toList() ??
      const [];

  factory MatrixResult.fromJson(Map<String, dynamic> json) => MatrixResult(
        durationsS: _grid(json['durations_s']),
        distancesM: _grid(json['distances_m']),
      );
}

/// Una parada reordenada por `/v1/optimization`.
class OptimizationStop {
  final String name;
  final double lat;
  final double lon;

  const OptimizationStop(
      {required this.name, required this.lat, required this.lon});

  factory OptimizationStop.fromJson(Map<String, dynamic> json) =>
      OptimizationStop(
        name: (json['name'] ?? '').toString(),
        lat: _toDouble(json['lat']),
        lon: _toDouble(json['lon']),
      );
}

/// Respuesta de `/v1/optimization` (TSP single-vehicle).
class OptimizationResult {
  final num distanceM;
  final num durationS;

  /// Paradas reordenadas en el orden óptimo de visita.
  final List<OptimizationStop> stops;

  final List<RouteLeg> legs;

  /// Geometría GeoJSON de la ruta completa.
  final Map<String, dynamic>? geometry;

  const OptimizationResult({
    required this.distanceM,
    required this.durationS,
    this.stops = const [],
    this.legs = const [],
    this.geometry,
  });

  factory OptimizationResult.fromJson(Map<String, dynamic> json) =>
      OptimizationResult(
        distanceM: (json['distance_m'] as num?) ?? 0,
        durationS: (json['duration_s'] as num?) ?? 0,
        stops: (json['stops'] as List?)
                ?.map((e) => OptimizationStop.fromJson(
                    (e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
        legs: (json['legs'] as List?)
                ?.map(
                    (e) => RouteLeg.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
        geometry: (json['geometry'] as Map?)?.cast<String, dynamic>(),
      );
}

/// Un matching de `/v1/match` (map matching de traza GPS).
class Matching {
  final num distanceM;
  final num durationS;

  /// Confianza del matching entre 0 y 1.
  final double confidence;

  /// Geometría GeoJSON del tramo ajustado a la red vial.
  final Map<String, dynamic>? geometry;

  const Matching({
    required this.distanceM,
    required this.durationS,
    required this.confidence,
    this.geometry,
  });

  factory Matching.fromJson(Map<String, dynamic> json) => Matching(
        distanceM: (json['distance_m'] as num?) ?? 0,
        durationS: (json['duration_s'] as num?) ?? 0,
        confidence: _toDouble(json['confidence'] ?? 0),
        geometry: (json['geometry'] as Map?)?.cast<String, dynamic>(),
      );
}

/// Un tracepoint ajustado de `/v1/match` (puede ser `null` si no se pudo
/// emparejar ese punto de la traza).
class Tracepoint {
  final double lat;
  final double lon;

  const Tracepoint({required this.lat, required this.lon});

  factory Tracepoint.fromJson(Map<String, dynamic> json) => Tracepoint(
        lat: _toDouble(json['lat']),
        lon: _toDouble(json['lon']),
      );
}

/// Respuesta de `/v1/match`.
class MatchResult {
  final List<Matching> matchings;

  /// Tracepoints en el mismo orden que la traza de entrada; `null` donde no
  /// hubo emparejamiento.
  final List<Tracepoint?> tracepoints;

  const MatchResult({this.matchings = const [], this.tracepoints = const []});

  factory MatchResult.fromJson(Map<String, dynamic> json) => MatchResult(
        matchings: (json['matchings'] as List?)
                ?.map((e) =>
                    Matching.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
        tracepoints: (json['tracepoints'] as List?)
                ?.map((e) => e == null
                    ? null
                    : Tracepoint.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
      );
}

/// Una vía cercana de `/v1/nearest`.
class NearestWaypoint {
  final double lat;
  final double lon;

  /// Distancia desde el punto consultado hasta la vía, en metros.
  final int distanceM;

  /// Nombre de la vía (puede ser cadena vacía).
  final String name;

  const NearestWaypoint({
    required this.lat,
    required this.lon,
    required this.distanceM,
    required this.name,
  });

  factory NearestWaypoint.fromJson(Map<String, dynamic> json) =>
      NearestWaypoint(
        lat: _toDouble(json['lat']),
        lon: _toDouble(json['lon']),
        distanceM: _toInt(json['distance_m'] ?? 0),
        name: (json['name'] ?? '').toString(),
      );
}

/// Respuesta de `/v1/nearest`.
class NearestResult {
  final List<NearestWaypoint> waypoints;

  const NearestResult({this.waypoints = const []});

  factory NearestResult.fromJson(Map<String, dynamic> json) => NearestResult(
        waypoints: (json['waypoints'] as List?)
                ?.map((e) =>
                    NearestWaypoint.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
      );
}

/// Respuesta de `/v1/elevation`.
class ElevationResult {
  final double lat;
  final double lon;

  /// Elevación en metros sobre el nivel del mar.
  final double elevationM;

  const ElevationResult(
      {required this.lat, required this.lon, required this.elevationM});

  factory ElevationResult.fromJson(Map<String, dynamic> json) =>
      ElevationResult(
        lat: _toDouble(json['lat']),
        lon: _toDouble(json['lon']),
        elevationM: _toDouble(json['elevation_m']),
      );
}

/// Respuesta de `/v1/timezone`.
class TimezoneResult {
  /// Zona horaria IANA (ej. `America/Guayaquil`).
  final String tz;

  /// Offset UTC en minutos, `null` si el gateway no lo incluyó.
  final num? offset;

  /// Campos extra (passthrough).
  final Map<String, dynamic> extra;

  const TimezoneResult({required this.tz, this.offset, this.extra = const {}});

  factory TimezoneResult.fromJson(Map<String, dynamic> json) {
    const known = {'tz', 'offset'};
    return TimezoneResult(
      tz: (json['tz'] ?? '').toString(),
      offset: json['offset'] as num?,
      extra: {
        for (final e in json.entries)
          if (!known.contains(e.key)) e.key: e.value,
      },
    );
  }
}
