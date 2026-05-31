import 'dart:convert';

import 'package:eviav/eviav.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

EviavClient clientReturning(
  Object responseBody, {
  int status = 200,
  Map<String, String> headers = const {'content-type': 'application/json'},
  void Function(http.Request req)? onRequest,
}) {
  final mock = MockClient((req) async {
    onRequest?.call(req);
    return http.Response(
      responseBody is String ? responseBody : jsonEncode(responseBody),
      status,
      headers: headers,
    );
  });
  return EviavClient(apiKey: 'eviav_test_x', httpClient: mock, maxRetries: 0);
}

void main() {
  test('geocode parsea resultados y manda x-api-key', () async {
    String? sentKey;
    Uri? sentUri;
    final c = clientReturning(
      {
        'results': [
          {'name': 'Plaza Foch', 'lat': -0.2, 'lon': -78.48, 'layer': 'venue'}
        ]
      },
      onRequest: (req) {
        sentKey = req.headers['x-api-key'];
        sentUri = req.url;
      },
    );

    final hits = await c.geocode('Plaza Foch', limit: 3);

    expect(sentKey, 'eviav_test_x');
    expect(sentUri!.path, '/v1/geocode');
    expect(sentUri!.queryParameters['q'], 'Plaza Foch');
    expect(sentUri!.queryParameters['limit'], '3');
    expect(hits, hasLength(1));
    expect(hits.first.name, 'Plaza Foch');
    expect(hits.first.lat, -0.2);
    expect(hits.first.layer, 'venue');
    c.close();
  });

  test('directions con voz serializa coordenadas lat,lon y parsea steps',
      () async {
    Uri? sentUri;
    final c = clientReturning(
      {
        'routes': [
          {
            'distance_m': 1200,
            'duration_s': 300,
            'geometry': {'type': 'LineString', 'coordinates': []},
            'legs': [
              {
                'distance_m': 1200,
                'duration_s': 300,
                'steps': [
                  {
                    'instruction': 'Gira a la derecha',
                    'voice_instruction': 'Gira a la derecha en Av. Amazonas',
                    'voice_after': 'Continúa 200 m',
                    'type': 10,
                    'street_names': ['Av. Amazonas'],
                    'distance_m': 200,
                    'duration_s': 40
                  }
                ]
              }
            ]
          }
        ]
      },
      onRequest: (req) => sentUri = req.url,
    );

    final res = await c.directions(
      [
        [-0.2, -78.48],
        [-0.21, -78.49],
      ],
      voice: true,
      language: 'es-ES',
    );

    expect(sentUri!.queryParameters['coordinates'], '-0.2,-78.48;-0.21,-78.49');
    expect(sentUri!.queryParameters['voice'], 'true');
    expect(sentUri!.queryParameters['language'], 'es-ES');
    final step = res.routes.first.legs.first.steps.first;
    expect(step.voiceInstruction, 'Gira a la derecha en Av. Amazonas');
    expect(step.voiceAfter, 'Continúa 200 m');
    expect(step.streetNames, ['Av. Amazonas']);
    expect(step.distanceM, 200);
    c.close();
  });

  test('places parsea details enriquecidos', () async {
    final c = clientReturning({
      'results': [
        {
          'name': 'Café X',
          'category': 'cafe',
          'lat': -0.2,
          'lon': -78.48,
          'distance_m': 42,
          'details': {
            'opening_hours': 'Mo-Fr 08:00-18:00',
            'phone': '+593...',
            'website': null,
            'cuisine': 'coffee_shop',
            'brand': null,
            'wheelchair': 'yes',
            'shop': null,
            'tourism': null
          }
        }
      ]
    });

    final pois = await c.places(-0.2, -78.48, 'cafe');
    expect(pois.first.details.openingHours, 'Mo-Fr 08:00-18:00');
    expect(pois.first.details.cuisine, 'coffee_shop');
    expect(pois.first.details.website, isNull);
    expect(pois.first.distanceM, 42);
    c.close();
  });

  test('error >= 400 lanza EviavException con code y request_id', () async {
    final c = clientReturning(
      {'error': 'cuota agotada', 'code': 'quota_exceeded', 'request_id': 'req_1'},
      status: 429,
    );

    expect(
      () => c.geocode('x'),
      throwsA(isA<EviavException>()
          .having((e) => e.status, 'status', 429)
          .having((e) => e.code, 'code', 'quota_exceeded')
          .having((e) => e.requestId, 'requestId', 'req_1')
          .having((e) => e.message, 'message', 'cuota agotada')),
    );
    c.close();
  });

  test('matrix parsea grillas con nulls', () async {
    final c = clientReturning({
      'durations_s': [
        [0, 120],
        [130, 0]
      ],
      'distances_m': [
        [0, null],
        [1500, 0]
      ]
    });

    final m = await c.matrix([
      [-0.2, -78.48],
      [-0.21, -78.49],
    ], [
      [-0.2, -78.48],
      [-0.21, -78.49],
    ]);
    expect(m.durationsS[0][1], 120);
    expect(m.distancesM[0][1], isNull);
    c.close();
  });
}
