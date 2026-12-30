import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart'
    show BuildContext, Navigator, MaterialPageRoute;
import '../providers/connectivity_provider.dart';
import '../providers/offline_edit_permission.dart';
import 'finance_live.dart';
import 'finance_queue.dart';
import 'finance_sync.dart';
import 'finance_vault.dart';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../database/offline_identity.dart';
import '../services/base_api_service.dart';
import '../services/offline_cache_interceptor.dart';
import '../services/permission_service.dart';
import '../services/realtime_transport.dart';
import '../services/retry_interceptor.dart';
import '../services/tenant_service.dart';
import '../utils/network_errors.dart';

part 'finance_offline.dart';
part 'finance_pending.dart';

/// Используйте ObjectKey(api) для состояния экрана. Диалог должен сохранить
/// исходный экземпляр API и закрыться, если он больше не принадлежит сеансу.
final financeApiProvider = Provider<FinanceApi>((ref) {
  final org = ref.watch(currentOrganizationProvider);
  final function = ref.watch(currentOrganizationFunctionProvider);
  ref.watch(tenantSessionProvider);
  final identity = ref.watch(offlineIdentityProvider);
  final grants = ref.watch(
    permissionStateProvider.select(
      (p) => (
        p.isLoaded,
        p.version,
        jsonEncode(p.permissions.keys.where(p.hasPermission).toList()..sort()),
      ),
    ),
  );
  final dio = ref.watch(dioProvider);
  final api = FinanceApi(dio);
  if (org != null &&
      org > 0 &&
      identity.org == org &&
      (identity.user ?? 0) > 0 &&
      identity.folder.isNotEmpty &&
      identity.folder != 'guest' &&
      function.hasUk &&
      grants.$1 &&
      ref
          .read(permissionStateProvider)
          .permissions
          .keys
          .any(
            (key) =>
                (key.startsWith('finance.') ||
                    key.startsWith('purchase.') ||
                    key.startsWith('payroll.')) &&
                ref.read(permissionStateProvider).hasPermission(key),
          )) {
    final owner = [
      dio.options.baseUrl,
      identity.folder,
      org,
      identity.user,
      function.name,
    ];
    // Snapshots are tied to the exact grant revision. Keep user input across
    // unrelated permission changes without ever sharing it across finance roles.
    final financeRights =
        ref
            .read(permissionStateProvider)
            .permissions
            .entries
            .where(
              (e) =>
                  e.value &&
                  RegExp(
                    r'^(finance|payroll|purchase|incident|scope)\.',
                  ).hasMatch(e.key),
            )
            .map((e) => e.key)
            .toList()
          ..sort();
    api.enableOffline(
      FinanceVault(scope: jsonEncode([...owner, grants.$2, grants.$3])),
      drafts: FinanceVault(
        scope: jsonEncode([...owner, 'drafts', financeRights]),
      ),
      org: org,
      offline: ref.read(isOfflineProvider),
      canRead: () => ref.mounted && ref.read(canReadOfflineProvider),
      canEdit: () => ref.mounted && ref.read(canEditOfflineProvider),
      checkRights: () async {
        if (ref.mounted) {
          await ref.read(permissionStateProvider.notifier).loadFromServer();
        }
      },
    );
    ref.listen(isOfflineProvider, (_, next) => api._local?.network(next));
  }
  ref.onDispose(api.close);
  return api;
});

class FinanceApi {
  FinanceApi(this._dio);

  final Dio _dio;
  _LocalFinance? _local;

  void enableOffline(
    FinanceVault vault, {
    required int org,
    required bool offline,
    required Future<void> Function() checkRights,
    FinanceVault? drafts,
    bool Function()? canRead,
    bool Function()? canEdit,
  }) {
    _checkSession();
    if (_local != null) throw StateError('Сеанс уже привязан');
    final local = _LocalFinance(
      this,
      vault,
      drafts ?? vault,
      org,
      offline,
      checkRights,
      canRead,
      canEdit,
    );
    _local = local;
    bindFinanceSync(this, local);
  }

  final _session = TenantService.sessionGeneration;
  final _pending = <CancelToken>{};
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _local?.dispose();
    for (final token in _pending) {
      token.cancel();
    }
    _pending.clear();
  }

  void _checkSession() {
    if (_closed || TenantService.sessionGeneration != _session) {
      throw const _SessionChanged();
    }
  }

  // Параметры передаются отдельно. Случайный абсолютный адрес или переход
  // в соседний раздел не должны получить ни токен, ни финансовые данные.
  static final _route = RegExp(
    r'^/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+(?:\.[A-Za-z0-9]+)?/?$',
  );

  Future<dynamic> _request(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    bool download = false,
  }) async {
    _checkSession();
    if (!_route.hasMatch(path)) {
      throw ArgumentError('Некорректный адрес запроса');
    }
    final local = _local;
    if (local != null) {
      final result = await local.request(method, path, data, query, download);
      _checkSession();
      return result;
    }
    return _remote(method, path, data: data, query: query, download: download);
  }

  Future<dynamic> _remote(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    bool download = false,
    String? requestKey,
    CancelToken? cancellation,
  }) async {
    _checkSession();
    if (!_route.hasMatch(path)) {
      throw ArgumentError('Некорректный адрес запроса');
    }
    final write = method != 'GET';
    final token = cancellation ?? CancelToken();
    _pending.add(token);
    try {
      final result = await _dio.request<dynamic>(
        '/finance$path',
        data: data,
        queryParameters: query,
        cancelToken: token,
        options: Options(
          method: method,
          responseType: download ? ResponseType.bytes : ResponseType.json,
          followRedirects: false,
          sendTimeout: data is FormData ? const Duration(minutes: 2) : null,
          receiveTimeout: download
              ? const Duration(minutes: 2)
              : path == '/changes'
              ? const Duration(seconds: 35)
              : null,
          headers: {
            'Cache-Control': 'no-store',
            if (write) 'Idempotency-Key': requestKey ?? const Uuid().v4(),
          },
          // Снимки и черновики обслуживает только приватное хранилище
          // финансов. Общий кэш и автоматический повтор записи исключены.
          extra: {
            httpOnlyExtraKey: true,
            offlineNoStoreExtraKey: true,
            offlineSkipFallbackExtraKey: true,
            retrySkipExtraKey: true,
            if (write) skipAuthReplayExtraKey: true,
          },
        ),
      );
      _checkSession();
      return result.data;
    } on DioException catch (e) {
      _checkSession();
      if (e.requestOptions.extra[authRefreshOfflineExtraKey] == true) {
        throw DioException(
          requestOptions: e.requestOptions,
          type: DioExceptionType.connectionError,
        );
      }
      if (e.requestOptions.extra[authRefreshNoReplayExtraKey] == true) {
        throw const FinanceOfflineException(
          'Сеанс обновлён. Операция не повторялась. Проверьте данные перед отправкой.',
        );
      }
      if (e.response?.statusCode == 401 ||
          (e.response?.statusCode == 403 && path == '/context')) {
        _local?._deny();
      } else if (e.response?.statusCode == 403 && _local != null) {
        unawaited(_local!.checkRights().catchError((Object _) {}));
      }
      rethrow;
    } catch (_) {
      _checkSession();
      rethrow;
    } finally {
      _pending.remove(token);
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _request('GET', path, query: query);

  Future<dynamic> post(String path, [Object? data]) =>
      _request('POST', path, data: data);

  Future<dynamic> put(String path, [Object? data]) =>
      _request('PUT', path, data: data);

  Future<dynamic> patch(String path, [Object? data]) =>
      _request('PATCH', path, data: data);

  Future<dynamic> delete(String path) => _request('DELETE', path);

  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) async {
    final data = await _request('GET', path, query: query, download: true);
    if (data is! List<int> || data.isEmpty) throw const FormatException();
    return data is Uint8List ? data : Uint8List.fromList(data);
  }
}

/// Server-only read for confirmations. Written without an additional
/// method on the interface so injected APIs keep the same contract.
extension FinanceFresh on FinanceApi {
  /// Open the queue and live status even on a navigation-only landing page.
  void startFinanceSync() {
    final local = financeSyncFor(this);
    if (local is _LocalFinance && !local.denied) local._start();
  }

  Future<dynamic> getFresh(String path, {Map<String, dynamic>? query}) async {
    final local = financeSyncFor(this);
    if (local is! _LocalFinance) return get(path, query: query);
    local._start();
    if (local._noNetwork) {
      throw const FinanceOfflineException(
        'Для подтверждения требуется подключение к серверу.',
      );
    }
    final result = await _remote('GET', path, query: query);
    local._guard();
    await local._verified(path, query, result);
    local._guard();
    return result;
  }
}

class _SessionChanged implements Exception {
  const _SessionChanged();
}

String financeError(Object error) {
  if (error is FinanceOfflineException) return error.message;
  if (error is _SessionChanged ||
      error is DioException && CancelToken.isCancel(error)) {
    return 'Сеанс или права изменились. Откройте раздел заново.';
  }
  const offline = 'Для работы с финансами нужна связь с сервером.';
  const unexpected = 'Не удалось получить данные. Обновите страницу.';
  if (error is! DioException) {
    return isNetworkError(error) ? offline : unexpected;
  }
  if (error.requestOptions.extra[offlineShortCircuitExtraKey] == true) {
    return offline;
  }
  final status = error.response?.statusCode;
  if (status == null || status >= 500 || status == 408) {
    if (error.requestOptions.method != 'GET') {
      return 'Сервер не подтвердил операцию. Проверьте журнал и остатки перед повтором.';
    }
    return isNetworkError(error) ? offline : unexpected;
  }
  if (status == 401) return 'Сеанс истёк. Проверьте вход в приложение.';
  if (status == 403) return 'Недостаточно прав для этой операции.';
  if (status == 404) return 'Запись не найдена или больше недоступна.';
  if (status == 413) {
    return 'Файл слишком большой. Выберите файл меньшего размера.';
  }
  if (status == 429) return 'Слишком много запросов. Подождите немного.';
  // Показываем только короткое объяснение отказа. Трассировки, исходные
  // поля валидатора, заголовки и адреса запросов не выводим.
  if (const {400, 409, 422}.contains(status)) {
    final body = error.response?.data;
    final detail = body is Map ? body['detail'] : null;
    final message = detail is Map ? detail['message'] : detail;
    if (message is String &&
        message.length <= 240 &&
        RegExp(
          r'^[А-Яа-яЁё][А-Яа-яЁё0-9 .,!?№:()«»₽%–—−+\u00A0\u202F-]*$',
        ).hasMatch(message)) {
      return message;
    }
  }
  return switch (status) {
    400 || 422 => 'Проверьте заполненные поля и сумму.',
    409 => 'Данные изменились. Обновите страницу и проверьте операцию.',
    _ => unexpected,
  };
}

/// Денежные суммы передаются в целых копейках, в том числе в веб-клиенте.
String formatMoney(int cents) {
  final digits = cents.toString().replaceFirst('-', '').padLeft(3, '0');
  final split = digits.length - 2;
  final rubles = digits
      .substring(0, split)
      .replaceAllMapped(
        RegExp(r'(\d)(?=(?:\d{3})+$)'),
        (match) => '${match[1]}\u00A0',
      );
  return '${cents < 0 ? '−' : ''}$rubles,${digits.substring(split)}\u00A0₽';
}

// Вид операции задаёт направление движения. В поле суммы знак не вводится.
final _amount = RegExp(
  r'^([0-9]+|[0-9]{1,3}(?:[ \u00A0\u202F][0-9]{3})+)(?:[,.]([0-9]{1,2}))?$',
);

int? parseMoney(String text) {
  final match = _amount.firstMatch(text.trim());
  if (match == null) return null;
  final whole = match[1]!.replaceAll(RegExp(r'[ \u00A0\u202F]'), '');
  final fraction = (match[2] ?? '').padRight(2, '0');
  final cents = int.tryParse('$whole$fraction');
  // Общий предел точного целого для Flutter Web и нативных сборок.
  return cents != null && cents <= 9007199254740991 ? cents : null;
}

/// Обратное преобразование для полей ввода. Направление задаёт операция.
String formatMoneyInput(int cents, {bool trimZeroCents = false}) {
  final digits = cents.toString().replaceFirst('-', '').padLeft(3, '0');
  final split = digits.length - 2;
  final whole = digits.substring(0, split);
  final fraction = digits.substring(split);
  return trimZeroCents && fraction == '00' ? whole : '$whole,$fraction';
}

String? moneyInputError(
  String? value, {
  required int maxCents,
  int minimumCents = 0,
  bool optional = false,
  bool allowZero = false,
}) {
  final text = value?.trim() ?? '';
  if (optional && text.isEmpty) return null;
  final cents = parseMoney(text);
  if (cents == null) return 'Укажите рубли и до двух знаков копеек';
  if (cents > maxCents) return 'Сумма превышает допустимую';
  if (cents < minimumCents) return 'Минимум ${formatMoney(minimumCents)}';
  if (cents == 0 && !allowZero) return 'Укажите сумму больше нуля';
  return null;
}
