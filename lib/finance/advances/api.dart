import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../database/offline_identity.dart';
import '../../services/base_api_service.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/safe_filename.dart';
import '../../utils/web_download.dart';
import '../finance_api.dart';
import '../finance_vault.dart';

typedef AdvanceJson = Map<String, dynamic>;
typedef AdvanceCommand =
    Future<AdvanceJson> Function(
      String action,
      AdvanceJson body, {
      String? requestId,
      int? purchaseId,
      int? version,
    });

/// Each callback belongs to the displayed revision, even inside a dialog
/// left open during a refresh.
class AdvanceScope {
  const AdvanceScope({
    required this.api,
    required this.contextData,
    this.purchase,
    required Future<void> Function() refresh,
    required Future<void> Function(int) open,
    required Future<int?> Function(String) upload,
    required AdvanceCommand command,
  }) : _refresh = refresh,
       _open = open,
       _upload = upload,
       _command = command;

  final AdvanceApi api;
  final AdvanceJson contextData;
  final AdvanceJson? purchase;
  final Future<void> Function() _refresh;
  final Future<void> Function(int) _open;
  final Future<int?> Function(String) _upload;
  final AdvanceCommand _command;

  AdvanceJson get state => purchase?['state'] as AdvanceJson? ?? const {};
  bool can(String fullKey) =>
      (contextData['rights'] as List?)?.contains(fullKey) == true;
  Future<void> refresh() => _refresh();
  Future<void> open(int id) => _open(id);
  Future<int?> upload(String kind) => _upload(kind);

  Future<AdvanceJson> command(
    String action,
    AdvanceJson body, {
    String? requestId,
    int? purchaseId,
    int? version,
  }) async {
    final current = purchase;
    if (current != null &&
        current['organization_id'] != null &&
        current['organization_id'] != contextData['organization_id']) {
      throw const AdvanceException(
        'Организация изменилась. Откройте раздел заново.',
        statusCode: 403,
      );
    }
    final id = purchaseId ?? current?['id'];
    final revision =
        version ?? (id == (current?['id']) ? (current?['version']) : null);
    return _command(
      action,
      body,
      requestId: requestId,
      purchaseId: id,
      version: revision,
    );
  }
}

class AdvanceException implements Exception {
  const AdvanceException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

final advanceApiProvider = Provider<AdvanceApi>((ref) {
  ref.watch(tenantSessionProvider);
  ref.watch(currentOrganizationFunctionProvider);
  ref.watch(permissionStateProvider);
  final identity = ref.watch(offlineIdentityProvider);
  final org = ref.watch(currentOrganizationProvider);
  final dio = ref.watch(dioProvider);
  final api = AdvanceApi(
    dio,
    deskUpdates: ref.watch(financeApiProvider),
    organizationId: org,
    userId: identity.user,
    receipts: org != null && identity.org == org && identity.user != null
        ? FinanceVault(
            scope: jsonEncode([
              'advance-requests',
              dio.options.baseUrl,
              org,
              identity.user,
            ]),
          )
        : null,
  );
  ref.onDispose(api.close);
  return api;
});

class AdvanceApi {
  /// Use the same authenticated transport and session guards as finance.
  /// A dedicated instance keeps commands out of the deferred write queue.
  AdvanceApi(
    Dio dio, {
    this.deskUpdates,
    FinanceVault? receipts,
    int? organizationId,
    int? userId,
  }) : _remote = FinanceApi(dio),
       _org = organizationId ?? TenantService.currentOrganizationId,
       _user = userId,
       _receipts = receipts;

  static const _base = '/advances';
  // Borrow the session cursor only. Never close it or queue desk commands.
  final FinanceApi? deskUpdates;
  final FinanceApi _remote;
  final int? _org, _user;
  final FinanceVault? _receipts;
  final _session = TenantService.sessionGeneration;
  final _sending = <String, Future<AdvanceJson>>{};
  final _pending = <String, String>{};
  bool _closed = false;

  void close() {
    _closed = true;
    _remote.close();
    _pending.clear();
  }

  void _guard() {
    if (_closed || TenantService.sessionGeneration != _session) {
      throw const AdvanceException(
        'Сеанс или доступ изменился. Откройте раздел заново.',
        statusCode: 401,
      );
    }
  }

  String _path(String path) {
    if (path == '' || path == '/') return _base;
    if (!path.startsWith('/')) {
      throw const AdvanceException('Проверьте ссылку на документ.');
    }
    return '$_base$path';
  }

  Future<T> _run<T>(Future<T> Function() task) async {
    _guard();
    try {
      final result = await task();
      _guard();
      return result;
    } on AdvanceException {
      rethrow;
    } catch (error) {
      _guard();
      throw AdvanceException(
        financeError(error),
        statusCode: error is DioException ? error.response?.statusCode : null,
      );
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final result = await _run(() => _remote.get(_path(path), query: query));
    if ((path == '' || path == '/') && result is AdvanceJson) {
      final owner = result['context'];
      if (owner is! AdvanceJson ||
          _org != null && owner['organization_id'] != _org ||
          _user != null && owner['user_id'] != _user) {
        throw const AdvanceException(
          'Сеанс изменился. Откройте раздел заново.',
          statusCode: 403,
        );
      }
    }
    return result;
  }

  Future<dynamic> post(String path, Map<String, dynamic> data) =>
      _run(() => _remote.post(_path(path), data));

  Future<Uint8List> bytes(String path, {Map<String, dynamic>? query}) =>
      _run(() => _remote.bytes(_path(path), query: query));

  Future<void> save(
    String path,
    String filename, {
    Map<String, dynamic>? query,
  }) async {
    final data = await bytes(path, query: query);
    _guard();
    final name = safeFileName(filename, fallback: 'Документ');
    try {
      if (kIsWeb) {
        await triggerWebDownload(data, name);
      } else {
        final saved = await FilePicker.saveFile(
          dialogTitle: 'Сохранить документ',
          fileName: name,
          bytes: data,
        );
        if (saved == null) throw const AdvanceException('Сохранение отменено.');
      }
    } on AdvanceException {
      rethrow;
    } catch (_) {
      throw const AdvanceException(
        'Не удалось сохранить документ. Проверьте место на устройстве.',
      );
    }
    _guard();
  }

  Future<int?> upload(String kind, {int? purchaseId}) async {
    _guard();
    final types = kind == 'form'
        ? const {
            'docx':
                'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          }
        : const {
            'jpg': 'image/jpeg',
            'jpeg': 'image/jpeg',
            'png': 'image/png',
            'pdf': 'application/pdf',
          };
    FilePickerResult? picked;
    try {
      picked = await FilePicker.pickFiles(
        dialogTitle: kind == 'form'
            ? 'Выбрать документ Word'
            : 'Прикрепить скан или фото',
        type: FileType.custom,
        allowedExtensions: types.keys.toList(),
        withReadStream: true,
        withData: false,
      );
    } catch (_) {
      throw const AdvanceException(
        'Не удалось открыть выбор файла. Проверьте доступ к файлам.',
      );
    }
    _guard();
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.single;
    final type = types[file.extension?.toLowerCase()];
    const limit = 16 << 20;
    final invalid = AdvanceException(
      kind == 'form'
          ? 'Выберите DOCX размером до 16 МБ.'
          : 'Выберите PDF, PNG или JPEG размером до 16 МБ.',
    );
    if (type == null || file.size <= 0 || file.size > limit) throw invalid;
    final data = BytesBuilder(copy: false);
    try {
      await for (final chunk in file.readStream ?? file.xFile.openRead()) {
        _guard();
        if (data.length + chunk.length > limit) throw invalid;
        data.add(chunk);
      }
    } on AdvanceException {
      rethrow;
    } catch (_) {
      throw const AdvanceException(
        'Не удалось прочитать файл. Выберите его заново.',
      );
    }
    if (data.length != file.size) throw invalid;
    final form = FormData.fromMap({
      'kind': kind,
      'purchase_id': ?purchaseId,
      'file': MultipartFile.fromBytes(
        data.takeBytes(),
        filename: safeFileName(file.name),
        contentType: DioMediaType.parse(type),
      ),
    });
    final dynamic response;
    try {
      response = await _run(() => _remote.post('$_base/files', form));
    } on AdvanceException catch (error) {
      if (error.statusCode == 422) throw invalid;
      rethrow;
    }
    if (response is! AdvanceJson ||
        response['id'] is! int ||
        response['id'] <= 0) {
      throw const AdvanceException('Сервер не подтвердил загрузку файла.');
    }
    return response['id'] as int;
  }

  /// The fingerprint groups identical concurrent taps and reconnects.
  /// Only a request UUID and the digest ever enter the private receipt store.
  Future<AdvanceJson> command(
    String action,
    AdvanceJson body, {
    String? requestId,
    int? purchaseId,
    int? version,
  }) async {
    _guard();
    if (purchaseId != null &&
        (purchaseId <= 0 || version == null || version < 1)) {
      throw const AdvanceException('Обновите заявку перед отправкой.');
    }
    if (purchaseId != null &&
        (action.startsWith('cash.') || action.startsWith('bank.')) &&
        const {
          'buyer_id',
          'recipient_id',
          'limit_cents',
          'items',
        }.any(body.containsKey)) {
      throw const AdvanceException(
        'Нельзя изменить получателя или смету при выплате.',
      );
    }
    final payload = <String, dynamic>{
      'action': action,
      'purchase_id': purchaseId,
      'version': version,
      'body': _sorted(body),
    };
    final key = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    return _sending.putIfAbsent(
      key,
      () => _send(key, payload, requestId).whenComplete(() {
        _sending.remove(key);
      }),
    );
  }

  static Object? _sorted(Object? value) {
    if (value is List) return value.map(_sorted).toList();
    if (value is Map) {
      return SplayTreeMap<String, dynamic>.from(
        value.map((k, v) => MapEntry(k as String, _sorted(v))),
      );
    }
    return value;
  }

  Future<AdvanceJson> _send(
    String key,
    AdvanceJson payload,
    String? requestId,
  ) async {
    final store = _receipts;
    final previous =
        _pending[key] ??
        (await _run(() async => store?.read(key)))?['id'] as String?;
    final id = previous ?? requestId ?? const Uuid().v4();
    if (!RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(id)) {
      throw const AdvanceException('Некорректный номер операции.');
    }
    if (previous != null) {
      final known = await _lookup(id, payload);
      if (known != null) return _finish(key, known);
    } else {
      await _run(() async => store?.write(key, {'id': id}));
      _pending[key] = id;
    }
    try {
      final reply = await post('/command', {...payload, 'request_id': id});
      if (_confirmed(reply, payload)) return _finish(key, reply as AdvanceJson);
    } on AdvanceException catch (error) {
      final status = error.statusCode;
      if (status != null && status < 500 && status != 408) {
        await _forget(key);
        rethrow;
      }
    }
    // A committed payment may have lost its response. Never POST on recovery.
    final known = await _lookup(id, payload);
    if (known != null) return _finish(key, known);
    throw const AdvanceException(
      'Ответ не получен. Проверьте состояние заявки перед повтором.',
    );
  }

  bool _confirmed(dynamic reply, AdvanceJson payload) {
    if (reply is! AdvanceJson ||
        reply['result'] is! AdvanceJson ||
        reply['replayed'] is! bool ||
        !reply.containsKey('purchase')) {
      return false;
    }
    final card = reply['purchase'];
    final id = payload['purchase_id'];
    if (card == null) {
      return id == null && payload['action'] != 'purchases.create';
    }
    return card is AdvanceJson &&
        card['id'] is int &&
        card['id'] > 0 &&
        card['version'] is int &&
        card['version'] > 0 &&
        (id == null || card['id'] == id) &&
        (_org == null || card['organization_id'] == _org);
  }

  Future<AdvanceJson?> _lookup(String id, AdvanceJson payload) async {
    try {
      final reply = await get('/requests/$id');
      if (_confirmed(reply, payload)) return reply as AdvanceJson;
    } on AdvanceException catch (error) {
      if (error.statusCode == 404) return null;
      if (error.statusCode == 401 || error.statusCode == 403) rethrow;
    }
    throw const AdvanceException(
      'Пока нет подтверждения сервера. При повторе сначала проверим результат операции.',
    );
  }

  Future<void> _forget(String key) async {
    _pending.remove(key);
    try {
      await _receipts?.remove(key);
    } catch (_) {
      // A stale receipt is safe: the next attempt checks the server first.
    }
  }

  Future<AdvanceJson> _finish(String key, AdvanceJson response) async {
    await _forget(key);
    _guard();
    return response;
  }
}
