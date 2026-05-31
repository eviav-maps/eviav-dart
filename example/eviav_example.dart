// Ejemplo de uso del SDK eviav. Corré con:
//   dart run example/eviav_example.dart
//
// Requiere una API key válida en la variable de entorno EVIAV_API_KEY.
import 'dart:io';

import 'package:eviav/eviav.dart';

Future<void> main() async {
  final apiKey = Platform.environment['EVIAV_API_KEY'];
  if (apiKey == null || apiKey.isEmpty) {
    stderr.writeln('Definí EVIAV_API_KEY con tu clave de Eviav.');
    exitCode = 1;
    return;
  }

  final eviav = EviavClient(apiKey: apiKey);

  try {
    // 1. Geocoding directo.
    final hits = await eviav.geocode('Plaza Foch, Quito', limit: 3);
    if (hits.isEmpty) {
      stdout.writeln('Sin resultados de geocoding.');
      return;
    }
    final origin = hits.first;
    stdout.writeln('Origen: ${origin.name} (${origin.lat}, ${origin.lon})');

    // 2. Reverse geocoding.
    final place = await eviav.reverse(origin.lat, origin.lon);
    stdout.writeln('Reverse: ${place?.name}');

    // 3. POIs cercanos con datos enriquecidos.
    final restaurants =
        await eviav.places(origin.lat, origin.lon, 'restaurant', radius: 800);
    stdout.writeln('Restaurantes cerca: ${restaurants.length}');
    for (final r in restaurants.take(3)) {
      stdout.writeln(
          '  - ${r.name} (${r.distanceM} m) tel: ${r.details.phone ?? "—"}');
    }

    // 4. Directions con navegación por voz (TTS).
    final destination = [-0.2105, -78.4894];
    final route = await eviav.directions(
      [
        [origin.lat, origin.lon],
        destination,
      ],
      voice: true,
      language: 'es-ES',
    );
    final main = route.routes.first;
    stdout.writeln(
        'Ruta: ${(main.distanceM / 1000).toStringAsFixed(1)} km, '
        '${(main.durationS / 60).round()} min');
    for (final step in main.legs.expand((l) => l.steps).take(3)) {
      stdout.writeln('  voz: ${step.voiceInstruction}');
    }

    // 5. Isócrona de 10 y 20 minutos en auto (GeoJSON crudo).
    final iso = await eviav.isochrone(
      origin.lat,
      origin.lon,
      contours: [10, 20],
    );
    stdout.writeln('Isócrona features: ${(iso['features'] as List?)?.length}');

    // 6. Grounding con IA.
    final answer = await eviav.grounding(
      '¿Dónde tomo un buen café cerca?',
      lat: origin.lat,
      lon: origin.lon,
    );
    stdout.writeln('IA: ${answer['answer']}');
  } on EviavException catch (e) {
    stderr.writeln('Error de Eviav [${e.status} ${e.code}]: ${e.message}');
    if (e.requestId != null) stderr.writeln('request_id: ${e.requestId}');
    exitCode = 1;
  } finally {
    eviav.close();
  }
}
