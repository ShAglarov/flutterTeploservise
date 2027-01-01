import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'list_revalidation.dart';
import 'offline_blob_store.dart';
import 'offline_resolver_domains.dart';
import 'local_reports_engine.dart';
import 'offline_whatsapp.dart';
import 'local_report_exports.dart';
import 'package:dio/dio.dart';
import '../models/cashier_attribution.dart';
import '../utils/app_logger.dart';
import '../models/legal_decision_version.dart';
import '../utils/io_error_checks.dart';
import '../utils/network_errors.dart';
import 'offline_cache_store.dart';
import 'retry_interceptor.dart';
import '../utils/directory_search.dart';

/// Ответ отдан из офлайн-кэша, а не сервером.
const offlineCacheExtraKey = 'offline_cache';

/// The caller publishes all pages atomically. Reads from cache are still allowed.
const deferSnapshotSaveKey = 'defer_snapshot_save';

/// Только открытая страница ПД и её сводка. Запись копии не задерживает показ.
const paymentWindowReadKey = 'payment_window_read';

/// Когда кэшированный ответ был получен с сервера (ISO 8601).
const offlineCacheSavedAtExtraKey = 'offline_cache_saved_at';

/// OFFLINE: чтение без сети для экранов, которые ходят в API напрямую.
///
/// - Успешный GET → ответ сохраняется в [OfflineCacheStore].
/// - GET не дошёл до сервера → отдаётся сохранённый ответ, а если его нет —
///   ответ, собранный [OfflineResolver] из предзагруженных записей.
/// - Сервер уже известен как недоступный → запрос не отправляется вовсе:
///   GET сразу получает кэш, остальные — мгновенную сетевую ошибку. Без
///   этого каждое действие без сети ждало connectTimeout (15 с), прежде чем
///   сработать offline-очередь.
///
/// Перехватчик стоит ПОСЛЕДНИМ: ошибки, которые до него дошли, уже прошли
/// через AuthInterceptor (обновление токена) и учтены в ServerReachability.
class OfflineCacheInterceptor extends Interceptor {
  final OfflineCacheStore Function() _store;
  final bool Function() _isServerUnreachable;

  final bool Function()? isUncertain;
  final bool Function()? isActive;
  final Future<void> Function(RequestOptions options)? revalidate;
  final Object Function()? sessionKey;
  // Для клиентов приложения первый показ имеет смысл только с получателем.
  // Отдельные клиенты с собственным наблюдением Drift сохраняют прежний режим.
  final bool requireListOwner;
  static const _backgroundKey = 'pulse_background_list_read';
  // One immediate first paint per list and complete snapshot. A manual
  // refresh, pagination request or reload after a write must see the server.
  final _openedLists = <String, (Object?, DateTime)>{};
  DateTime? _lastWrite;
  static const _initialLists = {
    // Открытые страницы передают ListRevalidation. Выбор из формы и другие
    // разовые запросы при доступном сервере получают его ответ напрямую.
    '/accounts', '/meters', '/benefits', '/subsidies', '/residents',
    '/announcements', '/debt-notices', '/tariffs', '/extra-services',
    '/org-requisites', '/gis/executors', '/whatsapp/campaigns',
    // Нет подписчика на корневой GET. Для домов читают путь с ID,
    // для показаний и дел используются другие выборки и карточки.
    // Корни нужны для обнаружения изменений в recordResponse.
    '/meter-readings', '/legal-cases', '/house-documents',
    '/house-works', '/work-plans', '/work-reports',
  };
  final bool Function(String path)? canRead;
  final bool Function()? canReadCachedCashAccounts;

  OfflineCacheInterceptor(this._store, this._isServerUnreachable, {
    this.isUncertain, this.canRead, this.isActive, this.revalidate,
    this.sessionKey, this.requireListOwner = false, this.canReadCachedCashAccounts,
  });

  /// Маршруты, которые в HTTP-кэш не пишутся:
  /// - авторизация и синхронизация — кэшировать нечего и нельзя;
  /// - профиль — у него свой кэш с привязкой к сессии (UserCacheService);
  /// - большие списки, которые и так лежат в Drift (инциденты, дома,
  ///   котельные) — их пересериализация на каждом обновлении карты дорога.
  static const _skipPrefixes = [
    '/auth', '/sync', '/health', '/users/me', '/permissions', '/locations/changes',
    // Статус может содержать одноразовый QR и устаревает при обрыве связи.
    '/whatsapp/session', '/whatsapp/proxy',
    // Контроль перед отправкой в ГИС и окончательные выгрузки требуют свежей проверки.
    '/gis/preflight', '/gis/export',
  ];
  static const _skipExact = {'/incidents', '/locations', '/boiler-houses'};

  /// Ответы крупнее этого не сохраняются (символы JSON).
  static const _maxBodyChars = 32 * 1024 * 1024;
  static const _snapshotKey = 'offline_cache_snapshot';
  static const _paymentKey = 'payment_window_owner';
  final _paymentReads = <String, _PaymentRead>{};
  static final _caseCard = RegExp(r'^/legal-cases/account/([0-9]+)(?:/new-cycle|/decision-file)?$');

  static DioException decisionUnavailable(RequestOptions request, {bool denied = false}) {
    final message = denied
        ? 'Нет доступа к решению суда.'
        : 'Актуальной копии решения суда на устройстве нет. При подключении обновите карточку и откройте файл заново.';
    final error = DioException(
      requestOptions: request,
      type: DioExceptionType.badResponse,
      response: Response(requestOptions: request, statusCode: denied ? 403 : 409, data: {'detail': message}),
      message: message,
    );
    error.stringBuilder = (_) => message;
    return error;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (isActive?.call() == false) {
      return handler.reject(DioException.requestCancelled(
          requestOptions: options, reason: 'Подключение уже закрыто', stackTrace: StackTrace.current));
    }
    final path = normalizePath(options);
    final background = options.extra[_backgroundKey] as _ListRead?;
    if (background != null && !background.accepts(options)) {
      return handler.reject(DioException.requestCancelled(
          requestOptions: options, reason: 'Запрос списка устарел', stackTrace: StackTrace.current));
    }
    final offline = _isServerUnreachable();
    final bypass = options.extra[offlineBypassExtraKey] == true;
    final read = options.method == 'GET' &&
        options.extra[offlineNoStoreExtraKey] != true &&
        options.extra[offlineSkipFallbackExtraKey] != true;
    if (options.method == 'GET' && options.responseType == ResponseType.bytes &&
        LegalDecisionVersion.accountForPath(path) != null) {
      if (canRead?.call(path) == false) {
        return handler.reject(decisionUnavailable(options, denied: true));
      }
      // Сохранить привязку к исходной базе также при транспортном повторе.
      options.extra.putIfAbsent(_snapshotKey, () => _store().version(path));
    } else if (options.method != 'GET' && _caseCard.hasMatch(path)) {
      options.extra[_snapshotKey] = _store().version(path);
    } else if (read && _shouldStore(path)) {
      options.extra[_snapshotKey] = _store().version(path);
    }
    if (read && options.extra[paymentWindowReadKey] == true &&
        (path == '/payment-documents' || path == '/payment-documents/statistics' ||
            OfflineResolver._docDetailsById.hasMatch(path)) &&
        options.responseType == ResponseType.json && options.extra[deferSnapshotSaveKey] != true &&
        ListRevalidation.of(options) == null) {
      final owner = _PaymentRead(path, options.baseUrl, cacheKey(options), _store(),
          sessionKey?.call(), options.extra[_snapshotKey]!);
      options.extra[_paymentKey] = owner;
    }
    // Повтор после сетевой ошибки сохраняет первоначальную сессию и версию.
    final payment = options.extra[_paymentKey] as _PaymentRead?;
    if (payment != null && !_canDeliver(payment, options)) {
      return handler.reject(_denied(options));
    }
    final uncertain = isUncertain?.call() == true;
    // При восстановлении сети не ждём освобождения Drift до отправки
    // запроса ПД. Быстрая попытка сохраняет обычный возврат к копии при сбое.
    if (read && !bypass && (offline || (uncertain && payment == null))) {
      final cached = await lookup(options);
      if (cached != null) return handler.resolve(cached);
    }
    if (read && !bypass && !offline && !uncertain &&
        options.responseType == ResponseType.json && revalidate != null &&
        _initialLists.contains(path) && canRead?.call(path) != false) {
      final local = await _firstPaint(options, path);
      if (local != null) return handler.resolve(local);
    }
    if (!offline || bypass) {
      if (payment != null && read) _paymentReads[payment.key] = payment;
      // The connection can fail between two pings even while Wi-Fi stays
      // connected. Limit only the first attempt of ordinary interactive reads.
      // A cache miss can retry with the original timeout on a reachable server.
      if (!bypass && read && (uncertain ||
          (isUncertain != null && options.extra[retrySkipExtraKey] != true &&
              (_shouldStore(path) || _skipExact.contains(path))))) {
        const fast = Duration(milliseconds: 2200);
        final connect = options.connectTimeout;
        final receive = options.receiveTimeout;
        if (connect != null && connect > fast) {
          options.extra[retryConnectTimeoutKey] = connect;
          options.connectTimeout = fast;
        }
        if (options.responseType == ResponseType.json && receive != null &&
            receive > fast && (receive <= const Duration(seconds: 30) || (uncertain && payment != null))) {
          options.extra[retryReceiveTimeoutKey] = receive;
          options.receiveTimeout = fast;
        }
        if (uncertain) options.extra[retrySkipExtraKey] = true;
      }
      return handler.next(options);
    }
    final shortCircuitOpts = options.copyWith(
      extra: {
        ...options.extra,
        offlineShortCircuitExtraKey: true,
      },
    );
    final miss = read && _shouldStore(path) && canRead?.call(path) != false;
    final failure = DioException(
      requestOptions: shortCircuitOpts,
      type: DioExceptionType.connectionError,
      error: createOfflineException('Сервер недоступен (offline)'),
      message: miss ? missingOfflineDataMessage : 'Нет подключения к интернету',
    );
    // Старые экраны могут выводить исключение строкой. Не включать сюда URL
    // и техническое описание ошибки. Тип ошибки сохраняется для очереди.
    failure.stringBuilder = (e) => e.message!;
    handler.reject(failure);
  }

  Future<Response?> _firstPaint(RequestOptions options, String path) async {
    try {
      final owner = ListRevalidation.of(options);
      if ((owner == null && requireListOwner) || owner?.cancelled == true) return null;
      final store = _store();
      final session = sessionKey?.call();
      final token = options.extra[_snapshotKey];
      final query = normalizedQuery(options);
      bool current() => owner?.cancelled != true && isActive?.call() != false &&
          sessionKey?.call() == session && token == _store().version(path) &&
          canRead?.call(path) != false;
      if (query.containsKey('search') || query.containsKey('q') ||
          (query['skip'] ?? '0') != '0' || (query['offset'] ?? '0') != '0' ||
          options.extra[deferSnapshotSaveKey] == true) {
        return null;
      }
      final updated = await store.warmedAt('all');
      if (updated == null || (session, updated) == _openedLists[path] ||
          DateTime.now().difference(updated) > const Duration(minutes: 30) ||
          (_lastWrite != null && !updated.isAfter(_lastWrite!))) {
        return null;
      }
      _openedLists[path] = (session, updated);
      final result = await OfflineResolver.resolve(store, path, query);
      if (result == null || !current()) {
        return null;
      }
      if (!_isServerUnreachable()) {
        final read = _ListRead(options, current, updated, result);
        owner?.start(current);
        final refresh = options.copyWith(
          extra: {
            ...options.extra, _backgroundKey: read,
            offlineSkipFallbackExtraKey: true, retrySkipExtraKey: true,
          },
          queryParameters: Map<String, dynamic>.of(options.queryParameters),
          headers: Map<String, dynamic>.of(options.headers),
        );
        unawaited(revalidate!(refresh).catchError((Object e) {
          logDebug('Не удалось обновить $path в фоне: $e');
        }).whenComplete(() {
          if (!read.published) owner?.cancel();
        }));
      }
      return _response(options, result, updated);
    } catch (e) {
      logDebug('Первый локальный показ $path пропущен: $e');
      return null;
    }
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) async {
    try {
      await recordResponse(response);
      handler.next(response);
    } on DioException catch (error) {
      handler.reject(error);
    }
  }

  Future<void> recordResponse(Response response) async {
    final options = response.requestOptions;
    final path = normalizePath(options);
    if (options.method == 'GET' && options.responseType == ResponseType.bytes &&
        LegalDecisionVersion.accountForPath(path) != null) {
      if (!await _acceptDecision(response, path)) {
        throw decisionUnavailable(options);
      }
      return;
    }
    final payment = options.extra[_paymentKey] as _PaymentRead?;
    if (payment != null && !_canDeliver(payment, options)) {
      _finishPayment(payment);
      throw _denied(options);
    }
    if (options.method == 'GET' && path.startsWith('/payment-documents') &&
        response.statusCode == 200 && CashierAttribution.filtered(options.queryParameters)) {
      final values = response.headers[CashierAttribution.header];
      // Never display or cache an unconfirmed selection, even if the server
      // returned a successful status. This is not a network retry or a logout.
      try {
        CashierAttribution.verify(options.queryParameters, values?.singleOrNull);
      } on CashierFilterMismatch catch (mismatch) {
        if (payment != null) _finishPayment(payment);
        final error = DioException.requestCancelled(
          requestOptions: options, reason: mismatch, stackTrace: StackTrace.current,
        );
        error.stringBuilder = (_) => mismatch.message;
        throw error;
      }
    }
    if (payment != null) {
      if (response.statusCode == 200 && response.extra[offlineCacheExtraKey] != true &&
          options.extra[offlineNoStoreExtraKey] != true && options.extra[deferSnapshotSaveKey] != true &&
          response.data is Map && (payment.path.endsWith('/statistics') ||
              (OfflineResolver._docDetailsById.hasMatch(payment.path)
                  ? response.data['id']?.toString() == OfflineResolver._docDetailsById.firstMatch(payment.path)![1]
                  : response.data['items'] is List))) {
        // До первого await фиксируем JSON без ссылок на изменяемые строки
        // экрана. Заголовки запроса и токен доступа не попадают в задачу.
        unawaited(_savePayment(payment, response.data));
      } else {
        _finishPayment(payment);
      }
      return;
    }
    if (isActive?.call() == false) return;
    if (const {'POST', 'PUT', 'PATCH', 'DELETE'}.contains(options.method) &&
        _initialLists.any((p) => path == p || path.startsWith('$p/'))) {
      _lastWrite = DateTime.now();
    }
    if (options.method != 'GET' && _caseCard.hasMatch(path) &&
        options.headers['X-Offline-Write'] == null && response.data is Map &&
        (response.statusCode ?? 0) >= 200 && (response.statusCode ?? 0) < 300) {
      // При отправке очереди состояние публикует acceptMutation.
      try {
        final store = _store();
        final token = options.extra[_snapshotKey];
        if (token != null && isActive?.call() != false && canRead?.call(path) != false) {
          await store.saveIfCurrent(path, token, () async {
            final account = int.parse(_caseCard.firstMatch(path)![1]!);
            await store.absorbLegalCase(account, response.data);
            await store.invalidateHttpByPathPrefix('/legal-cases');
          });
        }
      } catch (error) {
        logDebug('Не удалось обновить локальную карточку дела: $error');
      }
    }
    if (options.method.toUpperCase() == 'GET' &&
        (response.statusCode ?? 0) >= 200 && (response.statusCode ?? 0) < 300 &&
        response.extra[offlineCacheExtraKey] != true &&
        options.extra[deferSnapshotSaveKey] != true &&
        options.extra[offlineNoStoreExtraKey] != true &&
        _shouldStore(normalizePath(options))) {
      if (options.responseType == ResponseType.bytes && response.data is List<int> &&
          response.statusCode == 200 && !options.headers.containsKey('Range')) {
        await _saveBytes(response);
      } else if (options.responseType == ResponseType.json &&
          (response.data is Map || response.data is List)) {
        // Этот же путь вызывается после успешного повтора 401. Не запускаем
        // ещё один GET и не доставляем повторно результат одного запроса.
        final read = options.extra[_backgroundKey] as _ListRead?;
        if (read != null && (!read.accepts(options) || !read.isListResponse(response))) return;
        final saved = await _save(response);
        if (read != null && saved && read.accepts(options)) {
          read.published = true;
          read.owner?.publish(response);
        }
      }
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    // Во время промежуточных ретраев RetryInterceptor не подменяем сбой
    // кэшем — даём повторам шанс получить свежие данные с сервера.
    if (options.extra[offlineSkipFallbackExtraKey] == true) {
      return handler.next(err);
    }
    final payment = options.extra[_paymentKey] as _PaymentRead?;
    if (payment != null) _finishPayment(payment);
    if (options.method.toUpperCase() == 'GET' && isNetworkError(err)) {
      final cached = await lookup(options);
      if (cached != null) return handler.resolve(cached);
      if (options.extra[offlineBypassExtraKey] != true &&
          options.extra[offlineNoStoreExtraKey] != true &&
          err.response == null && _shouldStore(normalizePath(options)) &&
          canRead?.call(normalizePath(options)) != false) {
        final failure = err.copyWith(message: missingOfflineDataMessage);
        failure.stringBuilder = (_) => missingOfflineDataMessage;
        return handler.next(failure);
      }
    }
    handler.next(err);
  }

  DioException _denied(RequestOptions options) => DioException.requestCancelled(
    requestOptions: options, reason: 'Изменился доступ к документам', stackTrace: StackTrace.current,
  );

  bool _sameReader(_PaymentRead read) => isActive?.call() != false &&
      sessionKey?.call() == read.session && identical(_store(), read.store) &&
      canRead?.call(read.path) != false;

  bool _canDeliver(_PaymentRead read, RequestOptions options) =>
      options.method == 'GET' && options.cancelToken?.isCancelled != true &&
      read.baseUrl == options.baseUrl && read.key == cacheKey(options) && _sameReader(read);

  void _finishPayment(_PaymentRead read) {
    if (identical(_paymentReads[read.key], read)) _paymentReads.remove(read.key);
  }

  Future<void> _savePayment(_PaymentRead read, Object body) async {
    bool current() => identical(_paymentReads[read.key], read) && _sameReader(read) &&
        read.token == read.store.version(read.path);
    try {
      if (!current()) return;
      final encoded = jsonEncode(body);
      if (encoded.length > _maxBodyChars) return;
      final detail = OfflineResolver._docDetailsById.hasMatch(read.path);
      final legalVersion = detail && canRead?.call('/legal-cases') != false
          ? read.store.version('/legal-cases') : null;
      await read.store.saveIfCurrent(read.path, read.token, () async {
        if (!current()) throw const _ObsoleteList();
        if (read.path == '/payment-documents') {
          final rows = OfflineResolver.paymentDocRecords(jsonDecode(encoded)['items'] as List);
          final complete = await _saveDocuments(read.store, rows);
          if (!current()) throw const _ObsoleteList();
          // Сохраняем остальные строки, но не устаревший HTTP-ответ целиком.
          if (!complete) return;
        }
        await read.store.putHttp(read.key, read.path, encoded, 200);
        // Detail responses also carry the legal case. Keep the two writes in
        // one transaction and do not resurrect a revoked or superseded case.
        if (detail) {
          if (!current()) throw const _ObsoleteList();
          final data = jsonDecode(encoded) as Map<String, dynamic>;
          await OfflineResolver.absorb(read.store, read.path, const {}, data);
          if (data['legal_case'] is Map && data['account_id'] is int) {
            bool legalCurrent() => legalVersion != null &&
                legalVersion == read.store.version('/legal-cases') &&
                canRead?.call('/legal-cases') != false;
            if (!legalCurrent()) throw const _ObsoleteList();
            await read.store.absorbLegalCase(data['account_id'], data['legal_case']);
            if (!legalCurrent()) throw const _ObsoleteList();
          }
        }
        if (!current()) throw const _ObsoleteList();
      });
    } on _ObsoleteList {
      // Смена прав, новый запрос или WS во время записи откатывают обе копии.
    } catch (error) {
      logDebug('Копия окна ПД не сохранена: ${error.runtimeType}');
    } finally {
      _finishPayment(read);
    }
  }

  // Две выборки с разными фильтрами могут содержать один и тот же документ.
  // Сверяем только ключи страницы, без сканирования истории всего дома.
  Future<bool> _saveDocuments(OfflineCacheStore store, List<OfflineRecord> rows) async {
    if (rows.isEmpty) return true;
    var complete = true;
    const collection = OfflineCollections.paymentDocument;
    final pending = await store.pendingMutationIds(collection);
    final db = store.database;
    for (var start = 0; start < rows.length; start += 200) {
      final page = {for (final row in rows.skip(start).take(200)) row.id: row};
      final total = page.length;
      page.removeWhere((id, _) => pending.contains(int.tryParse(id)));
      if (page.isEmpty) {
        complete = false;
        continue;
      }
      final local = await (db.select(db.cachedRecords)
            ..where((r) => r.collection.equals(collection))
            ..where((r) => r.recordId.isIn(page.keys)))
          .get();
      for (final record in local) {
        final data = jsonDecode(record.body);
        final old = DateTime.tryParse('${data['updated_at']}');
        final incoming = DateTime.tryParse('${page[record.recordId]!.json['updated_at']}');
        if (data['_local_pending'] == true || old != null && (incoming == null || old.isAfter(incoming))) {
          page.remove(record.recordId);
        }
      }
      if (page.length != total) complete = false;
      await store.putRecords(collection, page.values.toList());
    }
    return complete;
  }

  bool _shouldStore(String path) {
    if (_skipExact.contains(path)) return false;
    for (final p in _skipPrefixes) {
      if (path == p || path.startsWith('$p/')) return false;
    }
    return true;
  }

  Future<bool> _save(Response response) async {
    try {
      final options = response.requestOptions;
      final path = normalizePath(options);
      final encoded = jsonEncode(response.data);
      if (encoded.length > _maxBodyChars) return false;
      final store = _store();
      final token = options.extra[_snapshotKey];
      if (token == null) return false;
      final read = options.extra[_backgroundKey] as _ListRead?;
      final owner = ListRevalidation.of(options);
      final query = normalizedQuery(options);
      final session = owner == null ? null : sessionKey?.call();
      bool current() => owner == null || (!owner.cancelled && isActive?.call() != false &&
          sessionKey?.call() == session && token == _store().version(path) &&
          canRead?.call(path) != false);
      if (!current()) return false;
      dynamic visible = response.data;
      final saved = await store.saveIfCurrent(path, token, () async {
        if (read != null &&
            (await store.warmedAt('all') != read.warmedAt || !read.accepts(options))) {
          throw const _ObsoleteList();
        }
        // В HTTP-кэше остаётся точный ответ. При ручном и фоновом обновлении
        // сохраняем в Drift и списке правки из очереди, включая удаления.
        if (owner != null) {
          visible = await _ListRead.withPending(store, owner, path, query, visible, read?.local);
        }
        await store.putHttp(cacheKey(options), path, encoded, response.statusCode ?? 200);
        await OfflineResolver.absorb(store, path, query, visible);
        if (!current() || (read != null && !read.accepts(options))) throw const _ObsoleteList();
        final data = visible;
        if (data is! Map) return;
        final card = _caseCard.firstMatch(path);
        final embedded = data['legal_case'] is Map && data['account_id'] is int &&
            OfflineResolver._docDetailsById.hasMatch(path);
        if ((card != null || embedded) && isActive?.call() != false && canRead?.call('/legal-cases') != false) {
          await store.absorbLegalCase(
            card == null ? data['account_id'] : int.parse(card[1]!),
            card == null ? data['legal_case'] : data,
          );
        }
      });
      if (!saved || !current()) return false;
      if (owner != null) response.data = visible;
      return true;
    } on _ObsoleteList {
      // Транзакция откатилась при смене контекста во время записи.
      return false;
    } catch (e) {
      logDebug('⚠️ [OfflineCache] save skipped: $e');
      return false;
    }
  }

  bool _authorized(OfflineCacheStore store, RequestOptions options, String path) =>
      isActive?.call() != false && canRead?.call(path) != false &&
      identical(_store(), store) && options.extra[_snapshotKey] == store.version(path);

  static String _decisionKey(RequestOptions options, LegalDecisionVersion version) =>
      version.key(options.uri.host, inline: normalizedQuery(options)['inline'] == 'true');

  Future<bool> _acceptDecision(Response response, String path) async {
    final options = response.requestOptions;
    final version = options.extra[LegalDecisionVersion.extra];
    if (version is! LegalDecisionVersion ||
        version.accountId != LegalDecisionVersion.accountForPath(path)) {
      return false;
    }
    try {
      final store = _store();
      if (!_authorized(store, options, path)) return false;
      final data = response.data;
      if (response.statusCode == 200 && data is List<int> &&
          !options.headers.containsKey('Range') && response.extra[offlineCacheExtraKey] != true &&
          options.extra[offlineNoStoreExtraKey] != true && options.extra[deferSnapshotSaveKey] != true) {
        await store.saveIfCurrent(path, options.extra[_snapshotKey]!, () async {
          if (!await store.decisionIsCurrent(version) || !_authorized(store, options, path)) return;
          await OfflineBlobStore(store.database).put(
            _decisionKey(options, version),
            data is Uint8List ? data : Uint8List.fromList(data),
            mimeType: response.headers.value('content-type'),
            name: response.headers.value('content-disposition'),
          );
        });
      }
      // Поздний GET не должен попасть и в открытый просмотрщик.
      return await store.decisionIsCurrent(version) && _authorized(store, options, path);
    } catch (error) {
      logDebug('Не удалось проверить актуальность решения суда: $error');
      return false;
    }
  }

  Future<void> _saveBytes(Response response) async {
    try {
      final options = response.requestOptions;
      final path = normalizePath(options);
      final store = _store();
      final token = options.extra[_snapshotKey];
      if (token == null) return;
      final bytes = response.data as List<int>;
      await store.saveIfCurrent(path, token, () =>
        OfflineBlobStore(store.database).put('http:${cacheKey(options)}',
          bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
          mimeType: response.headers.value('content-type'),
          name: response.headers.value('content-disposition')));
    } catch (e) {
      logDebug('Offline binary cache write skipped: $e');
    }
  }

  Future<Response?> lookup(RequestOptions options) async {
    final payment = options.extra[_paymentKey] as _PaymentRead?;
    if (payment == null) return _lookup(options);
    if (!_canDeliver(payment, options)) return null;
    final cached = await _lookup(options);
    if (cached != null) {
      _finishPayment(payment);
      if (!_canDeliver(payment, options) || payment.token != payment.store.version(payment.path)) return null;
    }
    return cached;
  }

  Future<Response?> _lookup(RequestOptions options) async {
    try {
      final store = _store();
      final path = normalizePath(options);
      if (options.extra[offlineNoStoreExtraKey] == true ||
          options.extra[offlineBypassExtraKey] == true ||
          _skipPrefixes.any((p) => path == p || path.startsWith('$p/')) ||
          canRead?.call(path) == false) {
        return null;
      }
      final token = options.extra[_snapshotKey];
      if (token != null && token != store.version(path)) return null;
      final query = normalizedQuery(options);
      final hideDesks = path.startsWith('/payment-documents') &&
          canReadCachedCashAccounts?.call() == false;
      if (hideDesks && query.containsKey('cash_account_id')) return null;
      if (options.responseType == ResponseType.bytes) {
        if (options.headers.containsKey('Range')) return null;
        final generated = await localReportExport(store, path, query, hideDesks: hideDesks);
        if (generated != null) {
          final result = _response(options, generated, await store.warmedAt('all'));
          result.headers.set('content-type', (path.startsWith('/receipts/') || path == '/payment-documents/export/pdf')
              ? 'application/pdf'
              : path.endsWith('/export')
              ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
              : switch (query['format']) {
                  'pdf' => 'application/pdf',
                  'csv' => 'text/csv; charset=utf-8',
                  _ => 'application/json',
                });
          return result;
        }
        if (hideDesks && path == '/payment-documents/reports/payments-register/export') return null;
        final files = OfflineBlobStore(store.database);
        final account = LegalDecisionVersion.accountForPath(path);
        final OfflineBlob? blob;
        if (account != null) {
          final version = options.extra[LegalDecisionVersion.extra];
          if (version is! LegalDecisionVersion || version.accountId != account ||
              !_authorized(store, options, path)) {
            return null;
          }
          blob = await files.get(_decisionKey(options, version));
          if (blob == null || !await store.decisionIsCurrent(version) ||
              !_authorized(store, options, path)) {
            return null;
          }
        } else {
          blob = await files.get('http:${cacheKey(options)}');
        }
        if (blob == null) return null;
        final response = _response(options, blob.bytes, blob.savedAt);
        if (blob.mimeType != null) response.headers.set('content-type', blob.mimeType!);
        if (blob.name != null) response.headers.set('content-disposition', blob.name!);
        return response;
      }
      if (options.responseType != ResponseType.json) return null;

      // Сохраняем полную историю карточки, пока в списке ПД не появилась
      // более новая версия. Время получения HTTP-ответа не задаёт версию ПД.
      final details = OfflineResolver._docDetailsById.firstMatch(path);
      final preferHttpFirst = details != null || path == '/payment-documents/cashier-filters' ||
          ((path == '/payment-documents/periods' || path == '/payment-documents/locations') &&
            await store.warmedAt('payment_documents_full') == null);
      if (preferHttpFirst) {
        final exactEntry = await store.getHttp(cacheKey(options));
        if (exactEntry != null) {
          final data = jsonDecode(exactEntry.body);
          final stale = details != null && data is Map<String, dynamic> &&
              await _hasNewerPaymentRecord(store, details[1]!, data['updated_at']);
          if (!stale) {
            if (details != null && data is Map<String, dynamic>) {
              await OfflineResolverDomains.applyPenalties(store, int.parse(details[1]!), data,
                  savedAt: exactEntry.savedAt);
            }
            logDebug('📴 [OfflineCache] Served cached exact: $path (saved ${exactEntry.savedAt})');
            return _response(options, data, exactEntry.savedAt, statusCode: exactEntry.statusCode);
          }
        }
      }

      // Сначала — собранное из предзагруженных записей: они обновляются
      // и правками без сети, а сохранённый ответ застыл на момент запроса.
      final resolved = await OfflineResolver.resolve(store, path, query);
      if (resolved != null) {
        final savedAt = await store.warmedAt('all') ??
            await store.warmedAt(OfflineResolver.sectionForPath(path));
        logDebug('📴 [OfflineCache] Resolved offline: $path');
        return _response(options, resolved, savedAt);
      }

      if (preferHttpFirst) return null;
      final entry = await store.getHttp(cacheKey(options));
      if (entry != null) {
        logDebug('📴 [OfflineCache] Served cached: $path (saved ${entry.savedAt})');
        return _response(options, jsonDecode(entry.body), entry.savedAt,
            statusCode: entry.statusCode);
      }
    } catch (e) {
      logDebug('⚠️ [OfflineCache] lookup failed: $e');
    }
    return null;
  }

  static Future<bool> _hasNewerPaymentRecord(
      OfflineCacheStore store, String id, Object? updatedAt) async {
    final cardVersion = DateTime.tryParse(updatedAt?.toString() ?? '');
    if (cardVersion == null) return false;
    final row = await store.getRecord(OfflineCollections.paymentDocument, id);
    final rowVersion = DateTime.tryParse(row?['updated_at']?.toString() ?? '');
    return rowVersion != null && rowVersion.isAfter(cardVersion);
  }

  Response _response(RequestOptions options, Object? data, DateTime? savedAt,
      {int statusCode = 200}) {
    if (data is Map && normalizePath(options).startsWith('/payment-documents') &&
        canReadCachedCashAccounts?.call() == false) {
      // Copy only the payment fields. Do not modify the stored response
      // or remove cashier identity, which belongs to the payment history.
      Map<String,dynamic> strip(Map item) => Map<String,dynamic>.from(item)
        ..remove('cash_account_name')
        ..remove('cash_account_id');
      final body = Map<String,dynamic>.from(data);
      for (final field in const ['by_cash_account', 'cash_accounts']) {
        if (body.containsKey(field)) body[field] = <Map<String,dynamic>>[];
      }
      if (body['accepted_by'] case final Map who) body['accepted_by'] = strip(who);
      for (final field in const ['rows','ledger','operations']) {
        if (body[field] case final List items) {
          body[field] = items.whereType<Map>().map(strip).toList();
        }
      }
      data = body;
    }
    return Response(
      requestOptions: options,
      data: data,
      statusCode: statusCode,
      headers: CashierAttribution.filtered(options.queryParameters) &&
          normalizePath(options).startsWith('/payment-documents')
          ? Headers.fromMap({CashierAttribution.header: [CashierAttribution.signature(options.queryParameters)]})
          : null,
      extra: {
        offlineCacheExtraKey: true,
        if (savedAt != null) offlineCacheSavedAtExtraKey: savedAt.toIso8601String(),
      },
    );
  }

  /// Путь запроса относительно `/api/v1`, без завершающего `/`.
  static String normalizePath(RequestOptions options) {
    final uri = options.uri;
    var path = uri.path;
    final basePath = Uri.tryParse(options.baseUrl)?.path ?? '';
    if (basePath.isNotEmpty && basePath != '/' && path.startsWith(basePath)) {
      path = path.substring(basePath.length);
    }
    while (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return path.isEmpty ? '/' : path;
  }

  /// Query без служебного `device_id` (его добавляет AuthInterceptor, и он
  /// не влияет на данные).
  static Map<String, String> normalizedQuery(RequestOptions options) {
    final all = options.uri.queryParametersAll;
    final result = <String, String>{};
    for (final key in all.keys.toList()..sort()) {
      if (key == 'device_id') continue;
      result[key] = all[key]!.join(',');
    }
    return result;
  }

  static String cacheKey(RequestOptions options) {
    final host = Uri.tryParse(options.baseUrl)?.host ?? '';
    final params = normalizedQuery(options);
    if (CashierAttribution.filtered(params) && normalizePath(options).startsWith('/payment-documents')) {
      // Only validated responses enter this namespace. Legacy HTTP pages
      // lack a server acknowledgement and cannot be served as filtered.
      return 'GET cashier-v1 $host${normalizePath(options)}?${Uri(queryParameters: params).query}';
    }
    final query = params
        .entries
        .map((e) => '${e.key}=${e.value}')
        .join('&');
    return 'GET $host${normalizePath(options)}?$query';
  }
}

class _PaymentRead {
  _PaymentRead(this.path, this.baseUrl, this.key, this.store, this.session, this.token);
  final String path;
  final String baseUrl;
  final String key;
  final OfflineCacheStore store;
  final Object? session;
  final Object token;
}

/// Маркер сохраняется в extra при повторе с новым JWT. В отличие от ключа
/// HTTP-кэша здесь важен весь адрес сервера, включая схему и порт.
class _ListRead {
  _ListRead(RequestOptions options, this.current, this.warmedAt, this.local)
      : key = _key(options), owner = ListRevalidation.of(options);

  final DateTime warmedAt;
  final Object local;

  final (String, String, String) key;
  final ListRevalidation? owner;
  final bool Function() current;
  bool published = false;

  static (String, String, String) _key(RequestOptions options) => (
    options.baseUrl,
    OfflineCacheInterceptor.normalizePath(options),
    jsonEncode(OfflineCacheInterceptor.normalizedQuery(options)),
  );

  bool accepts(RequestOptions options) =>
      !published && options.method == 'GET' && identical(owner, ListRevalidation.of(options)) &&
      key == _key(options) && current();

  bool isListResponse(Response response) {
    final data = response.data;
    final page = local is Map;
    final rows = page && data is Map ? data['items'] : data;
    return response.statusCode == 200 && page == (data is Map) &&
        rows is List && rows.every((row) => row is Map<String, dynamic>);
  }

  // Для /accounts и /announcements объединением уже занимаются владельцы
  // списка. Здесь используем именно отфильтрованный снимок первого показа.
  static Future<dynamic> withPending(
    OfflineCacheStore store,
    ListRevalidation owner,
    String path,
    Map<String, String> query,
    dynamic data,
    Object? local,
  ) async {
    final collection = const {
      '/tariffs': OfflineCollections.tariff,
      '/extra-services': OfflineCollections.extraService,
      '/org-requisites': OfflineCollections.orgRequisites,
      '/benefits': OfflineCollections.benefit,
      '/debt-notices': OfflineCollections.debtNotice,
      '/subsidies': OfflineCollections.subsidy,
      '/meters': OfflineCollections.meter,
      '/gis/executors': OfflineCollections.gisExecutor,
    }[path];
    if (collection == null) return data;
    final remote = data is Map ? data['items'] : data;
    if (remote is! List) return data;
    final pending = await store.pendingMutationIds(collection);
    if (pending.isEmpty) return data;
    final snapshot = local ?? await OfflineResolver.resolve(store, path, query);
    final first = snapshot is Map ? snapshot['items'] : snapshot;
    final rows = [
      if (first is List)
        for (final row in first.whereType<Map<String, dynamic>>())
          if (pending.contains(row['id'])) row,
      for (final row in remote.cast<Map<String, dynamic>>())
        if (!pending.contains(row['id'])) row,
    ];
    // Не сдвигать серверный offset из-за вставки или удаления в локальной очереди.
    owner.localDelta = rows.length - remote.length;
    return data is Map ? <String, dynamic>{...data, 'items': rows} : rows;
  }
}

class _ObsoleteList implements Exception {
  const _ObsoleteList();
}

/// Пометка запроса, ответ на который в HTTP-кэш не пишется — например,
/// страницы предзагрузки: они сохраняются как записи, а не как ответы.
const offlineNoStoreExtraKey = 'offline_no_store';

/// Пометка запроса, который должен идти в сеть даже при известной
/// недоступности сервера (проверки связи, явное «Повторить»).
const offlineBypassExtraKey = 'offline_bypass';

/// Сборка ответов API из предзагруженных записей.
///
/// Повторяет фильтры сервера ровно настолько, насколько их используют
/// экраны. Возвращает `null`, если коллекция не предзагружена — тогда
/// перехватчик пробует HTTP-кэш.
class OfflineResolver {
  static final _accountById = RegExp(r'^/accounts/(\d+)$');
  static final _docsByAccount = RegExp(r'^/payment-documents/by-account/(\d+)$');
  static final _docDetailsById = RegExp(r'^/payment-documents/(\d+)/details$');
  static final _docOperationsById = RegExp(r'^/payment-documents/(\d+)/operations$');
  static final _locationById = RegExp(r'^/locations/(\d+)$');
  static final _boilerHouseById = RegExp(r'^/boiler-houses/(\d+)$');
  static final _mcById = RegExp(r'^/management-companies/([^/]+)$');
  static final _userById = RegExp(r'^/users/(\d+)$');

  static String sectionForPath(String path) {
    if (path.startsWith('/payment-documents')) return 'payment_documents';
    if (path.startsWith('/accounts')) return 'accounts';
    if (path.startsWith('/locations')) return 'locations';
    if (path.startsWith('/boiler-houses')) return 'boiler_houses';
    if (path.startsWith('/management-companies')) return 'management_companies';
    if (path.startsWith('/users')) return 'users';
    return 'all';
  }

  static Future<bool> _hasOrWarmed(
    OfflineCacheStore store,
    String collection,
    String section,
  ) async {
    if (await store.hasCollection(collection)) return true;
    if (await store.warmedAt(section) != null) return true;
    return await store.warmedAt('all') != null;
  }

  static Future<Object?> resolve(
    OfflineCacheStore store,
    String path,
    Map<String, String> query,
  ) async {
    if (path.startsWith('/whatsapp/') && OfflineWhatsapp.supports(path)) {
      return OfflineWhatsapp.resolve(store, path, query);
    }
    if (path == '/payment-documents/cashier-filters') {
      return LocalReportsEngine.cashierDirectory(store);
    }
    final domain = await OfflineResolverDomains.resolve(store, path, query);
    if (domain != null) return domain;
    final report = await LocalReportsEngine.resolve(store, path, query);
    if (report != null) return report;
    if (path == '/org-requisites/default') {
      return store.getDefaultOrgRequisites();
    }
    if (path == '/org-requisites') {
      if (!await _hasOrWarmed(store, OfflineCollections.orgRequisites, 'org_requisites')) {
        return null;
      }
      final rows = await store.getRecords(OfflineCollections.orgRequisites);
      return rows.where((r) => r['id'] != null).toList();
    }
    if (path == '/tariffs') {
      if (!await _hasOrWarmed(store, OfflineCollections.tariff, 'tariffs')) return null;
      return store.getRecords(OfflineCollections.tariff);
    }
    if (path == '/extra-services') {
      if (!await _hasOrWarmed(store, OfflineCollections.extraService, 'tariffs')) {
        return null;
      }
      final rows = await store.getRecords(OfflineCollections.extraService);
      return {'items': rows, 'total': rows.length};
    }
    if (path == '/payment-documents/reports/cashier-shift') {
      // Для диапазона и фильтров нужна точная запись HTTP-кэша.
      if (query.keys.any((key) => key != 'shift_date')) return null;
      final dateKey = (query['shift_date'] ?? '').isNotEmpty
          ? query['shift_date']!
          : 'today';
      return store.getRecord(OfflineCollections.cashierShift, dateKey);
    }

    if (path == '/accounts' || path == '/accounts/count') {
      if (!await _hasOrWarmed(store, OfflineCollections.account, 'accounts')) return null;
      final rows = await OfflineResolverDomains.accountsInScope(store, query, page: path == '/accounts');
      return path == '/accounts/count' ? rows.length : rows;
    }

    if (_accountById.firstMatch(path) case final m?) {
      return store.getRecord(OfflineCollections.account, m.group(1)!);
    }

    if (path == '/payment-documents') {
      if (!await store.hasCollection(OfflineCollections.paymentDocument) && await store.warmedAt('payment_documents_full') == null) {
        return null;
      }
      final filtered = CashierAttribution.filtered(query);
      var rows = await OfflineResolverDomains.paymentDocuments(
        store, filtered ? {...query, 'latest_only': 'false'} : query,
      );
      if (filtered) {
        final matched = await LocalReportsEngine.filterDocuments(store, query, rows);
        if (matched == null) return null;
        rows = query['latest_only'] != 'false' &&
            const {'period', 'period_date', 'period_from','period_to'}.every((key) => query[key] == null)
            ? _latestDocs(matched) : matched;
      }
      rows = _filterDocs(rows, query);
      if (rows.isEmpty && await store.warmedAt('payment_documents_full') == null &&
          await _shouldDeferEmptyPaymentDocsToHttpCache(store, query)) {
        return null;
      }
      _sortDocs(rows, query);
      final skip = int.tryParse(query['skip'] ?? '') ?? 0;
      final limit = int.tryParse(query['limit'] ?? '') ?? 100;
      // ВАЖНО: явная типизация <String, dynamic> и <Map<String, dynamic>> —
      // без неё Dart выводит `_Map<String, Object>`, и экраны с
      // `response.data as Map<String, dynamic>` падают в TypeError!
      return <String, dynamic>{
        'items': <Map<String, dynamic>>[...rows.skip(skip).take(limit)],
        'total': rows.length,
        'skip': skip,
        'limit': limit,
      };
    }

    if (_docsByAccount.firstMatch(path) case final m?) {
      if (!await _hasOrWarmed(
          store, OfflineCollections.paymentDocument, 'payment_documents')) {
        return null;
      }
      final accountId = int.parse(m.group(1)!);
      final rows = await store.getRecords(OfflineCollections.paymentDocument,
          parentId: accountId);
      rows.sort((a, b) => '${b['period_date']}'.compareTo('${a['period_date']}'));
      return rows;
    }

    if (path == '/payment-documents/statistics') {
      if (!await store.hasCollection(OfflineCollections.paymentDocument) && await store.warmedAt('payment_documents_full') == null) {
        return null;
      }
      final filtered = CashierAttribution.filtered(query);
      var rows = await OfflineResolverDomains.paymentDocuments(
        store, filtered ? {...query, 'latest_only':'false'} : query,
      );
      List<Map<String,dynamic>>? balances;
      if (filtered) {
        final matched = await LocalReportsEngine.filterDocuments(store, query, rows);
        if (matched == null) return null;
        final accounts = matched.map((d) => d['account_id'] ?? d['id']).toSet();
        balances = _filterDocs(_latestDocs(rows.where((d) => accounts.contains(d['account_id'] ?? d['id']))), query);
        rows = _filterDocs(matched, query);
      } else {
        rows = _filterDocs(rows, query);
      }
      if (rows.isEmpty && await store.warmedAt('payment_documents_full') == null &&
          await _shouldDeferEmptyPaymentDocsToHttpCache(store, query)) {
        return null;
      }
      double totalDebt = 0;
      double totalCharged = 0;
      double totalPaid = 0;
      var debtorsCount = 0;
      var overpaidCount = 0;
      for (final d in rows) {
        totalCharged += _num(d['total_charged']);
        totalPaid += _num(d['total_paid']);
      }
      for (final d in balances ?? rows) {
        final debt = _num(d['total_debt_end']);
        totalDebt += debt;
        if (filtered ? debt >= 0.005 : debt > 0.01) debtorsCount++;
        if (filtered ? debt <= -0.005 : debt < -0.01) overpaidCount++;
      }
      return <String, dynamic>{
        'total_count': rows.length,
        if (filtered) 'count': rows.length,
        if (CashierAttribution.filtered(query))
          'matched_paid': rows.fold<int>(0, (sum, row) => sum + (_num(row['matched_paid']) * 100).round()) / 100,
        'debtors_count': debtorsCount,
        'overpaid_count': overpaidCount,
        'total_debt': totalDebt,
        'total_charged': totalCharged,
        'total_paid': totalPaid,
      };
    }

    if (path == '/locations' || path == '/locations/count') {
      final data = await store.locationResponse(query, count: path == '/locations/count');
      if (((data is List && data.isEmpty) || data == 0) &&
          await store.warmedAt('locations') == null && await store.warmedAt('all') == null &&
          await store.locationResponse(const {'off_balance': 'all'}, count: true) == 0) {
        return null;
      }
      return data;
    }
    if (_locationById.firstMatch(path) case final m?) {
      final targetId = int.tryParse(m.group(1)!);
      if (targetId != null) return store.locationResponse(const {}, id: targetId);
    }

    if (path == '/boiler-houses' || path == '/boiler-houses/count') {
      final rows = await store.getBoilerHousesAsApiJson();
      if (rows.isEmpty) return null;
      final search = AddressSearchQuery(query['q'] ?? query['search'] ?? '');
      final matches = search.isEmpty ? rows : search.ranked(
        rows, (r) => r['address']?.toString() ?? '',
        extra: (r) => [r['site_manager']?.toString(), r['site_number']?.toString()],
      );
      return path.endsWith('/count') ? matches.length : _page(matches, query);
    }
    if (_boilerHouseById.firstMatch(path) case final m?) {
      final targetId = int.tryParse(m.group(1)!);
      if (targetId != null) {
        final rows = await store.getBoilerHousesAsApiJson();
        for (final r in rows) {
          if (_int(r['id']) == targetId) return r;
        }
      }
    }

    if (_docDetailsById.firstMatch(path) case final m?) {
      final doc = await store.getRecord(OfflineCollections.paymentDocument, m.group(1)!);
      if (doc != null) {
        final details = buildFallbackDocDetails(doc);
        await OfflineResolverDomains.applyPenalties(store, int.parse(m[1]!), details);
        // В списке ПД нет приглашения. При первом открытии без сети
        // персональный QR берём из отдельно предзагруженного Л/С.
        final accountId = _int(doc['account_id']);
        if (accountId != null && _inviteToken(doc).isEmpty) {
          final account = await store.getRecord(OfflineCollections.account, '$accountId');
          if (account != null && _int(account['id']) == accountId) {
            final token = _inviteToken(account);
            if (token.isNotEmpty) details['account_qr_invite_token'] = token;
          }
        }
        return details;
      }
    }

    if (_docOperationsById.firstMatch(path) case final m?) {
      final doc = await store.getRecord(OfflineCollections.paymentDocument, m.group(1)!);
      if (doc != null) {
        final docId = int.tryParse(m.group(1)!) ?? 0;
        final limit = int.tryParse(query['limit'] ?? '') ?? 200;
        final offset = int.tryParse(query['offset'] ?? '') ?? 0;
        return <String, dynamic>{
          'doc_id': docId,
          'count': 0,
          'total': 0,
          'limit': limit,
          'offset': offset,
          'truncated': false,
          'operations': <Map<String, dynamic>>[],
        };
      }
    }

    if (path == '/management-companies/count') {
      if (!await store.hasCollection(OfflineCollections.managementCompany)) return null;
      final rows = await store.getRecords(OfflineCollections.managementCompany);
      return rows.length;
    }

    if (path == '/management-companies') {
      if (!await store.hasCollection(OfflineCollections.managementCompany)) return null;
      final rows = await store.getRecords(OfflineCollections.managementCompany);
      rows.sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
      return rows;
    }
    if (_mcById.firstMatch(path) case final m?) {
      if (m.group(1) == 'count') return null;
      return store.getRecord(OfflineCollections.managementCompany, m.group(1)!);
    }

    if (path == '/users') {
      if (!await store.hasCollection(OfflineCollections.user)) return null;
      final rows = await store.getRecords(OfflineCollections.user);
      rows.sort((a, b) => _num(a['id']).compareTo(_num(b['id'])));
      return rows;
    }
    if (_userById.firstMatch(path) case final m?) {
      return store.getRecord(OfflineCollections.user, m.group(1)!);
    }

    return null;
  }

  /// Обновляет записи по ответам, полученным при обычной работе онлайн:
  /// открыл пользователь дом — его счета в офлайн-кэше стали свежими.
  static Future<void> absorb(
    OfflineCacheStore store,
    String path,
    Map<String, String> query,
    Object? data,
  ) async {
    if (path == '/payment-documents/reports/presets' && data is List) {
      final existing = await store.getRecords('custom_report_preset');
      final dirty = {for (final r in existing) if (r['_local_pending'] == true && r['id'] is int) r['id'] as int};
      await store.replaceRecords('custom_report_preset',
          idRecords(data).where((r) => !dirty.contains(int.tryParse(r.id))).toList(), preserve: dirty);
      await store.markWarmed('presets');
    } else if (path == '/accounts' && data is List) {
      final locationId = int.tryParse(query['location_id'] ?? '');
      final skip = int.tryParse(query['skip'] ?? '') ?? 0;
      final limit = int.tryParse(query['limit'] ?? '') ?? 5000;
      final dirty = await store.pendingAccountIds();
      final records = accountRecords(data)
          .where((r) => !dirty.contains(int.tryParse(r.id))).toList();
      // Полный список дома (первая и единственная страница) — заменяем
      // целиком, чтобы ушли счета, удалённые на сервере.
      final complete = query.keys.every(const {'location_id', 'skip', 'limit'}.contains);
      if (complete && locationId != null && skip == 0 && data.length < limit) {
        await store.replaceRecords(OfflineCollections.account, records,
            parentId: locationId, preserve: dirty);
      } else {
        await store.putRecords(OfflineCollections.account, records);
      }
    } else if (_accountById.hasMatch(path) && data is Map<String, dynamic>) {
      if (!(await store.pendingAccountIds()).contains(_int(data['id']))) {
        await store.putRecords(OfflineCollections.account, accountRecords([data]));
      }
    } else if (path == '/management-companies' && data is List) {
      final skip = int.tryParse(query['skip'] ?? '') ?? 0;
      final limit = int.tryParse(query['limit'] ?? '') ?? 1000;
      if (skip == 0 && data.length < limit && query.keys.every(const {'skip','limit'}.contains)) {
        await store.replaceRecords(OfflineCollections.managementCompany, idRecords(data));
      } else {
        await store.putRecords(OfflineCollections.managementCompany, idRecords(data));
      }
    } else if (path == '/org-requisites/default' && data is Map<String, dynamic>) {
      await store.putRecords(
          OfflineCollections.orgRequisites, [OfflineRecord('default', data)]);
    } else if (path == '/org-requisites' && data is List) {
      await store.putRecords(OfflineCollections.orgRequisites, idRecords(data));
    } else if (path == '/tariffs' && data is List) {
      if (query['active_only'] == 'false' && query.keys.every((k) => k == 'active_only')) {
        await store.replaceRecords(OfflineCollections.tariff, idRecords(data));
      } else {
        await store.putRecords(OfflineCollections.tariff, idRecords(data));
      }
    } else if (path == '/extra-services') {
      final List<dynamic>? items = data is List
          ? data
          : (data is Map && data['items'] is List ? data['items'] as List : null);
      if (items != null) {
        if (query.keys.every((k) => k == 'active_only') && query['active_only'] != 'true' &&
            (data is! Map || data['total'] == items.length)) {
          await store.replaceRecords(OfflineCollections.extraService, idRecords(items));
        } else {
          await store.putRecords(OfflineCollections.extraService, idRecords(items));
        }
      }
    } else if (path == '/payment-documents' &&
        data is Map &&
        data['items'] is List) {
      await store.putRecords(
        OfflineCollections.paymentDocument,
        paymentDocRecords(data['items'] as List),
      );
    } else if (path == '/payment-documents/reports/cashier-shift' &&
        query.keys.every((key) => key == 'shift_date') &&
        data is Map<String, dynamic>) {
      final dateKey = (query['shift_date'] ?? '').isNotEmpty
          ? query['shift_date']!
          : 'today';
      await store.putRecords(
          OfflineCollections.cashierShift, [OfflineRecord(dateKey, data)]);
    }
    await OfflineResolverDomains.absorb(store, path, query, data);
  }

  static String _inviteToken(Map<String, dynamic> data) {
    final token = data['account_qr_invite_token']?.toString().trim() ?? '';
    return token.isNotEmpty ? token : data['qr_invite_token']?.toString().trim() ?? '';
  }

  /// Собирает базовую карточку платёжного документа офлайн, если детальный
  /// эндпоинт `/details` ещё не открывался онлайн, но сам документ предзагружен.
  static Map<String, dynamic> buildFallbackDocDetails(Map<String, dynamic> doc) {
    const baseServices = [
      ('heating', 'Отопление'),
      ('hot_water', 'Горячая вода'),
      ('maintenance', 'Техобслуживание'),
      ('waste', 'ТБО'),
      ('odn_electricity', 'ОДН Электричество'),
      ('odn_water', 'ОДН Вода'),
    ];
    final services = <Map<String, dynamic>>[];
    final breakdown = doc['charge_breakdown'];
    double sumDebtStart = 0, sumCharged = 0, sumPaid = 0, sumRecalc = 0, sumDebtEnd = 0;
    for (final (key, label) in baseServices) {
      final ds = _num(doc['debt_${key}_start']);
      final ch = _num(doc['charged_$key']);
      final pd = _num(doc['paid_$key']);
      final rc = _num(doc['recalc_$key']);
      final de = _num(doc['debt_${key}_end']);
      if ((breakdown is Map && breakdown[key] is Map) ||
          ds.abs() > 0.001 ||
          ch.abs() > 0.001 ||
          pd.abs() > 0.001 ||
          rc.abs() > 0.001 ||
          de.abs() > 0.001) {
        services.add({
          'key': key,
          'label': label,
          'debt_start': ds,
          'charged': ch,
          'paid': pd,
          'recalc': rc,
          'debt_end': de,
        });
        sumDebtStart += ds;
        sumCharged += ch;
        sumPaid += pd;
        sumRecalc += rc;
        sumDebtEnd += de;
      }
    }

    // Сохраняем дополнительные услуги в офлайн-fallback:
    // если документ уже хранит массив extra_services / service_charges — восстанавливаем
    // каждую доп. услугу; иначе добавляем сводную строку из *_extra колонок.
    final rawExtras = doc['extra_charges'] ?? doc['extra_services'] ?? doc['service_charges'];
    if (rawExtras is List && rawExtras.isNotEmpty) {
      for (final item in rawExtras.whereType<Map>()) {
        final key = (item['key'] ?? item['service'] ?? item['code'] ?? '').toString();
        if (key.isEmpty || services.any((s) => s['key'] == key)) continue;
        final ds = _num(item['debt_start']);
        final ch = _num(item['charged']);
        final pd = _num(item['paid']);
        final rc = _num(item['recalc']);
        final de = _num(item['debt_end']);
        services.add({
          'key': key,
          'label': (item['label'] ?? item['name'] ?? key).toString(),
          'debt_start': ds,
          'charged': ch,
          'paid': pd,
          'recalc': rc,
          'debt_end': de,
          'is_extra': true,
        });
        sumDebtStart += ds;
        sumCharged += ch;
        sumPaid += pd;
        sumRecalc += rc;
        sumDebtEnd += de;
      }
    } else {
      final eds = _num(doc['debt_extra_start']);
      final ech = _num(doc['charged_extra']);
      final epd = _num(doc['paid_extra']);
      final erc = _num(doc['recalc_extra']);
      final ede = _num(doc['debt_extra_end']);
      if (eds.abs() > 0.001 ||
          ech.abs() > 0.001 ||
          epd.abs() > 0.001 ||
          erc.abs() > 0.001 ||
          ede.abs() > 0.001) {
        services.add({
          'key': 'extra_summary',
          'label': 'Дополнительные услуги',
          'debt_start': eds,
          'charged': ech,
          'paid': epd,
          'recalc': erc,
          'debt_end': ede,
          'is_extra': true,
        });
        sumDebtStart += eds;
        sumCharged += ech;
        sumPaid += epd;
        sumRecalc += erc;
        sumDebtEnd += ede;
      }
    }

    // Если документ нулевой (все 6 базовых услуг 0 и допуслуг нет), добавляем
    // базовые строки с нулями, чтобы кассир мог провести начисление или
    // корректировку офлайн (иначе dropdown услуг окажется пустым).
    if (services.isEmpty) {
      for (final (key, label) in baseServices) {
        services.add(<String, dynamic>{
          'key': key,
          'label': label,
          'debt_start': 0.0,
          'charged': 0.0,
          'paid': 0.0,
          'recalc': 0.0,
          'debt_end': 0.0,
        });
      }
    }

    return <String, dynamic>{
      ...doc,
      'services': services,
      'totals': <String, dynamic>{
        'debt_start': doc['total_debt_start'] ?? sumDebtStart,
        'charged': doc['total_charged'] ?? sumCharged,
        'paid': doc['total_paid'] ?? sumPaid,
        'recalc': doc['total_recalc'] ?? sumRecalc,
        'debt_end': doc['total_debt_end'] ?? sumDebtEnd,
      },
      'period_history': <Map<String, dynamic>>[],
      'ledger': <Map<String, dynamic>>[],
    };
  }

  static List<OfflineRecord> accountRecords(List<dynamic> data) => [
        for (final a in data)
          if (a is Map && a['id'] != null)
            OfflineRecord(
              '${a['id']}',
              Map<String, dynamic>.from(a),
              parentId: _int(a['location_id']),
            ),
      ];

  static List<OfflineRecord> paymentDocRecords(List<dynamic> data) => [
        for (final d in data)
          if (d is Map && d['id'] != null)
            OfflineRecord(
              '${d['id']}',
              Map<String, dynamic>.from(d)..remove('matched_paid'),
              parentId: _int(d['account_id']),
            ),
      ];

  static List<OfflineRecord> idRecords(List<dynamic> data) => [
        for (final d in data)
          if (d is Map && d['id'] != null)
            OfflineRecord('${d['id']}', Map<String, dynamic>.from(d)),
      ];

  /// Если локальный кэш ПД вернул пустой список, не выдаём его за «Документы
  /// не найдены», пока коллекция не прогрета полностью (или нет сужающих фильтров):
  /// пусть перехватчик проверит точный HTTP-кэш или покажет сетевую ошибку.
  static Future<bool> _shouldDeferEmptyPaymentDocsToHttpCache(
    OfflineCacheStore store,
    Map<String, String> query,
  ) async {
    final hasNarrowingFilter = (query['search'] ?? '').trim().isNotEmpty ||
        query['has_debt'] == 'true' ||
        query['has_overpayment'] == 'true' ||
        double.tryParse(query['min_debt'] ?? '') != null ||
        double.tryParse(query['max_debt'] ?? '') != null;
    if (hasNarrowingFilter) return false;
    final hasScopeFilter = int.tryParse(query['account_id'] ?? '') != null ||
        int.tryParse(query['location_id'] ?? '') != null;
    if (!hasScopeFilter) return true;
    final fullyWarmed = (await store.warmedAt('payment_documents')) != null ||
        (await store.warmedAt('all')) != null;
    return !fullyWarmed;
  }

  static List<Map<String,dynamic>> _latestDocs(Iterable<Map<String,dynamic>> rows) {
    final latest = <Object?,Map<String,dynamic>>{};
    for (final doc in rows) {
      final key = doc['account_id'] ?? doc['id'];
      final old = latest[key];
      final order = '${doc['period_date']}'.compareTo('${old?['period_date']}');
      if (old == null || order > 0 || (order == 0 && _num(doc['id']) > _num(old['id']))) {
        latest[key] = doc;
      }
    }
    return latest.values.toList();
  }

  static List<Map<String, dynamic>> _filterDocs(
    List<Map<String, dynamic>> rows,
    Map<String, String> query,
  ) {
    final search = AddressSearchQuery(query['search'] ?? '', identifierMinLength: 1);
    final hasDebt = query['has_debt'] == 'true';
    final hasOverpayment = query['has_overpayment'] == 'true';
    final minDebt = double.tryParse(query['min_debt'] ?? '');
    final maxDebt = double.tryParse(query['max_debt'] ?? '');
    return rows.where((d) {
      final debt = _num(d['total_debt_end']);
      if (hasDebt && debt <= 0) return false;
      if (hasOverpayment && debt >= 0) return false;
      if (minDebt != null && debt < minDebt) return false;
      if (maxDebt != null && debt > maxDebt) return false;
      return search.matchesAccount(d);
    }).toList();
  }

  static void _sortDocs(List<Map<String, dynamic>> rows, Map<String, String> query) {
    final sortBy = query['sort_by'] ?? 'debt_end';
    final desc = (query['sort_order'] ?? 'desc') == 'desc';
    if (sortBy == 'last_payment' || sortBy == 'last_payment_date') {
      rows.sort((a, b) => _compareByLastPayment(a, b, desc: desc));
      return;
    }
    int cmp(Map<String, dynamic> a, Map<String, dynamic> b) {
      switch (sortBy) {
        case 'total_charged':
          return _num(a['total_charged']).compareTo(_num(b['total_charged']));
        case 'total_paid':
          return _num(a['total_paid']).compareTo(_num(b['total_paid']));
        case 'period':
          return '${a['period_date']}'.compareTo('${b['period_date']}');
        case 'account_number':
        case 'fio':
        case 'address':
          return '${a[sortBy] ?? ''}'.compareTo('${b[sortBy] ?? ''}');
        case 'apartment':
          return '${a['address'] ?? ''}'.compareTo('${b['address'] ?? ''}');
        default:
          return _num(a['total_debt_end']).compareTo(_num(b['total_debt_end']));
      }
    }

    rows.sort((a, b) => desc ? cmp(b, a) : cmp(a, b));
  }

  static int _compareByLastPayment(
    Map<String, dynamic> a,
    Map<String, dynamic> b, {
    required bool desc,
  }) {
    final dateA = (a['last_payment_date']?.toString() ?? '').trim();
    final dateB = (b['last_payment_date']?.toString() ?? '').trim();
    final hasDateA = dateA.isNotEmpty;
    final hasDateB = dateB.isNotEmpty;

    if (hasDateA != hasDateB) return hasDateA ? -1 : 1; // NULLS LAST всегда
    if (hasDateA && hasDateB) {
      final dateCmp = dateA.compareTo(dateB);
      if (dateCmp != 0) return desc ? -dateCmp : dateCmp;

      final atA = (a['last_payment_at']?.toString() ?? '').trim();
      final atB = (b['last_payment_at']?.toString() ?? '').trim();
      if (atA.isNotEmpty != atB.isNotEmpty) return atA.isNotEmpty ? -1 : 1;
      if (atA.isNotEmpty && atB.isNotEmpty) {
        final atCmp = atA.compareTo(atB);
        if (atCmp != 0) return desc ? -atCmp : atCmp;
      }
    } else {
      // Fallback: оплаченные документы без точной даты идут выше неоплаченных.
      final paidA = _num(a['total_paid']) > 0;
      final paidB = _num(b['total_paid']) > 0;
      if (paidA != paidB) return paidA ? -1 : 1;
      if (paidA && paidB) {
        final perCmp = '${a['period_date'] ?? ''}'.compareTo('${b['period_date'] ?? ''}');
        if (perCmp != 0) return desc ? -perCmp : perCmp;
      }
    }

    final paidAmtCmp = _num(a['total_paid']).compareTo(_num(b['total_paid']));
    if (paidAmtCmp != 0) return desc ? -paidAmtCmp : paidAmtCmp;
    return (_int(a['id']) ?? 0).compareTo(_int(b['id']) ?? 0);
  }

  static List<Map<String, dynamic>> _page(
    List<Map<String, dynamic>> rows,
    Map<String, String> query,
  ) {
    final skip = int.tryParse(query['skip'] ?? '') ?? 0;
    final limit = int.tryParse(query['limit'] ?? '');
    final paged = rows.skip(skip);
    return (limit == null ? paged : paged.take(limit)).toList();
  }

  static double _num(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

  static int? _int(Object? v) => v is int ? v : int.tryParse('${v ?? ''}');

}
