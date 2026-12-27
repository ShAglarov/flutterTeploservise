import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_cache_hive_store/http_cache_hive_store.dart';
import 'package:teploservice_flutter/providers/cached_tile_provider.dart';

const _url = 'https://tiles.example.test/1/2/3.png';

class _Tiles implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  final first = Completer<void>();
  int status = 502;
  bool recover = false;
  bool retryAfter = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    if (!first.isCompleted) first.complete();
    final code = recover && calls.length > 1 ? 200 : status;
    return ResponseBody.fromBytes(
      [1, 2, 3],
      code,
      headers: {
        'content-type': ['image/png'],
        if (code == 200) 'cache-control': ['public,max-age=7200'],
        if (retryAfter) 'retry-after': ['180'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<Response<List<int>>> _load(
  Dio dio,
  CancelToken? cancel, {
  String url = _url,
}) => dio.get<List<int>>(
  url,
  options: Options(responseType: ResponseType.bytes),
  cancelToken: cancel,
);

void main() {
  for (final cached in [true, false]) {
    test(
      'Тайл после 502 загружается со второго запроса, кэш $cached',
      () async {
        final store = cached ? MemCacheStore() : null;
        final provider = CachedTileProviderManager.onlineProvider(store);
        final server = _Tiles()..recover = true;
        provider.dio.httpClientAdapter = server;
        final token = CancelToken();
        expect(provider.supportsCancelLoading, isTrue);
        expect((await _load(provider.dio, token)).data, [1, 2, 3]);
        expect(server.calls, hasLength(2));
        for (final request in server.calls) {
          expect(request.cancelToken, same(token));
          expect(request.uri.toString(), _url);
          expect(request.headers['cache-control'], isNot('no-cache'));
          expect(
            request.headers.keys.map((k) => k.toLowerCase()),
            isNot(contains('authorization')),
          );
        }
        expect((await _load(provider.dio, CancelToken())).data, [1, 2, 3]);
        expect(server.calls, hasLength(cached ? 2 : 3));
        await store?.close();
      },
    );

    test('Только повтор после 502 просит обновить тайл Pulse, кэш $cached', () async {
      const url = 'https://standart.teploservis05.ru/tiles/osm/13/5176/3009.png';
      final store = cached ? MemCacheStore() : null;
      final dio = CachedTileProviderManager.onlineProvider(store).dio;
      final server = _Tiles()..recover = true;
      dio.httpClientAdapter = server;
      final token = CancelToken();
      expect((await _load(dio, token, url: url)).statusCode, 200);
      expect(server.calls, hasLength(2));
      expect(server.calls.first.headers['cache-control'], isNot('no-cache'));
      expect(server.calls.last.headers['cache-control'], 'no-cache');
      expect(server.calls.last.uri, Uri.parse(url));
      expect(server.calls.last.cancelToken, same(token));
      expect((await _load(dio, CancelToken(), url: url)).data, [1, 2, 3]);
      expect(server.calls, hasLength(cached ? 2 : 3));
      await store?.close();
    });
  }

  test('Отмена загрузки при движении карты исключает повтор', () async {
    final dio = CachedTileProviderManager.onlineProvider(null).dio;
    final server = _Tiles();
    dio.httpClientAdapter = server;
    final token = CancelToken();
    final done = expectLater(
      _load(dio, token),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );
    await server.first.future;
    await Future<void>.delayed(const Duration(milliseconds: 25));
    token.cancel();
    await done;
    await Future<void>.delayed(const Duration(milliseconds: 650));
    expect(server.calls, hasLength(1));
  });

  test('Фоновая подгрузка, Retry-After и другие коды не повторяются', () async {
    final dio = CachedTileProviderManager.onlineProvider(null).dio;
    final server = _Tiles();
    dio.httpClientAdapter = server;
    await expectLater(_load(dio, null), throwsA(isA<DioException>()));
    server.retryAfter = true;
    await expectLater(_load(dio, CancelToken()), throwsA(isA<DioException>()));
    server.retryAfter = false;
    for (final code in [401, 403, 404, 429, 503]) {
      server.status = code;
      await expectLater(
        _load(dio, CancelToken()),
        throwsA(isA<DioException>()),
      );
    }
    expect(server.calls, hasLength(7));
  });

  test(
    'При длительном сбое ограничивается число повторов на весь экран',
    () async {
      final dio = CachedTileProviderManager.onlineProvider(null).dio;
      final server = _Tiles();
      dio.httpClientAdapter = server;
      await Future.wait([
        for (var i = 0; i < 20; i++)
          expectLater(
            _load(
              dio,
              CancelToken(),
              url: 'https://tiles.example.test/6/2/$i.png',
            ),
            throwsA(
              isA<DioException>().having(
                (e) => e.response?.statusCode,
                'code',
                502,
              ),
            ),
          ),
      ]);
      expect(server.calls, hasLength(24));
      final counts = <Uri, int>{};
      for (final request in server.calls) {
        counts.update(request.uri, (n) => n + 1, ifAbsent: () => 1);
      }
      expect(counts.values, everyElement(lessThanOrEqualTo(2)));
    },
  );

  test('HiveCacheStore (http_cache_hive_store) works with CachedTileProvider',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('hive_tile_cache_');
    HiveCacheStore? store;
    try {
      store = HiveCacheStore(
        tempDir.path,
        hiveBoxName: 'map_tiles_test',
      );
      final provider = CachedTileProvider(
        store: store,
        maxStale: const Duration(days: 365),
        hitCacheOnErrorCodes: const [404, 408, 429, 500, 502, 503, 504],
        hitCacheOnNetworkFailure: true,
      );

      expect(provider.dio.interceptors, isNotEmpty);
      expect(
        provider.dio.interceptors.any((i) => i is DioCacheInterceptor),
        isTrue,
      );
      expect(CachedTileProviderManager.instance.tileProvider, isNotNull);

      final response = CacheResponse(
        cacheControl: CacheControl(),
        content: <int>[1, 2, 3, 4],
        date: DateTime.now().toUtc(),
        eTag: '"test-etag"',
        expires: null,
        headers: null,
        key: 'tile-1-2-3',
        lastModified: null,
        maxStale: DateTime.now().toUtc().add(const Duration(days: 1)),
        priority: CachePriority.normal,
        requestDate: DateTime.now().toUtc(),
        responseDate: DateTime.now().toUtc(),
        url: 'https://tile.example.test/1/2/3.png',
        statusCode: 200,
      );
      await store.set(response);
      final cached = await store.get('tile-1-2-3');
      expect(cached, isNotNull);
      expect(cached!.content, equals(<int>[1, 2, 3, 4]));
    } finally {
      await store?.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
