/// SDK oficial de Eviav para Dart y Flutter.
///
/// Wrapper tipado de la API REST de mapas de Eviav (api.eviav.com): geocoding,
/// ruteo, places, matrix, optimización, fleet, isócronas, elevación, timezone,
/// tilequery y grounding con IA.
///
/// ```dart
/// import 'package:eviav/eviav.dart';
///
/// final eviav = EviavClient(apiKey: 'eviav_live_...');
/// try {
///   final results = await eviav.geocode('Plaza Foch, Quito');
///   final route = await eviav.directions([
///     [results.first.lat, results.first.lon],
///     [-0.18, -78.48],
///   ], voice: true, language: 'es-ES');
///   print(route.routes.first.distanceM);
/// } on EviavException catch (e) {
///   print('Error ${e.status}: ${e.message}');
/// } finally {
///   eviav.close();
/// }
/// ```
library;

export 'src/client.dart' show EviavClient, EviavException, kDefaultBaseUrl;
export 'src/models.dart';
