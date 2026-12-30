import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/offline_identity.dart';
import '../models/organization_models.dart';
import '../utils/constants.dart';
import 'offline_auth_vault_service.dart';
import '../utils/app_logger.dart';

/// Текущая организация (tenant) на устройстве.
///
/// Зачем клиенту знать организацию, если изоляция сделана на сервере:
///
///   * **локальный кэш.** Drift хранит данные в файле на устройстве. Если на
///     одном планшете работают сотрудники двух управляющих компаний,
///     единый `db.sqlite` смешает их данные: второй увидит дома и лицевые
///     счета первого, пока не пройдёт полная пересинхронизация. Имя файла
///     включает id организации — кэши физически разные.
///   * **push и realtime.** Уведомление может прийти на устройство после
///     выхода и входа под другой организацией (APNs доставляет с задержкой,
///     WebSocket переподключается). Клиент сверяет `organization_id` в
///     payload со своей организацией и молча отбрасывает чужое.
///   * **функция организации.** УК / РСО / УК + РСО определяет, какие
///     разделы карты, инцидентов и отчётов показывать пользователю.
///
/// Значение читается синхронно (`currentOrganizationId`) — оно нужно в
/// момент открытия файла БД, до любых await.
class TenantService {
  static const _prefsKey = 'current_organization_id';
  static const _superadminKey = 'current_is_superadmin';
  static const _orgFunctionKey = 'current_organization_function';

  /// Кэш в памяти: открытие БД не может ждать SharedPreferences.
  static int? _cached;

  // In-flight requests must not survive logout and a second login, even
  // when the second employee belongs to the same organization.
  static final _sessionGeneration = ValueNotifier<int>(0);
  static int get sessionGeneration => _sessionGeneration.value;
  static bool _superadmin = false;
  static bool _hasOrgFunction = false;
  static Future<bool>? _pendingWrite;

  // Запись режима, вход и выход используют одни ключи. Более ранняя
  // запись не должна завершиться поверх настроек следующего сеанса.
  static Future<bool> _persist(
    Future<bool> Function(SharedPreferences prefs) write,
  ) async {
    final previous = _pendingWrite;
    Future<bool> run() async {
      try {
        if (previous != null) await previous;
        return await write(await SharedPreferences.getInstance());
      } catch (e) {
        logDebug('⚠️ [Tenant] Не удалось сохранить настройки организации: $e');
        return false;
      }
    }

    final pending = _pendingWrite = run();
    final saved = await pending;
    if (identical(_pendingWrite, pending)) _pendingWrite = null;
    return saved;
  }

  static OrganizationFunction _orgFunction = OrganizationFunction.both;

  /// Организация текущей сессии. null — не определена (не вошли, или
  /// суперадмин без привязки).
  static int? get currentOrganizationId => _cached;

  /// Функция организации текущей сессии (УК / РСО / УК + РСО).
  static OrganizationFunction get currentOrganizationFunction => _orgFunction;

  /// Суперадмин — владелец сервиса, видит список организаций и создаёт новые.
  ///
  /// Флаг только для UI: показать или скрыть раздел. Доступ решает сервер,
  /// подделка значения на устройстве даёт 403 на каждом запросе.
  static bool get isSuperadmin => _superadmin;

  /// Поднимает сохранённое значение в память. Вызывается при старте
  /// приложения ДО инициализации базы.
  static Future<int?> restore() async {
    try {
      final generation = sessionGeneration;
      if (_pendingWrite != null) await _pendingWrite;
      final prefs = await SharedPreferences.getInstance();
      if (generation != sessionGeneration || _pendingWrite != null) return _cached;
      final value = prefs.getInt(_prefsKey);
      final superadmin = prefs.getBool(_superadminKey) ?? false;
      final changed = value != _cached || superadmin != _superadmin;
      _cached = value;
      _superadmin = superadmin;
      final raw = value == null ? null : prefs.getString(_orgFunctionKey);
      _hasOrgFunction = raw != null;
      _orgFunction = OrganizationFunction.fromApi(raw);
      if (changed) _sessionGeneration.value++;
      logDebug(
        '🏢 [Tenant] Восстановлена организация: $value '
        '(sa=$_superadmin, fn=${_orgFunction.apiValue})',
      );
      return value;
    } catch (e) {
      logDebug('⚠️ [Tenant] Не удалось восстановить организацию: $e');
      return null;
    }
  }

  /// Запоминает организацию после входа.
  static Future<void> setOrganization(
    int? orgId, {
    bool isSuperadmin = false,
    OrganizationFunction? organizationFunction,
  }) async {
    _cached = orgId;
    _superadmin = isSuperadmin;
    _hasOrgFunction = orgId != null && organizationFunction != null;
    final function = _orgFunction =
        _hasOrgFunction ? organizationFunction! : OrganizationFunction.both;
    final saving = _persist((prefs) async {
      final idSaved = orgId == null
          ? await prefs.remove(_prefsKey)
          : await prefs.setInt(_prefsKey, orgId);
      final modeSaved = orgId == null || organizationFunction == null
          ? await prefs.remove(_orgFunctionKey)
          : await prefs.setString(_orgFunctionKey, function.apiValue);
      final roleSaved = isSuperadmin
          ? await prefs.setBool(_superadminKey, true)
          : await prefs.remove(_superadminKey);
      return idSaved && modeSaved && roleSaved;
    });
    _sessionGeneration.value++;
    if (!await saving) logDebug('⚠️ [Tenant] Настройки организации не сохранены');
  }

  static Future<bool> _setOrganizationFunction(OrganizationFunction fn) {
    _hasOrgFunction = true;
    _orgFunction = fn;
    return _persist((prefs) => prefs.setString(_orgFunctionKey, fn.apiValue));
  }

  /// Сбрасывает при выходе.
  static Future<void> clear() => setOrganization(
        null,
        isSuperadmin: false,
        organizationFunction: OrganizationFunction.both,
      );

  /// Относится ли событие к текущей организации.
  ///
  /// Событие без `organization_id` считаем своим: так продолжают работать
  /// старые сборки сервера и системные сообщения, у которых тенанта нет.
  /// Отбрасываем только явное несовпадение — ситуацию, когда уведомление
  /// принадлежит другой компании.
  static bool belongsToCurrentOrg(dynamic eventOrgId) {
    if (eventOrgId == null) return true;
    final current = _cached;
    if (current == null) return true;
    final int? incoming = eventOrgId is int
        ? eventOrgId
        : int.tryParse(eventOrgId.toString());
    if (incoming == null) return true;
    final ok = incoming == current;
    if (!ok) {
      logDebug('🚫 [Tenant] Событие чужой организации ($incoming ≠ $current) — отброшено');
    }
    return ok;
  }
}

/// Организация текущей сессии — для UI и для провайдера локальной БД.
///
/// `NotifierProvider`, а не `StateProvider`: последний убран из публичного
/// API Riverpod 3, который используется в проекте.
class CurrentOrganization extends Notifier<int?> {
  @override
  int? build() => TenantService.currentOrganizationId;

  /// Вызывается после входа и выхода. Пересоздаёт зависимые провайдеры —
  /// в том числе базу данных, чей файл привязан к тенанту.
  void set(int? orgId) => state = orgId;
}

final currentOrganizationProvider =
    NotifierProvider<CurrentOrganization, int?>(CurrentOrganization.new);

typedef OrganizationFunctionScope = ({int? org, int generation, int revision});

enum FunctionPublication { saved, notSaved, stale }

enum FunctionSource { organization, profile, cachedProfile }

const organizationFunctionSaveWarning =
    'Режим применён, но не сохранён на устройстве. После перезапуска проверьте функцию организации.';

class _FunctionSaveFailed extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(tenantSessionProvider);
    return false;
  }

  void update(bool failed) => state = failed;
}

final organizationFunctionSaveFailedProvider =
    NotifierProvider<_FunctionSaveFailed, bool>(_FunctionSaveFailed.new);

/// Единственная точка публикации изменённого режима в активном сеансе.
class CurrentOrganizationFunction extends Notifier<OrganizationFunction> {
  int _revision = 0;

  @override
  OrganizationFunction build() {
    ref.watch(tenantSessionProvider);
    return TenantService.currentOrganizationFunction;
  }

  OrganizationFunctionScope get scope => (
    org: ref.read(currentOrganizationProvider),
    generation: TenantService.sessionGeneration,
    revision: _revision,
  );

  bool isCurrent(OrganizationFunctionScope expected) =>
      ref.mounted && expected.org == TenantService.currentOrganizationId &&
      expected == scope;

  // Тесты отдельных экранов переключают режим без организации и диска.
  @visibleForTesting
  void set(OrganizationFunction fn) {
    if (state != fn) state = fn;
  }

  /// Сначала синхронно меняем оба представления, затем проверяем запись.
  /// Старый кэш профиля может дополнить только отсутствующую настройку.
  Future<FunctionPublication> publish(
    OrganizationFunction fn, {
    required OrganizationFunctionScope expected,
    FunctionSource source = FunctionSource.organization,
  }) async {
    if (expected.org == null || !isCurrent(expected)) {
      return FunctionPublication.stale;
    }
    if (source == FunctionSource.cachedProfile && TenantService._hasOrgFunction) {
      return FunctionPublication.stale;
    }
    if (state != fn) _revision++;
    final applied = scope;
    final saving = TenantService._setOrganizationFunction(fn);
    set(fn);
    var saved = await saving;
    if (!isCurrent(applied)) return FunctionPublication.stale;
    // Свежий профиль записывается целиком в currentUserProvider. Для
    // событий и ответов редактора обновляем только функцию сотрудника.
    if (source == FunctionSource.organization) {
      final owner = ref.read(offlineIdentityProvider);
      if (owner.org == applied.org && owner.user != null) {
        final offlineSaved = await ref.read(offlineAuthVaultProvider).updateOrganizationFunction(
          serverBaseUrl: AppConstants.baseUrl,
          organizationId: owner.org!,
          userId: owner.user!,
          function: fn.apiValue,
          current: () => isCurrent(applied) && ref.read(offlineIdentityProvider) == owner,
        );
        if (!isCurrent(applied)) return FunctionPublication.stale;
        saved = saved && offlineSaved;
      }
    }
    ref.read(organizationFunctionSaveFailedProvider.notifier).update(!saved);
    return saved ? FunctionPublication.saved : FunctionPublication.notSaved;
  }
}

final currentOrganizationFunctionProvider =
    NotifierProvider<CurrentOrganizationFunction, OrganizationFunction>(
  CurrentOrganizationFunction.new,
);

/// Повторный вход в ту же организацию тоже завершает доступ к старым данным.
final tenantSessionProvider = Provider.autoDispose<int>((ref) {
  final generation = TenantService._sessionGeneration;
  void changed() => ref.invalidateSelf();
  generation.addListener(changed);
  ref.onDispose(() => generation.removeListener(changed));
  return generation.value;
});
