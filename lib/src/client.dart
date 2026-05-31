import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// URL por defecto del gateway de producción de Eviav.
const String kDefaultBaseUrl = 'https://api.eviav.com';

/// Excepción lanzada cuando la API de Eviav responde con un status >= 400.
///
/// Replica la forma canónica de error del gateway `{ error, code, request_id }`.
class EviavException implements Exception {
  /// HTTP status code (0 si fue un error de red/transporte).
  final int status;

  /// Código de error canónico de Eviav (ej. `rate_limited`, `not_found`).
  final String? code;

  /// Mensaje legible para humanos.
  final String message;

  /// ID de la request para correlacionar con logs — reportar a support@eviav.com.
  final String? requestId;

  const EviavException({
    required this.status,
    required this.message,
    this.code,
    this.requestId,
  });

  @override
  String toString() =>
      'EviavException(status: $status, code: $code, message: $message, '
      'requestId: $requestId)';
}

/// Cliente HTTP tipado para la API REST de Eviav (api.eviav.com).
///
/// Funciona tanto en apps Flutter como en backend Dart puro (no depende de
/// widgets). Autentica con el header `x-api-key`.
///
/// ```dart
/// final eviav = EviavClient(apiKey: 'eviav_live_...');
/// final hits = await eviav.geocode('Plaza Foch, Quito');
/// print(hits.first.lat);
/// eviav.close();
/// ```
///
/// Importante: en toda la API pública las coordenadas son **lat, lon** (en ese
/// orden). El parámetro `coordinates` se serializa como `"lat,lon;lat,lon"`.
class EviavClient {
  /// API key de Eviav (`eviav_live_…` o `eviav_test_…`).
  final String apiKey;

  /// Base URL del gateway. Permite apuntar a un self-hosted o staging.
  final String baseUrl;

  /// Número máximo de reintentos en 429/5xx (con backoff exponencial).
  final int maxRetries;

  /// Timeout por request.
  final Duration timeout;

  /// Telemetría de tráfico (probe-data). On por default (modelo Mapbox): la
  /// recolección ocurre solo si tu app tiene permiso de ubicación del SO y
  /// llamás a [reportTelemetry]. **Debés ofrecer a tus usuarios un opt-out**;
  /// poné este flag en `false` para respetarlo. Eviav anonimiza y agrega.
  final bool telemetryEnabled;

  final http.Client _http;

  /// Crea un cliente de Eviav.
  ///
  /// - [apiKey]: obligatorio.
  /// - [baseUrl]: por defecto `https://api.eviav.com`.
  /// - [maxRetries]: reintentos en 429/5xx honrando `Retry-After` (default 2,
  ///   es decir 3 intentos en total).
  /// - [telemetryEnabled]: telemetría de tráfico on/off (opt-out del usuario).
  /// - [httpClient]: inyectable para tests.
  EviavClient({
    required this.apiKey,
    this.baseUrl = kDefaultBaseUrl,
    this.maxRetries = 2,
    this.timeout = const Duration(seconds: 30),
    this.telemetryEnabled = true,
    http.Client? httpClient,
  })  : assert(apiKey != '', 'apiKey es obligatorio'),
        _http = httpClient ?? http.Client();

  Map<String, String> get _headers => {
        'x-api-key': apiKey,
        'accept': 'application/json',
        'user-agent': 'eviav-dart/0.1.0',
      };

  /// Serializa una lista de coordenadas `[[lat, lon], ...]` al formato
  /// `"lat,lon;lat,lon"` que espera la API pública.
  static String _coordList(List<List<double>> coordinates) =>
      coordinates.map((c) => '${c[0]},${c[1]}').join(';');

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final qp = <String, String>{};
    query?.forEach((k, v) {
      if (v != null) qp[k] = v.toString();
    });
    final base = Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');
    return base.replace(queryParameters: qp.isEmpty ? null : qp);
  }

  /// Ejecuta una request con retry exponencial honrando `Retry-After` en 429.
  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    final uri = _uri(path, query);
    var attempt = 0;
    while (true) {
      http.Response resp;
      try {
        final req = http.Request(method, uri)..headers.addAll(_headers);
        if (body != null) {
          req.headers['content-type'] = 'application/json';
          req.body = jsonEncode(body);
        }
        final streamed = await _http.send(req).timeout(timeout);
        resp = await http.Response.fromStream(streamed);
      } on TimeoutException catch (e) {
        if (attempt < maxRetries) {
          await Future<void>.delayed(_backoff(attempt, null));
          attempt++;
          continue;
        }
        throw EviavException(status: 0, message: 'timeout de red: $e');
      } catch (e) {
        if (attempt < maxRetries) {
          await Future<void>.delayed(_backoff(attempt, null));
          attempt++;
          continue;
        }
        throw EviavException(status: 0, message: 'error de red: $e');
      }

      final retriable = resp.statusCode == 429 ||
          (resp.statusCode >= 500 && resp.statusCode <= 599);
      if (retriable && attempt < maxRetries) {
        await Future<void>.delayed(
            _backoff(attempt, resp.headers['retry-after']));
        attempt++;
        continue;
      }

      return _parse(resp);
    }
  }

  Duration _backoff(int attempt, String? retryAfter) {
    if (retryAfter != null) {
      final secs = int.tryParse(retryAfter.trim());
      if (secs != null) return Duration(seconds: secs);
    }
    // 1s, 2s, 4s, ...
    return Duration(milliseconds: (1000 * (1 << attempt)));
  }

  Map<String, dynamic> _parse(http.Response resp) {
    final requestId = resp.headers['x-request-id'];
    dynamic decoded;
    if (resp.body.isNotEmpty) {
      try {
        decoded = jsonDecode(resp.body);
      } catch (_) {
        decoded = null;
      }
    }

    if (resp.statusCode >= 400) {
      var message = 'HTTP ${resp.statusCode}';
      String? code;
      String? rid = requestId;
      if (decoded is Map) {
        message = (decoded['error'] ?? message).toString();
        code = decoded['code']?.toString();
        rid = decoded['request_id']?.toString() ?? rid;
      }
      throw EviavException(
        status: resp.statusCode,
        message: message,
        code: code,
        requestId: rid,
      );
    }

    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return decoded.cast<String, dynamic>();
    // Cuerpo vacío (ej. 204) o no-objeto: devolvemos un wrapper.
    return <String, dynamic>{'data': decoded};
  }

  // ════════════════════════════════════════════════════════════════════════
  //                               SEARCH
  // ════════════════════════════════════════════════════════════════════════

  /// Geocoding directo: convierte texto (dirección o lugar) en coordenadas.
  ///
  /// `GET /v1/geocode`. [limit] máx 20 (default servidor 5). [lat]/[lon]
  /// opcionales sesgan los resultados hacia un punto.
  Future<List<Place>> geocode(
    String q, {
    int? limit,
    double? lat,
    double? lon,
  }) async {
    final json = await _request('GET', '/v1/geocode',
        query: {'q': q, 'limit': limit, 'lat': lat, 'lon': lon});
    return _places(json['results']);
  }

  /// Reverse geocoding: convierte coordenadas en el lugar más cercano.
  ///
  /// `GET /v1/reverse`. Devuelve `null` si no hay resultado.
  Future<Place?> reverse(double lat, double lon) async {
    final json =
        await _request('GET', '/v1/reverse', query: {'lat': lat, 'lon': lon});
    final result = json['result'];
    if (result == null) return null;
    return Place.fromJson((result as Map).cast<String, dynamic>());
  }

  /// Search / autocompletado predictivo (typeahead).
  ///
  /// `GET /v1/search`. [limit] se envía como `size` (máx 20, default 8).
  Future<List<Place>> search(
    String text, {
    double? lat,
    double? lon,
    int? limit,
  }) async {
    final json = await _request('GET', '/v1/search',
        query: {'text': text, 'lat': lat, 'lon': lon, 'size': limit});
    return _places(json['results']);
  }

  /// Address autofill: búsqueda completa con componentes de dirección.
  ///
  /// `GET /v1/autofill`. [limit] se envía como `size` (máx 10, default 5).
  Future<List<Place>> autofill(
    String text, {
    double? lat,
    double? lon,
    int? limit,
  }) async {
    final json = await _request('GET', '/v1/autofill',
        query: {'text': text, 'lat': lat, 'lon': lon, 'size': limit});
    return _places(json['results']);
  }

  /// Alias de [autofill] para quienes prefieren el nombre `autocomplete`.
  Future<List<Place>> autocomplete(
    String text, {
    double? lat,
    double? lon,
    int? limit,
  }) =>
      autofill(text, lat: lat, lon: lon, limit: limit);

  /// POIs de OpenStreetMap por categoría cerca de un punto.
  ///
  /// `GET /v1/places`. Cada resultado incluye `details` con datos OSM
  /// enriquecidos (horarios, teléfono, web, cocina, etc.).
  ///
  /// - [category]: categoría OSM (ej. `restaurant`, `atm`, `pharmacy`).
  /// - [radius]: metros (default 1000, máx 50000).
  /// - [limit]: cantidad máxima (default 20, máx 100).
  Future<List<PointOfInterest>> places(
    double lat,
    double lon,
    String category, {
    int radius = 1000,
    int limit = 20,
  }) async {
    final json = await _request('GET', '/v1/places', query: {
      'lat': lat,
      'lon': lon,
      'category': category,
      'radius': radius,
      'limit': limit,
    });
    final results = (json['results'] as List?) ?? const [];
    return results
        .map((e) =>
            PointOfInterest.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  // ════════════════════════════════════════════════════════════════════════
  //                               ROUTING
  // ════════════════════════════════════════════════════════════════════════

  /// Directions: ruta entre 2+ puntos con distancia, duración, geometría y,
  /// opcionalmente, steps turn-by-turn.
  ///
  /// `GET /v1/directions`. [coordinates] es una lista de `[lat, lon]` (mínimo
  /// 2). Con [voice] = true se obtienen instrucciones de voz (Valhalla) en cada
  /// `leg.steps[]` listas para TTS; [language] controla el idioma (BCP-47, ej.
  /// `es-ES`, `en-US`).
  Future<DirectionsResult> directions(
    List<List<double>> coordinates, {
    bool steps = false,
    bool voice = false,
    String? language,
    bool alternatives = false,
    bool overview = true,
  }) async {
    final json = await _request('GET', '/v1/directions', query: {
      'coordinates': _coordList(coordinates),
      'steps': steps ? 'true' : 'false',
      'voice': voice ? 'true' : 'false',
      'alternatives': alternatives ? 'true' : 'false',
      'overview': overview ? 'true' : 'false',
      'language': language,
    });
    return DirectionsResult.fromJson(json);
  }

  /// Matrix: matriz NxM de tiempos y distancias entre orígenes y destinos.
  ///
  /// `GET /v1/matrix`. [sources] y [destinations] son listas de `[lat, lon]`.
  /// Máx 2500 elementos (orígenes × destinos).
  Future<MatrixResult> matrix(
    List<List<double>> sources,
    List<List<double>> destinations,
  ) async {
    final json = await _request('GET', '/v1/matrix', query: {
      'sources': _coordList(sources),
      'destinations': _coordList(destinations),
    });
    return MatrixResult.fromJson(json);
  }

  /// Optimization: ordena varias paradas en el recorrido más corto (TSP
  /// single-vehicle).
  ///
  /// `POST /v1/optimization`. [coordinates] es una lista de `[lat, lon]`
  /// (mínimo 2). Con [roundtrip] = true vuelve al punto de inicio.
  Future<OptimizationResult> optimization(
    List<List<double>> coordinates, {
    bool roundtrip = false,
  }) async {
    final json = await _request('POST', '/v1/optimization', body: {
      'coordinates': coordinates,
      'roundtrip': roundtrip,
    });
    return OptimizationResult.fromJson(json);
  }

  /// Fleet routing (VROOM): optimización multi-vehículo con restricciones.
  ///
  /// `POST /v1/fleet`. [body] se pasa tal cual al upstream VROOM (vehicles,
  /// jobs, shipments, options) y la respuesta se devuelve en crudo.
  Future<Map<String, dynamic>> fleet(Map<String, dynamic> body) =>
      _request('POST', '/v1/fleet', body: body);

  /// Map matching: ajusta una traza GPS ruidosa a la red vial real.
  ///
  /// `GET /v1/match`. [coordinates] es la traza como lista de `[lat, lon]`
  /// (mínimo 2 puntos).
  Future<MatchResult> match(List<List<double>> coordinates) async {
    final json = await _request('GET', '/v1/match',
        query: {'coordinates': _coordList(coordinates)});
    return MatchResult.fromJson(json);
  }

  /// Nearest: encuentra la(s) vía(s) más cercana(s) a un punto.
  ///
  /// `GET /v1/nearest`. [number] vías a devolver (default 1, máx 10).
  Future<NearestResult> nearest(double lat, double lon, {int number = 1}) async {
    final json = await _request('GET', '/v1/nearest',
        query: {'point': '$lat,$lon', 'number': number});
    return NearestResult.fromJson(json);
  }

  // ════════════════════════════════════════════════════════════════════════
  //                                 DATA
  // ════════════════════════════════════════════════════════════════════════

  /// Isochrone: polígonos GeoJSON de áreas alcanzables en X minutos.
  ///
  /// `GET /v1/isochrone`. [contours] son minutos (máx 4 contornos, ej.
  /// `[10, 20, 30]`). [costing] uno de `auto`, `pedestrian`, `bicycle`.
  /// La respuesta GeoJSON (FeatureCollection de Valhalla) se devuelve en crudo.
  Future<Map<String, dynamic>> isochrone(
    double lat,
    double lon, {
    required List<int> contours,
    String costing = 'auto',
  }) =>
      _request('GET', '/v1/isochrone', query: {
        'lat': lat,
        'lon': lon,
        'contours': contours.join(','),
        'costing': costing,
      });

  /// Elevation: altitud en metros sobre el nivel del mar para una coordenada.
  ///
  /// `GET /v1/elevation`.
  Future<ElevationResult> elevation(double lat, double lon) async {
    final json =
        await _request('GET', '/v1/elevation', query: {'lat': lat, 'lon': lon});
    return ElevationResult.fromJson(json);
  }

  /// Timezone: zona horaria IANA y offset UTC para una coordenada.
  ///
  /// `GET /v1/timezone`.
  Future<TimezoneResult> timezone(double lat, double lon) async {
    final json =
        await _request('GET', '/v1/timezone', query: {'lat': lat, 'lon': lon});
    return TimezoneResult.fromJson(json);
  }

  /// Tile query: features OSM cercanos a una coordenada con sus properties.
  ///
  /// `GET /v1/tilequery`. [radius] metros (default 50, máx 1000), [limit]
  /// features (default 20, máx 100). Las features GeoJSON se devuelven en crudo
  /// bajo la clave `features`.
  Future<Map<String, dynamic>> tilequery(
    double lat,
    double lon, {
    int radius = 50,
    int limit = 20,
  }) =>
      _request('GET', '/v1/tilequery', query: {
        'lat': lat,
        'lon': lon,
        'radius': radius,
        'limit': limit,
      });

  // ════════════════════════════════════════════════════════════════════════
  //                                  AI
  // ════════════════════════════════════════════════════════════════════════

  /// Maps grounding: respuesta en lenguaje natural fundamentada con datos del
  /// mapa (no alucina, devuelve lugares reales).
  ///
  /// `POST /v1/grounding`. Devuelve el cuerpo crudo `{ answer }`.
  Future<Map<String, dynamic>> grounding(
    String query, {
    double? lat,
    double? lon,
  }) =>
      _request('POST', '/v1/grounding', body: {
        'query': query,
        if (lat != null) 'lat': lat,
        if (lon != null) 'lon': lon,
      });

  /// Reporta una traza GPS para la telemetría de tráfico (probe-data, modelo
  /// Mapbox). Eviav anonimiza al instante (recorta origen/destino, agrega y
  /// descarta el crudo). No hace nada si [telemetryEnabled] es `false` (respeta
  /// el opt-out del usuario) o si hay menos de 4 puntos.
  ///
  /// [points]: lista de `{'lat': .., 'lon': .., 'ts': epochMs}` (mín 4).
  /// [session]: token efímero/rotativo opcional (no se almacena).
  Future<void> reportTelemetry(
    List<Map<String, num>> points, {
    String? session,
  }) async {
    if (!telemetryEnabled || points.length < 4) return;
    try {
      await _request('POST', '/v1/telemetry', body: {
        if (session != null) 'session': session,
        'points': points,
      });
    } catch (_) {
      // Telemetría best-effort: nunca rompe el flujo de la app.
    }
  }

  // ── helpers ───────────────────────────────────────────────────────────────

  List<Place> _places(Object? results) =>
      ((results as List?) ?? const [])
          .map((e) => Place.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Libera el [http.Client] subyacente. Llamar al terminar de usar el cliente.
  void close() => _http.close();
}
