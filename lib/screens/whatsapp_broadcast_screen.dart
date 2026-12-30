import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../database/offline_identity.dart';
import '../models/announcement_audience.dart';
import '../models/permission_key.dart';
import '../services/list_revalidation.dart';
import '../services/announcement_recipients.dart';
import '../models/pulse_review.dart';
import '../providers/connectivity_provider.dart';
import '../services/pulse_review_service.dart';
import '../services/whatsapp_drafts.dart';
import 'pulse_review_queue_screen.dart';
import 'whatsapp_draft_editor.dart';
import '../models/whatsapp_broadcast_models.dart';
import '../services/permission_service.dart';
import '../services/realtime_transport.dart';
import '../services/tenant_service.dart';
import '../services/whatsapp_broadcast_service.dart';
import '../utils/app_theme.dart';
import '../utils/debt_range.dart';
import '../utils/money_format.dart';
import '../utils/network_errors.dart';
import '../utils/pulse_ai.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/account_phone_dialog.dart';
import '../widgets/ios_ui.dart';
import '../widgets/whatsapp_director_settings.dart';
import '../widgets/whatsapp_groups_widgets.dart';
import '../widgets/whatsapp_subscription_link.dart';
import '../widgets/whatsapp_payment_preview.dart';
import 'whatsapp_dialog_chat_sheet.dart';
import '../utils/directory_search.dart';
import '../widgets/house_selection_dialog.dart';
import '../services/base_api_service.dart';

const Color _kWaGreen = Color(0xFF25D366);
const Color _kWaDarkGreen = Color(0xFF128C7E);

bool _canRequestPayments(PermissionSnapshot rights) =>
    rights.isLoaded &&
    rights.hasPermission(PermissionKey.announcementRead) &&
    rights.hasPermission(PermissionKey.announcementCreate) &&
    rights.hasPermission(PermissionKey.accountCreate);

String _formatWaNetworkError(Object error, {required String prefix}) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['detail'] != null) {
      final d = data['detail'].toString().trim();
      if (d.isNotEmpty) return d;
    }
    if (isNetworkError(error)) {
      return '$prefix: нет связи с сервером (таймаут). Проверьте интернет или VPN и повторите.';
    }
    return '$prefix: ${humanizeError(error)}';
  }
  return '$prefix: $error';
}

/// Центр WhatsApp-рассылок абонентам (iOS 26 Liquid Glass).
///
/// Возможности:
/// - Подключение WhatsApp по QR-коду (мультитенантная сессия whatsapp-web.js).
/// - Автоматический список всех абонентов с указанным телефоном (и переключение
///   на всех абонентов для быстрого дозаполнения номеров).
/// - Фильтры по сумме долга (`от 5 000 до 10 000 ₽`, `от 10 000 ₽ до ∞`, ручной ввод),
///   по котельной, конкретному дому и поиску.
/// - Выборочная (галочки) или массовая (всем по фильтру) отправка.
/// - Шаблоны с переменными `{{fio}}`, `{{sum}}`, `{{address}}`, `{{apartment}}`,
///   `{{period}}`, живой предпросмотр, антибан-джиттер и журнал доставок.
class WhatsappBroadcastScreen extends ConsumerStatefulWidget {
  final String? initialTitle;
  final String? initialMessage;
  final int? initialLocationId;
  final int? initialBoilerHouseId;
  final List<int>? initialAccountIds;
  final AnnouncementAudience? announcementAudience;
  final bool Function()? announcementIsCurrent;
  final double? initialDebtMin;
  final double? initialDebtMax;

  const WhatsappBroadcastScreen({
    super.key,
    this.initialTitle,
    this.initialMessage,
    this.initialLocationId,
    this.initialBoilerHouseId,
    this.initialAccountIds,
    this.announcementAudience,
    this.announcementIsCurrent,
    this.initialDebtMin,
    this.initialDebtMax,
  });

  @override
  ConsumerState<WhatsappBroadcastScreen> createState() =>
      _WhatsappBroadcastScreenState();
}

typedef _GisPolicy = ({bool enabled, int? version});

class _WhatsappBroadcastScreenState
    extends ConsumerState<WhatsappBroadcastScreen>
    with RealtimeScreenMixin<WhatsappBroadcastScreen> {
  String _activeTab = 'recipients'; // recipients | campaigns | dialogs | monthly

  // ── Сессия WhatsApp ──
  WhatsappSessionStatus? _session;
  bool _sessionLoading = true;
  Timer? _sessionPollTimer;

  // ── Фильтры получателей ──
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _debtMinCtrl = TextEditingController();
  final TextEditingController _debtMaxCtrl = TextEditingController();
  Timer? _searchDebounce;

  bool _mobileFiltersExpanded = false;
  bool _onlyWithPhone = true;
  bool _onlyDebtors = false;
  bool _onlyNotSentThisMonth = false;
  bool _onlyMissingDossier = false;
  late DebtRange _debt;
  double? get _debtMin => _debt.min;
  double? get _debtMax => _debt.max;
  int? _boilerHouseId;
  int? _locationId;
  String _sortBy = 'debt_desc';

  List<Map<String, dynamic>> _boilerHouses = [];
  List<Map<String, dynamic>> _locations = [];
  final _chosenHouses = <int, String>{};

  // ── Список получателей ──
  WhatsappRecipientsPage? _recipientsPage;
  bool _recipientsLoading = true;
  String? _recipientsError;
  bool _selectAllFiltered = true;
  final Map<int, WhatsappRecipientItem?> _selectedAccounts = {};

  // ── Кампании и авто-поллинг ──
  List<WhatsappCampaignItem> _campaigns = [];
  String _campaignStatusFilter = 'all'; // all | active | completed | stopped
  bool _campaignsLoading = false;
  String? _campaignsError;
  Timer? _campaignsPollTimer;
  bool _syncingResidentPhones = false;

  // ── Помесячный отчёт рассылок ──
  WhatsappMonthlyReport? _monthlyReport;
  bool _monthlyLoading = false;
  String? _monthlyError;
  late String _selectedMonth; // YYYY-MM
  String _monthlyDeliveryFilter = 'all'; // all | sent | not_sent | skipped_or_failed | in_progress | unsubscribed
  String _monthlySubTab = 'accounts'; // accounts | campaigns
  int? _monthlyBoilerHouseId;
  int? _monthlyLocationId;
  bool _monthlyIncludeDryRun = false;
  final TextEditingController _monthlySearchCtrl = TextEditingController();
  Timer? _monthlySearchDebounce;
  final Set<int> _expandedMonthlyAccounts = {};

  // ── Встроенный бот и вкладка «Диалоги» ──
  WhatsappDialogsPage? _dialogsPage;
  WhatsappBotSummary _botSummary = const WhatsappBotSummary();
  WhatsappBotSummary _dialogCounts = const WhatsappBotSummary();
  bool _dialogsLoading = false;
  String? _dialogsError;
  String _dialogsFilter = 'active'; // active | unread | needs_operator | owner_phone | bot_active | closed | all
  bool _onlyResidents = true; // По умолчанию скрываем всех, кроме жильцов дома (привязанных к Л/С)
  final TextEditingController _dialogsSearchCtrl = TextEditingController();
  Timer? _dialogsSearchDebounce;
  Timer? _dialogsPollTimer;
  bool _togglingBot = false;
  bool _togglingPulseDm = false;
  bool _togglingGisDirect = false;

  final _sessionGeneration = TenantService.sessionGeneration;
  final _audienceRevision = ValueNotifier<int>(0);
  bool get _fromEditor => widget.announcementAudience != null;
  bool get _restricted => widget.announcementAudience?.restricted == true;
  late final OfflineIdentity _owner;

  bool get _currentOwner => mounted &&
      _sessionGeneration == TenantService.sessionGeneration &&
      _owner == ref.read(offlineIdentityProvider) &&
      (widget.announcementIsCurrent?.call() ?? true);

  bool get _canCompose {
    if (!_currentOwner) return false;
    return _canReadRecipients &&
        ref.read(permissionStateProvider).hasPermission(PermissionKey.announcementCreate);
  }

  final _gisPolicy = ValueNotifier<_GisPolicy>((enabled: false, version: null));
  PulseReviewSummary? _pulseReviewSummary;
  bool _pulseReviewQueueOpen = false;
  int _versionPulseSummary = 0;

  // GET настроек и список диалогов могут прийти уже после успешного PATCH.
  void _acceptBotSummary(WhatsappBotSummary next) {
    final version = _gisPolicy.value.version;
    if (version != null && (next.gisPolicyVersion ?? -1) < version) return;
    final prior = DateTime.tryParse(_botSummary.updatedAt ?? '');
    final updated = DateTime.tryParse(next.updatedAt ?? '');
    if (prior != null && (updated == null || updated.isBefore(prior))) return;
    _botSummary = next;
    if (updated != null || next.gisPolicyVersion != null) {
      _gisPolicy.value = (
        enabled: next.allowGisOwnerMatchWithoutConsent,
        version: next.gisPolicyVersion,
      );
    }
  }

  Future<int?> _refreshGisPolicy() async {
    if (!_currentOwner) return null;
    final before = _restricted ? _recipientsPage : null;
    // The restricted reload invalidates the open preview immediately. Only
    // this single revision may be rechecked. A concurrent change to rights,
    // session, connection or recipients still requires a new selection.
    final expected = _audienceRevision.value + 1;
    await Future.wait([
      _loadBotSummarySilent(),
      _loadRecipients(silent: true),
      if (_activeTab == 'monthly') _loadMonthlyReport(silent: true),
    ]);
    final after = _recipientsPage;
    if (before == null || after == null || !_canCompose ||
        _recipientsLoading || _recipientsError != null ||
        _audienceRevision.value != expected ||
        !sameAnnouncementRecipients(before, after)) {
      return null;
    }
    return expected;
  }

  // ── Групповые чаты WhatsApp (мониторинг 24/7) ──
  WhatsappGroupsPage? _groupsPage;
  bool _groupsLoading = false;
  bool _groupsSyncing = false;
  bool _groupsExpanded = false; // По умолчанию свёрнуто — разворачивается по клику
  final Set<int> _togglingGroupIds = {};
  final TextEditingController _groupsSearchCtrl = TextEditingController();
  String _groupsSearchQuery = '';

  // ── Запомненный черновик сообщения ──
  String? _draftTitle;
  String? _draftMessage;

  bool get _hasInvalidDebtRange => _debt.invalid;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
    _owner = ref.read(offlineIdentityProvider);
    _draftTitle = widget.initialTitle;
    _draftMessage = widget.initialMessage;
    _locationId = widget.initialLocationId;
    _boilerHouseId = widget.initialBoilerHouseId;
    _debtMinCtrl.text = formatDebtRubles(widget.initialDebtMin);
    _debtMaxCtrl.text = formatDebtRubles(widget.initialDebtMax);
    _debt = DebtRange(_debtMinCtrl.text, _debtMaxCtrl.text);
    if (!_fromEditor && widget.initialAccountIds != null &&
        widget.initialAccountIds!.isNotEmpty) {
      _selectAllFiltered = false;
      _selectedAccounts.addEntries(widget.initialAccountIds!.map((id) => MapEntry(id, null)));
    }

    ref.listenManual(
      permissionStateProvider.select((p) => (
        p.isLoaded,
        _fromEditor ? p.version : null,
        p.hasPermission(PermissionKey.scopeAllObjects),
        p.hasPermission(PermissionKey.announcementRead),
        p.hasPermission(PermissionKey.announcementCreate),
      )),
      (_, _) {
        _audienceRevision.value++;
        _loadRecipients();
      },
    );
    ref.listenManual(tenantSessionProvider, (_, _) => _audienceRevision.value++);
    ref.listenManual(offlineIdentityProvider, (_, _) => _audienceRevision.value++);
    ref.listenManual(isOfflineProvider, (_, _) {
      _audienceRevision.value++;
      if (_restricted) _loadRecipients();
    });
    _loadInitialData();
    _dialogsPollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!mounted || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          ref.read(realtimeTransportProvider).replayActive ||
          ref.read(isOfflineProvider) || ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      if (_activeTab == 'dialogs') {
        _loadDialogs(silent: true);
      } else {
        _loadBotSummarySilent();
      }
    });
    subscribeRealtime(
      const {
        'whatsapp_campaign', 'whatsapp_dialog', 'whatsapp_group',
        'whatsapp_settings', 'whatsapp_proxy', 'pulse_review', 'pulse_reviews',
        'account', 'payment_document',
        'saved_location', 'management_company', 'boiler_house',
      },
      readsFromServer: true,
      onEvents: (events) {
        bool changed(String kind) => events.any((e) => e.matchesEntity(kind));
        final campaign = changed('whatsapp_campaign');
        final settings = changed('whatsapp_settings') || changed('whatsapp_proxy');
        if (changed('pulse_review') || changed('pulse_reviews')) {
          _loadPulseReviewSummarySilent();
        }
        if (settings) _loadSessionStatus(silent: true);
        if (changed('saved_location') || changed('management_company') ||
            changed('boiler_house')) {
          _loadScopeDictionaries();
        }
        if (campaign) _loadCampaigns(silent: true);
        if (_activeTab == 'monthly' && (campaign || changed('whatsapp_settings'))) {
          _loadMonthlyReport(silent: true);
        }
        if (campaign ||
            (_restricted && (changed('saved_location') ||
                changed('management_company') || changed('boiler_house'))) ||
            changed('whatsapp_settings') ||
            changed('account') ||
            changed('payment_document')) {
          _loadRecipients(silent: true);
        }
        if (campaign || settings || changed('whatsapp_dialog') ||
            changed('whatsapp_group') || changed('account')) {
          if (_activeTab == 'dialogs') {
            _loadDialogs(silent: true);
          } else {
            _loadBotSummarySilent();
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _campaignRead?.cancel();
    _audienceRevision.dispose();
    _gisPolicy.dispose();
    _searchDebounce?.cancel();
    _monthlySearchDebounce?.cancel();
    _dialogsSearchDebounce?.cancel();
    _sessionPollTimer?.cancel();
    _campaignsPollTimer?.cancel();
    _dialogsPollTimer?.cancel();
    _searchCtrl.dispose();
    _monthlySearchCtrl.dispose();
    _dialogsSearchCtrl.dispose();
    _groupsSearchCtrl.dispose();
    _debtMinCtrl.dispose();
    _debtMaxCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    await Future.wait([
      _loadSessionStatus(),
      _loadScopeDictionaries(),
      _loadRecipients(),
      _loadCampaigns(silent: true),
      _loadBotSummarySilent(),
      _loadPulseReviewSummarySilent(),
    ]);
  }

  Future<void> _loadPulseReviewSummarySilent() async {
    // The queue refreshes its own counters. Read the badge once on return,
    // not once per review event while processing a batch.
    if (!mounted || _pulseReviewQueueOpen ||
        _sessionGeneration != TenantService.sessionGeneration ||
        ref.read(isOfflineProvider)) {
      return;
    }
    if (!ref
        .read(permissionStateProvider)
        .hasPermission(PermissionKey.announcementRead)) {
      return;
    }
    final version = ++_versionPulseSummary;
    try {
      final summary = await ref.read(pulseReviewServiceProvider).fetchSummary();
      if (!mounted ||
          version != _versionPulseSummary ||
          _sessionGeneration != TenantService.sessionGeneration) {
        return;
      }
      setState(() => _pulseReviewSummary = summary);
    } catch (_) {
      if (!mounted || version != _versionPulseSummary) return;
      if (_pulseReviewSummary != null) {
        setState(() => _pulseReviewSummary = null);
      }
    }
  }

  Future<void> _openPulseReviewQueue() async {
    if (_pulseReviewQueueOpen) return;
    _pulseReviewQueueOpen = true;
    int? openConversationId;
    int? openGroupChatId;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) => PulseReviewQueueScreen(
          onOpenConversation: (conversationId) {
            openConversationId = conversationId;
            Navigator.of(routeContext).pop();
          },
          onOpenGroupChat: (groupChatId) {
            openGroupChatId = groupChatId;
            Navigator.of(routeContext).pop();
          },
        ),
      ),
    ).whenComplete(() => _pulseReviewQueueOpen = false);
    if (!mounted || _sessionGeneration != TenantService.sessionGeneration) {
      return;
    }
    _loadPulseReviewSummarySilent();
    if (openConversationId != null) {
      await _openConversationFromReview(openConversationId!);
    } else if (openGroupChatId != null) {
      await _openGroupChatFromReview(openGroupChatId!);
    }
  }

  Future<void> _openConversationFromReview(int conversationId) async {
    if (!mounted || _sessionGeneration != TenantService.sessionGeneration) {
      return;
    }
    setState(() => _activeTab = 'dialogs');
    WhatsappDialogItem? existing;
    for (final item in _dialogsPage?.items ?? const <WhatsappDialogItem>[]) {
      if (item.id == conversationId) {
        existing = item;
        break;
      }
    }
    final canCreate = ref
        .read(permissionStateProvider)
        .hasPermission(PermissionKey.announcementCreate);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WhatsappDialogChatSheet(
        ref: ref,
        conversationId: conversationId,
        initialDialog: existing,
        canCreate: canCreate,
        onChanged: () {
          _loadDialogs(silent: true);
          _loadRecipients(silent: true);
          _loadPulseReviewSummarySilent();
        },
      ),
    );
    if (mounted) _loadDialogs(silent: true);
  }

  Future<void> _openGroupChatFromReview(int groupChatId) async {
    if (!mounted || _sessionGeneration != TenantService.sessionGeneration) {
      return;
    }
    setState(() {
      _activeTab = 'dialogs';
      _groupsExpanded = true;
    });
    if (_groupsPage == null && !ref.read(isOfflineProvider)) {
      await _loadGroupsSilent();
    }
    if (!mounted || _sessionGeneration != TenantService.sessionGeneration) {
      return;
    }
    WhatsappGroupChatItem? matched;
    for (final item in _groupsPage?.items ?? const <WhatsappGroupChatItem>[]) {
      if (item.id == groupChatId) {
        matched = item;
        break;
      }
    }
    final group =
        matched ??
        WhatsappGroupChatItem(
          id: groupChatId,
          groupJid: '',
          subject: 'Группа #$groupChatId',
        );
    final canCreate = ref
        .read(permissionStateProvider)
        .hasPermission(PermissionKey.announcementCreate);
    await _openGroupActivitySheet(group, canCreate: canCreate);
  }

  // Сводка и список возвращают один счётчик. Запоздалый ответ не должен
  // вернуть старое число после прочтения или смены фильтра жильцов.
  int _versionBotSummary = 0;
  // Both GETs carry the DM setting. SQLite can give successive writes the same updated_at.
  int _pulseDmRevision = 0;

  void _acceptDialogSummary(WhatsappBotSummary summary, int pulseRevision) {
    // В офлайн-снимке есть счётчики, но нет версии настроек бота.
    _dialogCounts = summary;
    if (pulseRevision == _pulseDmRevision) _acceptBotSummary(summary);
  }

  Future<void> _loadBotSummarySilent() async {
    final version = ++_versionBotSummary;
    final pulseRevision = _pulseDmRevision;
    try {
      final sum = await ref
          .read(whatsappBroadcastServiceProvider)
          .getBotSettings(residentsOnly: _onlyResidents);
      if (!mounted || version != _versionBotSummary) return;
      setState(() => _acceptDialogSummary(sum, pulseRevision));
    } catch (_) {
      // Не блокируем основной экран при отсутствии данных бота
    }
  }

  int _versionDialogs = 0;
  Future<void> _loadDialogs({bool silent = false}) async {
    final version = ++_versionDialogs;
    final summaryVersion = ++_versionBotSummary;
    final pulseRevision = _pulseDmRevision;
    if (!silent) {
      setState(() {
        _dialogsLoading = true;
        _dialogsError = null;
      });
    }
    _loadGroupsSilent();
    try {
      final page =
          await ref.read(whatsappBroadcastServiceProvider).listDialogs(
                filter: _dialogsFilter,
                residentsOnly: _onlyResidents,
                search: _dialogsSearchCtrl.text,
              );
      if (!mounted || version != _versionDialogs) return;
      setState(() {
        _dialogsPage = page;
        if (summaryVersion == _versionBotSummary) {
          _acceptDialogSummary(page.summary, pulseRevision);
        }
        _dialogsLoading = false;
      });
    } catch (e) {
      if (!mounted || version != _versionDialogs) return;
      setState(() {
        _dialogsLoading = false;
        if (!silent) {
          _dialogsError =
              _formatWaNetworkError(e, prefix: 'Не удалось загрузить диалоги');
        }
      });
    }
  }

  Future<void> _toggleBotEnabled(bool nextVal) async {
    if (_togglingBot) return;
    setState(() => _togglingBot = true);
    try {
      final sum = await ref
          .read(whatsappBroadcastServiceProvider)
          .updateBotSettings(
            botEnabled: nextVal,
            ifUnmodifiedSince: _botSummary.updatedAt,
            residentsOnly: _onlyResidents,
          );
      if (!mounted) return;
      setState(() {
        _acceptBotSummary(sum);
        _togglingBot = false;
      });
      if (_groupsPage?.items.any((g) => g.pulseHourlyStatus != null) == true) {
        unawaited(_loadGroupsSilent());
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextVal
                ? 'Умный бот WhatsApp включён'
                : 'Умный бот WhatsApp поставлен на паузу (сообщения продолжают сохраняться)',
          ),
          backgroundColor: nextVal ? _kWaDarkGreen : AppTheme.orange(context),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _togglingBot = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_formatWaNetworkError(e, prefix: 'Ошибка настройки бота')),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Future<void> _togglePulseDm(bool enabled) async {
    bool canEdit() {
      final rights = ref.read(permissionStateProvider);
      return _sessionGeneration == TenantService.sessionGeneration &&
          rights.hasPermission(PermissionKey.announcementRead) &&
          rights.hasPermission(PermissionKey.announcementCreate) &&
          !ref.read(isOfflineProvider) &&
          !_togglingBot && !_togglingPulseDm;
    }

    final before = _botSummary;
    if (!canEdit() || before.pulseDmEnabled == null ||
        (!before.pulseDmWaiting && before.pulseDmEnabled == enabled)) {
      return;
    }
    if (enabled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Включить автоответы для всей организации?'),
          content: const Text(
            'Pulse AI отвечает на свободные вопросы в активных личных чатах. '
            'Только на новые сообщения после включения.\n\n'
            'Для подготовки ответа Pulse AI отправляет два запроса во внешний сервис. Для контекста '
            'используются последние реплики, тема обращения и справочные данные УК. '
            'Маскировка может пропустить личные данные в тексте.\n\n'
            'ИИ не должен раскрывать в ответе суммы, номера счетов или личные данные. '
            'Ответ уйдёт автоматически без проверки оператором. ИИ может ошибаться. '
            'Сложный вопрос попадёт в очередь на проверку. Бот продолжит отвечать на новые сообщения в этом чате. '
            'Ручные черновики работают отдельно.\n\n'
            'Нужно разрешение на передачу переписки во внешний сервис и автоматическую отправку ответов.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              key: const Key('wa_pulse_dm_confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Разрешение получено, включить'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !canEdit()) return;
      if (_botSummary.updatedAt != before.updatedAt ||
          _botSummary.pulseDmAutomatic != before.pulseDmAutomatic ||
          _botSummary.pulseDmEnabled != before.pulseDmEnabled) {
        _toast('Настройки изменились. Проверьте их ещё раз.', AppTheme.orange(context));
        return;
      }
    }
    setState(() => _togglingPulseDm = true);
    try {
      final result = await ref.read(whatsappBroadcastServiceProvider).updateBotSettings(
        pulseDmEnabled: enabled,
        ifUnmodifiedSince: before.updatedAt,
        residentsOnly: _onlyResidents,
      );
      if (!mounted || _sessionGeneration != TenantService.sessionGeneration) return;
      setState(() {
        _pulseDmRevision++;
        _acceptBotSummary(result);
      });
      if (_botSummary.pulseDmEnabled != enabled || _botSummary.pulseDmAutomatic == true) {
        _toast('Сервер не подтвердил изменение автоответов.', AppTheme.orange(context));
        unawaited(_loadBotSummarySilent());
      }
    } catch (e) {
      if (!mounted || _sessionGeneration != TenantService.sessionGeneration) return;
      unawaited(_loadBotSummarySilent());
      _toast(
        pulseAiMessage(_formatWaNetworkError(e, prefix: 'Не удалось изменить автоответы Pulse AI')),
        AppTheme.red(context),
      );
    } finally {
      if (mounted) setState(() => _togglingPulseDm = false);
    }
  }

  Future<void> _toggleGisOwnerMatchDirect(bool nextVal) async {
    bool canEdit() {
      final rights = ref.read(permissionStateProvider);
      return rights.isAdmin &&
          rights.hasPermission(PermissionKey.announcementCreate) &&
          !ref.read(isOfflineProvider) &&
          _sessionGeneration == TenantService.sessionGeneration;
    }
    if (_togglingGisDirect || !canEdit()) return;
    final prior = _gisPolicy.value;
    final updatedAt = _botSummary.updatedAt;
    final policyMessage = nextVal
        ? 'Во всех новых рассылках сотрудники по умолчанию смогут отправлять сообщения без согласия и ответа жильца при совпадении адреса квартиры и ФИО собственника. Совпадение не подтверждает принадлежность номера.'
        : 'В новых рассылках для номеров ГИС по умолчанию потребуется явное согласие жильца.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Изменить настройку для всей организации?'),
        scrollable: true,
        content: Text(
          '$policyMessage'
          '\n\nДля отдельной новой рассылки можно выбрать другой режим. При отключении общей настройки номера ГИС без согласия в уже созданных очередях будут пропущены, даже если позже её снова включить. Отписанные номера исключаются.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            key: const Key('wa_confirm_gis_policy'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(nextVal ? 'Включить для всех' : 'Выключить для всех'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || !canEdit()) return;
    if (prior != _gisPolicy.value) {
      _toast('Настройка уже изменилась. Проверьте её ещё раз.', AppTheme.orange(context));
      return;
    }
    setState(() => _togglingGisDirect = true);
    try {
      final sum = await ref
          .read(whatsappBroadcastServiceProvider)
          .updateBotSettings(
            allowGisOwnerMatchWithoutConsent: nextVal,
            expectedGisPolicyVersion: prior.version,
            ifUnmodifiedSince: prior.version == null ? updatedAt : null,
            residentsOnly: _onlyResidents,
          );
      if (!mounted) return;
      setState(() {
        _acceptBotSummary(sum);
        _togglingGisDirect = false;
        _recipientsPage = null;
        _monthlyReport = null;
      });
      await _loadRecipients();
      if (!mounted) return;
      if (_gisPolicy.value.enabled != nextVal) {
        _toast('Сервер не подтвердил изменение настройки.', AppTheme.orange(context));
        return;
      }
      _toast(
        nextVal
            ? 'Для новых рассылок организации включена прямая отправка по ГИС. Отписанные исключаются.'
            : 'Для новых рассылок по умолчанию нужно согласие. Номера ГИС без согласия в текущих очередях будут пропущены.',
        nextVal ? _kWaDarkGreen : AppTheme.orange(context),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _togglingGisDirect = false);
      if (e is DioException && {409, 412}.contains(e.response?.statusCode)) {
        unawaited(_refreshGisPolicy());
      }
      _toast(
        _formatWaNetworkError(e, prefix: 'Ошибка настройки отправки ГИС'),
        AppTheme.red(context),
      );
    }
  }

  Future<void> _quickApplyOwnerPhone(WhatsappDialogItem d) async {
    try {
      final res = await ref
          .read(whatsappBroadcastServiceProvider)
          .applyOwnerPhone(d.id);
      if (!mounted) return;
      final newDisp = res['new_phone_display']?.toString() ??
          d.extractedOwnerPhoneDisplay ??
          d.extractedOwnerPhone ??
          '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Номер собственника $newDisp подставлен в Л/С'),
          backgroundColor: _kWaDarkGreen,
        ),
      );
      await _loadDialogs(silent: true);
      _loadRecipients(silent: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_formatWaNetworkError(e, prefix: 'Не удалось подставить номер')),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Future<void> _openDialogChat(
    WhatsappDialogItem d, {
    required bool canCreate,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WhatsappDialogChatSheet(
        ref: ref,
        conversationId: d.id,
        initialDialog: d,
        canCreate: canCreate,
        onChanged: () {
          _loadDialogs(silent: true);
          _loadRecipients(silent: true);
        },
      ),
    );
  }

  Future<void> _loadScopeDictionaries() async {
    final svc = ref.read(whatsappBroadcastServiceProvider);
    try {
      final results = await Future.wait([
        svc.fetchBoilerHouses(),
        firstHouseMenuPage(ref.read(dioProvider)),
      ]);
      if (!mounted) return;
      setState(() {
        _boilerHouses = results[0];
        _locations = results[1];
      });
    } catch (_) {
      // справочники опциональны — не блокируем экран
    }
  }

  int _versionSessionStatus = 0;
  Future<void> _loadSessionStatus({bool silent = false}) async {
    final version = ++_versionSessionStatus;
    if (!silent) setState(() => _sessionLoading = true);
    try {
      final st =
          await ref.read(whatsappBroadcastServiceProvider).getSessionStatus();
      if (!mounted || version != _versionSessionStatus) return;
      setState(() {
        _session = st;
        _sessionLoading = false;
      });
      _syncSessionPolling(st);
    } catch (e) {
      if (!mounted || version != _versionSessionStatus) return;
      final offline = WhatsappSessionStatus(
        orgId: '',
        status: 'gateway_offline',
        lastError: isNetworkError(e)
            ? 'Статус WhatsApp обновится при подключении. Для отправки нужна сеть.'
            : _formatWaNetworkError(e, prefix: 'Не удалось получить статус WhatsApp'),
      );
      setState(() {
        _sessionLoading = false;
        _session = offline;
      });
      _syncSessionPolling(offline);
    }
  }

  void _syncSessionPolling(WhatsappSessionStatus st) {
    if (st.isConnecting) {
      _sessionPollTimer ??= Timer.periodic(
        const Duration(seconds: 2),
        (_) => _loadSessionStatus(silent: true),
      );
    } else {
      _sessionPollTimer?.cancel();
      _sessionPollTimer = null;
    }
  }

  Future<void> _openDraft() async {
    final owner = ref.read(whatsappDraftsProvider);
    if (owner == null) return;
    try {
      final saved = await owner.read();
      if (!mounted || ref.read(whatsappDraftsProvider) != owner) return;
      final draft = await showDialog<WhatsappDraft>(
        context: context,
        builder: (_) => WhatsappDraftEditor(
          owner: owner,
          initial: saved ?? (title: _draftTitle ?? '', message: _draftMessage ?? ''),
        ),
      );
      if (!mounted || draft == null || ref.read(whatsappDraftsProvider) != owner) return;
      if (ref.read(isOfflineProvider)) {
        _toast('Черновик сохранён. Проверка получателей требует связи.', AppTheme.orange(context));
        return;
      }
      _searchDebounce?.cancel();
      setState(() {
        _activeTab = 'recipients';
        _recipientsPage = null;
        _selectedAccounts.clear();
        _selectAllFiltered = false;
      });
      await _loadRecipients(review: draft);
    } catch (_) {
      if (mounted) _toast('Не удалось открыть локальный черновик', AppTheme.red(context));
    }
  }

  int _versionRecipients = 0;
  Future<void> _loadRecipients({bool silent = false, WhatsappDraft? review}) async {
    if (!silent) _searchDebounce?.cancel();
    final version = ++_versionRecipients;
    if (_restricted) _audienceRevision.value++;
    if (!_currentOwner || !_canReadRecipients ||
        (_restricted && ref.read(isOfflineProvider))) {
      setState(() {
        _recipientsPage = null;
        _recipientsLoading = false;
        _selectedAccounts.clear();
        _recipientsError = _restricted && ref.read(isOfflineProvider)
            ? 'Подключитесь к сети, чтобы проверить получателей объявления'
            : 'Нет доступа к списку получателей';
      });
      return;
    }
    if (_hasInvalidDebtRange) {
      setState(() {
        _recipientsLoading = false;
        _recipientsError = null;
      });
      return;
    }
    if (!silent || _restricted) {
      setState(() {
        _recipientsLoading = true;
        _recipientsError = null;
        if (_restricted) _recipientsPage = null;
      });
    }
    try {
      final service = ref.read(whatsappBroadcastServiceProvider);
      bool current() => _currentOwner && version == _versionRecipients &&
          _canReadRecipients && (!_restricted || !ref.read(isOfflineProvider));
      Future<WhatsappRecipientsPage> fetch(int? locationId, int skip) =>
          service.fetchRecipients(
            requireFresh: _restricted || review != null,
            onlyWithPhone: _onlyWithPhone,
            onlyDebtors: _onlyDebtors,
            onlyNotSentThisMonth: _onlyNotSentThisMonth,
            onlyMissingDossier: _onlyMissingDossier,
            debtMin: _debtMin,
            debtMax: _debtMax,
            boilerHouseId: _boilerHouseId,
            locationId: locationId,
            search: _searchCtrl.text.trim(),
            sortBy: _sortBy,
            skip: skip,
            limit: 250,
          );
      final page = _restricted
          ? await announcementRecipients(
              widget.announcementAudience!,
              fetch: fetch,
              current: current,
            )
          : await fetch(_locationId, 0);
      if (!current()) return;
      setState(() {
        _recipientsPage = page;
        if (_restricted) {
          final allowed = page.items.where(_canSelectAccount)
              .map((item) => item.accountId).toSet();
          _selectedAccounts.removeWhere((id, _) => !allowed.contains(id));
        }
        for (final item in page.items) {
          if (_selectedAccounts.containsKey(item.accountId)) {
            _selectedAccounts[item.accountId] = item;
          }
        }
        if ((_botSummary.updatedAt == null && _gisPolicy.value.version == null) ||
            (page.gisPolicyVersion ?? -1) > (_gisPolicy.value.version ?? -1)) {
          _gisPolicy.value = (
            enabled: page.allowGisOwnerMatchWithoutConsent,
            version: page.gisPolicyVersion,
          );
        }
        _recipientsLoading = false;
        _recipientsError = null;
        if (review != null) {
          _draftTitle = review.title;
          _draftMessage = review.message;
          _selectAllFiltered = false;
          _selectedAccounts.clear();
        }
      });
      if (review != null) {
        _toast('Данные обновлены. Выберите получателей и проверьте текст перед отправкой.', _kWaDarkGreen);
      }
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      if (!mounted || version != _versionRecipients) return;
      setState(() {
        _recipientsLoading = false;
        if (_restricted) _selectedAccounts.clear();
        _recipientsError = _restricted && isNetworkError(e)
            ? 'Связь прервана. Заново проверьте получателей объявления.'
            : isNetworkError(e)
            ? 'Список по этим фильтрам ещё не сохранён. Обновите его при подключении.'
            : detail ?? humanizeError(e);
      });
    } catch (e) {
      if (!mounted || version != _versionRecipients) return;
      setState(() {
        _recipientsLoading = false;
        if (_restricted) _selectedAccounts.clear();
        _recipientsError = 'Ошибка загрузки: $e';
      });
    }
  }

  // A just-created campaign may not be visible in the history GET yet.
  final _campaignReceipts = <int, WhatsappCampaignItem>{};
  ListRevalidation? _campaignRead;
  bool _campaignRequestActive = false;
  bool get _loadingHistory => _campaignRequestActive || _campaignRead?.waiting == true;
  int _versionCampaigns = 0;
  Future<void> _loadCampaigns({bool silent = false}) async {
    _campaignRead?.cancel();
    final refresh = _campaignRead = ListRevalidation();
    final version = ++_versionCampaigns;
    _campaignRequestActive = true;
    if (!silent) {
      setState(() {
        _campaignsLoading = true;
        _campaignsError = null;
      });
    }
    try {
      void apply(List<WhatsappCampaignItem> list) {
        if (!_currentOwner || version != _versionCampaigns) return;
        setState(() {
          for (final item in list) {
            _campaignReceipts.remove(item.id);
          }
          _campaigns = [..._campaignReceipts.values.toList().reversed, ...list];
          _campaignsLoading = false;
          _campaignsError = null;
        });
        _syncCampaignPolling();
      }

      apply(await ref.read(whatsappBroadcastServiceProvider)
          .listCampaigns(revalidation: refresh));
      refresh.listen((response) => apply(WhatsappBroadcastService.parseCampaigns(response)));
    } catch (e) {
      if (!_currentOwner || version != _versionCampaigns) return;
      if (!silent || _campaigns.isEmpty) {
        setState(() {
          _campaignsLoading = false;
          _campaignsError = 'Ошибка загрузки кампаний: $e';
        });
      }
    } finally {
      if (version == _versionCampaigns) _campaignRequestActive = false;
    }
  }

  void _syncCampaignPolling() {
    final hasRunning = _campaigns.any((c) => c.isActive);
    if (hasRunning && _campaignsPollTimer == null) {
      _campaignsPollTimer = Timer.periodic(
        const Duration(seconds: 3),
        (_) {
          if (_currentOwner && !_loadingHistory &&
              !ref.read(realtimeTransportProvider).replayActive) {
            _loadCampaigns(silent: true);
          }
        },
      );
    } else if (!hasRunning && _campaignsPollTimer != null) {
      _campaignsPollTimer?.cancel();
      _campaignsPollTimer = null;
    }
  }

  void _onDebtTextChanged() {
    setState(() {
      _debt = DebtRange(_debtMinCtrl.text, _debtMaxCtrl.text);
      if ((_debtMin ?? 0) > 0) _onlyDebtors = false;
    });
    _scheduleReloadRecipients();
  }

  void _applyDebtPreset({
    bool onlyDebtors = false,
    double? min,
    double? max,
  }) {
    setState(() {
      _onlyDebtors = onlyDebtors;
      _debtMinCtrl.text = formatDebtRubles(min);
      _debtMaxCtrl.text = formatDebtRubles(max);
      _debt = DebtRange(_debtMinCtrl.text, _debtMaxCtrl.text);
    });
    _loadRecipients();
  }

  void _swapDebtBounds() {
    if (_debtMin == null || _debtMax == null) return;
    final low = _debtMax!;
    final high = _debtMin!;
    _applyDebtPreset(onlyDebtors: false, min: low, max: high);
  }

  void _scheduleReloadRecipients() {
    _searchDebounce?.cancel();
    ++_versionRecipients;
    if (_restricted) _audienceRevision.value++;
    if (_hasInvalidDebtRange) {
      setState(() {
        _recipientsLoading = false;
        _recipientsError = null;
        _recipientsPage = null;
      });
      return;
    }
    setState(() => _recipientsLoading = true);
    _searchDebounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) _loadRecipients();
    });
  }

  Future<void> _openQrConnectSheet() async {
    final connected = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WhatsappQrSheet(
        ref: ref,
        onOpenProxySettings: _openProxySettingsSheet,
      ),
    );
    await _loadSessionStatus(silent: true);
    if (connected == true && mounted) {
      _toast('WhatsApp успешно подключён!', _kWaDarkGreen);
    }
  }

  Future<void> _openProxySettingsSheet() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WhatsappProxySheet(
        ref: ref,
        initialProxy: _session?.proxy,
      ),
    );
    if (changed == true && mounted) {
      await _loadSessionStatus(silent: true);
      _toast('Настройки прокси WhatsApp обновлены', _kWaDarkGreen);
    }
  }

  Future<void> _disconnectWhatsapp() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final screenW = MediaQuery.sizeOf(ctx).width;
        final isCompact = screenW < 460;
        final textScale =
            (MediaQuery.textScalerOf(ctx).scale(14) / 14).clamp(1.0, 2.0);

        final cancelFg =
            isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
        final cancelBorder =
            cs.outline.withAlpha(isDark ? 145 : 130);
        final pauseBtnBg =
            isDark ? const Color(0xFF1A64CC) : const Color(0xFF005FCC);
        final pauseCardBg =
            isDark ? const Color(0xFF162338) : const Color(0xFFEFF6FF);
        final pauseCardBorder = isDark
            ? const Color(0xFF60A5FA).withAlpha(90)
            : const Color(0xFFBFDBFE);
        final pauseTitleColor =
            isDark ? const Color(0xFF93C5FD) : const Color(0xFF0B3D91);
        final logoutFg =
            isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C);
        final logoutBg =
            isDark ? const Color(0xFF361D22) : const Color(0xFFFEF2F2);
        final logoutBorder = isDark
            ? const Color(0xFFFF8A80).withAlpha(135)
            : const Color(0xFFF87171);
        final bodyTextColor =
            isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);

        final titleStyle =
            (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.25,
          color: cs.onSurface,
        );
        final optionLeadStyle =
            (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          height: 1.35,
        );
        final optionBodyStyle =
            (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          height: 1.35,
          color: bodyTextColor,
        );
        final btnTextStyle =
            (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.2,
        );
        const btnPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 11);
        final btnShape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        );

        final cancelBtn = OutlinedButton(
          onPressed: () => Navigator.pop(ctx),
          style: OutlinedButton.styleFrom(
            foregroundColor: cancelFg,
            side: BorderSide(color: cancelBorder),
            padding: btnPadding,
            minimumSize: const Size(0, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: btnTextStyle,
            shape: btnShape,
          ),
          child: const Text('Отмена'),
        );
        final pauseBtn = FilledButton(
          onPressed: () => Navigator.pop(ctx, 'pause'),
          style: FilledButton.styleFrom(
            backgroundColor: pauseBtnBg,
            foregroundColor: Colors.white,
            padding: btnPadding,
            minimumSize: const Size(0, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: btnTextStyle,
            shape: btnShape,
          ),
          child: const Text('Приостановить'),
        );
        final logoutBtn = OutlinedButton(
          onPressed: () => Navigator.pop(ctx, 'logout'),
          style: OutlinedButton.styleFrom(
            foregroundColor: logoutFg,
            backgroundColor: logoutBg,
            side: BorderSide(color: logoutBorder, width: 1.0),
            padding: btnPadding,
            minimumSize: const Size(0, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: btnTextStyle,
            shape: btnShape,
          ),
          child: const Text('Выйти полностью'),
        );

        return Dialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: isCompact ? 16 : 24,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isCompact ? 340 : 456),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(isCompact ? 18 : 22),
              child: LayoutBuilder(
                builder: (_, constraints) {
                  final stackActions = constraints.maxWidth < 392 * textScale;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: pauseCardBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: pauseCardBorder,
                                width: 0.8,
                              ),
                            ),
                            child: Icon(
                              Icons.link_off_rounded,
                              size: 18,
                              color: pauseTitleColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Отключить WhatsApp?',
                              style: titleStyle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: pauseCardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: pauseCardBorder,
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1.5),
                              child: Icon(
                                Icons.pause_circle_outline_rounded,
                                size: 17,
                                color: pauseTitleColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: 'Приостановить — ',
                                      style: optionLeadStyle.copyWith(
                                        color: pauseTitleColor,
                                      ),
                                    ),
                                    TextSpan(
                                      text:
                                          'временно остановить сессию (авторизация сохранится).',
                                      style: optionBodyStyle,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: logoutBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: logoutBorder.withAlpha(isDark ? 105 : 130),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1.5),
                              child: Icon(
                                Icons.logout_rounded,
                                size: 17,
                                color: logoutFg,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: 'Выйти полностью — ',
                                      style: optionLeadStyle.copyWith(
                                        color: logoutFg,
                                      ),
                                    ),
                                    TextSpan(
                                      text: 'выйти с удалением привязки.',
                                      style: optionBodyStyle,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (stackActions)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            cancelBtn,
                            const SizedBox(height: 8),
                            pauseBtn,
                            const SizedBox(height: 8),
                            logoutBtn,
                          ],
                        )
                      else
                        Row(
                          children: [
                            cancelBtn,
                            const Spacer(),
                            pauseBtn,
                            const SizedBox(width: 8),
                            logoutBtn,
                          ],
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
    if (choice == null) return;
    try {
      final st = await ref
          .read(whatsappBroadcastServiceProvider)
          .disconnectSession(logout: choice == 'logout');
      if (!mounted) return;
      setState(() => _session = st);
      _toast(
        choice == 'logout' ? 'Сессия WhatsApp сброшена' : 'WhatsApp остановлен',
        AppTheme.orange(context),
      );
    } catch (e) {
      if (mounted) _toast('Ошибка отключения: $e', AppTheme.red(context));
    }
  }

  bool get _canReadRecipients {
    final rights = ref.read(permissionStateProvider);
    return rights.isLoaded && rights.hasPermission(PermissionKey.announcementRead);
  }

  bool get _canSyncPhones =>
      _sessionGeneration == TenantService.sessionGeneration &&
      ref.read(permissionStateProvider).hasPermission(PermissionKey.announcementCreate) &&
      !ref.read(isOfflineProvider);

  Widget _phoneSyncButton() => TextButton.icon(
    key: const Key('wa_sync_residents_btn'),
    icon: Icon(_syncingResidentPhones ? Icons.hourglass_top_rounded : Icons.contact_phone_outlined),
    label: const Text('Привязать телефоны'),
    onPressed: _syncingResidentPhones || ref.watch(isOfflineProvider) ? null : _syncResidentPhones,
  );

  Future<void> _syncResidentPhones() async {
    if (_syncingResidentPhones || !_canSyncPhones) return;
    setState(() => _syncingResidentPhones = true);
    try {
      final service = ref.read(whatsappBroadcastServiceProvider);
      // У сервера нет dry-run для привязки. Оцениваем кандидатов в доступной
      // выборке без фильтров и явно отделяем оценку от результата записи.
      String? estimate;
      if (_canReadRecipients) {
        try {
          final page = await service.fetchRecipients(requireFresh: true, limit: 500);
          if (!mounted || !_canSyncPhones) return;
          if (_canReadRecipients) {
            final candidates = page.items.where((item) =>
                (item.rawAccountPhone ?? '').trim().isEmpty &&
                (item.phoneSource == 'resident' || item.phoneSource == 'dossier')).length;
            estimate = 'Проверено ${page.items.length} из ${page.total} ЛС с телефоном. '
                'Возможных привязок: $candidates. Это предварительная оценка.';
          }
        } on DioException catch (error) {
          if (error.response?.statusCode != 403) rethrow;
        }
      }
      if (!mounted || !_canSyncPhones || !identical(service, ref.read(whatsappBroadcastServiceProvider))) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('Привязать телефоны жильцов?'),
          content: Text(
            '${estimate ?? "Предварительная оценка недоступна без права просмотра получателей."}\n\n'
            'Для всей организации номера из анкет и досье попадут в пустые поля телефонов ЛС. '
            'Фильтры и отметки получателей не ограничивают эту операцию.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
            FilledButton(
              key: const Key('wa_confirm_sync_residents_btn'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Привязать телефоны'),
            ),
          ],
        ),
      );
      if (!mounted || confirm != true || !_canSyncPhones ||
          !identical(service, ref.read(whatsappBroadcastServiceProvider))) {
        return;
      }
      final res = await service.syncResidentPhones();
      if (!mounted || _sessionGeneration != TenantService.sessionGeneration) return;
      if (estimate == null || !_canReadRecipients) {
        _toast('Привязка телефонов завершена', _kWaDarkGreen);
        return;
      }
      final updated = (res['updated_accounts'] as num?)?.toInt() ?? 0;
      final checked = (res['checked_residents'] as num?)?.toInt() ?? 0;
      _toast(
        updated > 0
            ? 'Привязано к лицевым счетам: $updated (проверено жильцов: $checked)'
            : 'Все телефоны жильцов уже привязаны (проверено: $checked)',
        _kWaDarkGreen,
      );
      await _loadRecipients(silent: true);
    } catch (e) {
      if (mounted) {
        _toast('Ошибка синхронизации телефонов: $e', AppTheme.red(context));
      }
    } finally {
      if (mounted) setState(() => _syncingResidentPhones = false);
    }
  }

  Future<void> _editRecipientPhone(WhatsappRecipientItem item) async {
    // При пустом основном номере сервер может подобрать дополнительный
    // контакт для рассылки. Не переносим его в поле основного при правке.
    final primary = item.rawAccountPhone ??
        (item.phoneSource == 'extra_phone' ? null : item.phone);
    final res = await showAccountPhoneDialog(
      context: context,
      ref: ref,
      accountId: item.accountId,
      currentPhone: primary,
      accountLabel:
          'Л/С ${item.accountNumber ?? '—'} · ${item.fio ?? item.address ?? ''}',
    );
    if (res == null || !mounted) return;
    final hasPrimary = res.phone != null && res.phone!.isNotEmpty;
    final primaryWasEmpty = (primary ?? '').trim().isEmpty;
    _toast(
      res.extraPhonesChanged && !hasPrimary && primaryWasEmpty
          ? 'Дополнительные номера обновлены'
          : (hasPrimary
              ? 'Телефон сохранён: ${res.phoneDisplay ?? res.phone}'
              : 'Телефон удалён из лицевого счёта'),
      _kWaDarkGreen,
    );
    await _loadRecipients(silent: true);
  }

  // Отписка относится к конкретному номеру. Сервер проверяет каждый
  // дополнительный номер отдельно и убирает дубликаты в предпросмотре.
  bool _canSelectAccount(WhatsappRecipientItem item) {
    if (!item.hasPhone) return false;
    if (!item.waUnsubscribed) return true;
    final main = formatRuPhoneDisplay(item.phone);
    return item.extraPhones.any((phone) =>
        !phone.waUnsubscribed && phone.phone.trim().isNotEmpty &&
        formatRuPhoneDisplay(phone.phone) != main);
  }

  bool _isItemSelected(WhatsappRecipientItem item) {
    if (!_canSelectAccount(item)) return false;
    return _selectAllFiltered || _selectedAccounts.containsKey(item.accountId);
  }

  void _onToggleSelectAllSwitch(bool selectAll) {
    setState(() {
      _selectAllFiltered = selectAll;
      _selectedAccounts.clear();
    });
  }

  int get _eligibleCount {
    final page = _recipientsPage;
    if (page == null) return 0;
    // Вне загруженной страницы про дополнительные номера ничего не известно.
    // Пока не получен прогноз сервера, указываем верхнюю границу числа ЛС.
    final excluded = page.items.where((i) => i.hasPhone && !_canSelectAccount(i)).length;
    return (page.withPhoneCount - excluded).clamp(0, page.withPhoneCount);
  }

  bool get _uncertainCount {
    final page = _recipientsPage;
    if (page == null || !_selectAllFiltered) return false;
    return page.unsubscribedCount > page.items.where((i) => i.waUnsubscribed).length;
  }

  bool get _needsPhonePreview => _uncertainCount || (_selectAllFiltered
      ? _recipientsPage?.items.any((i) => i.extraPhones.isNotEmpty) == true
      : _selectedAccounts.values.any((i) => i == null || i.extraPhones.isNotEmpty));

  Set<int> get _hiddenSelection => _selectedAccounts.keys.toSet()..removeAll(
      _recipientsPage?.items.where(_canSelectAccount)
          .map((i) => i.accountId) ?? const <int>[]);

  String _hiddenLabel(int count) {
    final page = _recipientsPage;
    return page != null && page.total > page.items.length
        ? 'Вне загруженной страницы: $count'
        : 'Вне фильтра: $count';
  }

  Future<bool> _reviewSelected({bool beforePreview = false}) async {
    final selected = Map.of(_selectedAccounts);
    final ids = selected.keys.toList();
    final checked = selected.keys.toSet();
    final hidden = _hiddenSelection;
    final page = _recipientsPage;
    final listScrollCtrl = ScrollController();
    final bool? accepted;
    try {
      accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            final theme = Theme.of(ctx);
            final cs = theme.colorScheme;
            final isDark = theme.brightness == Brightness.dark;
            final screenW = MediaQuery.sizeOf(ctx).width;
            final isCompact = screenW < 460;

            final actionBlue =
                isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC);
            final primaryBtnBg =
                isDark ? const Color(0xFF1D6FE2) : const Color(0xFF005FCC);
            final secondaryTextColor =
                isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
            final phoneTextColor =
                isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
            final warnTextColor =
                isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700);
            final warnBgColor =
                isDark ? const Color(0xFF2E2114) : const Color(0xFFFFF7ED);
            final warnBorderColor = isDark
                ? const Color(0xFFFDBA74).withAlpha(95)
                : const Color(0xFFFDBA74);
            final itemBgColor =
                isDark ? const Color(0xFF1E2534) : const Color(0xFFF8FAFC);
            final itemBorderColor =
                cs.outline.withAlpha(isDark ? 95 : 85);
            final dividerColor =
                cs.onSurface.withAlpha(isDark ? 32 : 24);
            final badgeBgColor =
                actionBlue.withAlpha(isDark ? 36 : 24);

            final headerStyle =
                (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: cs.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            final accountLabelStyle =
                (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
              fontSize: isCompact ? 12 : 13.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: actionBlue,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            final nameStyle =
                (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              height: 1.28,
              color: cs.onSurface,
            );
            final addressStyle =
                (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
              fontSize: 12.5,
              height: 1.32,
              color: secondaryTextColor,
            );
            final phoneStyle =
                (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: phoneTextColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            final hiddenRowStyle =
                (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: warnTextColor,
            );
            final actionLabelStyle =
                (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            );

            return AlertDialog(
              insetPadding: EdgeInsets.symmetric(
                horizontal: isCompact ? 12 : 20,
                vertical: 20,
              ),
              titlePadding: EdgeInsets.fromLTRB(
                isCompact ? 16 : 20,
                16,
                isCompact ? 16 : 20,
                0,
              ),
              contentPadding: EdgeInsets.fromLTRB(
                isCompact ? 14 : 20,
                12,
                isCompact ? 14 : 20,
                12,
              ),
              actionsPadding: EdgeInsets.fromLTRB(
                isCompact ? 14 : 20,
                4,
                isCompact ? 14 : 20,
                14,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: badgeBgColor,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          Icons.checklist_rounded,
                          size: 18,
                          color: actionBlue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Выбрано: ${checked.length}',
                          style: headerStyle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Divider(height: 1, color: dividerColor),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (hidden.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: warnBgColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: warnBorderColor,
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1.5),
                              child: Icon(
                                Icons.info_outline_rounded,
                                size: 15,
                                color: warnTextColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_hiddenLabel(checked.intersection(hidden).length)}. '
                                'Отмеченные ЛС войдут в рассылку независимо от фильтра.',
                                style: hiddenRowStyle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Flexible(
                      child: Scrollbar(
                        controller: listScrollCtrl,
                        thumbVisibility: selected.length > 3,
                        child: ListView.separated(
                          controller: listScrollCtrl,
                          shrinkWrap: true,
                          itemCount: selected.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final id = ids[index];
                            final row = selected[id];
                            final accountText =
                                'ЛС ${row?.accountNumber ?? '#$id'}';
                            final fioText = row?.fio ?? 'Нет данных';
                            final addressText = row?.address?.trim() ?? '';
                            final phoneText = row?.phoneDisplay?.trim() ?? '';
                            final isHiddenRow = hidden.contains(id);
                            final hasSubtitle = isHiddenRow ||
                                addressText.isNotEmpty ||
                                phoneText.isNotEmpty;

                            return Container(
                              decoration: BoxDecoration(
                                color: itemBgColor,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isHiddenRow
                                      ? warnBorderColor
                                      : itemBorderColor,
                                  width: 0.8,
                                ),
                              ),
                              child: CheckboxListTile(
                                contentPadding: const EdgeInsets.fromLTRB(
                                  12,
                                  6,
                                  4,
                                  6,
                                ),
                                titleAlignment: ListTileTitleAlignment.top,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                activeColor: primaryBtnBg,
                                checkColor: Colors.white,
                                side: BorderSide(
                                  color: secondaryTextColor,
                                  width: 1.6,
                                ),
                                value: checked.contains(id),
                                title: isCompact
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: badgeBgColor,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              accountText,
                                              style: accountLabelStyle,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(fioText, style: nameStyle),
                                        ],
                                      )
                                    : Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: accountText,
                                              style: accountLabelStyle,
                                            ),
                                            TextSpan(
                                              text: ' · ',
                                              style: accountLabelStyle.copyWith(
                                                color: secondaryTextColor,
                                              ),
                                            ),
                                            TextSpan(
                                              text: fioText,
                                              style: nameStyle,
                                            ),
                                          ],
                                        ),
                                      ),
                                subtitle: hasSubtitle
                                    ? Padding(
                                        padding: const EdgeInsets.only(top: 5),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (isHiddenRow) ...[
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      top: 1.5,
                                                    ),
                                                    child: Icon(
                                                      Icons
                                                          .visibility_off_outlined,
                                                      size: 13.5,
                                                      color: warnTextColor,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Expanded(
                                                    child: Text(
                                                      'Не отображается в текущем списке',
                                                      style: hiddenRowStyle,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (addressText.isNotEmpty ||
                                                  phoneText.isNotEmpty)
                                                const SizedBox(height: 4),
                                            ],
                                            if (addressText.isNotEmpty)
                                              Text(
                                                addressText,
                                                style: addressStyle,
                                              ),
                                            if (phoneText.isNotEmpty) ...[
                                              if (addressText.isNotEmpty)
                                                const SizedBox(height: 3),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.phone_outlined,
                                                    size: 13.5,
                                                    color: secondaryTextColor,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Flexible(
                                                    child: Text(
                                                      phoneText,
                                                      style: phoneStyle,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      )
                                    : null,
                                onChanged: (value) => update(() {
                                  if (value == true) {
                                    checked.add(id);
                                  } else {
                                    checked.remove(id);
                                  }
                                }),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: TextButton.styleFrom(
                    foregroundColor: actionBlue,
                    textStyle: actionLabelStyle,
                  ),
                  child: const Text('Отмена'),
                ),
                if (hidden.isNotEmpty)
                  TextButton(
                    onPressed: () => update(() => checked.removeAll(hidden)),
                    style: TextButton.styleFrom(
                      foregroundColor: warnTextColor,
                      textStyle: actionLabelStyle,
                    ),
                    child: const Text('Снять скрытых'),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryBtnBg,
                    foregroundColor: Colors.white,
                    textStyle: actionLabelStyle,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    beforePreview && checked.isNotEmpty
                        ? 'К предпросмотру'
                        : 'Применить',
                  ),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      listScrollCtrl.dispose();
    }
    if (!mounted || accepted != true || _selectAllFiltered) return false;
    if (!identical(page, _recipientsPage)) {
      _toast('Список обновился. Проверьте получателей ещё раз.', AppTheme.orange(context));
      return false;
    }
    setState(() => _selectedAccounts.removeWhere((id, _) => !checked.contains(id)));
    return checked.isNotEmpty;
  }

  Future<void> _onToggleRecipientCheckbox(WhatsappRecipientItem item, bool checked) async {
    if (!_canSelectAccount(item) || _recipientsLoading) return;
    if (_restricted && _recipientsPage?.items.contains(item) != true) return;
    if (_selectAllFiltered && !checked) {
      final page = _recipientsPage;
      if (page == null) return;
      final loaded = {
        for (final row in page.items)
          if (_canSelectAccount(row) && row.accountId != item.accountId)
            row.accountId: row,
      };
      final unseen = _eligibleCount - loaded.length - 1;
      if (unseen > 0) {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) {
            final theme = Theme.of(ctx);
            final cs = theme.colorScheme;
            final isDark = theme.brightness == Brightness.dark;
            final screenW = MediaQuery.sizeOf(ctx).width;
            final isCompact = screenW < 460;
            final textScale =
                (MediaQuery.textScalerOf(ctx).scale(14) / 14).clamp(1.0, 2.0);

            final secondaryTextColor =
                isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
            final warnFg =
                isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700);
            final warnBg =
                isDark ? const Color(0xFF2E2114) : const Color(0xFFFFF7ED);
            final warnBorder = isDark
                ? const Color(0xFFFDBA74).withAlpha(110)
                : const Color(0xFFFDBA74);
            final cancelFg =
                isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
            final cancelBorder = cs.outline.withAlpha(isDark ? 145 : 130);
            final confirmBg =
                isDark ? const Color(0xFF1A64CC) : const Color(0xFF005FCC);

            final titleStyle =
                (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: cs.onSurface,
            );
            final bodyStyle =
                (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
              fontSize: 14,
              height: 1.4,
              color: cs.onSurface,
            );
            final consequenceStyle =
                (theme.textTheme.titleSmall ?? const TextStyle()).copyWith(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              height: 1.32,
              color: warnFg,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            final noteStyle =
                (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
              fontSize: 12.5,
              height: 1.35,
              color: secondaryTextColor,
            );
            final btnTextStyle =
                (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.2,
            );
            const btnPadding =
                EdgeInsets.symmetric(horizontal: 16, vertical: 11);
            final btnShape = RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            );

            final leadText = _uncertainCount
                ? 'Снимем отметку с этого ЛС и всех ЛС за пределами страницы.'
                : 'Отметка будет снята с этого ЛС и со всех ЛС за пределами страницы ($unseen).';
            final consequenceText = _uncertainCount
                ? 'Останется ${loaded.length} ЛС.'
                : 'Останется ${loaded.length} из $_eligibleCount ЛС.';
            final showPreviewNote = _uncertainCount || _needsPhonePreview;

            final cancelBtn = OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              style: OutlinedButton.styleFrom(
                foregroundColor: cancelFg,
                side: BorderSide(color: cancelBorder),
                padding: btnPadding,
                minimumSize: const Size(0, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: btnTextStyle,
                shape: btnShape,
              ),
              child: const Text('Отмена'),
            );
            final confirmBtn = FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: confirmBg,
                foregroundColor: Colors.white,
                padding: btnPadding,
                minimumSize: const Size(0, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: btnTextStyle,
                shape: btnShape,
              ),
              child: Text('Оставить ${loaded.length}'),
            );

            return Dialog(
              insetPadding: EdgeInsets.symmetric(
                horizontal: isCompact ? 16 : 24,
                vertical: 24,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isCompact ? 340 : 440),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(isCompact ? 18 : 22),
                  child: LayoutBuilder(
                    builder: (_, constraints) {
                      final stackActions =
                          constraints.maxWidth < 310 * textScale;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: warnBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: warnBorder,
                                    width: 0.8,
                                  ),
                                ),
                                child: Icon(
                                  Icons.warning_amber_rounded,
                                  size: 19,
                                  color: warnFg,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Перейти к ручному выбору?',
                                  style: titleStyle,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(leadText, style: bodyStyle),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: warnBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: warnBorder,
                                width: 0.9,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 17,
                                  color: warnFg,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    consequenceText,
                                    style: consequenceStyle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (showPreviewNote) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Точное число получателей покажет предпросмотр.',
                              style: noteStyle,
                            ),
                          ],
                          const SizedBox(height: 18),
                          if (stackActions)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                cancelBtn,
                                const SizedBox(height: 8),
                                confirmBtn,
                              ],
                            )
                          else
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 10,
                                runSpacing: 8,
                                children: [cancelBtn, confirmBtn],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
        if (!mounted || confirm != true || !identical(page, _recipientsPage)) return;
      }
      setState(() {
        _selectAllFiltered = false;
        _selectedAccounts
          ..clear()
          ..addAll(loaded);
      });
    } else if (!_selectAllFiltered) {
      setState(() {
        if (checked) {
          _selectedAccounts[item.accountId] = item;
        } else {
          _selectedAccounts.remove(item.accountId);
        }
      });
    }
  }

  int _versionMonthlyReport = 0;
  Future<void> _loadMonthlyReport({bool silent = false}) async {
    if (!silent) _monthlySearchDebounce?.cancel();
    final version = ++_versionMonthlyReport;
    if (!silent) {
      setState(() {
        _monthlyLoading = true;
        _monthlyError = null;
      });
    }
    try {
      final rep = await ref
          .read(whatsappBroadcastServiceProvider)
          .fetchMonthlyReport(
            month: _selectedMonth,
            deliveryStatus: _monthlyDeliveryFilter,
            boilerHouseId: _monthlyBoilerHouseId,
            locationId: _monthlyLocationId,
            search: _monthlySearchCtrl.text.trim(),
            includeDryRun: _monthlyIncludeDryRun,
            limit: 300,
          );
      if (!mounted || version != _versionMonthlyReport) return;
      setState(() {
        _monthlyReport = rep;
        _selectedMonth = rep.month.isNotEmpty ? rep.month : _selectedMonth;
        _monthlyLoading = false;
        _monthlyError = null;
      });
    } catch (e) {
      if (!mounted || version != _versionMonthlyReport) return;
      if (!silent || _monthlyReport == null) {
        setState(() {
          _monthlyLoading = false;
          _monthlyError = _formatWaNetworkError(
            e,
            prefix: 'Ошибка загрузки помесячного отчёта',
          );
        });
      }
    }
  }

  void _shiftSelectedMonth(int deltaMonths) {
    final parts = _selectedMonth.split('-');
    if (parts.length != 2) return;
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts[1]) ?? DateTime.now().month;
    final dt = DateTime(y, m + deltaMonths, 1);
    setState(() {
      _selectedMonth =
          '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';
    });
    _loadMonthlyReport();
  }

  void _scheduleReloadMonthlyReport() {
    ++_versionMonthlyReport;
    _monthlySearchDebounce?.cancel();
    _monthlySearchDebounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) _loadMonthlyReport();
    });
  }

  Future<void> _openComposerForMonthlyMissing(List<int> accountIds) async {
    if (_restricted || accountIds.isEmpty || !_canCompose) return;
    final revision = _audienceRevision.value;
    final monthLabel = _monthlyReport?.monthLabel ?? _selectedMonth;
    final created = await showModalBottomSheet<WhatsappCampaignItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WhatsappComposerSheet(
        ref: ref,
        session: _session,
        onRequestConnectQr: _openQrConnectSheet,
        gisPolicy: _gisPolicy,
        refreshPolicy: _refreshGisPolicy,
        sessionGeneration: _sessionGeneration,
        audienceRevision: _audienceRevision,
        initialRevision: revision,
        canCompose: () => _canCompose,
        currentOwner: () => _currentOwner,
        initialTitle: 'Доотправка за $monthLabel (${accountIds.length} абон.)',
        initialMessage: _draftMessage,
        initialInstantMode: false,
        accountIds: List.unmodifiable(accountIds),
        onlyDebtors: false,
        onlyNotSentThisMonth: false,
        expectedRecipientsCount: accountIds.length,
        filterDescription:
            'Не получали в $monthLabel (${accountIds.length} Л/С)',
      ),
    );
    if (created != null && mounted && _currentOwner && _canReadRecipients) {
      setState(() => _activeTab = 'campaigns');
      _toast(
        created.dryRun
            ? 'Тестовая кампания (DRY-RUN) «${created.title}» создана (${created.totalCount} адр.) — реальные сообщения адресатам не отправляются'
            : 'Безопасная рассылка «${created.title}» поставлена в очередь (${created.totalCount} адр.)',
        created.dryRun ? AppTheme.accent(context) : _kWaDarkGreen,
      );
      await Future.wait([
        _loadCampaigns(),
        _loadRecipients(silent: true),
        _loadMonthlyReport(silent: true),
      ]);
    }
  }

  Future<void> _openComposer({
    required bool selective,
    required bool instantMode,
  }) async {
    if (_hasInvalidDebtRange) {
      _toast('Исправьте диапазон долга «от / до»', AppTheme.orange(context));
      return;
    }

    if (_recipientsLoading || _recipientsError != null) return;
    if (selective && _hiddenSelection.isNotEmpty && !await _reviewSelected(beforePreview: true)) return;
    if (!mounted || !_canCompose || _recipientsLoading || _recipientsError != null ||
        _hasInvalidDebtRange || selective == _selectAllFiltered) {
      return;
    }
    final verified = _restricted
        ? _recipientsPage?.items.where(_canSelectAccount)
            .map((item) => item.accountId).toSet() ?? <int>{}
        : null;
    if (verified != null && !verified.containsAll(_selectedAccounts.keys)) {
      _toast('Обновите список получателей объявления', AppTheme.orange(context));
      return;
    }
    final ids = selective ? _selectedAccounts.keys : verified;
    final selectedIds = ids == null ? null : List<int>.unmodifiable(ids);
    if (selectedIds != null && selectedIds.isEmpty) {
      _toast('Выберите хотя бы одного абонента', AppTheme.orange(context));
      return;
    }

    final expectedCount = selectedIds?.length ?? _eligibleCount;
    if (expectedCount <= 0) {
      _toast(
        'Нет абонентов с указанным телефоном по выбранным фильтрам',
        AppTheme.orange(context),
      );
      return;
    }

    final defaultTitle = _draftTitle?.trim().isNotEmpty == true
        ? _draftTitle!
        : _buildAutoCampaignTitle(
            selective: selective,
            count: expectedCount,
            instantMode: instantMode,
          );

    final explicit = selectedIds != null;
    final revision = _audienceRevision.value;
    final created = await showModalBottomSheet<WhatsappCampaignItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WhatsappComposerSheet(
        ref: ref,
        session: _session,
        onRequestConnectQr: _openQrConnectSheet,
        gisPolicy: _gisPolicy,
        refreshPolicy: _refreshGisPolicy,
        sessionGeneration: _sessionGeneration,
        audienceRevision: _audienceRevision,
        initialRevision: revision,
        canCompose: () => _canCompose,
        currentOwner: () => _currentOwner,
        fromEditor: _fromEditor,
        initialTitle: defaultTitle,
        initialMessage: _draftMessage,
        initialInstantMode: instantMode,
        accountIds: selectedIds,
        onlyDebtors: explicit ? false : _onlyDebtors,
        onlyNotSentThisMonth: explicit ? false : _onlyNotSentThisMonth,
        onlyMissingDossier: explicit ? false : _onlyMissingDossier,
        debtMin: explicit ? null : _debtMin,
        debtMax: explicit ? null : _debtMax,
        boilerHouseId: explicit ? null : _boilerHouseId,
        locationId: explicit ? null : _locationId,
        search: explicit ? null : _searchCtrl.text.trim(),
        expectedRecipientsCount: _needsPhonePreview ? null : expectedCount,
        filterDescription: _buildFilterSummary(selective: selective),
      ),
    );

    if (created != null && mounted && _currentOwner && _canReadRecipients) {
      setState(() {
        _activeTab = 'campaigns';
        _campaignStatusFilter = 'all';
        _campaignReceipts[created.id] = created;
        _campaigns = [created, ..._campaigns.where((c) => c.id != created.id)];
        if (!_selectAllFiltered) {
          _selectedAccounts.clear();
        }
      });
      _toast(
        created.dryRun
            ? 'Тестовая кампания (DRY-RUN) «${created.title}» создана (${created.totalCount} адр.) — реальные сообщения адресатам не отправляются'
            : (created.sendMode == 'instant'
                ? 'Мгновенная отправка «${created.title}» запущена (${created.totalCount} адр.)'
                : 'Безопасная рассылка «${created.title}» поставлена в очередь (${created.totalCount} адр.)'),
        created.dryRun ? AppTheme.accent(context) : _kWaDarkGreen,
      );
      _syncCampaignPolling();
      await _loadCampaigns(silent: true);
    }
  }

  String _buildAutoCampaignTitle({
    required bool selective,
    required int count,
    bool instantMode = false,
  }) {
    if (_needsPhonePreview && (instantMode || selective)) {
      return instantMode ? 'Мгновенная рассылка' : 'Безопасная рассылка';
    }
    if (instantMode) {
      return selective
          ? 'Мгновенная отправка ($count абон.)'
          : 'Мгновенная рассылка ($count абон.)';
    }
    if (selective) return 'Безопасная рассылка ($count абон.)';
    if (_debtMin != null && _debtMax != null) {
      return 'Должники ${formatDebtRubles(_debtMin)}–${formatDebtRubles(_debtMax)} ₽';
    }
    if (_debtMin != null) {
      return 'Должники от ${formatDebtRubles(_debtMin)} ₽';
    }
    if (_debtMax != null) {
      return 'Должники до ${formatDebtRubles(_debtMax)} ₽';
    }
    if (_onlyDebtors) return 'Уведомление должникам';
    return 'Объявление абонентам в WhatsApp';
  }

  String _buildFilterSummary({required bool selective}) {
    if (_restricted) {
      final count = selective ? _selectedAccounts.length : _eligibleCount;
      return '${widget.announcementAudience!.label} · выбрано ЛС: $count';
    }
    if (selective) {
      return 'Выбрано лицевых счетов — ${_selectedAccounts.length}';
    }
    final parts = <String>[
      'Все по фильтру',
      if (_searchCtrl.text.trim().isNotEmpty) 'Поиск «${_searchCtrl.text.trim()}»',
      if (_onlyNotSentThisMonth) 'Не получали в этом месяце',
      if (_onlyMissingDossier) 'С неполными данными',
    ];
    if (_locationId != null) {
      final loc = _locations.firstWhere(
        (e) => (e['id'] as num?)?.toInt() == _locationId,
        orElse: () => const {},
      );
      final name = _chosenHouses[_locationId] ?? loc['name'] ?? '№$_locationId';
      parts.add('Дом: $name');
    } else if (_boilerHouseId != null) {
      final bh = _boilerHouses.firstWhere(
        (e) => (e['id'] as num?)?.toInt() == _boilerHouseId,
        orElse: () => const {},
      );
      final bhLabel = _formatBoilerHouseLabel(bh);
      if (bhLabel.isNotEmpty) parts.add('Котельная: $bhLabel');
    }
    if (_debtMin != null && _debtMax != null) {
      parts.add(
        'Долг ${formatDebtRubles(_debtMin)} – ${formatDebtRubles(_debtMax)} ₽',
      );
    } else if (_debtMin != null) {
      parts.add('Долг от ${formatDebtRubles(_debtMin)} ₽ до ∞');
    } else if (_debtMax != null) {
      parts.add('Долг до ${formatDebtRubles(_debtMax)} ₽');
    } else if (_onlyDebtors) {
      parts.add('Только с долгом (> 0 ₽)');
    }
    return parts.join(' · ');
  }

  Future<void> _pauseCampaign(WhatsappCampaignItem c) async {
    try {
      await ref.read(whatsappBroadcastServiceProvider).pauseCampaign(c.id);
      if (!mounted) return;
      _toast('Рассылка «${c.title}» поставлена на паузу', AppTheme.orange(context));
      await _loadCampaigns(silent: true);
    } catch (e) {
      if (mounted) _toast('Ошибка паузы: $e', AppTheme.red(context));
    }
  }

  Future<void> _resumeCampaign(WhatsappCampaignItem c) async {
    try {
      await ref.read(whatsappBroadcastServiceProvider).resumeCampaign(c.id);
      if (!mounted) return;
      _toast('Рассылка «${c.title}» продолжена', _kWaDarkGreen);
      await _loadCampaigns(silent: true);
    } on DioException catch (e) {
      if (mounted) {
        _toast(
          _formatWaNetworkError(e, prefix: 'Не удалось продолжить'),
          AppTheme.red(context),
        );
      }
    } catch (e) {
      if (mounted) _toast('Ошибка продолжения: $e', AppTheme.red(context));
    }
  }

  Future<void> _cancelCampaign(WhatsappCampaignItem c) async {
    try {
      await ref.read(whatsappBroadcastServiceProvider).cancelCampaign(c.id);
      if (!mounted) return;
      _toast('Рассылка «${c.title}» остановлена', AppTheme.orange(context));
      await _loadCampaigns(silent: true);
    } catch (e) {
      if (mounted) _toast('Ошибка остановки: $e', AppTheme.red(context));
    }
  }

  Future<void> _retryCampaign(WhatsappCampaignItem c) async {
    try {
      await ref.read(whatsappBroadcastServiceProvider).retryFailed(c.id);
      if (!mounted) return;
      _toast('Повторная отправка запущена', _kWaDarkGreen);
      await _loadCampaigns(silent: true);
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      if (mounted) {
        _toast(detail ?? 'Ошибка повтора: ${e.message}', AppTheme.red(context));
      }
    } catch (e) {
      if (mounted) _toast('Ошибка повтора: $e', AppTheme.red(context));
    }
  }

  void _openCampaignDetailSheet(WhatsappCampaignItem c) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WhatsappCampaignDetailSheet(
        ref: ref,
        campaignId: c.id,
        initialTitle: c.title,
      ),
    );
  }

  void _toast(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(permissionStateProvider);
    ref.watch(tenantSessionProvider);
    ref.watch(offlineIdentityProvider);
    if (_fromEditor && (!_currentOwner || !_canReadRecipients)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Рассылки WhatsApp')),
        body: const Center(child: Text('Проверьте права и откройте объявление заново')),
      );
    }
    final canCreate = perms.hasPermission(PermissionKey.announcementCreate);
    final canEditPhone = perms.hasPermission(PermissionKey.accountUpdate);
    final activeCount = _campaigns.where((c) => c.isActive).length;

    final screenSize = MediaQuery.sizeOf(context);
    final compact = screenSize.width < 620;
    final textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    final hasBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final tabs = {
      'recipients': 'Получатели${_recipientsPage != null ? ' (${_recipientsPage!.total})' : ''}',
      'campaigns': activeCount > 0 ? 'Рассылки · $activeCount' : 'Рассылки (${_campaigns.length})',
      'dialogs': _dialogCounts.totalUnreadCount > 0
          ? 'Диалоги · ${_dialogCounts.totalUnreadCount}'
          : 'Диалоги',
      'monthly': 'По месяцам',
    };
    void selectTab(String value) {
      setState(() => _activeTab = value);
      if (value == 'campaigns') {
        // При первом открытии вкладки уже может идти обновление из _loadInitialData.
        if (!_loadingHistory) _loadCampaigns();
      } else if (value == 'dialogs') {
        _loadDialogs();
      } else if (value == 'monthly') {
        _loadMonthlyReport();
      }
    }

    final actionSize = compact ? 32.0 : 36.0;
    final actionIconSize = compact ? 18.0 : 20.0;
    final actionGap = compact ? 4.0 : 6.0;

    final secondaryActions = <Widget>[
      if (canCreate) ...[
        if (ref.watch(whatsappDraftsProvider) != null)
          IosCircleIconButton(
            key: const Key('wa_draft_btn'),
            icon: Icons.drafts_outlined,
            tooltip: 'Черновик рассылки',
            size: actionSize,
            iconSize: actionIconSize,
            onPressed: _openDraft,
          ),
        IosCircleIconButton(
          key: const Key('wa_proxy_settings_btn'),
          icon: Icons.vpn_lock_rounded,
          iconColor: _session?.proxy?.configured == true
              ? _kWaDarkGreen
              : AppTheme.orange(context),
          tooltip: _session?.proxy?.configured == true
              ? 'Прокси WhatsApp: ${_session!.proxy!.summary}'
              : 'Настроить прокси WhatsApp',
          size: actionSize,
          iconSize: actionIconSize,
          onPressed: _openProxySettingsSheet,
        ),
        if (!compact) _phoneSyncButton(),
      ],
      if (perms.hasPermission(PermissionKey.announcementRead))
        Badge(
          isLabelVisible: (_pulseReviewSummary?.openCount ?? 0) > 0,
          label: Text('${_pulseReviewSummary?.openCount ?? 0}'),
          backgroundColor: _pulseReviewSummary?.hasUrgent == true
              ? const Color(0xFFD92D20)
              : AppTheme.orange(context),
          child: IosCircleIconButton(
            key: const Key('wa_pulse_review_queue_btn'),
            icon: Icons.fact_check_outlined,
            iconColor: _pulseReviewSummary?.hasUrgent == true
                ? const Color(0xFFD92D20)
                : null,
            tooltip: (_pulseReviewSummary?.openCount ?? 0) > 0
                ? 'Очередь Pulse AI (${_pulseReviewSummary!.openCount})'
                : 'Очередь Pulse AI',
            size: actionSize,
            iconSize: actionIconSize,
            onPressed: _openPulseReviewQueue,
          ),
        ),
    ];

    final refreshButton = IosCircleIconButton(
      key: const Key('wa_refresh_btn'),
      icon: Icons.refresh_rounded,
      tooltip: 'Обновить',
      size: actionSize,
      iconSize: actionIconSize,
      onPressed: () {
        _loadSessionStatus(silent: true);
        _loadPulseReviewSummarySilent();
        if (_activeTab != 'dialogs') _loadBotSummarySilent();
        if (_activeTab == 'recipients') {
          _loadRecipients();
        } else if (_activeTab == 'dialogs') {
          _loadDialogs();
        } else if (_activeTab == 'monthly') {
          _loadMonthlyReport();
        } else {
          _loadCampaigns();
        }
      },
    );

    final stackedActions = secondaryActions.isNotEmpty &&
        screenSize.height >= 420 &&
        (screenSize.width < 380 ||
            (hasBack && screenSize.width < 460) ||
            (textScale > 1.15 && screenSize.width < 540));

    return Scaffold(
      appBar: AppBar(
        centerTitle: compact ? false : null,
        titleSpacing: compact ? (hasBack ? 0 : 16) : null,
        toolbarHeight: stackedActions
            ? (textScale > 1.25
                ? (kToolbarHeight * textScale.clamp(1.0, 1.3)).ceilToDouble()
                : 44)
            : null,
        title: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: stackedActions
              ? const Text(
                  'WhatsApp-рассылка',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: compact ? Alignment.centerLeft : Alignment.center,
                  child: Text(
                    'WhatsApp-рассылка',
                    maxLines: 1,
                    style: compact ? const TextStyle(fontSize: 17) : null,
                  ),
                ),
        ),
        actions: [
          if (!stackedActions)
            for (final btn in secondaryActions) ...[
              btn,
              SizedBox(width: !compact && btn.key == const Key('wa_sync_residents_btn') ? 16 : actionGap),
            ],
          refreshButton,
          const SizedBox(width: 12),
        ],
        bottom: stackedActions
            ? PreferredSize(
                preferredSize: const Size.fromHeight(38),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: secondaryActions,
                    ),
                  ),
                ),
              )
            : null,
      ),
      body: Center(
        child: IosAdaptiveBody(
          maxWidth: 980,
          child: Column(
            children: [
              // На узком экране статус прокручивается вместе со списком.
              if (!compact ||
                  (_activeTab != 'recipients' &&
                      (screenSize.height -
                              MediaQuery.viewInsetsOf(context).bottom) >=
                          460))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: _buildSessionBanner(canCreate: canCreate),
                ),

              // ── Нативный iOS 26 переключатель вкладок ──
              Padding(
                key: const ValueKey('wa_tabs'),
                padding: EdgeInsets.fromLTRB(16, 0, 16, compact ? 6 : 10),
                child: IosSegmentedControl<String>(
                  segments: tabs,
                  selected: _activeTab,
                  columns: MediaQuery.sizeOf(context).width < 520 ? 2 : null,
                  onChanged: selectTab,
                ),
              ),

              Expanded(
                child: _activeTab == 'recipients'
                    ? _buildRecipientsTab(
                        canCreate: canCreate,
                        canEditPhone: canEditPhone,
                      )
                    : _activeTab == 'dialogs'
                        ? _buildDialogsTab(canCreate: canCreate)
                        : _activeTab == 'monthly'
                            ? _buildMonthlyReportTab(canCreate: canCreate)
                            : _buildCampaignsTab(canCreate: canCreate),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _activeTab == 'recipients' && canCreate && _canReadRecipients
          ? _buildBottomActionBar()
          : null,
    );
  }

  Widget _buildSessionBanner({required bool canCreate}) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final st = _session;

    Color accent = AppTheme.orange(context);
    IconData icon = Icons.qr_code_2_rounded;
    String title = 'WhatsApp не подключён';
    String subtitle = 'Отсканируйте QR-код с телефона для запуска рассылок';

    if (_sessionLoading && st == null) {
      accent = AppTheme.accent(context);
      icon = Icons.sync_rounded;
      title = 'Проверка подключения WhatsApp...';
      subtitle = 'Запрашиваем статус шлюза';
    } else if (st != null) {
      if (st.isReady) {
        accent = _kWaGreen;
        icon = Icons.check_circle_rounded;
        title = 'WhatsApp подключён';
        subtitle = [
          if (st.phoneNumber != null && st.phoneNumber!.isNotEmpty)
            formatRuPhoneDisplay(st.phoneNumber),
          if (st.pushname != null && st.pushname!.isNotEmpty) st.pushname!,
        ].join(' · ');
        if (subtitle.isEmpty) subtitle = 'Готов к отправке сообщений';
      } else if (st.hasQr) {
        accent = AppTheme.accent(context);
        icon = Icons.qr_code_scanner_rounded;
        title = 'Ожидает сканирования QR-кода';
        subtitle = 'Нажмите «Показать QR» и отсканируйте в WhatsApp';
      } else if (st.isConnecting) {
        accent = AppTheme.accent(context);
        icon = Icons.hourglass_top_rounded;
        title = 'Подключение к WhatsApp...';
        subtitle = 'Восстановление соединения с сервером WhatsApp';
      } else if (st.isGatewayOffline) {
        accent = AppTheme.red(context);
        icon = Icons.cloud_off_rounded;
        title = 'WhatsApp-шлюз не отвечает';
        subtitle = st.lastError ?? 'Проверьте сервис whatsapp-gateway на сервере';
      } else if (st.lastError != null && st.lastError!.isNotEmpty) {
        subtitle = st.lastError!;
      }
    }

    final secondaryText = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final proxyWarningColor = isDark
        ? const Color(0xFFFDBA74)
        : const Color(0xFF9A4700);
    final proxyConfiguredColor = isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF0E6B60);
    final connectBg = const Color(0xFF0F766E);

    final stackAction = MediaQuery.sizeOf(context).width < 520;
    final isReady = st?.isReady == true;
    final action = isReady
        ? OutlinedButton(
            onPressed: _disconnectWhatsapp,
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: cs.onSurface.withAlpha(210),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Отключить'),
          )
        : FilledButton.icon(
            key: const Key('wa_connect_qr_btn'),
            onPressed: _openQrConnectSheet,
            icon: const Icon(Icons.qr_code_2_rounded, size: 17),
            label: Text(st?.hasQr == true ? 'Показать QR' : 'Подключить'),
            style: FilledButton.styleFrom(
              backgroundColor: connectBg,
              foregroundColor: Colors.white,
              minimumSize: Size(0, stackAction ? 42 : 40),
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: theme.textTheme.labelLarge?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          );

    final proxyWidget = st?.proxy != null
        ? InkWell(
            onTap: canCreate ? _openProxySettingsSheet : null,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1.5),
                    child: Icon(
                      Icons.vpn_lock_rounded,
                      size: 13.5,
                      color: st!.proxy!.configured
                          ? proxyConfiguredColor
                          : proxyWarningColor,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      st.proxy!.configured
                          ? 'Прокси: ${st.proxy!.summary} (${(st.proxy!.scheme ?? 'http').toUpperCase()}) · Изменить'
                          : 'Прокси не задан · Настроить',
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: st.proxy!.configured
                            ? proxyConfiguredColor
                            : proxyWarningColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        : null;

    if (stackAction) {
      return IosGlassCard(
        key: const Key('wa_session_card'),
        tintColor: accent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                IosSquircleIcon(icon: icon, color: accent, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      height: 1.2,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                height: 1.32,
                color: secondaryText,
              ),
            ),
            if (canCreate && st != null && st.isReady)
              WhatsappSubscriptionLink(
                session: st,
                refresh: () async {
                  await _loadSessionStatus(silent: true);
                  return mounted ? _session : null;
                },
              ),
            if (proxyWidget != null) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: proxyWidget,
              ),
            ],
            if (canCreate) ...[
              const SizedBox(height: 8),
              if (isReady)
                Align(alignment: Alignment.centerLeft, child: action)
              else
                action,
            ],
          ],
        ),
      );
    }

    return IosGlassCard(
      key: const Key('wa_session_card'),
      tintColor: accent,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          IosSquircleIcon(icon: icon, color: accent, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    height: 1.3,
                    color: secondaryText,
                  ),
                ),
                if (canCreate && st != null && st.isReady)
                  WhatsappSubscriptionLink(
                    session: st,
                    refresh: () async {
                      await _loadSessionStatus(silent: true);
                      return mounted ? _session : null;
                    },
                  ),
                if (proxyWidget != null) ...[
                  const SizedBox(height: 3),
                  proxyWidget,
                ],
              ],
            ),
          ),
          if (canCreate) ...[
            const SizedBox(width: 10),
            action,
          ],
        ],
      ),
    );
  }

  Color _waSuccessColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF34D399)
          : const Color(0xFF0B6B60);

  Color _waCyanColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF38BDF8)
          : const Color(0xFF0E7490);

  Color _waInfoColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF60A5FA)
          : AppTheme.accent(context);

  bool get _hasActiveRecipientFilters =>
      _searchCtrl.text.trim().isNotEmpty ||
      _onlyDebtors ||
      _hasInvalidDebtRange ||
      _debtMin != null ||
      _debtMax != null ||
      _boilerHouseId != null ||
      _locationId != null ||
      !_onlyWithPhone ||
      _onlyNotSentThisMonth ||
      _onlyMissingDossier ||
      _sortBy != 'debt_desc';

  void _resetRecipientFilters() {
    setState(() {
      _searchCtrl.clear();
      _onlyDebtors = false;
      _debt = DebtRange('', '');
      _debtMinCtrl.clear();
      _debtMaxCtrl.clear();
      _boilerHouseId = null;
      _locationId = null;
      _onlyWithPhone = true;
      _onlyNotSentThisMonth = false;
      _onlyMissingDossier = false;
      _sortBy = 'debt_desc';
    });
    _loadRecipients();
  }

  String _formatMonthPrepositional(String label) {
    const map = <String, String>{
      'январь': 'январе',
      'февраль': 'феврале',
      'март': 'марте',
      'апрель': 'апреле',
      'май': 'мае',
      'июнь': 'июне',
      'июль': 'июле',
      'август': 'августе',
      'сентябрь': 'сентябре',
      'октябрь': 'октябре',
      'ноябрь': 'ноябре',
      'декабрь': 'декабре',
    };
    final parts = label.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return label;
    final low = parts.first.toLowerCase();
    final prep = map[low];
    if (prep == null) return label;
    return [prep, ...parts.skip(1)].join(' ');
  }

  String _prettifyTemplatePreview(String tpl) {
    return tpl
        .replaceAll('*', '')
        .replaceAll('{{service_name}}', '[услуга]')
        .replaceAll('{{service}}', '[услуга]')
        .replaceAll('{{services}}', '[услуги]')
        .replaceAll('{{sum}}', '[сумма]')
        .replaceAll('{{sum_words}}', '[сумма прописью]')
        .replaceAll('{{fio}}', '[ФИО]')
        .replaceAll('{{fio_dat}}', '[ФИО]')
        .replaceAll('{{fio_gen}}', '[ФИО]')
        .replaceAll('{{address_with_apt}}', '[адрес и кв.]')
        .replaceAll('{{full_address}}', '[адрес]')
        .replaceAll('{{address}}', '[адрес]')
        .replaceAll('{{house}}', '[дом]')
        .replaceAll('{{apartment}}', '[кв.]')
        .replaceAll('{{account_number}}', '[№ Л/С]')
        .replaceAll('{{period}}', '[период]')
        .replaceAll('{{period_ru}}', '[период]')
        .replaceAll('{{org_name}}', '[компания]')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Widget _buildRecipientsTab({
    required bool canCreate,
    required bool canEditPhone,
  }) {
    final cs = Theme.of(context).colorScheme;
    if (!_canReadRecipients) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Нет доступа к списку получателей'),
          if (canCreate && MediaQuery.sizeOf(context).width < 620)
            _phoneSyncButton(),
        ],
      );
    }
    final page = _recipientsPage;
    final items = page?.items ?? const [];
    final totalWithPhone = page?.withPhoneCount ?? 0;
    final compact = MediaQuery.sizeOf(context).width < 620;
    final hasSelection = canCreate && !_selectAllFiltered && _selectedAccounts.isNotEmpty;
    final clearSelection = TextButton(
      key: const Key('wa_clear_selection_btn'),
      onPressed: () => setState(() => _selectedAccounts.clear()),
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      child: const Text('Снять'),
    );
    final hidden = _hiddenSelection;
    final successClr = _waSuccessColor(context);
    final infoClr = _waInfoColor(context);

    return RefreshIndicator(
      onRefresh: () => _loadRecipients(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (compact)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                child: _buildSessionBanner(canCreate: canCreate),
              ),
            ),
          if (_fromEditor)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Text('Объявление · ${widget.announcementAudience!.label}'),
              ),
            ),
          // ── Блок фильтров (объекты + диапазон долга + телефон + поиск) ──
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, compact ? 4 : 10),
              child: compact
                  ? ExpansionTile(
                      // У полей ввода собственные позиции прокрутки. Ключ
                      // PageStorage у родителя подменял их смещения флагом bool.
                      key: const ValueKey('wa_mobile_filters'),
                      initiallyExpanded: _mobileFiltersExpanded,
                      onExpansionChanged: (open) => _mobileFiltersExpanded = open,
                      visualDensity: VisualDensity.compact,
                      minTileHeight: 44,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                      leading: const Icon(Icons.tune_rounded),
                      title: Text(_hasActiveRecipientFilters ? 'Фильтры применены' : 'Поиск и фильтры'),
                      children: [_buildFiltersCard()],
                    )
                  : _buildFiltersCard(),
            ),
          ),

          // При вводе «до» промежуточное значение может быть меньше «от».
          // Меняем только содержимое ниже фильтров, чтобы поле не теряло фокус.
          if (compact && canCreate && (page == null || _hasInvalidDebtRange))
            SliverToBoxAdapter(child: _phoneSyncButton()),
          // ── Панель выбора + сводка по найденным ──
          if (page != null && !_hasInvalidDebtRange)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, compact ? 6 : 10),
                child: Container(
                  key: const Key('wa_selection_toolbar'),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withAlpha(
                      Theme.of(context).brightness == Brightness.dark ? 110 : 140,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: (_selectAllFiltered
                              ? _kWaGreen
                              : (_selectedAccounts.isNotEmpty
                                  ? infoClr
                                  : cs.onSurface.withAlpha(35)))
                          .withAlpha(110),
                      width: 1.0,
                    ),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: compact ? 8 : 11,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (canCreate)
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: (_selectAllFiltered
                                        ? _kWaGreen
                                        : (_selectedAccounts.isNotEmpty
                                            ? infoClr
                                            : cs.onSurface))
                                    .withAlpha(28),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                _selectAllFiltered
                                    ? Icons.done_all_rounded
                                    : (_selectedAccounts.isNotEmpty
                                        ? Icons.checklist_rounded
                                        : Icons.deselect_rounded),
                                size: 18,
                                color: _selectAllFiltered
                                    ? successClr
                                    : (_selectedAccounts.isNotEmpty
                                        ? infoClr
                                        : cs.onSurface.withAlpha(140)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _selectAllFiltered
                                        ? 'Выбрать всех найденных (${_uncertainCount ? "до " : ""}$_eligibleCount)'
                                        : (_selectedAccounts.isEmpty
                                            ? 'Галочки сняты со всех'
                                            : 'Выбрано вручную: ${_selectedAccounts.length}'),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    _selectAllFiltered
                                        ? _needsPhonePreview
                                            ? 'Точное число получателей с учётом дополнительных номеров покажет предпросмотр.'
                                            : 'Выключите тумблер, чтобы выбрать отдельных абонентов вручную'
                                        : 'Отметьте галочками нужных абонентов (одного или нескольких)',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurface.withAlpha(155),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!compact && hasSelection) clearSelection,
                            Switch.adaptive(
                              key: const Key('wa_select_all_switch'),
                              value: _selectAllFiltered && _eligibleCount > 0,
                              activeTrackColor: _kWaGreen,
                              onChanged: _eligibleCount > 0 && !_recipientsLoading
                                  ? _onToggleSelectAllSwitch
                                  : null,
                            ),
                          ],
                        ),
                      if (compact && hasSelection) clearSelection,
                      if (hasSelection)
                        TextButton.icon(
                          key: const Key('wa_review_selected_btn'),
                          onPressed: _recipientsLoading ? null : () => _reviewSelected(),
                          icon: const Icon(Icons.checklist_rounded),
                          label: Text(hidden.isEmpty
                              ? 'Проверить выбранных (${_selectedAccounts.length})'
                              : 'Проверить выбор · ${_hiddenLabel(hidden.length)}'),
                        ),
                      if (canCreate && MediaQuery.sizeOf(context).width < 620)
                        _phoneSyncButton(),
                      if (canCreate)
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: compact ? 4 : 8,
                          ),
                          child: Divider(
                            height: 1,
                            color: cs.onSurface.withAlpha(20),
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IosStatusPill(
                            label: 'С телефоном: $totalWithPhone',
                            maxLines: null,
                            icon: Icons.phone_rounded,
                            color: successClr,
                          ),
                          if (page.debtorsCount > 0)
                            IosStatusPill(
                              label:
                                  'Долг: ${formatRub(page.totalDebt)} (${page.debtorsCount})',
                              maxLines: null,
                              icon: Icons.account_balance_wallet_rounded,
                              color: AppTheme.red(context),
                            ),
                          if (page.optedInCount > 0)
                            IosStatusPill(
                              label: 'Подтверждены: ${page.optedInCount}',
                              maxLines: null,
                              icon: Icons.verified_user_rounded,
                              color: successClr,
                            ),
                          if (page.gisOwnerMatchCount > 0)
                            IosStatusPill(
                              label: 'ГИС без согласия: ${page.gisOwnerMatchCount}',
                              maxLines: null,
                              icon: Icons.info_outline_rounded,
                              color: AppTheme.orange(context),
                            ),
                          if (page.coldCount > 0)
                            IosStatusPill(
                              label: 'Новых: ${page.coldCount}',
                              maxLines: null,
                              icon: Icons.mark_chat_unread_outlined,
                              color: infoClr,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

          if (_hasInvalidDebtRange && !_debt.reversed)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Проверьте сумму долга в фильтрах получателей.'),
              ),
            )
          else if (_debt.reversed)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: IosGlassCard(
                  tintColor: AppTheme.orange(context),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(
                        Icons.swap_horiz_rounded,
                        color: AppTheme.orange(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '«Долг от» (${formatDebtRubles(_debtMin)}) больше «Долг до» (${formatDebtRubles(_debtMax)}).',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        key: const Key('wa_swap_debt_bounds_btn'),
                        onPressed: _swapDebtBounds,
                        child: const Text('Поменять'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (_recipientsLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_recipientsError != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                child: IosEmptyState(
                  icon: Icons.error_outline_rounded,
                  iconColor: AppTheme.red(context),
                  title: 'Ошибка загрузки',
                  subtitle: _recipientsError!,
                  action: FilledButton.icon(
                    onPressed: _loadRecipients,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Повторить'),
                  ),
                ),
              ),
            )
          else if (items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  compact ? 6 : 14,
                  20,
                  compact ? 24 : 36,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IosSquircleIcon(
                          icon: Icons.chat_bubble_outline_rounded,
                          color: _kWaDarkGreen,
                          size: compact ? 44 : 52,
                          iconSize: compact ? 23 : 27,
                        ),
                        SizedBox(height: compact ? 8 : 12),
                        Text(
                          _onlyWithPhone
                              ? 'Нет абонентов с телефоном'
                              : 'Абоненты не найдены',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: compact ? 4 : 6),
                        Text(
                          _onlyWithPhone
                              ? 'Отключите фильтр «Только с телефоном», чтобы быстро добавить номера к лицевым счетам, или измените диапазон долга.'
                              : 'Попробуйте изменить параметры поиска или фильтр по долгам.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cs.onSurface.withAlpha(155),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        if (_onlyWithPhone) ...[
                          SizedBox(height: compact ? 10 : 14),
                          OutlinedButton.icon(
                            onPressed: () {
                              setState(() => _onlyWithPhone = false);
                              _loadRecipients();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: successClr,
                              backgroundColor: successClr.withAlpha(
                                Theme.of(context).brightness == Brightness.dark
                                    ? 34
                                    : 20,
                              ),
                              side: BorderSide(
                                color: successClr.withAlpha(
                                  Theme.of(context).brightness == Brightness.dark
                                      ? 125
                                      : 105,
                                ),
                                width: 1.0,
                              ),
                              minimumSize: const Size(0, 44),
                              padding: EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: compact ? 10 : 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.add_call, size: 18),
                            label: const Text(
                              'Показать всех и добавить номера',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            )
          else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, idx) => _buildRecipientCard(
                  items[idx],
                  canCreate: canCreate,
                  canEditPhone: canEditPhone,
                ),
              ),
            ),
            if (page != null && page.total > items.length)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Text(
                    'Показано ${items.length} из ${page.total}. С телефоном по фильтру — ${page.withPhoneCount}. Число получателей после проверки номеров видно в предпросмотре.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withAlpha(155),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _formatBoilerHouseLabel(Map<String, dynamic> b) {
    final addr = (b['address'] ?? b['name'] ?? '').toString().trim();
    final site = (b['site_number'] ?? '').toString().trim();
    if (addr.isEmpty) return site.isNotEmpty ? 'Уч. $site' : '';
    return site.isNotEmpty ? 'Уч. $site · $addr' : addr;
  }

  Widget _houseFilter({bool monthly = false}) {
    final id = monthly ? _monthlyLocationId : _locationId;
    final boiler = monthly ? _monthlyBoilerHouseId : _boilerHouseId;
    final name = _chosenHouses[id] ??
        _locations.where((h) => h['id'] == id).firstOrNull?['name']?.toString();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 210, minHeight: 38),
      child: OutlinedButton.icon(
        icon: const Icon(Icons.apartment_rounded, size: 18),
        label: Text(id == null ? 'Все дома' : name ?? 'Дом №$id', overflow: TextOverflow.ellipsis),
        onPressed: () => showPagedHouseFilter(
          context,
          selectedId: id,
          boilerHouseId: boiler,
          onSelect: (selected, label) {
            if (!mounted || _sessionGeneration != TenantService.sessionGeneration) return;
            setState(() {
              if (selected != null) _chosenHouses[selected] = label;
              if (monthly) {
                _monthlyLocationId = selected;
              } else {
                _locationId = selected;
              }
            });
            if (monthly) {
              _loadMonthlyReport();
            } else {
              _loadRecipients();
            }
          },
        ),
      ),
    );
  }

  Widget _buildFiltersCard() {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final successClr = _waSuccessColor(context);
    final filteredLocations = _boilerHouseId == null
        ? _locations
        : _locations
            .where((l) => (l['boiler_house_id'] as num?)?.toInt() == _boilerHouseId)
            .toList();

    bool isPresetActive({bool debtors = false, double? min, double? max}) =>
        !_hasInvalidDebtRange &&
        _onlyDebtors == debtors && _debtMin == min && _debtMax == max;

    final fieldFill = cs.onSurface.withAlpha(isDark ? 16 : 10);
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: cs.onSurface.withAlpha(28), width: 0.8),
    );

    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Строка 1: Поиск + Сброс фильтров ──
          Row(
            children: [
              Expanded(
                child: IosSearchBar(
                  controller: _searchCtrl,
                  hintText: 'Поиск по ФИО, Л/С, адресу или телефону...',
                  height: 40,
                  onChanged: (_) => _scheduleReloadRecipients(),
                  onClear: () => _loadRecipients(),
                ),
              ),
              if (_hasActiveRecipientFilters) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _resetRecipientFilters,
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                  label: const Text(
                    'Сбросить',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.orange(context),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),

          // ── Строка 2: Быстрые пресеты по долгам ──
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _debtPresetChip(
                  key: const Key('wa_preset_all'),
                  label: 'Все',
                  selected: isPresetActive(),
                  onTap: () => _applyDebtPreset(),
                ),
                const SizedBox(width: 6),
                _debtPresetChip(
                  key: const Key('wa_preset_debtors'),
                  label: 'С долгом (> 0)',
                  selected: isPresetActive(debtors: true),
                  onTap: () => _applyDebtPreset(onlyDebtors: true),
                ),
                const SizedBox(width: 6),
                _debtPresetChip(
                  key: const Key('wa_preset_1k_5k'),
                  label: '1 – 5 тыс. ₽',
                  selected: isPresetActive(min: 1000, max: 5000),
                  onTap: () => _applyDebtPreset(min: 1000, max: 5000),
                ),
                const SizedBox(width: 6),
                _debtPresetChip(
                  key: const Key('wa_preset_5k_10k'),
                  label: '5 – 10 тыс. ₽',
                  selected: isPresetActive(min: 5000, max: 10000),
                  onTap: () => _applyDebtPreset(min: 5000, max: 10000),
                ),
                const SizedBox(width: 6),
                _debtPresetChip(
                  key: const Key('wa_preset_10k_inf'),
                  label: 'от 10 тыс. ₽',
                  selected: isPresetActive(min: 10000, max: null),
                  onTap: () => _applyDebtPreset(min: 10000, max: null),
                ),
                const SizedBox(width: 6),
                _debtPresetChip(
                  key: const Key('wa_preset_30k_inf'),
                  label: 'от 30 тыс. ₽',
                  selected: isPresetActive(min: 30000, max: null),
                  onTap: () => _applyDebtPreset(min: 30000, max: null),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // ── Строка 3: Точный диапазон долга без наползающих label ──
          const Row(
            children: [
              Expanded(child: Text('Долг от, ₽', style: TextStyle(fontSize: 12.5))),
              SizedBox(width: 8),
              Expanded(child: Text('Долг до, ₽', style: TextStyle(fontSize: 12.5))),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SizedBox(
                  height: _debt.lowerError == null ? 40 : null,
                  child: TextField(
                    key: const Key('wa_debt_min_input'),
                    controller: _debtMinCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _onDebtTextChanged(),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: '0',
                      errorText: _debt.lowerError,
                      errorMaxLines: 5,
                      suffixText: '₽',
                      filled: true,
                      fillColor: fieldFill,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: _debt.upperError == null ? 40 : null,
                  child: TextField(
                    key: const Key('wa_debt_max_input'),
                    controller: _debtMaxCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _onDebtTextChanged(),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: '∞',
                      errorText: _debt.upperError,
                      errorMaxLines: 5,
                      suffixText: '₽',
                      filled: true,
                      fillColor: fieldFill,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Строка 4: Объекты + Сортировка + Чипы статуса ──
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!_restricted && _boilerHouses.isNotEmpty)
                _scopeDropdown<int?>(
                  label: 'Котельная',
                  icon: Icons.local_fire_department_outlined,
                  value: _boilerHouseId,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Все котельные'),
                    ),
                    ..._boilerHouses.map(
                      (b) => DropdownMenuItem<int?>(
                        value: (b['id'] as num?)?.toInt(),
                        child: Text(
                          _formatBoilerHouseLabel(b).isNotEmpty
                              ? _formatBoilerHouseLabel(b)
                              : 'Котельная',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _boilerHouseId = v;
                      _locationId = null;
                    });
                    _loadRecipients();
                  },
                ),
              if (!_restricted && _locations.length >= houseMenuLimit)
                _houseFilter()
              else if (!_restricted && filteredLocations.isNotEmpty)
                _scopeDropdown<int?>(
                  label: 'Дом',
                  icon: Icons.apartment_rounded,
                  value: _locationId,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Все дома'),
                    ),
                    ...filteredLocations.map(
                      (l) => DropdownMenuItem<int?>(
                        value: (l['id'] as num?)?.toInt(),
                        child: Text(
                          (l['name'] ?? 'Дом').toString(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _locationId = v);
                    _loadRecipients();
                  },
                ),
              _scopeDropdown<String>(
                label: 'Сортировка',
                icon: Icons.swap_vert_rounded,
                value: _sortBy,
                maxWidth: 165,
                items: const [
                  DropdownMenuItem(value: 'debt_desc', child: Text('Долг ↓')),
                  DropdownMenuItem(value: 'debt_asc', child: Text('Долг ↑')),
                  DropdownMenuItem(value: 'address', child: Text('По адресу')),
                  DropdownMenuItem(value: 'fio', child: Text('По ФИО')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _sortBy = v);
                  _loadRecipients();
                },
              ),
              FilterChip(
                key: const Key('wa_only_with_phone_chip'),
                label: Text(
                  _onlyWithPhone
                      ? 'Только с телефоном'
                      : 'Все (включая без тел.)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _onlyWithPhone ? successClr : cs.onSurface,
                  ),
                ),
                avatar: Icon(
                  _onlyWithPhone ? Icons.phone_rounded : Icons.people_outline,
                  size: 15,
                  color: _onlyWithPhone ? successClr : cs.onSurface.withAlpha(170),
                ),
                selected: _onlyWithPhone,
                selectedColor: _kWaGreen.withAlpha(32),
                showCheckmark: false,
                side: BorderSide(
                  color: _onlyWithPhone
                      ? _kWaGreen.withAlpha(110)
                      : cs.onSurface.withAlpha(35),
                ),
                onSelected: (v) {
                  setState(() => _onlyWithPhone = v);
                  _loadRecipients();
                },
              ),
              FilterChip(
                key: const Key('wa_only_not_sent_month_chip'),
                label: Text(
                  'Не получали в этом мес.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _onlyNotSentThisMonth
                        ? AppTheme.orange(context)
                        : cs.onSurface,
                  ),
                ),
                avatar: Icon(
                  Icons.mark_chat_unread_rounded,
                  size: 15,
                  color: _onlyNotSentThisMonth
                      ? AppTheme.orange(context)
                      : cs.onSurface.withAlpha(170),
                ),
                selected: _onlyNotSentThisMonth,
                selectedColor: AppTheme.orange(context).withAlpha(32),
                showCheckmark: false,
                side: BorderSide(
                  color: _onlyNotSentThisMonth
                      ? AppTheme.orange(context).withAlpha(120)
                      : cs.onSurface.withAlpha(35),
                ),
                onSelected: (v) {
                  setState(() => _onlyNotSentThisMonth = v);
                  _loadRecipients();
                },
              ),
              FilterChip(
                key: const Key('wa_only_missing_dossier_chip'),
                label: Text(
                  'Нет данных для суда',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _onlyMissingDossier
                        ? AppTheme.accent(context)
                        : cs.onSurface,
                  ),
                ),
                avatar: Icon(
                  Icons.badge_outlined,
                  size: 15,
                  color: _onlyMissingDossier
                      ? AppTheme.accent(context)
                      : cs.onSurface.withAlpha(170),
                ),
                selected: _onlyMissingDossier,
                selectedColor: AppTheme.accent(context).withAlpha(28),
                showCheckmark: false,
                side: BorderSide(
                  color: _onlyMissingDossier
                      ? AppTheme.accent(context).withAlpha(120)
                      : cs.onSurface.withAlpha(35),
                ),
                onSelected: (v) {
                  setState(() => _onlyMissingDossier = v);
                  _loadRecipients();
                },
              ),
              Builder(
                builder: (context) {
                  final rights = ref.watch(permissionStateProvider);
                  final canEdit = rights.isAdmin &&
                      rights.hasPermission(PermissionKey.announcementCreate);
                  final isOffline = ref.watch(isOfflineProvider);
                  final enabled = _gisPolicy.value.enabled;
                  return Tooltip(
                    message:
                        'Настройка администратора для новых рассылок всей организации. Прямая отправка без согласия и ответа жильца при совпадении квартиры и ФИО собственника. Отписанные исключаются.',
                    child: FilterChip(
                      key: const Key('wa_gis_owner_match_direct_switch'),
                      label: Text(
                        'ГИС без согласия · вся организация',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: enabled ? successClr : cs.onSurface,
                        ),
                      ),
                      avatar: Icon(
                        Icons.verified_rounded,
                        size: 15,
                        color: enabled
                            ? successClr
                            : cs.onSurface.withAlpha(170),
                      ),
                      selected: enabled,
                      selectedColor: _kWaGreen.withAlpha(32),
                      showCheckmark: false,
                      side: BorderSide(
                        color: enabled
                            ? _kWaGreen.withAlpha(120)
                            : cs.onSurface.withAlpha(35),
                      ),
                      onSelected: (!canEdit || isOffline || _togglingGisDirect)
                          ? null
                          : _toggleGisOwnerMatchDirect,
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _debtPresetChip({
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final accent = _waInfoColor(context);
    final cs = Theme.of(context).colorScheme;
    return ChoiceChip(
      key: key,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? accent : cs.onSurface.withAlpha(200),
        ),
      ),
      selected: selected,
      selectedColor: accent.withAlpha(34),
      side: BorderSide(
        color: selected ? accent.withAlpha(120) : cs.onSurface.withAlpha(30),
      ),
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _scopeDropdown<T>({
    required String label,
    IconData? icon,
    double maxWidth = 210,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isFiltered = value != null && value != 'debt_desc';
    final accent = _waInfoColor(context);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, minHeight: 38),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isFiltered
              ? accent.withAlpha(24)
              : cs.onSurface.withAlpha(isDark ? 16 : 10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isFiltered
                ? accent.withAlpha(110)
                : cs.onSurface.withAlpha(30),
            width: 0.85,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 15,
                color: isFiltered ? accent : cs.onSurface.withAlpha(145),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<T>(
                  key: ValueKey<Object?>('$label-$value-${items.length}'),
                  value: value,
                  isExpanded: true,
                  isDense: true,
                  icon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: cs.onSurface.withAlpha(155),
                  ),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isFiltered ? FontWeight.w700 : FontWeight.w500,
                    color: isFiltered ? accent : cs.onSurface,
                  ),
                  items: items,
                  onChanged: onChanged,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecipientCard(
    WhatsappRecipientItem item, {
    required bool canCreate,
    required bool canEditPhone,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final successClr = _waSuccessColor(context);
    final selected = _isItemSelected(item);
    final hasDebt = item.debtAmount > 0.01;
    final debtColor = hasDebt
        ? AppTheme.red(context)
        : (item.debtAmount < -0.01
            ? AppTheme.systemMint
            : successClr);

    return Material(
      key: Key('wa_recipient_${item.accountId}'),
      color: isDark
          ? cs.surfaceContainerHighest.withAlpha(selected ? 115 : 85)
          : cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected
              ? _kWaGreen.withAlpha(isDark ? 125 : 155)
              : cs.onSurface.withAlpha(isDark ? 24 : 20),
          width: selected ? 1.15 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: (canCreate && _canSelectAccount(item))
            ? () => _onToggleRecipientCheckbox(item, !selected)
            : (canEditPhone && !item.hasPhone
                ? () => _editRecipientPhone(item)
                : null),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Тонкая акцентная полоска выбора слева вместо «заливки зелёным» всей карточки
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: selected ? 3.5 : 0,
                color: _kWaGreen,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (canCreate)
                        Checkbox(
                          key: Key('wa_check_${item.accountId}'),
                          value: selected,
                          activeColor: _kWaDarkGreen,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(5),
                          ),
                          onChanged: _canSelectAccount(item)
                              ? (v) => _onToggleRecipientCheckbox(item, v == true)
                              : null,
                        )
                      else
                        const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.fio?.isNotEmpty == true
                                        ? item.fio!
                                        : 'Без ФИО',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: debtColor.withAlpha(isDark ? 34 : 22),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: debtColor.withAlpha(65),
                                      width: 0.7,
                                    ),
                                  ),
                                  child: Text(
                                    hasDebt
                                        ? formatRub(item.debtAmount)
                                        : (item.debtAmount < -0.01
                                            ? 'Аванс ${formatRub(item.debtAmount.abs())}'
                                            : '0,00 ₽'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: debtColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (item.accountNumber != null &&
                                    item.accountNumber!.isNotEmpty)
                                  'Л/С ${item.accountNumber}',
                                if (item.address != null &&
                                    item.address!.isNotEmpty)
                                  item.address!,
                                if (item.periodLabel.isNotEmpty)
                                  item.periodLabel,
                              ].join(' · '),
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurface.withAlpha(160),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 6,
                              runSpacing: 5,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                InkWell(
                                  key: Key('wa_edit_phone_${item.accountId}'),
                                  onTap: canEditPhone
                                      ? () => _editRecipientPhone(item)
                                      : null,
                                  borderRadius: BorderRadius.circular(9),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (item.hasPhone
                                              ? successClr
                                              : AppTheme.orange(context))
                                          .withAlpha(isDark ? 30 : 22),
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(
                                        color: (item.hasPhone
                                                ? successClr
                                                : AppTheme.orange(context))
                                            .withAlpha(85),
                                        width: 0.75,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          item.hasPhone
                                              ? Icons.phone_rounded
                                              : Icons.add_call,
                                          size: 12.5,
                                          color: item.hasPhone
                                              ? successClr
                                              : AppTheme.orange(context),
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            item.hasPhone
                                                ? (item.phoneDisplay ??
                                                    item.phone ??
                                                    '')
                                                : '+ Добавить телефон',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: item.hasPhone
                                                  ? successClr
                                                  : AppTheme.orange(context),
                                            ),
                                          ),
                                        ),
                                        if (canEditPhone && item.hasPhone) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.edit_rounded,
                                            size: 11.5,
                                            color: successClr.withAlpha(200),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                if (item.phonesCount > 1)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.accent(context).withAlpha(22),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '+${item.phonesCount - 1} ном.',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.accent(context),
                                      ),
                                    ),
                                  ),
                                if (_onlyMissingDossier &&
                                    item.missingDossierFields.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.orange(context).withAlpha(24),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'Нет ${item.missingDossierFields.length} полей досье',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.orange(context),
                                      ),
                                    ),
                                  ),
                                if (item.hasPhone) _buildContactWaBadge(item),
                                if (item.waUnsubscribed && _canSelectAccount(item))
                                  const Text('Доступен дополнительный номер. Уточните в предпросмотре.',
                                      style: TextStyle(fontSize: 12)),
                                if (item.hasPhone &&
                                    _buildMonthlyReceivedBadge(item) != null)
                                  _buildMonthlyReceivedBadge(item)!,
                                if (item.phoneSource == 'resident' ||
                                    item.phoneSource == 'dossier' ||
                                    item.phoneSource == 'extra_phone')
                                  Text(
                                    switch (item.phoneSource) {
                                      'extra_phone' => item.extraPhones.any((ep) =>
                                              ep.isGisOwnerMatch &&
                                              formatRuPhoneDisplay(ep.phone) == formatRuPhoneDisplay(item.phone))
                                          ? 'доп. номер из ГИС ЖКХ'
                                          : 'доп. номер',
                                      'dossier' => 'из досье',
                                      _ => 'из кабинета',
                                    },
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cs.onSurface.withAlpha(135),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _buildMonthlyReceivedBadge(WhatsappRecipientItem item) {
    final cyanClr = _waCyanColor(context);
    final infoClr = _waInfoColor(context);
    if (item.sentThisMonthCount > 0) {
      final dtStr = _formatShortDateTime(item.lastSentThisMonthAt);
      final countPrefix = item.sentThisMonthCount > 1
          ? 'Получал ${item.sentThisMonthCount}× в этом мес.'
          : 'Получал в этом мес.';
      final label = dtStr.isNotEmpty ? '$countPrefix · $dtStr' : countPrefix;
      return Container(
        key: Key('wa_sent_month_badge_${item.accountId}'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: cyanClr.withAlpha(28),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: cyanClr.withAlpha(85),
            width: 0.7,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mark_chat_read_rounded,
              size: 11.5,
              color: cyanClr,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: cyanClr,
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (item.monthStatus == 'in_progress') {
      final lbl = item.monthLatestStatus == 'greeting_sent'
          ? 'Приветствие в этом мес.'
          : 'В очереди в этом мес.';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: infoClr.withAlpha(26),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: infoClr.withAlpha(75), width: 0.7),
        ),
        child: Text(
          lbl,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: infoClr,
          ),
        ),
      );
    }
    if (item.monthStatus == 'failed') {
      final clr = AppTheme.red(context);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: clr.withAlpha(26),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          'Ошибка в этом мес.',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: clr,
          ),
        ),
      );
    }
    if (item.monthStatus == 'skipped') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.grey.withAlpha(28),
          borderRadius: BorderRadius.circular(9),
        ),
        child: const Text(
          'Пропущен в этом мес.',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.grey,
          ),
        ),
      );
    }
    return null;
  }

  Widget _buildContactWaBadge(WhatsappRecipientItem item) {
    final Color color;
    final String label;
    final IconData icon;
    if (item.waUnsubscribed) {
      color = AppTheme.red(context);
      label = 'Отписан';
      icon = Icons.block_rounded;
    } else if (item.waOptedIn) {
      color = _waSuccessColor(context);
      label = item.phoneSource == 'extra_phone' ? 'Есть согласие' : 'Подтверждён';
      icon = Icons.verified_user_rounded;
    } else if (item.gisOwnerMatchDirect) {
      color = _waSuccessColor(context);
      label = 'ГИС · адрес и ФИО';
      icon = Icons.verified_rounded;
    } else {
      color = _waInfoColor(context);
      label = 'Новый · 2 шага';
      icon = Icons.mark_chat_unread_outlined;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withAlpha(75), width: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.5, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barDecoration = BoxDecoration(
      color: Theme.of(context).scaffoldBackgroundColor,
      border: Border(
        top: BorderSide(
          color: AppTheme.glassBorder(context),
          width: 0.85,
        ),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withAlpha(isDark ? 55 : 18),
          blurRadius: 10,
          offset: const Offset(0, -2),
        ),
      ],
    );
    if (ref.watch(whatsappDraftsProvider) != null && ref.watch(isOfflineProvider)) {
      return DecoratedBox(
        decoration: barDecoration,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('wa_draft_offline'),
                onPressed: _openDraft,
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Черновик рассылки'),
              ),
            ),
          ),
        ),
      );
    }
    final cs = Theme.of(context).colorScheme;
    final selectedCount = _selectedAccounts.length;
    final activeCount = _selectAllFiltered ? _eligibleCount : selectedCount;
    final hasTargets = !_hasInvalidDebtRange && !_recipientsLoading &&
        _recipientsError == null && activeCount > 0;
    final isSelective = !_selectAllFiltered;

    final hidden = isSelective ? _hiddenSelection.length : 0;
    final scope = _uncertainCount ? 'до $activeCount ЛС' : '$activeCount ЛС';
    final buttonCount = _needsPhonePreview ? scope : '$activeCount';
    if (hasTargets && MediaQuery.sizeOf(context).width < 620) {
      return DecoratedBox(
        decoration: barDecoration,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${_needsPhonePreview ? "$scope · получатели в предпросмотре" : "Получателей: $activeCount"}'
                    '${hidden > 0 ? ' · ${_hiddenLabel(hidden)}' : ''}',
                    textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        key: const Key('wa_send_safe_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _kWaDarkGreen,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        onPressed: () => _openComposer(selective: isSelective, instantMode: false),
                        child: const Text('Безопасно', textAlign: TextAlign.center),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('wa_send_instant_btn'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                        onPressed: () => _openComposer(selective: isSelective, instantMode: true),
                        child: const Text('Мгновенно', textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: barDecoration,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: hasTargets
                  ? Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: FilledButton.icon(
                            key: const Key('wa_send_safe_btn'),
                            onPressed: () => _openComposer(
                              selective: isSelective,
                              instantMode: false,
                            ),
                            icon: const Icon(Icons.shield_rounded, size: 18),
                            label: Text(
                              'Безопасная рассылка ($buttonCount)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: _kWaDarkGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: OutlinedButton.icon(
                            key: const Key('wa_send_instant_btn'),
                            onPressed: () => _openComposer(
                              selective: isSelective,
                              instantMode: true,
                            ),
                            icon: Icon(
                              Icons.bolt_rounded,
                              size: 18,
                              color: AppTheme.orange(context),
                            ),
                            label: Text(
                              'Мгновенно ($buttonCount)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.orange(context),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: AppTheme.orange(context).withAlpha(170),
                                width: 1.2,
                              ),
                              backgroundColor:
                                  AppTheme.orange(context).withAlpha(18),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 13,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('wa_send_disabled_btn'),
                            onPressed: null,
                            icon: const Icon(
                              Icons.check_box_outline_blank_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _recipientsLoading
                                  ? 'Проверяем получателей…'
                                  : _recipientsError != null || _hasInvalidDebtRange
                                  ? 'Проверьте фильтры и обновите список'
                                  : _selectAllFiltered
                                  ? 'Нет получателей с телефоном'
                                  : 'Отметьте абонентов или включите «Выбрать всех»',
                            ),
                            style: FilledButton.styleFrom(
                              disabledBackgroundColor:
                                  cs.onSurface.withAlpha(28),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Вкладка «Рассылки и статус» ───────────────────────────────────────────

  Widget _buildCampaignsTab({required bool canCreate}) {
    final cs = Theme.of(context).colorScheme;
    if (_campaignsLoading && _campaigns.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_campaignsError != null && _campaigns.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: IosEmptyState(
            icon: Icons.error_outline_rounded,
            iconColor: AppTheme.red(context),
            title: 'Ошибка загрузки',
            subtitle: _campaignsError!,
            action: FilledButton.icon(
              onPressed: _loadCampaigns,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Повторить'),
            ),
          ),
        ),
      );
    }
    if (_campaigns.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: IosEmptyState(
            icon: Icons.mark_chat_read_outlined,
            iconColor: _kWaDarkGreen,
            title: 'Рассылок пока нет',
            subtitle:
                'Перейдите во вкладку «Получатели», настройте фильтр и запустите первую WhatsApp-рассылку.',
            action: FilledButton.tonal(
              onPressed: () => setState(() => _activeTab = 'recipients'),
              child: const Text('Перейти к получателям'),
            ),
          ),
        ),
      );
    }

    final activeCount =
        _campaigns.where((c) => c.isActive || c.isPaused).length;
    final completedCount =
        _campaigns.where((c) => c.status == 'completed').length;
    final stoppedCount = _campaigns
        .where((c) => c.status == 'cancelled' || c.status == 'failed')
        .length;

    final filtered = _campaigns.where((c) {
      return switch (_campaignStatusFilter) {
        'active' => c.isActive || c.isPaused,
        'completed' => c.status == 'completed',
        'stopped' => c.status == 'cancelled' || c.status == 'failed',
        _ => true,
      };
    }).toList();

    return RefreshIndicator(
      onRefresh: () => _loadCampaigns(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
        children: [
          // Компактная полоса фильтров по статусу
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (code, lbl, cnt, clr) in [
                ('all', 'Все', _campaigns.length, cs.onSurface),
                ('active', 'Активные', activeCount, _waInfoColor(context)),
                (
                  'completed',
                  'Завершённые',
                  completedCount,
                  _waSuccessColor(context)
                ),
                (
                  'stopped',
                  'Остановленные',
                  stoppedCount,
                  AppTheme.orange(context)
                ),
              ])
                ChoiceChip(
                  label: Text(
                    '$lbl ($cnt)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: _campaignStatusFilter == code
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: _campaignStatusFilter == code
                          ? clr
                          : cs.onSurface.withAlpha(190),
                    ),
                  ),
                  selected: _campaignStatusFilter == code,
                  selectedColor: clr.withAlpha(28),
                  side: BorderSide(
                    color: _campaignStatusFilter == code
                        ? clr.withAlpha(115)
                        : cs.onSurface.withAlpha(30),
                  ),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      setState(() => _campaignStatusFilter = code),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: IosEmptyState(
                icon: Icons.filter_list_off_rounded,
                iconColor: Colors.grey,
                title: 'Нет рассылок с таким статусом',
                subtitle: 'Выберите другой фильтр сверху.',
              ),
            )
          else
            ...filtered.map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildCampaignCard(c, canCreate: canCreate),
              ),
            ),
        ],
      ),
    );
  }

  String _formatShortDateTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final parsed = DateTime.tryParse(iso)?.toLocal();
    if (parsed == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(parsed.day)}.${two(parsed.month)} ${two(parsed.hour)}:${two(parsed.minute)}';
  }

  Widget _buildCampaignStatPill({
    required String label,
    required Color color,
    bool bold = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withAlpha(65), width: 0.7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildCampaignCard(
    WhatsappCampaignItem c, {
    required bool canCreate,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final successClr = _waSuccessColor(context);
    final cyanClr = _waCyanColor(context);
    final actionBlue =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC);
    final dangerClr =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C);
    final warnClr =
        isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700);
    final neutralClr =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF4B5565);
    final optedInClr =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF146C2E);
    final secondaryTextColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
    final primaryMetaColor =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final quoteBgColor =
        isDark ? cs.onSurface.withAlpha(16) : const Color(0xFFF3F5F8);
    final quoteTextColor =
        isDark ? const Color(0xFFE5EAF3) : const Color(0xFF1F2937);

    final (statusLabel, statusColor, statusIcon) = switch (c.status) {
      'running' => ('Отправка...', actionBlue, Icons.send_rounded),
      'queued' => ('В очереди', warnClr, Icons.schedule_send_rounded),
      'waiting_replies' => ('Ждёт ответы', cyanClr, Icons.forum_rounded),
      'paused' => ('На паузе', dangerClr, Icons.pause_circle_rounded),
      'completed' => ('Завершена', successClr, Icons.check_circle_rounded),
      'cancelled' => ('Остановлена', warnClr, Icons.cancel_rounded),
      'failed' => ('Ошибка', dangerClr, Icons.error_rounded),
      _ => (c.status, neutralClr, Icons.campaign_rounded),
    };

    final modeLabel = switch (c.sendMode) {
      'instant' || 'instant_single' => 'Мгновенно',
      'opted_in_only' => 'Только подтв.',
      _ => 'Безопасная · 2 шага',
    };

    final displayTitle = c.title.replaceAllMapped(
      RegExp(r'№\s+'),
      (_) => '№\u00A0',
    );
    final dailyLimitLabel = '${c.dailyLimit}/сут';
    final hoursLabel =
        '${c.workStartHour.toString().padLeft(2, '0')}:00–${c.workEndHour.toString().padLeft(2, '0')}:00';
    final createdStr = _formatShortDateTime(c.createdAt);
    final pct = (c.progress.clamp(0.0, 1.0) * 100).round();
    final processedCount =
        c.sentCount + c.failedCount + c.skippedCount + c.unsubscribedCount;

    final titleStyle =
        (theme.textTheme.titleSmall ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      fontSize: 15,
      height: 1.28,
      color: cs.onSurface,
    );
    final modeMetaStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: primaryMetaColor,
    );
    final paramMetaStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: secondaryTextColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final quoteTextStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 13,
      height: 1.35,
      color: quoteTextColor,
    );
    final progressLabelStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: secondaryTextColor,
    );
    final actionTextStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    const actionPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(11),
    );
    final textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);

    Widget buildMetaWrap() => Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(modeLabel, style: modeMetaStyle),
            Text(dailyLimitLabel, style: paramMetaStyle),
            Text(hoursLabel, style: paramMetaStyle),
            if (createdStr.isNotEmpty) Text(createdStr, style: paramMetaStyle),
          ],
        );

    final primaryActions = <Widget>[
      if (c.isActive)
        OutlinedButton.icon(
          key: Key('wa_pause_campaign_${c.id}'),
          onPressed: () => _pauseCampaign(c),
          icon: const Icon(Icons.pause_circle_outline_rounded, size: 16),
          label: const Text('Пауза'),
          style: OutlinedButton.styleFrom(
            foregroundColor: warnClr,
            side: BorderSide(color: warnClr.withAlpha(135)),
            padding: actionPadding,
            minimumSize: const Size(0, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: actionTextStyle,
            shape: actionShape,
          ),
        ),
      if (c.isPaused)
        FilledButton.tonalIcon(
          key: Key('wa_resume_campaign_${c.id}'),
          onPressed: () => _resumeCampaign(c),
          icon: const Icon(Icons.play_arrow_rounded, size: 17),
          label: const Text('Продолжить'),
          style: FilledButton.styleFrom(
            backgroundColor: successClr.withAlpha(isDark ? 42 : 28),
            foregroundColor: successClr,
            padding: actionPadding,
            minimumSize: const Size(0, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: actionTextStyle,
            shape: actionShape,
          ),
        ),
      if (c.isActive || c.isPaused)
        OutlinedButton.icon(
          key: Key('wa_cancel_campaign_${c.id}'),
          onPressed: () => _cancelCampaign(c),
          icon: const Icon(Icons.stop_circle_outlined, size: 16),
          label: const Text('Остановить'),
          style: OutlinedButton.styleFrom(
            foregroundColor: dangerClr,
            side: BorderSide(color: dangerClr.withAlpha(135)),
            padding: actionPadding,
            minimumSize: const Size(0, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: actionTextStyle,
            shape: actionShape,
          ),
        ),
      if (c.status != 'running' && !c.isPaused && c.failedCount > 0)
        FilledButton.tonalIcon(
          key: Key('wa_retry_campaign_${c.id}'),
          onPressed: () => _retryCampaign(c),
          icon: const Icon(Icons.replay_rounded, size: 16),
          label: const Text('Повторить ошибки'),
          style: FilledButton.styleFrom(
            backgroundColor:
                isDark ? const Color(0xFF1D6FE2) : const Color(0xFF005FCC),
            foregroundColor: Colors.white,
            padding: actionPadding,
            minimumSize: const Size(0, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: actionTextStyle,
            shape: actionShape,
          ),
        ),
    ];

    final journalButton = FilledButton.tonalIcon(
      onPressed: () => _openCampaignDetailSheet(c),
      icon: const Icon(Icons.list_alt_rounded, size: 16),
      label: const Text('Журнал'),
      style: FilledButton.styleFrom(
        foregroundColor: actionBlue,
        backgroundColor: actionBlue.withAlpha(isDark ? 34 : 22),
        side: BorderSide(
          color: actionBlue.withAlpha(isDark ? 95 : 70),
          width: 0.8,
        ),
        padding: actionPadding,
        minimumSize: const Size(0, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: actionTextStyle,
        shape: actionShape,
      ),
    );

    return Material(
      key: Key('wa_campaign_${c.id}'),
      color: isDark
          ? cs.surfaceContainerHighest.withAlpha(c.isActive ? 115 : 85)
          : cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: c.isPaused
              ? dangerClr.withAlpha(120)
              : (c.isActive
                  ? actionBlue.withAlpha(115)
                  : cs.onSurface.withAlpha(isDark ? 28 : 22)),
          width: (c.isActive || c.isPaused) ? 1.1 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openCampaignDetailSheet(c),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: LayoutBuilder(
            builder: (layoutCtx, constraints) {
              final innerWidth = constraints.maxWidth;
              final isCompact = innerWidth < 400;
              final stackActions = innerWidth < 380 * textScale;
              final allActions = [...primaryActions, journalButton];

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Шапка карточки: иконка статуса + название + параметры + бейдж ──
                  if (isCompact) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: statusColor.withAlpha(28),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(statusIcon, size: 18, color: statusColor),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IosStatusPill(
                                label: statusLabel,
                                color: statusColor,
                              ),
                              if (c.dryRun)
                                IosStatusPill(
                                  label: 'DRY-RUN',
                                  color: warnClr,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(displayTitle, style: titleStyle),
                    const SizedBox(height: 6),
                    buildMetaWrap(),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: statusColor.withAlpha(28),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(statusIcon, size: 19, color: statusColor),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(displayTitle, style: titleStyle),
                              const SizedBox(height: 4),
                              buildMetaWrap(),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            IosStatusPill(
                              label: statusLabel,
                              color: statusColor,
                            ),
                            if (c.dryRun) ...[
                              const SizedBox(height: 4),
                              IosStatusPill(
                                label: 'DRY-RUN',
                                color: warnClr,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  const SizedBox(height: 10),

                  // ── Аккуратная цитата текста рассылки ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: quoteBgColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border(
                        left: BorderSide(
                          color: statusColor.withAlpha(isDark ? 185 : 175),
                          width: 3,
                        ),
                      ),
                    ),
                    child: Text(
                      c.campaignPurpose == whatsappPaymentPurpose
                          ? 'Оплата ЖКУ · QR-код и ссылка с перечнем услуг и суммой долга'
                          : _prettifyTemplatePreview(c.messageTemplate),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: quoteTextStyle,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // ── Прогресс-бар с % и счётчиком ──
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Обработано $processedCount из ${c.totalCount}',
                          style: progressLabelStyle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$pct%',
                        style: (theme.textTheme.bodySmall ?? const TextStyle())
                            .copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: c.isPaused ? dangerClr : statusColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: c.progress.clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: cs.onSurface.withAlpha(24),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        c.isPaused || (c.failedCount > 0 && c.sentCount == 0)
                            ? dangerClr
                            : _kWaGreen,
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),

                  // ── Пилюли счётчиков ──
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      _buildCampaignStatPill(
                        label: 'Отправлено: ${c.sentCount}',
                        color: successClr,
                        bold: true,
                      ),
                      if (c.queuedCount > 0)
                        _buildCampaignStatPill(
                          label: 'В очереди: ${c.queuedCount}',
                          color: neutralClr,
                        ),
                      if (c.greetingSentCount > 0)
                        _buildCampaignStatPill(
                          label: 'Ждут ответ: ${c.greetingSentCount}',
                          color: cyanClr,
                        ),
                      if (c.optedInCount > 0)
                        _buildCampaignStatPill(
                          label: 'Подтвердили: ${c.optedInCount}',
                          color: optedInClr,
                          bold: true,
                        ),
                      if (c.unsubscribedCount > 0)
                        _buildCampaignStatPill(
                          label: 'Отписались: ${c.unsubscribedCount}',
                          color: warnClr,
                        ),
                      if (c.failedCount > 0)
                        _buildCampaignStatPill(
                          label: 'Ошибок: ${c.failedCount}',
                          color: dangerClr,
                          bold: true,
                        ),
                      if (c.skippedCount > 0)
                        _buildCampaignStatPill(
                          label: 'Пропущено: ${c.skippedCount}',
                          color: neutralClr,
                        ),
                    ],
                  ),

                  // ── Время следующей отправки (высокий контраст) ──
                  if (c.isActive &&
                      c.nextSendAt != null &&
                      c.nextSendAt!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: cyanClr.withAlpha(22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: cyanClr.withAlpha(75),
                          width: 0.7,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: cyanClr,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Следующая отправка: ${_formatShortDateTime(c.nextSendAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: (theme.textTheme.bodySmall ??
                                      const TextStyle())
                                  .copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: cyanClr,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (c.isPaused &&
                      c.pauseReason != null &&
                      c.pauseReason!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      key: Key('wa_campaign_pause_banner_${c.id}'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: dangerClr.withAlpha(24),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: dangerClr.withAlpha(105),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 18,
                            color: dangerClr,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.pauseReason!,
                              style: (theme.textTheme.bodySmall ??
                                      const TextStyle())
                                  .copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: dangerClr,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (c.lastError != null &&
                      c.lastError!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      c.lastError!,
                      style: (theme.textTheme.bodySmall ?? const TextStyle())
                          .copyWith(
                        fontSize: 12,
                        color: dangerClr,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],

                  if (canCreate) ...[
                    const SizedBox(height: 10),
                    Divider(height: 1, color: cs.onSurface.withAlpha(20)),
                    const SizedBox(height: 8),
                    if (stackActions)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < allActions.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            allActions[i],
                          ],
                        ],
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: primaryActions,
                            ),
                          ),
                          if (primaryActions.isNotEmpty)
                            const SizedBox(width: 10),
                          journalButton,
                        ],
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
  int _versionGroupsSilent = 0;
  Future<void> _loadGroupsSilent({bool showSpinner = false}) async {
    final version = ++_versionGroupsSilent;
    if (showSpinner && mounted) {
      setState(() => _groupsLoading = true);
    }
    try {
      final page =
          await ref.read(whatsappBroadcastServiceProvider).listGroups();
      if (!mounted || version != _versionGroupsSilent) return;
      setState(() {
        _groupsPage = page;
        _groupsLoading = false;
      });
    } catch (_) {
      if (!mounted || version != _versionGroupsSilent) return;
      setState(() => _groupsLoading = false);
    }
  }

  Future<void> _syncGroupsFromWhatsapp() async {
    if (_groupsSyncing) return;
    setState(() => _groupsSyncing = true);
    try {
      final page =
          await ref.read(whatsappBroadcastServiceProvider).syncGroups();
      if (!mounted) return;
      setState(() {
        _groupsPage = page;
        _groupsSyncing = false;
        _groupsExpanded = true;
      });
      await _loadBotSummarySilent();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Синхронизировано групп WhatsApp: ${page.syncedCount ?? page.total}',
          ),
          backgroundColor: _kWaDarkGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _groupsSyncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _formatWaNetworkError(e, prefix: 'Не удалось загрузить группы'),
          ),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Future<void> _changeGroupSwitch(
    WhatsappGroupChatItem g, {
    bool? monitoring,
    bool? pulse,
  }) async {
    final startingPulse = monitoring == true && g.pulseHourlyAutomatic != null &&
        (g.pulseHourlyAutomatic == true || g.pulseHourlyEnabled == true);
    if (pulse == true || startingPulse) {
      final choice = await confirmWhatsappGroupPulse(
        context,
        g.subject,
        startingMonitoring: startingPulse,
      );
      if (!mounted || choice == null) return;
      if (!choice) pulse = false;
    }
    if (_togglingGroupIds.contains(g.id) ||
        _sessionGeneration != TenantService.sessionGeneration) {
      return;
    }
    setState(() => _togglingGroupIds.add(g.id));
    try {
      final updated = await ref
          .read(whatsappBroadcastServiceProvider)
          .updateGroupSettings(
            g.id,
            monitoringEnabled: monitoring,
            pulseHourlyEnabled: monitoring == false && g.pulseHourlyAutomatic == null
                ? g.pulseHourlyChange(false)
                : pulse,
            ifUnmodifiedSince: g.updatedAt,
          );
      if (!mounted) return;
      setState(() {
        // A group list requested before this PATCH may still be in flight.
        _versionGroupsSilent++;
        _groupsLoading = false;
        _togglingGroupIds.remove(g.id);
        final cur = _groupsPage;
        if (cur != null) {
          final nextItems = cur.items
              .map((item) => item.id == updated.id ? updated : item)
              .toList();
          _groupsPage = WhatsappGroupsPage(
            items: nextItems,
            total: nextItems.length,
            monitoredCount:
                nextItems.where((x) => x.monitoringEnabled).length,
            totalIncidentsCreated: nextItems.fold(
              0,
              (acc, x) => acc + x.incidentsCreatedCount,
            ),
            totalSpamWarnings: nextItems.fold(
              0,
              (acc, x) => acc + x.spamWarningsCount,
            ),
            defaultRulesText: cur.defaultRulesText,
          );
        }
      });
      await _loadBotSummarySilent();
    } catch (e) {
      if (!mounted) return;
      setState(() => _togglingGroupIds.remove(g.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pulseAiMessage(_formatWaNetworkError(e, prefix: 'Не удалось обновить группу')),
          ),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Future<void> _openGroupSettingsSheet(WhatsappGroupChatItem g) async {
    if (_sessionGeneration != TenantService.sessionGeneration) return;
    final updated = await showModalBottomSheet<WhatsappGroupChatItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WhatsappGroupSettingsSheet(
        group: g,
        locations: _locations,
        defaultRulesText: _groupsPage?.defaultRulesText ?? '',
      ),
    );
    if (updated != null && mounted) {
      await _loadGroupsSilent();
      await _loadBotSummarySilent();
    }
  }

  Future<void> _openGroupActivitySheet(
    WhatsappGroupChatItem g, {
    required bool canCreate,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WhatsappGroupActivitySheet(
        group: g,
        canSend: canCreate,
      ),
    );
    if (mounted) {
      await _loadGroupsSilent();
    }
  }

  Widget _buildGroupsCard({required bool canCreate}) {
    final cs = Theme.of(context).colorScheme;
    final successClr = _waSuccessColor(context);
    final infoClr = _waInfoColor(context);
    final page = _groupsPage;
    final allItems = page?.items ?? const <WhatsappGroupChatItem>[];
    final hasPulse = allItems.any((g) => g.pulseHourlyEnabled != null);
    final defaultHint = allItems.any((g) => g.pulseHourlyAutomatic != null)
        ? 'При мониторинге автоответы включены по умолчанию, если бот работает и доступен Pulse AI. '
        : '';
    final canTogglePulse = canCreate && hasPulse && !ref.watch(isOfflineProvider);
    final pulseCount = allItems.where((g) => g.monitoringEnabled && g.pulseHourlyEnabled == true).length;
    final qLower = _groupsSearchQuery.trim().toLowerCase();
    final items = qLower.isEmpty
        ? allItems
        : AddressSearchQuery(qLower).ranked(
            allItems,
            (g) => g.savedLocationName ?? '',
            extra: (g) => [g.subject],
          );
    final monitoredCnt = page?.monitoredCount ?? _botSummary.monitoredGroupsCount;
    final incCnt =
        page?.totalIncidentsCreated ?? _botSummary.groupIncidentsCount;
    final spamCnt =
        page?.totalSpamWarnings ?? _botSummary.groupSpamWarningsCount;

    return IosGlassCard(
      key: const Key('wa_groups_card'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('wa_groups_toggle_header'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _groupsExpanded = !_groupsExpanded),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: (monitoredCnt > 0 ? successClr : infoClr)
                        .withAlpha(26),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    Icons.groups_rounded,
                    color: monitoredCnt > 0 ? successClr : infoClr,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              hasPulse ? 'Pulse AI в группах' : 'Групповые чаты WhatsApp (24/7)',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (allItems.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '(${allItems.length})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface.withAlpha(140),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _groupsExpanded
                            ? hasPulse
                                ? '$defaultHint'
                                    'На @упоминание или прямой вопрос бот отвечает сразу. Для остальных вопросов Pulse AI готовит общий ответ раз в час. Настройте каждую группу отдельно.'
                                : 'Бот читает выбранные группы 24/7, уточняет жалобы ЖКХ, создаёт инциденты с датой и выдержками и напоминает правила при спаме.'
                            : hasPulse
                                ? 'Выбрано для $pulseCount из ${allItems.length}. Откройте настройки и последние решения бота.'
                                : 'Нажмите, чтобы развернуть список групп и настройки мониторинга 24/7',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurface.withAlpha(155),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('wa_groups_expand_btn'),
                  tooltip: _groupsExpanded ? 'Свернуть' : 'Развернуть',
                  onPressed: () =>
                      setState(() => _groupsExpanded = !_groupsExpanded),
                  icon: Icon(
                    _groupsExpanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildCampaignStatPill(
                label: 'На мониторинге: $monitoredCnt',
                color: monitoredCnt > 0
                    ? successClr
                    : cs.onSurface.withAlpha(155),
                bold: monitoredCnt > 0,
              ),
              _buildCampaignStatPill(
                label: 'Инцидентов: $incCnt',
                color: incCnt > 0
                    ? AppTheme.orange(context)
                    : cs.onSurface.withAlpha(155),
                bold: incCnt > 0,
              ),
              _buildCampaignStatPill(
                label: 'Антиспам: $spamCnt',
                color: spamCnt > 0
                    ? infoClr
                    : cs.onSurface.withAlpha(155),
              ),
              if (canCreate)
                OutlinedButton.icon(
                  key: const Key('wa_groups_sync_btn'),
                  onPressed: _groupsSyncing ? null : _syncGroupsFromWhatsapp,
                  icon: _groupsSyncing
                      ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 15),
                  label: Text(
                    _groupsSyncing ? 'Поиск групп...' : 'Найти группы в WA',
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
            ],
          ),
          if (_groupsExpanded) ...[
            const SizedBox(height: 10),
            if (allItems.length > 4) ...[
              TextField(
                key: const Key('wa_groups_search_input'),
                controller: _groupsSearchCtrl,
                onChanged: (v) => setState(() => _groupsSearchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Поиск группы по названию или дому (${allItems.length})...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _groupsSearchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 17),
                          onPressed: () {
                            _groupsSearchCtrl.clear();
                            setState(() => _groupsSearchQuery = '');
                          },
                        )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: cs.surfaceContainerHighest.withAlpha(110),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (_groupsLoading && allItems.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (allItems.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withAlpha(75),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Группы ещё не загружены. Нажмите «Найти группы в WA», чтобы определить все групповые чаты подключённого WhatsApp и включить мониторинг 24/7.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: cs.onSurface.withAlpha(155),
                  ),
                ),
              )
            else if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'По запросу «$_groupsSearchQuery» группы не найдены.',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withAlpha(150),
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (final g in items)
                    Container(
                      key: Key('wa_group_row_${g.id}'),
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withAlpha(70),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: g.monitoringEnabled
                              ? _kWaGreen.withAlpha(110)
                              : cs.outline.withAlpha(35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      g.subject,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        'Участников: ${g.participantsCount}',
                                        if (g.savedLocationName != null)
                                          'Дом: ${g.savedLocationName}',
                                        g.monitoringEnabled ? 'Мониторинг 24/7' : 'Мониторинг выключен',
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: cs.onSurface.withAlpha(150),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (canCreate)
                                Switch.adaptive(
                                  key: Key('wa_group_monitor_switch_${g.id}'),
                                  value: g.monitoringEnabled,
                                  activeTrackColor: _kWaGreen,
                                  onChanged: _togglingGroupIds.contains(g.id)
                                      ? null
                                      : (v) => _changeGroupSwitch(g, monitoring: v),
                                ),
                            ],
                          ),
                          if (g.pulseHourlyEnabled != null) ...[
                            const Divider(height: 8),
                            SwitchListTile.adaptive(
                              key: Key('wa_group_pulse_switch_${g.id}'),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              activeTrackColor: _kWaGreen,
                              title: const Text(
                                'Pulse AI в группах',
                                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              subtitle: !g.monitoringEnabled
                                  ? const Text('Сначала включите мониторинг 24/7')
                                  : null,
                              value: g.monitoringEnabled && g.pulseHourlyEnabled == true,
                              onChanged: canTogglePulse && g.monitoringEnabled &&
                                      !_togglingGroupIds.contains(g.id)
                                  ? (v) => _changeGroupSwitch(g, pulse: v)
                                  : null,
                            ),
                          ],
                          WhatsappGroupPulseStatus(group: g),
                          if (g.monitoringEnabled && g.pulseHourlyWaiting && canCreate)
                            TextButton(
                              onPressed: canTogglePulse && !_togglingGroupIds.contains(g.id)
                                  ? () => _changeGroupSwitch(g, pulse: false)
                                  : null,
                              child: const Text('Отключить автозапуск Pulse AI'),
                            ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (g.announceOnly)
                                _buildCampaignStatPill(
                                  label: 'Только админы',
                                  color: AppTheme.orange(context),
                                  bold: true,
                                ),
                              if (g.activeSessionsCount > 0)
                                _buildCampaignStatPill(
                                  label: 'Уточнений: ${g.activeSessionsCount}',
                                  color: AppTheme.orange(context),
                                  bold: true,
                                ),
                              _buildCampaignStatPill(
                                label: 'Сообщ.: ${g.messagesCount}',
                                color: cs.onSurface.withAlpha(155),
                              ),
                              _buildCampaignStatPill(
                                label: 'Инцидентов: ${g.incidentsCreatedCount}',
                                color: g.incidentsCreatedCount > 0
                                    ? AppTheme.orange(context)
                                    : cs.onSurface.withAlpha(155),
                              ),
                              _buildCampaignStatPill(
                                label: 'Правила/спам: ${g.spamWarningsCount}',
                                color: g.spamWarningsCount > 0
                                    ? infoClr
                                    : cs.onSurface.withAlpha(155),
                              ),
                              if (canCreate)
                                TextButton.icon(
                                  key: Key('wa_group_settings_btn_${g.id}'),
                                  onPressed: () => _openGroupSettingsSheet(g),
                                  icon: const Icon(Icons.tune_rounded, size: 15),
                                  label: const Text(
                                    'Настройки',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                  ),
                                ),
                              TextButton.icon(
                                key: Key('wa_group_log_btn_${g.id}'),
                                onPressed: () => _openGroupActivitySheet(
                                  g,
                                  canCreate: canCreate,
                                ),
                                icon: const Icon(
                                  Icons.receipt_long_rounded,
                                  size: 15,
                                ),
                                label: const Text(
                                  'Журнал 24/7',
                                  style: TextStyle(fontSize: 12),
                                ),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (g.pulseRecentDecisions case final decisions?)
                            WhatsappGroupDecisions(decisions: decisions),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  // ── Вкладка «Диалоги и встроенный бот» ───────────────────────────────────

  Widget _buildDialogsTab({required bool canCreate}) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final successClr = _waSuccessColor(context);
    final infoClr = _waInfoColor(context);
    final warnClr = isDark ? AppTheme.orange(context) : const Color(0xFFB45309);
    final screenW = MediaQuery.sizeOf(context).width;
    final textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    final dialogsSearchHint = screenW < 460 || textScale > 1.15
        ? 'ФИО, Л/С, адрес, тел.'
        : 'Поиск по ФИО, Л/С, адресу, телефону или тексту...';
    final page = _dialogsPage;
    // Страхуем порядок как в оригинальном WhatsApp (свежие сообщения всегда сверху)
    // и клиентскую фильтрацию жильцов при включённом тумблере.
    final rawItems = page?.items ?? const <WhatsappDialogItem>[];
    final items = (_onlyResidents
            ? rawItems.where((d) => d.accountId != null).toList()
            : List<WhatsappDialogItem>.from(rawItems))
      ..sort((a, b) {
        final ta = DateTime.tryParse(a.lastMessageAt ?? a.createdAt ?? '')
                ?.microsecondsSinceEpoch ??
            0;
        final tb = DateTime.tryParse(b.lastMessageAt ?? b.createdAt ?? '')
                ?.microsecondsSinceEpoch ??
            0;
        if (tb != ta) return tb.compareTo(ta);
        return b.id.compareTo(a.id);
      });
    final sum = _dialogCounts;
    final bot = _botSummary;
    final canToggleDm = canCreate && _canReadRecipients && bot.pulseDmEnabled != null &&
        !_togglingBot && !_togglingPulseDm && !ref.watch(isOfflineProvider);
    final dmHint = bot.pulseDmAutomatic == false && bot.pulseDmEnabled == false
        ? 'Выключено вручную. Автоматически не включится.'
        : 'Автоответы включены по умолчанию, если бот работает и доступен Pulse AI.';
    final dmReason = bot.pulseDmStatusText ?? '';
    final dmStatus = switch (bot) {
      WhatsappBotSummary(pulseDmWaiting: true, botEnabled: false) => 'Авто · бот на паузе',
      WhatsappBotSummary(pulseDmWaiting: true) =>
        dmReason.isEmpty ? 'Авто · ожидает запуска' : 'Авто · $dmReason',
      _ when dmReason.isNotEmpty => dmReason,
      WhatsappBotSummary(pulseDmEnabled: true, botEnabled: false) =>
        'Бот на паузе. Автоответы не отправляются.',
      _ => bot.pulseDmEnabled == true ? 'Включено для всей организации' : 'Выключено',
    };

    return RefreshIndicator(
      onRefresh: () => _loadDialogs(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
        children: [
          // ── Панель управления встроенным ботом (0 RAM) ──
          IosGlassCard(
            key: const Key('wa_bot_toggle_card'),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: (bot.botEnabled ? successClr : Colors.grey)
                            .withAlpha(28),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.smart_toy_rounded,
                        color: bot.botEnabled ? successClr : Colors.grey,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bot.botEnabled
                                ? 'Умный бот WhatsApp включён'
                                : 'Умный бот WhatsApp на паузе',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Ручной ответ не отключает бота. Чтобы остановить автоответы в чате, нажмите «Пауза бота». Жилец может написать «СТОП».',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurface.withAlpha(155),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (canCreate)
                      Switch.adaptive(
                        key: const Key('wa_bot_enabled_switch'),
                        value: bot.botEnabled,
                        activeTrackColor: _kWaGreen,
                        onChanged: _togglingBot || _togglingPulseDm ? null : _toggleBotEnabled,
                      ),
                  ],
                ),
                if (bot.pulseDmEnabled != null && _canReadRecipients) ...[
                  const Divider(height: 16),
                  SwitchListTile.adaptive(
                    key: const Key('wa_pulse_dm_switch'),
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: _kWaGreen,
                    title: const Text(
                      'Pulse AI в личных чатах',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                    subtitle: Text(dmStatus, style: const TextStyle(fontSize: 11.5)),
                    value: bot.pulseDmEnabled!,
                    onChanged: canToggleDm ? _togglePulseDm : null,
                  ),
                  if (bot.pulseDmWaiting && canCreate)
                    TextButton(
                      onPressed: canToggleDm ? () => _togglePulseDm(false) : null,
                      child: const Text('Отключить автозапуск Pulse AI'),
                    ),
                  Text(
                    '$dmHint Для ответов на свободные вопросы Pulse AI использует внешний сервис. '
                    'Ручные черновики работают отдельно.',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                  ),
                ],
                WhatsappDirectorSettings(sessionGeneration: _sessionGeneration),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildCampaignStatPill(
                      label: 'Нужен оператор: ${sum.needsOperatorCount}',
                      color: sum.needsOperatorCount > 0
                          ? AppTheme.red(context)
                          : cs.onSurface.withAlpha(160),
                      bold: sum.needsOperatorCount > 0,
                    ),
                    _buildCampaignStatPill(
                      label: 'Номера собств.: ${sum.ownerPhonesPendingCount}',
                      color: sum.ownerPhonesPendingCount > 0
                          ? warnClr
                          : cs.onSurface.withAlpha(160),
                      bold: sum.ownerPhonesPendingCount > 0,
                    ),
                    _buildCampaignStatPill(
                      label: 'Ведёт бот: ${sum.botActiveCount}',
                      color: successClr,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // ── Групповые чаты WhatsApp (мониторинг 24/7, авто-инциденты ЖКХ и антиспам) ──
          _buildGroupsCard(canCreate: canCreate && _canReadRecipients),
          const SizedBox(height: 10),

          // ── Поиск и фильтры диалогов ──
          IosGlassCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _dialogsSearchCtrl,
                  onChanged: (_) {
                    setState(() {});
                    ++_versionDialogs;
                    _dialogsSearchDebounce?.cancel();
                    _dialogsSearchDebounce = Timer(
                      const Duration(milliseconds: 300),
                      () => _loadDialogs(),
                    );
                  },
                  decoration: InputDecoration(
                    hintText: dialogsSearchHint,
                    hintMaxLines: 2,
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                    suffixIcon: _dialogsSearchCtrl.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Очистить поиск',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _dialogsSearchDebounce?.cancel();
                              _dialogsSearchCtrl.clear();
                              setState(() {});
                              _loadDialogs();
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: cs.surfaceContainerHighest
                        .withAlpha(isDark ? 95 : 130),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest
                        .withAlpha(isDark ? 70 : 100),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _onlyResidents
                            ? Icons.home_rounded
                            : Icons.people_outline_rounded,
                        size: 18,
                        color: _onlyResidents
                            ? _kWaDarkGreen
                            : cs.onSurface.withAlpha(155),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Скрыть всех, кроме жильцов дома',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _onlyResidents && sum.nonResidentsCount > 0
                                  ? 'Показаны только привязанные к Л/С · скрыто посторонних: ${sum.nonResidentsCount}'
                                  : 'Показываются только чаты привязанных к Л/С жильцов',
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurface.withAlpha(150),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        key: const Key('wa_dialogs_residents_only_switch'),
                        value: _onlyResidents,
                        activeTrackColor: _kWaGreen,
                        onChanged: (v) {
                          setState(() => _onlyResidents = v);
                          _loadDialogs();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (code, lbl, cnt, clr) in [
                      ('active', 'Активные', sum.activeDialogsCount, _kWaDarkGreen),
                      ('unread', 'Непрочитанные', sum.totalUnreadCount, successClr),
                      ('needs_operator', 'Нужен оператор', sum.needsOperatorCount, AppTheme.red(context)),
                      (
                        'owner_phone',
                        'Номера собств.',
                        sum.ownerPhonesPendingCount,
                        warnClr,
                      ),
                      ('bot_active', 'Ведёт бот', sum.botActiveCount, successClr),
                      ('closed', 'Закрытые', sum.closedDialogsCount, infoClr),
                      ('all', 'Все', sum.totalDialogs, cs.onSurface),
                    ])
                      ChoiceChip(
                        key: Key('wa_dialog_filter_$code'),
                        label: Text(
                          cnt > 0 ? '$lbl · $cnt' : lbl,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _dialogsFilter == code
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _dialogsFilter == code
                                ? clr
                                : cs.onSurface.withAlpha(190),
                          ),
                        ),
                        selected: _dialogsFilter == code,
                        selectedColor: clr.withAlpha(28),
                        side: BorderSide(
                          color: _dialogsFilter == code
                              ? clr.withAlpha(115)
                              : cs.onSurface.withAlpha(30),
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() => _dialogsFilter = code);
                          _loadDialogs();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          if (_dialogsLoading && page == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_dialogsError != null && page == null)
            IosEmptyState(
              icon: Icons.error_outline_rounded,
              iconColor: AppTheme.red(context),
              title: 'Ошибка загрузки диалогов',
              subtitle: _dialogsError!,
              action: FilledButton.icon(
                onPressed: _loadDialogs,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Повторить'),
              ),
            )
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: IosEmptyState(
                icon: Icons.forum_outlined,
                iconColor: _kWaDarkGreen,
                title: switch (_dialogsFilter) {
                  'unread' => 'Нет непрочитанных сообщений',
                  'closed' => 'Закрытых диалогов пока нет',
                  _ => 'Диалогов пока нет',
                },
                subtitle: switch (_dialogsFilter) {
                  'unread' => _dialogsSearchCtrl.text.trim().isEmpty
                      ? null
                      : 'Попробуйте изменить запрос.',
                  'active' when sum.closedDialogsCount > 0 =>
                    'Новые ответы из закрытых диалогов появятся здесь автоматически.',
                  _ when _onlyResidents && sum.nonResidentsCount > 0 =>
                    'Среди жильцов дома диалогов в этом разделе нет (скрыто посторонних контактов: ${sum.nonResidentsCount}).',
                  _ => 'Здесь появятся переписки бота с жильцами, присланные номера собственников и обращения к оператору.',
                },
              ),
            )
          else
            ...items.map(
              (d) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildDialogCard(d, canCreate: canCreate),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDialogCard(
    WhatsappDialogItem d, {
    required bool canCreate,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final successClr = _waSuccessColor(context);
    final infoClr = _waInfoColor(context);
    final warnClr = isDark ? AppTheme.orange(context) : const Color(0xFFB45309);
    final screenW = MediaQuery.sizeOf(context).width;
    final textScale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    final stackOwnerAction = screenW < 460 || textScale > 1.15;
    final hasUnread = d.unreadCount > 0;
    final wrapHeaderBadge = screenW < 420 && (textScale > 1.15 || hasUnread);

    final (statusLbl, statusClr) = () {
      if (d.state == 'closed') {
        return ('Закрыт', Colors.grey);
      }
      if (d.state == 'owner_phone_received') {
        return (
          d.ownerPhoneApplied ? 'Номер внесён' : 'Прислал номер собств.',
          d.ownerPhoneApplied ? successClr : warnClr,
        );
      }
      if (d.needsOperator) {
        return ('Нужен оператор', AppTheme.red(context));
      }
      if (d.botPaused) {
        return ('На паузе', Colors.grey);
      }
      return switch (d.state) {
        'collecting_dossier' => ('Собирает досье', AppTheme.accent(context)),
        'awaiting_no_clarification' => ('Уточняет статус', warnClr),
        'awaiting_owner_phone' => ('Ждёт номер собств.', warnClr),
        'awaiting_owner_confirm' => ('Ждёт ответ', infoClr),
        _ => ('Ведёт бот', successClr),
      };
    }();

    final whenStr = _formatShortDateTime(d.lastMessageAt ?? d.createdAt);

    return Material(
      key: Key('wa_dialog_${d.id}'),
      color: isDark ? cs.surfaceContainerHighest.withAlpha(88) : cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: d.hasPendingOwnerPhone
              ? AppTheme.orange(context).withAlpha(130)
              : (d.needsOperator && d.state != 'closed'
                  ? AppTheme.red(context).withAlpha(115)
                  : cs.onSurface.withAlpha(isDark ? 24 : 20)),
          width: (d.hasPendingOwnerPhone || d.needsOperator) ? 1.05 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDialogChat(d, canCreate: canCreate),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3.5, color: statusClr),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Builder(
                        builder: (context) {
                          final statusBadge = Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusClr.withAlpha(isDark ? 32 : 22),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: statusClr.withAlpha(isDark ? 95 : 85),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              statusLbl,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: statusClr,
                              ),
                            ),
                          );
                          final nameAndUnread = Row(
                            children: [
                              Expanded(
                                child: Text(
                                  d.contactName?.isNotEmpty == true
                                      ? d.contactName!
                                      : (d.phoneDisplay ?? d.phone),
                                  maxLines: wrapHeaderBadge ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (!wrapHeaderBadge) ...[
                                const SizedBox(width: 6),
                                statusBadge,
                              ],
                              if (hasUnread) ...[
                                const SizedBox(width: 8),
                                Container(
                                  key: Key('wa_dialog_unread_${d.id}'),
                                  constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: const ShapeDecoration(
                                    color: _kWaGreen,
                                    shape: StadiumBorder(),
                                  ),
                                  child: Center(
                                    widthFactor: 1,
                                    child: Text(
                                      '${d.unreadCount}',
                                      semanticsLabel: 'Непрочитанных сообщений ${d.unreadCount}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF062C1E),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          );
                          if (!wrapHeaderBadge) return nameAndUnread;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              nameAndUnread,
                              const SizedBox(height: 4),
                              statusBadge,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (d.accountId == null) 'Не жилец',
                          if (d.accountNumber != null &&
                              d.accountNumber!.isNotEmpty)
                            'Л/С ${d.accountNumber}',
                          if (d.address != null && d.address!.isNotEmpty)
                            d.address!,
                          d.phoneDisplay ?? d.phone,
                          if (whenStr.isNotEmpty) whenStr,
                        ].join(' · '),
                        maxLines: textScale > 1.15 ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.3,
                          color: cs.onSurface.withAlpha(isDark ? 195 : 175),
                        ),
                      ),
                      if (d.operatorReason != null &&
                          d.operatorReason!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          d.operatorReason!,
                          maxLines: textScale > 1.15 ? 3 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: d.hasPendingOwnerPhone
                                ? warnClr
                                : AppTheme.red(context),
                          ),
                        ),
                      ],
                      if (d.lastMessageText != null &&
                          d.lastMessageText!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${d.lastMessageDirection == 'in' ? (d.accountId == null ? 'Контакт: ' : 'Жилец: ') : 'Вы: '}${d.lastMessageText}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: hasUnread ? cs.onSurface : cs.onSurface.withAlpha(205),
                            fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
                            height: 1.3,
                          ),
                        ),
                      ],
                      if (d.hasPendingOwnerPhone && canCreate) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.orange(context).withAlpha(22),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: AppTheme.orange(context).withAlpha(90),
                              width: 0.8,
                            ),
                          ),
                          child: Builder(
                            builder: (context) {
                              final phoneRow = Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Icon(
                                      Icons.contact_phone_rounded,
                                      size: 17,
                                      color: warnClr,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Собственник: ${d.extractedOwnerPhoneDisplay ?? d.extractedOwnerPhone}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.3,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                              final applyBtn = d.accountId != null
                                  ? FilledButton(
                                      key: Key('wa_quick_apply_owner_${d.id}'),
                                      onPressed: () =>
                                          _quickApplyOwnerPhone(d),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _kWaDarkGreen,
                                        foregroundColor: Colors.white,
                                        minimumSize: const Size(0, 44),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                      ),
                                      child: const Text(
                                        'Подставить в Л/С',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    )
                                  : null;
                              if (stackOwnerAction) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    phoneRow,
                                    if (applyBtn != null) ...[
                                      const SizedBox(height: 8),
                                      applyBtn,
                                    ],
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: phoneRow),
                                  if (applyBtn != null) ...[
                                    const SizedBox(width: 10),
                                    applyBtn,
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Вкладка «Помесячный отчёт рассылок» ──────────────────────────────────

  Widget _buildMonthlyReportTab({required bool canCreate}) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final successClr = _waSuccessColor(context);
    final infoClr = _waInfoColor(context);
    final rep = _monthlyReport;
    final summary = rep?.summary;
    final filteredLocations = _monthlyBoilerHouseId == null
        ? _locations
        : _locations
            .where(
              (l) =>
                  (l['boiler_house_id'] as num?)?.toInt() ==
                  _monthlyBoilerHouseId,
            )
            .toList();

    final monthPrep = rep != null
        ? _formatMonthPrepositional(rep.monthLabel)
        : _selectedMonth;

    final activeFilterName = switch (_monthlyDeliveryFilter) {
      'sent' => 'Отправлено',
      'not_sent' => 'Не отправляли',
      'skipped_or_failed' => 'Пропущено / Ошибки',
      'in_progress' => 'В процессе',
      'unsubscribed' => 'Отписаны',
      _ => null,
    };

    final secondaryText = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final warningAccent = isDark
        ? AppTheme.orange(context)
        : const Color(0xFFB25900);
    final unselectedSegColor = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF3E4554);
    final sendMissingBg = const Color(0xFF0F766E);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () => _loadMonthlyReport(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
        children: [
          // ── Компактная сбалансированная шапка месяца ──
          IosGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Material(
                      color: cs.onSurface.withAlpha(isDark ? 18 : 12),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        key: const Key('wa_month_prev_btn'),
                        onPressed: () => _shiftSelectedMonth(-1),
                        icon: const Icon(Icons.chevron_left_rounded, size: 22),
                        tooltip: 'Предыдущий месяц',
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            rep?.monthLabel.isNotEmpty == true
                                ? rep!.monthLabel
                                : _selectedMonth,
                            key: const Key('wa_monthly_title'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (summary != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Кампаний: ${summary.campaignsCount} · Отправлено сообщений: ${summary.sentMessagesCount}',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                height: 1.3,
                                color: secondaryText,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: cs.onSurface.withAlpha(isDark ? 18 : 12),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        key: const Key('wa_month_next_btn'),
                        onPressed: () => _shiftSelectedMonth(1),
                        icon: const Icon(Icons.chevron_right_rounded, size: 22),
                        tooltip: 'Следующий месяц',
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, box) {
                    final hasMonthChips =
                        rep != null && rep.availableMonths.length > 1;
                    final dryRunChip = FilterChip(
                      label: const Text(
                        'Тесты Dry-run',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      selected: _monthlyIncludeDryRun,
                      selectedColor: warningAccent.withAlpha(30),
                      showCheckmark: false,
                      avatar: Icon(
                        Icons.science_outlined,
                        size: 14,
                        color: _monthlyIncludeDryRun
                            ? warningAccent
                            : secondaryText,
                      ),
                      visualDensity: VisualDensity.compact,
                      onSelected: (v) {
                        setState(() => _monthlyIncludeDryRun = v);
                        _loadMonthlyReport();
                      },
                    );
                    if (!hasMonthChips && box.maxWidth < 360) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Нажмите на карточку показателя ниже, чтобы отфильтровать список',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              height: 1.3,
                              color: secondaryText,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: dryRunChip,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        if (hasMonthChips)
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final m in rep.availableMonths)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(
                                          m,
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        selected: m == _selectedMonth,
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) {
                                          setState(() => _selectedMonth = m);
                                          _loadMonthlyReport();
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          )
                        else
                          Expanded(
                            child: Text(
                              'Нажмите на карточку показателя ниже, чтобы отфильтровать список',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                height: 1.3,
                                color: secondaryText,
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        dryRunChip,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          if (_monthlyLoading && rep == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_monthlyError != null && rep == null)
            IosEmptyState(
              icon: Icons.error_outline_rounded,
              iconColor: AppTheme.red(context),
              title: 'Ошибка загрузки отчёта',
              subtitle: _monthlyError!,
              action: FilledButton.icon(
                onPressed: _loadMonthlyReport,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Повторить'),
              ),
            )
          else if (rep != null) ...[
            // ── Полноширинная адаптивная сетка KPI (единый фильтр по статусу) ──
            LayoutBuilder(
              builder: (context, constraints) {
                void selectMonthlyFilter(String status) {
                  setState(() {
                    _monthlyDeliveryFilter = status;
                    _monthlySubTab = 'accounts';
                  });
                  _loadMonthlyReport();
                }

                final tiles = <Widget>[
                  _monthlyKpiTile(
                    icon: Icons.phone_rounded,
                    label: 'С телефоном',
                    value: '${summary!.totalWithPhone}',
                    color: cs.onSurface,
                    selected: _monthlyDeliveryFilter == 'all',
                    onTap: () => selectMonthlyFilter('all'),
                  ),
                  _monthlyKpiTile(
                    key: const Key('wa_kpi_sent'),
                    icon: Icons.check_circle_rounded,
                    label: 'Отправлено',
                    value: '${summary.sentAccountsCount}',
                    color: successClr,
                    selected: _monthlyDeliveryFilter == 'sent',
                    onTap: () => selectMonthlyFilter('sent'),
                  ),
                  _monthlyKpiTile(
                    key: const Key('wa_kpi_not_sent'),
                    icon: Icons.mark_chat_unread_rounded,
                    label: 'Не отправляли',
                    value: '${summary.notSentCount}',
                    color: warningAccent,
                    selected: _monthlyDeliveryFilter == 'not_sent',
                    onTap: () => selectMonthlyFilter('not_sent'),
                  ),
                  _monthlyKpiTile(
                    key: const Key('wa_kpi_skipped_failed'),
                    icon: Icons.error_outline_rounded,
                    label: 'Пропущено / Ошибки',
                    value: '${summary.skippedCount + summary.failedCount}',
                    color: isDark
                        ? AppTheme.red(context)
                        : const Color(0xFFC62828),
                    selected: _monthlyDeliveryFilter == 'skipped_or_failed',
                    onTap: () => selectMonthlyFilter('skipped_or_failed'),
                  ),
                  if (summary.inProgressCount > 0)
                    _monthlyKpiTile(
                      icon: Icons.schedule_rounded,
                      label: 'В процессе',
                      value: '${summary.inProgressCount}',
                      color: infoClr,
                      selected: _monthlyDeliveryFilter == 'in_progress',
                      onTap: () => selectMonthlyFilter('in_progress'),
                    ),
                  if (summary.unsubscribedCount > 0)
                    _monthlyKpiTile(
                      icon: Icons.block_rounded,
                      label: 'Отписались',
                      value: '${summary.unsubscribedCount}',
                      color: secondaryText,
                      selected: _monthlyDeliveryFilter == 'unsubscribed',
                      onTap: () => selectMonthlyFilter('unsubscribed'),
                    ),
                ];

                if (constraints.maxWidth >= 560) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < tiles.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(child: tiles[i]),
                        ],
                      ],
                    ),
                  );
                }
                final cols = constraints.maxWidth >= 360 ? 3 : 2;
                final rows = <Widget>[];
                for (var start = 0; start < tiles.length; start += cols) {
                  if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
                  rows.add(
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var col = 0; col < cols; col++) ...[
                            if (col > 0) const SizedBox(width: 8),
                            Expanded(
                              child: start + col < tiles.length
                                  ? tiles[start + col]
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: rows,
                );
              },
            ),

            // ── Баннер доотправки тем, кому не отправляли в этом месяце ──
            if (!_restricted && canCreate && rep.notSentAccountIds.isNotEmpty) ...[
              const SizedBox(height: 10),
              IosGlassCard(
                tintColor: warningAccent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                    final stackBanner = box.maxWidth < textScale * 440;
                    final iconBox = Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: warningAccent.withAlpha(isDark ? 36 : 26),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.mark_chat_unread_rounded,
                        color: warningAccent,
                        size: 19,
                      ),
                    );
                    final textBlock = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Не получали в $monthPrep: ${rep.notSentAccountIds.length} абон.',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Можно запустить безопасную рассылку только по этим абонентам',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            height: 1.32,
                            color: secondaryText,
                          ),
                        ),
                      ],
                    );
                    final actionBtn = FilledButton.icon(
                      key: const Key('wa_monthly_send_missing_btn'),
                      onPressed: () =>
                          _openComposerForMonthlyMissing(rep.notSentAccountIds),
                      icon: const Icon(Icons.shield_rounded, size: 16),
                      label: const Text('Отправить им'),
                      style: FilledButton.styleFrom(
                        backgroundColor: sendMissingBg,
                        foregroundColor: Colors.white,
                        minimumSize: Size(0, stackBanner ? 42 : 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                    if (stackBanner) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              iconBox,
                              const SizedBox(width: 10),
                              Expanded(child: textBlock),
                            ],
                          ),
                          const SizedBox(height: 10),
                          actionBtn,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        iconBox,
                        const SizedBox(width: 12),
                        Expanded(child: textBlock),
                        const SizedBox(width: 10),
                        actionBtn,
                      ],
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),

            // ── Переключатель: По абонентам / Кампании месяца ──
            IosSegmentedControl<String>(
              segments: {
                'accounts': 'По абонентам (${rep.total})',
                'campaigns': 'Кампании месяца (${rep.campaigns.length})',
              },
              selected: _monthlySubTab,
              unselectedTextColor: unselectedSegColor,
              onChanged: (v) => setState(() => _monthlySubTab = v),
            ),
            const SizedBox(height: 10),

            if (_monthlySubTab == 'accounts') ...[
              // Поиск + Котельная + Дом (без дублирования чипов KPI!)
              IosGlassCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, c) {
                        final searchBar = IosSearchBar(
                          controller: _monthlySearchCtrl,
                          hintText:
                              'Поиск абонента по ФИО, Л/С, адресу, телефону...',
                          height: 38,
                          onChanged: (_) => _scheduleReloadMonthlyReport(),
                          onClear: () => _loadMonthlyReport(),
                        );
                        final bhDropdown = _boilerHouses.isNotEmpty
                            ? _scopeDropdown<int?>(
                                label: 'Котельная',
                                icon: Icons.local_fire_department_outlined,
                                value: _monthlyBoilerHouseId,
                                items: [
                                  const DropdownMenuItem<int?>(
                                    value: null,
                                    child: Text('Все котельные'),
                                  ),
                                  ..._boilerHouses.map(
                                    (b) => DropdownMenuItem<int?>(
                                      value: (b['id'] as num?)?.toInt(),
                                      child: Text(
                                        _formatBoilerHouseLabel(b).isNotEmpty
                                            ? _formatBoilerHouseLabel(b)
                                            : 'Котельная',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) {
                                  setState(() {
                                    _monthlyBoilerHouseId = v;
                                    _monthlyLocationId = null;
                                  });
                                  _loadMonthlyReport();
                                },
                              )
                            : null;
                        final locDropdown = _locations.length >= houseMenuLimit
                            ? _houseFilter(monthly: true)
                            : filteredLocations.isNotEmpty
                            ? _scopeDropdown<int?>(
                                label: 'Дом',
                                icon: Icons.apartment_rounded,
                                value: _monthlyLocationId,
                                items: [
                                  const DropdownMenuItem<int?>(
                                    value: null,
                                    child: Text('Все дома'),
                                  ),
                                  ...filteredLocations.map(
                                    (l) => DropdownMenuItem<int?>(
                                      value: (l['id'] as num?)?.toInt(),
                                      child: Text(
                                        (l['name'] ?? 'Дом').toString(),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) {
                                  setState(() => _monthlyLocationId = v);
                                  _loadMonthlyReport();
                                },
                              )
                            : null;

                        if (c.maxWidth >= 680) {
                          return Row(
                            children: [
                              Expanded(child: searchBar),
                              if (bhDropdown != null) ...[
                                const SizedBox(width: 8),
                                bhDropdown,
                              ],
                              if (locDropdown != null) ...[
                                const SizedBox(width: 8),
                                locDropdown,
                              ],
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            searchBar,
                            if (bhDropdown != null || locDropdown != null) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ?bhDropdown,
                                  ?locDropdown,
                                ],
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    if (activeFilterName != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          InputChip(
                            label: Text(
                              'Фильтр: $activeFilterName',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: infoClr,
                              ),
                            ),
                            backgroundColor: infoClr.withAlpha(24),
                            deleteIconColor: infoClr,
                            visualDensity: VisualDensity.compact,
                            onDeleted: () {
                              setState(() => _monthlyDeliveryFilter = 'all');
                              _loadMonthlyReport();
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),

              if (_monthlyLoading)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (rep.items.isEmpty)
                const IosEmptyState(
                  icon: Icons.inbox_outlined,
                  iconColor: Colors.grey,
                  title: 'Нет записей по фильтру',
                  subtitle: 'Попробуйте выбрать другой показатель сверху или месяц.',
                )
              else
                ...rep.items.map(_buildMonthlyAccountCard),
            ] else ...[
              if (rep.campaigns.isEmpty)
                IosEmptyState(
                  icon: Icons.event_busy_rounded,
                  iconColor: Colors.grey,
                  title: 'В $monthPrep кампаний не было',
                  subtitle:
                      'Выберите другой месяц или запустите рассылку из вкладки «Получатели».',
                )
              else
                ...rep.campaigns.map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildCampaignCard(c, canCreate: canCreate),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _monthlyKpiTile({
    Key? key,
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final unselectedLabelColor = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    return Material(
      key: key,
      color: selected
          ? color.withAlpha(isDark ? 36 : 24)
          : cs.surfaceContainerHighest.withAlpha(isDark ? 85 : 120),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? color : cs.onSurface.withAlpha(isDark ? 28 : 22),
          width: selected ? 1.5 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: color,
                    ),
                  ),
                  const Spacer(),
                  Icon(icon, size: 16, color: color.withAlpha(210)),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 2,
                softWrap: true,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: selected ? cs.onSurface : unselectedLabelColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthlyAccountCard(WhatsappMonthlyAccountRow row) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final successClr = _waSuccessColor(context);
    final infoClr = _waInfoColor(context);
    final secondaryText = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final actionBlue = isDark ? infoClr : const Color(0xFF005FCC);
    final warningClr = isDark
        ? AppTheme.orange(context)
        : const Color(0xFFB25900);
    final dangerClr = isDark
        ? AppTheme.red(context)
        : const Color(0xFFC62828);
    final optedInClr = isDark ? _kWaGreen : const Color(0xFF146C2E);
    final dividerColor = isDark
        ? Colors.white.withAlpha(24)
        : Colors.black.withAlpha(20);
    final expanded = _expandedMonthlyAccounts.contains(row.accountId);
    final (statusLbl, statusClr) = switch (row.monthStatus) {
      'sent' => (
          row.sentCount > 1 ? 'Отправлено (${row.sentCount}×)' : 'Отправлено',
          successClr
        ),
      'in_progress' => (
          row.monthLatestStatus == 'greeting_sent'
              ? 'Ждёт ответ'
              : (row.monthLatestStatus == 'opted_in'
                  ? 'Подтвердил'
                  : (row.monthLatestStatus == 'wrong_address_reply'
                      ? 'Извинение (не собств.)'
                      : (row.monthLatestStatus == 'tenant_reply'
                          ? 'Запрос номера собств.'
                          : 'В очереди'))),
          infoClr
        ),
      'failed' => ('Ошибка', dangerClr),
      'skipped' => ('Пропущено', secondaryText),
      'unsubscribed' => ('Отписался', dangerClr),
      _ => ('Не отправляли', warningClr),
    };

    final whenStr = _formatShortDateTime(row.lastSentAt ?? row.lastEventAt);
    final lastSummary = [
      if (whenStr.isNotEmpty) whenStr,
      if (row.lastCampaignTitle != null && row.lastCampaignTitle!.isNotEmpty)
        '«${row.lastCampaignTitle}»',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        key: Key('wa_monthly_row_${row.accountId}'),
        color: isDark
            ? cs.surfaceContainerHighest.withAlpha(88)
            : cs.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: row.monthStatus == 'sent'
                ? successClr.withAlpha(85)
                : cs.onSurface.withAlpha(isDark ? 24 : 20),
            width: 0.85,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: row.deliveries.isNotEmpty
              ? () => setState(() {
                    if (expanded) {
                      _expandedMonthlyAccounts.remove(row.accountId);
                    } else {
                      _expandedMonthlyAccounts.add(row.accountId);
                    }
                  })
              : null,
          child: LayoutBuilder(
            builder: (context, box) {
              final compactCard = box.maxWidth < 460;
              final historyToggle = row.deliveries.isNotEmpty
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (row.deliveries.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Text(
                              'История (${row.deliveries.length})',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: actionBlue,
                              ),
                            ),
                          ),
                        Icon(
                          expanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                          color: secondaryText,
                        ),
                      ],
                    )
                  : null;

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(width: 3.5, color: statusClr.withAlpha(200)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    row.fio?.isNotEmpty == true
                                        ? row.fio!
                                        : 'Без ФИО',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      height: 1.25,
                                      color: cs.onSurface,
                                    ),
                                    maxLines: 3,
                                    softWrap: true,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IosStatusPill(
                                  label: statusLbl,
                                  color: statusClr,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                if (row.accountNumber != null &&
                                    row.accountNumber!.isNotEmpty)
                                  'Л/С ${row.accountNumber}',
                                if (row.address != null &&
                                    row.address!.isNotEmpty)
                                  row.address!,
                                if (row.phoneDisplay != null &&
                                    row.phoneDisplay!.isNotEmpty)
                                  row.phoneDisplay!,
                              ].join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                height: 1.3,
                                color: secondaryText,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            if (row.monthStatus == 'not_sent')
                              Text(
                                'В этом месяце рассылки этому абоненту не отправлялись',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: warningClr,
                                ),
                              )
                            else ...[
                              if (compactCard && historyToggle != null)
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 1.5,
                                          ),
                                          child: Icon(
                                            Icons.schedule_rounded,
                                            size: 13.5,
                                            color: statusClr,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            lastSummary,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  fontSize: 12,
                                                  height: 1.3,
                                                  fontWeight: FontWeight.w600,
                                                  color: cs.onSurface,
                                                ),
                                            maxLines: 2,
                                            softWrap: true,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: historyToggle,
                                    ),
                                  ],
                                )
                              else
                                Row(
                                  children: [
                                    Icon(
                                      Icons.schedule_rounded,
                                      size: 13.5,
                                      color: statusClr,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        lastSummary,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: cs.onSurface,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (historyToggle != null) ...[
                                      const SizedBox(width: 12),
                                      historyToggle,
                                    ],
                                  ],
                                ),
                              if (row.lastError != null &&
                                  row.lastError!.isNotEmpty &&
                                  row.monthStatus != 'sent') ...[
                                const SizedBox(height: 4),
                                Text(
                                  row.lastError!,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: dangerClr,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                            if (expanded && row.deliveries.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Divider(
                                  height: 1,
                                  thickness: 0.75,
                                  color: dividerColor,
                                ),
                              ),
                              for (var i = 0; i < row.deliveries.length; i++)
                                Builder(
                                  builder: (context) {
                                    final d = row.deliveries[i];
                                    final dWhen = _formatShortDateTime(
                                      d.sentAt ?? d.eventAt,
                                    );
                                    final (dLbl, dClr) = switch (d.status) {
                                      'sent' => ('Отправлено', successClr),
                                      'greeting_sent' => (
                                        'Приветствие',
                                        infoClr,
                                      ),
                                      'opted_in' => ('Подтвердил', optedInClr),
                                      'wrong_address_reply' => (
                                        'Извинение (не собств.)',
                                        warningClr,
                                      ),
                                      'tenant_reply' => (
                                        'Запрос номера собств.',
                                        warningClr,
                                      ),
                                      'failed' => ('Ошибка', dangerClr),
                                      'unsubscribed' => (
                                        'Отписался',
                                        dangerClr,
                                      ),
                                      'skipped' || 'cancelled' => (
                                        'Пропущено',
                                        secondaryText,
                                      ),
                                      _ => ('В очереди', warningClr),
                                    };
                                    final openIcon = Icon(
                                      Icons.open_in_new_rounded,
                                      size: 16,
                                      color: actionBlue,
                                      semanticLabel: 'Открыть кампанию',
                                    );
                                    return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (i > 0)
                                          Divider(
                                            height: 1,
                                            thickness: 0.6,
                                            color: dividerColor,
                                          ),
                                        InkWell(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: () => showModalBottomSheet(
                                            context: context,
                                            isScrollControlled: true,
                                            backgroundColor: Colors.transparent,
                                            builder: (_) =>
                                                _WhatsappCampaignDetailSheet(
                                                  ref: ref,
                                                  campaignId: d.campaignId,
                                                  initialTitle: d.campaignTitle,
                                                ),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 7,
                                            ),
                                            child: compactCard
                                                ? Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          IosStatusPill(
                                                            label: dLbl,
                                                            color: dClr,
                                                          ),
                                                          if (dWhen
                                                              .isNotEmpty) ...[
                                                            const SizedBox(
                                                              width: 8,
                                                            ),
                                                            Expanded(
                                                              child: Text(
                                                                dWhen,
                                                                style: theme
                                                                    .textTheme
                                                                    .bodySmall
                                                                    ?.copyWith(
                                                                      fontSize:
                                                                          12,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600,
                                                                      fontFeatures: const [
                                                                        FontFeature.tabularFigures(),
                                                                      ],
                                                                      color:
                                                                          secondaryText,
                                                                    ),
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                            ),
                                                          ] else
                                                            const Spacer(),
                                                          const SizedBox(
                                                            width: 6,
                                                          ),
                                                          openIcon,
                                                        ],
                                                      ),
                                                      const SizedBox(height: 5),
                                                      Text(
                                                        d.campaignTitle,
                                                        softWrap: true,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              fontSize: 12.5,
                                                              height: 1.32,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color:
                                                                  cs.onSurface,
                                                            ),
                                                      ),
                                                      if (d.errorMessage !=
                                                              null &&
                                                          d.errorMessage!
                                                              .isNotEmpty) ...[
                                                        const SizedBox(
                                                          height: 3,
                                                        ),
                                                        Text(
                                                          d.errorMessage!,
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            color: dangerClr,
                                                          ),
                                                          maxLines: 2,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ],
                                                    ],
                                                  )
                                                : Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .center,
                                                    children: [
                                                      IosStatusPill(
                                                        label: dLbl,
                                                        color: dClr,
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              d.campaignTitle,
                                                              softWrap: true,
                                                              style: theme
                                                                  .textTheme
                                                                  .bodySmall
                                                                  ?.copyWith(
                                                                    fontSize:
                                                                        12,
                                                                    height:
                                                                        1.3,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    color: cs
                                                                        .onSurface,
                                                                  ),
                                                            ),
                                                            if (d.errorMessage !=
                                                                    null &&
                                                                d.errorMessage!
                                                                    .isNotEmpty)
                                                              Text(
                                                                d.errorMessage!,
                                                                style:
                                                                    TextStyle(
                                                                      fontSize:
                                                                          11.5,
                                                                      color:
                                                                          dangerClr,
                                                                    ),
                                                                maxLines: 2,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                          ],
                                                        ),
                                                      ),
                                                      if (dWhen.isNotEmpty) ...[
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Text(
                                                          dWhen,
                                                          style: theme
                                                              .textTheme
                                                              .bodySmall
                                                              ?.copyWith(
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                fontFeatures: const [
                                                                  FontFeature.tabularFigures(),
                                                                ],
                                                                color:
                                                                    secondaryText,
                                                              ),
                                                        ),
                                                      ],
                                                      const SizedBox(width: 8),
                                                      openIcon,
                                                    ],
                                                  ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ============================================================================
//  Модальный лист подключения WhatsApp по QR-коду (qr_flutter)
// ============================================================================

class _WhatsappQrSheet extends StatefulWidget {
  final WidgetRef ref;
  final Future<void> Function()? onOpenProxySettings;
  const _WhatsappQrSheet({required this.ref, this.onOpenProxySettings});

  @override
  State<_WhatsappQrSheet> createState() => _WhatsappQrSheetState();
}

class _WhatsappQrSheetState extends State<_WhatsappQrSheet> {
  WhatsappSessionStatus? _status;
  Timer? _pollTimer;
  Timer? _tickTimer;
  Timer? _refreshedBadgeTimer;
  bool _starting = true;
  bool _reloadingQr = false;
  bool _justRefreshed = false;

  String? _lastQrData;
  int _totalTtlSec = 58;
  int _remainingSec = 58;
  bool _hasServerTiming = false;
  bool _qrExpired = false;

  @override
  void initState() {
    super.initState();
    _startTicker();
    _startAndPoll();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tickTimer?.cancel();
    _refreshedBadgeTimer?.cancel();
    super.dispose();
  }

  void _startTicker() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_status?.hasQr != true || !_hasServerTiming || _qrExpired) return;
      setState(() {
        if (_remainingSec > 1) {
          _remainingSec -= 1;
        } else {
          _remainingSec = 0;
          _qrExpired = true;
        }
      });
    });
  }

  void _applySessionStatus(WhatsappSessionStatus st) {
    final prevQr = _lastQrData;
    _status = st;
    if (st.hasQr) {
      final changed = prevQr != null && prevQr != st.qr;
      _lastQrData = st.qr;
      if (st.qrRemainingSec != null || st.qrExpired) {
        _hasServerTiming = true;
        _totalTtlSec = (st.qrTtlSec ?? 20).clamp(5, 120);
        _remainingSec = (st.qrRemainingSec ?? 0).clamp(0, _totalTtlSec);
        _qrExpired = st.qrExpired || _remainingSec <= 0;
        _startTicker();
      } else if (changed || !_hasServerTiming) {
        // Fallback для старых моков/ответов без полей TTL
        _hasServerTiming = false;
        _totalTtlSec = 58;
        _remainingSec = 58;
        _qrExpired = false;
      }
      if (changed) {
        _justRefreshed = true;
        _refreshedBadgeTimer?.cancel();
        _refreshedBadgeTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _justRefreshed = false);
        });
      }
      _reloadingQr = false;
    } else if (st.isReady || st.status == 'authenticated' || st.status == 'auth_failure') {
      _reloadingQr = false;
    }
  }

  Future<void> _forceReloadQr() async {
    if (_reloadingQr) return;
    _pollTimer?.cancel();
    setState(() {
      _reloadingQr = true;
      _qrExpired = false;
      _justRefreshed = false;
    });
    await _startAndPoll(force: true);
  }

  Future<void> _startAndPoll({bool force = false}) async {
    final svc = widget.ref.read(whatsappBroadcastServiceProvider);
    try {
      var st = await svc.connectSession(force: force);
      if (!mounted) return;

      // Если при открытии окна сервер отдал уже истёкший QR (или ≤ 5 сек до конца),
      // сразу запрашиваем свежий 58-секундный QR, чтобы не сканировать просроченный код.
      final staleOnOpen = !force &&
          st.hasQr &&
          (st.qrExpired || (st.qrRemainingSec != null && st.qrRemainingSec! <= 5));
      if (staleOnOpen) {
        setState(() {
          _starting = false;
          _reloadingQr = true;
        });
        st = await svc.connectSession(force: true);
        if (!mounted) return;
      }

      setState(() {
        _starting = false;
        _applySessionStatus(st);
      });
      if (st.isReady) {
        Navigator.pop(context, true);
        return;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _reloadingQr = false;
        _status = WhatsappSessionStatus(
          orgId: '',
          status: 'gateway_offline',
          lastError: _formatWaNetworkError(e, prefix: 'Ошибка подключения'),
        );
      });
    }

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
      try {
        final st = await svc.getSessionStatus();
        if (!mounted) return;
        setState(() => _applySessionStatus(st));
        if (st.isReady) {
          _pollTimer?.cancel();
          Navigator.pop(context, true);
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final st = _status;
    final isExpired = _qrExpired || (st?.qrExpired == true);
    final isWarning = _hasServerTiming && !isExpired && _remainingSec <= 10;
    final progress = _hasServerTiming && _totalTtlSec > 0
        ? (_remainingSec / _totalTtlSec).clamp(0.0, 1.0)
        : 1.0;
    final timerColor = isExpired
        ? AppTheme.red(context)
        : (isWarning ? AppTheme.orange(context) : _kWaDarkGreen);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withAlpha(55),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const IosSquircleIcon(
                    icon: Icons.qr_code_2_rounded,
                    color: _kWaGreen,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Привязка WhatsApp',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (st?.hasQr == true && !_reloadingQr) ...[
                Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 220),
                      opacity: isExpired ? 0.16 : 1.0,
                      child: Container(
                        key: const Key('wa_qr_container'),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: AppTheme.cardShadow(context),
                          border: Border.all(
                            color: isExpired
                                ? AppTheme.red(context)
                                : (isWarning
                                    ? AppTheme.orange(context)
                                    : _kWaGreen.withAlpha(90)),
                            width: isExpired || isWarning ? 2 : 1,
                          ),
                        ),
                        child: QrImageView(
                          data: st!.qr!,
                          version: QrVersions.auto,
                          size: 230,
                          backgroundColor: Colors.white,
                        ),
                      ),
                    ),
                    if (_justRefreshed && !isExpired)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _kWaDarkGreen,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_rounded, size: 13, color: Colors.white),
                              SizedBox(width: 3),
                              Text(
                                'Обновлён',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (isExpired)
                      Container(
                        key: const Key('wa_qr_expired_overlay'),
                        width: 242,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 18,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .scaffoldBackgroundColor
                              .withAlpha(242),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: AppTheme.red(context).withAlpha(140),
                            width: 1.2,
                          ),
                          boxShadow: AppTheme.cardShadow(context),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.timer_off_rounded,
                              size: 38,
                              color: AppTheme.red(context),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Срок QR-кода истёк',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.red(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Обновите код, чтобы привязать телефон',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurface.withAlpha(170),
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              key: const Key('wa_qr_reload_btn'),
                              onPressed: _forceReloadQr,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Обновить QR'),
                              style: FilledButton.styleFrom(
                                backgroundColor: _kWaDarkGreen,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_hasServerTiming) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 262),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: cs.onSurface.withAlpha(24),
                            valueColor: AlwaysStoppedAnimation<Color>(timerColor),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isExpired
                                  ? Icons.error_outline_rounded
                                  : Icons.timer_outlined,
                              size: 16,
                              color: timerColor,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                isExpired
                                    ? 'Срок истёк — нажмите «Обновить QR»'
                                    : (isWarning
                                        ? 'Истекает через $_remainingSec сек...'
                                        : 'Действителен ещё $_remainingSec сек'),
                                key: const Key('wa_qr_countdown_text'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: timerColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  '1. Откройте WhatsApp на телефоне\n'
                  '2. Меню / Настройки → Связанные устройства\n'
                  '3. Нажмите «Привязка устройства» и наведите камеру',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: cs.onSurface.withAlpha(190),
                  ),
                ),
                if (!isExpired) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    key: const Key('wa_qr_manual_refresh_btn'),
                    onPressed: _forceReloadQr,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Сгенерировать новый QR'),
                  ),
                ],
              ] else if (st?.isGatewayOffline == true ||
                  st?.status == 'auth_failure') ...[
                Icon(
                  Icons.cloud_off_rounded,
                  size: 56,
                  color: AppTheme.red(context),
                ),
                const SizedBox(height: 10),
                Text(
                  st?.lastError ?? 'Не удалось инициализировать WhatsApp-шлюз',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.red(context), fontSize: 13.5),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (widget.onOpenProxySettings != null)
                      OutlinedButton.icon(
                        onPressed: () async {
                          await widget.onOpenProxySettings!();
                          if (!mounted) return;
                          setState(() => _starting = true);
                          _pollTimer?.cancel();
                          _startAndPoll(force: true);
                        },
                        icon: const Icon(Icons.vpn_lock_rounded, size: 17),
                        label: const Text('Настроить прокси'),
                      ),
                    FilledButton.icon(
                      onPressed: () {
                        setState(() => _starting = true);
                        _pollTimer?.cancel();
                        _startAndPoll(force: true);
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(
                  width: 52,
                  height: 52,
                  child: CircularProgressIndicator(color: _kWaDarkGreen),
                ),
                const SizedBox(height: 14),
                Text(
                  _reloadingQr
                      ? 'Обновляем QR-код (обычно 2–12 сек)...'
                      : (_starting
                          ? 'Запускаем сессию WhatsApp...'
                          : (st?.status == 'authenticated'
                              ? 'QR-код отсканирован! Подключаем WhatsApp...'
                              : 'Генерируем QR-код (обычно 5–15 сек)...')),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: st?.status == 'authenticated'
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: st?.status == 'authenticated'
                        ? _kWaDarkGreen
                        : cs.onSurface.withAlpha(185),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
//  Композер рассылки + шаблоны + live предпросмотр
// ============================================================================

class _WhatsappComposerSheet extends StatefulWidget {
  final WidgetRef ref;
  final WhatsappSessionStatus? session;
  final Future<void> Function() onRequestConnectQr;
  final String initialTitle;
  final String? initialMessage;
  final bool initialInstantMode;
  final ValueListenable<_GisPolicy> gisPolicy;
  final Future<int?> Function() refreshPolicy;
  final int sessionGeneration;
  final List<int>? accountIds;
  final ValueListenable<int> audienceRevision;
  final int initialRevision;
  final bool Function() canCompose;
  final bool Function() currentOwner;
  final bool fromEditor;
  final bool onlyDebtors;
  final bool onlyNotSentThisMonth;
  final bool onlyMissingDossier;
  final double? debtMin;
  final double? debtMax;
  final int? boilerHouseId;
  final int? locationId;
  final String? search;
  final int? expectedRecipientsCount;
  final String filterDescription;

  const _WhatsappComposerSheet({
    required this.ref,
    required this.session,
    required this.onRequestConnectQr,
    required this.initialTitle,
    this.initialMessage,
    this.initialInstantMode = false,
    required this.gisPolicy,
    required this.refreshPolicy,
    required this.sessionGeneration,
    this.accountIds,
    required this.audienceRevision,
    required this.initialRevision,
    required this.canCompose,
    required this.currentOwner,
    this.fromEditor = false,
    required this.onlyDebtors,
    this.onlyNotSentThisMonth = false,
    this.onlyMissingDossier = false,
    this.debtMin,
    this.debtMax,
    this.boilerHouseId,
    this.locationId,
    this.search,
    required this.expectedRecipientsCount,
    required this.filterDescription,
  });

  @override
  State<_WhatsappComposerSheet> createState() => _WhatsappComposerSheetState();
}

class _WhatsappComposerSheetState extends State<_WhatsappComposerSheet> {
  static const String _defaultGreeting =
      '{Здравствуйте|Добрый день}, вас беспокоит управляющая компания «{{org_name}}», '
      'вы являетесь собственником квартиры по адресу {{address_with_apt}}?';

  static final RegExp _urlWarnRe = RegExp(
    r'(https?://\S+|\bwww\.[a-z0-9-]+\.[a-z]{2,}|\b(?:t\.me|wa\.me|vk\.com|bit\.ly|clck\.ru)/\S*|(?<!@)\b[a-z0-9-]+\.(?:ru|com|org|net|rf|рф)\b)',
    caseSensitive: false,
  );

  late final TextEditingController _titleCtrl;
  late final TextEditingController _msgCtrl;
  late final TextEditingController _greetingCtrl;

  static const String _defaultCollectDossierTemplate =
      'Управляющая компания проводит плановую сверку данных лицевых счетов. '
      'Для сверки сведений обратитесь лично в офис управляющей компании. '
      'Пожалуйста, не отправляйте документы и персональные данные в этот чат.';
  static const String _collectDossierGreeting =
      'Здравствуйте! Это управляющая компания. '
      'Подскажите, вы собственник помещения, по которому мы с вами связываемся?';

  static const List<(String, String)> _collectFieldOptions = <(String, String)>[
    ('birth_date', 'Дата рождения'),
    ('birth_place', 'Место рождения'),
    ('passport', 'Паспорт'),
    ('snils', 'СНИЛС'),
    ('inn', 'ИНН'),
    ('registration_address', 'Прописка'),
    ('full_name', 'ФИО полностью'),
    ('cadastral_number', 'Кадастровый №'),
    ('egrn_number', 'ЕГРН'),
  ];

  static final RegExp _courtWordWarnRe = RegExp(
    r'(?:^|[^\p{L}])(суд(?:а|у|е|о|ом|ов|ам|ах|ами|ебн\p{L}*|ь[яиеюё]\p{L}*|ей)?|приказ\p{L}*|пристав\p{L}*|фссп|взыск\p{L}*|взыщ\p{L}*|должник\p{L}*|исков?\p{L}*|ист(?:ец|ц\p{L}*)|ответчик\p{L}*|досудебн\p{L}*|принудительн\p{L}*|повестк\p{L}*|арбитраж\p{L}*|госпошлин\p{L}*|исполнительн\p{L}*\s+(?:производств|лист|сбор)\p{L}*|арест\p{L}*\s+(?:счет|сч[её]т|имуществ)\p{L}*)(?:$|[^\p{L}])',
    caseSensitive: false,
    unicode: true,
  );

  static String _normalizeLookalikeLatin(String input) {
    const map = <String, String>{
      'A': 'А', 'B': 'В', 'C': 'С', 'E': 'Е', 'H': 'Н', 'K': 'К',
      'M': 'М', 'O': 'О', 'P': 'Р', 'T': 'Т', 'X': 'Х', 'Y': 'У',
      'a': 'а', 'c': 'с', 'e': 'е', 'o': 'о', 'p': 'р', 'x': 'х', 'y': 'у',
    };
    final sb = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      sb.write(map[ch] ?? ch);
    }
    return sb.toString();
  }

  late bool _instantMode;
  String _safeMode = 'two_step'; // two_step | opted_in_only
  String _campaignPurpose = 'debt';
  String? _previousPurpose;
  final _paymentTitleCtrl = TextEditingController(text: 'Оплата ЖКУ');

  bool get _isPayment => _campaignPurpose == whatsappPaymentPurpose;
  // Payment campaigns can only originate in the safe composer.
  bool get _canPay => !widget.initialInstantMode && !_instantMode &&
      _canRequestPayments(widget.ref.read(permissionStateProvider));
  TextEditingController get _title => _isPayment ? _paymentTitleCtrl : _titleCtrl;
  String get _message => _isPayment ? 'Оплата ЖКУ' : _msgCtrl.text.trim();
  String? get _greeting => !_isPayment && _effectiveSendMode == 'two_step'
      ? _greetingCtrl.text.trim() : null;
  bool? get _effectiveGis => _isPayment ? false : _gisOverride;
  final Set<String> _collectFields = {
    'birth_date',
    'birth_place',
    'passport',
    'snils',
    'inn',
    'registration_address',
  };
  bool _includeExtraPhones = true;
  int _delayMinMin = 25;
  int _delayMaxMin = 65;
  int _workStartHour = 9;
  int _workEndHour = 19;
  bool _skipWeekends = false;
  int _dailyLimit = 20;
  bool _sendStopConfirmation = false;
  bool _dryRun = false;
  bool _forceGreeting = false;
  late _GisPolicy _policy;
  bool? _gisOverride;
  bool get _allowGisOwnerMatchWithoutConsent => _effectiveGis ?? _policy.enabled;
  bool get _useGreeting => !_isPayment && _effectiveSendMode == 'two_step' && _forceGreeting;
  bool get _sameSession => widget.sessionGeneration == TenantService.sessionGeneration &&
      widget.currentOwner();

  Timer? _previewDebounce;

  WhatsappPreviewResponse? _preview;
  int _previewVersion = 0;
  Record? _previewCheckedKey;
  bool _previewLoading = false;
  bool _sending = false;
  String? _error;
  WhatsappSessionStatus? _session;

  String get _effectiveSendMode => _instantMode ? 'instant' : _safeMode;

  int get _effectiveDelayMinSec => _instantMode ? 0 : _delayMinMin * 60;
  int get _effectiveDelayMaxSec => _instantMode ? 0 : _delayMaxMin * 60;

  List<String> get _activeGreetingWarnings {
    if (_effectiveSendMode != 'two_step') return const [];
    final serverWarns = _preview?.greetingWarnings ?? const <String>[];
    final localWarns = <String>[];
    final text = _greetingCtrl.text.trim();
    if (text.isEmpty) {
      localWarns.add('Текст приветствия для новых контактов не задан.');
    } else if (_urlWarnRe.hasMatch(text)) {
      localWarns.add(
        'В приветствии для холодных контактов обнаружена ссылка — уберите URL из Шага 1, чтобы избежать блокировки.',
      );
    }
    return serverWarns.isNotEmpty ? serverWarns : localWarns;
  }

  static const _templates = <(String, String)>[
    (
      'Напоминание о долге',
      'Хотели сообщить вам, что у вас задолженность за *{{service_name}}*, '
          'общий долг на сегодняшний день составляет *{{sum}} рублей*.\n'
          'Просим произвести оплату удобным способом.\n'
          'С уважением,\n*{{org_name}}*',
    ),
    (
      'Досудебное (личное)',
      '*ДОСУДЕБНОЕ УВЕДОМЛЕНИЕ*\n'
          'Дата: {{notice_date}}\n\n'
          '*Кому:* {{fio_dat}}\n'
          '*Адрес:* {{full_address}}\n'
          '*Лицевой счёт:* {{account_number}}\n\n'
          '*Сумма задолженности по состоянию на {{period_ru}}: {{sum_words}}*\n\n'
          '*{{salutation}}*\n\n'
          'За Вашим помещением зафиксирована непогашенная задолженность по оплате жилищно-коммунальных услуг. Отсутствие своевременной оплаты приводит к дефициту средств, необходимых для надлежащего содержания и ремонта общего имущества Вашего дома и бесперебойного предоставления коммунальных услуг. До настоящего времени {{creditor_phrase}} {{creditor_verb_init}} процедуру принудительного взыскания, предоставляя Вам возможность добровольно погасить задолженность.\n\n'
          '*Предлагаем Вам погасить задолженность в добровольном порядке в срок до {{deadline}}.* В противном случае материалы будут переданы в суд для принудительного взыскания. После вынесения судебного акта и возбуждения исполнительного производства Федеральной службой судебных приставов к Вам могут быть применены предусмотренные законом меры принудительного исполнения:\n\n'
          '• *Увеличение суммы взыскания:* {{enforcement_fee_text}}\n'
          '• *Арест счетов и удержание из доходов:* на денежные средства на Ваших банковских счетах и картах судебным приставом-исполнителем может быть наложен арест и обращено взыскание (ст. 70, 81 Федерального закона № 229-ФЗ). С Вашего официального дохода (заработной платы, пенсии) может производиться ежемесячное удержание до 50% до полного погашения задолженности.\n'
          '• *Запрет на регистрационные действия:* в отношении принадлежащего Вам недвижимого имущества и транспортных средств может быть установлен запрет на совершение регистрационных действий (в Росреестре и ГИБДД).\n'
          '• *Ограничение выезда и обращение взыскания на имущество:* при задолженности свыше установленного законом порога Вам может быть временно ограничен выезд за пределы Российской Федерации (ст. 67 Федерального закона № 229-ФЗ), а также может быть обращено взыскание на имущество должника в порядке, установленном законом.\n'
          '{{requisites_block}}\n'
          '*{{org_signature}}*',
    ),
    (
      'Судебный приказ',
      '*УВЕДОМЛЕНИЕ О НАПРАВЛЕНИИ ЗАЯВЛЕНИЯ О ВЫНЕСЕНИИ СУДЕБНОГО ПРИКАЗА*\n'
          'Дата: {{notice_date}}\n\n'
          '*Взыскатель:* {{org_name}}\n'
          '*Должник:* {{fio}}\n'
          '*Адрес:* {{full_address}}\n'
          '*Лицевой счёт:* {{account_number}}\n\n'
          '*{{salutation}}*\n\n'
          'Уведомляем Вас о том, что в связи с непогашением задолженности по оплате жилищно-коммунальных услуг по лицевому счёту *{{account_number}}* ({{full_address}}) подготовлено *Заявление о вынесении судебного приказа* мировому судье (ст. 121–124, 126 ГПК РФ; ст. 153–158 ЖК РФ).\n\n'
          '*Сумма к взысканию с {{fio_gen}}:*\n'
          '— основной долг по состоянию на {{period_ru}}: *{{sum_words}}*;\n'
          '— расходы по уплате государственной пошлины (ст. 88, 98 ГПК РФ, гл. 25.3 НК РФ): *{{state_duty_words}}*;\n'
          '— *Итого к взысканию: {{total_court_sum_words}}* (дополнительно подлежат начислению пени по ч. 14 ст. 155 ЖК РФ и исполнительский сбор ФССП).\n\n'
          'До настоящего времени обязательство по оплате задолженности в полном объёме не исполнено. В соответствии со ст. 126 ГПК РФ судебный приказ выносится без судебного разбирательства и вызова сторон и имеет силу исполнительного документа.\n\n'
          '*Во избежание передачи заявления в суд и дополнительных судебных расходов просим погасить задолженность в срок до {{deadline}}.*\n'
          '{{requisites_block}}\n'
          '*{{org_signature}}*',
    ),
    (
      'Срочное объявление',
      '*Уважаемые жильцы!*\n'
          'Информируем вас по дому *{{house}}*:\n'
          '— укажите текст объявления здесь —\n'
          'С уважением,\n*{{org_name}}*',
    ),
  ];

  static const _variables = <(String, String)>[
    ('{{service_name}}', 'Услуга'),
    ('{{sum}}', 'Сумма долга'),
    ('{{address_with_apt}}', 'Адрес и кв.'),
    ('{{fio}}', 'ФИО'),
    ('{{sum_words}}', 'Сумма прописью'),
    ('{{address}}', 'Адрес'),
    ('{{house}}', 'Дом'),
    ('{{apartment}}', 'Кв.'),
    ('{{period}}', 'Период'),
    ('{{account_number}}', '№ Л/С'),
    ('{{deadline}}', 'Срок (+15 дн.)'),
    ('{{state_duty}}', 'Госпошлина'),
    ('{{requisites}}', 'Реквизиты'),
    ('{{org_name}}', 'Компания'),
    ('{{missing_dossier_fields}}', 'Недостающие поля досье'),
  ];

  // The list is immutable for the lifetime of the sheet.
  late final _recipientKey = widget.accountIds?.join(',');
  late int _checkedRevision = widget.initialRevision;
  bool get _validAudience => _checkedRevision == widget.audienceRevision.value &&
      widget.canCompose();

  Record get _currentPreviewKey => (
    _recipientKey,
    widget.audienceRevision.value,
    _campaignPurpose,
    _effectiveSendMode,
    _useGreeting,
    _includeExtraPhones,
    _effectiveGis,
    _message,
    _greeting,
    _campaignPurpose == 'collect_dossier' ? _collectFields.join(',') : null,
    _effectiveDelayMinSec,
    _effectiveDelayMaxSec,
    _workStartHour,
    _workEndHour,
    _skipWeekends,
    _dailyLimit,
  );

  bool get _hasActiveServerCollectWarnings =>
      _campaignPurpose == 'collect_dossier' &&
      _previewCheckedKey == _currentPreviewKey &&
      (_preview?.collectWarnings.isNotEmpty ?? false);

  bool get _hasForbiddenCourtWords {
    if (_campaignPurpose != 'collect_dossier') return false;
    if (_courtWordWarnRe.hasMatch(_normalizeLookalikeLatin(_msgCtrl.text))) {
      return true;
    }
    if (_effectiveSendMode == 'two_step' &&
        _courtWordWarnRe.hasMatch(_normalizeLookalikeLatin(_greetingCtrl.text))) {
      return true;
    }
    return false;
  }

  void _switchPurpose(String nextPurpose) {
    if (_sending || _campaignPurpose == nextPurpose) return;
    if (nextPurpose == whatsappPaymentPurpose && !_canPay) return;
    setState(() {
      if (nextPurpose == whatsappPaymentPurpose) {
        _previousPurpose = _campaignPurpose;
        _campaignPurpose = nextPurpose;
        return;
      }
      // The payment mode uses server text. Return to the unmodified draft.
      if (_isPayment) {
        _campaignPurpose = _previousPurpose ?? 'debt';
        _previousPurpose = null;
        if (_campaignPurpose == nextPurpose) return;
      }
      final wasCollecting = _campaignPurpose == 'collect_dossier';
      _campaignPurpose = nextPurpose;
      if (nextPurpose == 'collect_dossier') {
        _greetingCtrl.text = _collectDossierGreeting;
        _titleCtrl.text = 'Актуализация данных лицевых счетов';
        _msgCtrl.text = _defaultCollectDossierTemplate;
      } else if (nextPurpose == 'announcement') {
        if (wasCollecting) _greetingCtrl.text = _defaultGreeting;
        _titleCtrl.text = 'Информационное объявление';
        _msgCtrl.text = _templates.last.$2;
      } else {
        if (wasCollecting) _greetingCtrl.text = _defaultGreeting;
        _titleCtrl.text = widget.initialTitle;
        _msgCtrl.text = _templates.first.$2;
      }
    });
    _loadPreview();
  }

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _instantMode = widget.initialInstantMode;
    _policy = widget.gisPolicy.value;
    widget.gisPolicy.addListener(_policyChanged);
    widget.audienceRevision.addListener(_audienceChanged);
    if (widget.fromEditor) _campaignPurpose = 'announcement';
    _titleCtrl = TextEditingController(text: widget.initialTitle);
    _msgCtrl = TextEditingController(
      text: widget.initialMessage?.trim().isNotEmpty == true
          ? widget.initialMessage!
          : widget.fromEditor ? _templates.last.$2 : _templates.first.$2,
    );
    _greetingCtrl = TextEditingController(text: _defaultGreeting);
    _refreshSessionStatus();
    _loadPreview();
  }

  Future<void> _refreshSessionStatus() async {
    try {
      final fresh = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .getSessionStatus();
      if (mounted) setState(() => _session = fresh);
    } catch (_) {}
  }

  void _invalidatePreview() {
    _previewDebounce?.cancel();
    _previewVersion++;
    _preview = null;
    _previewCheckedKey = null;
    _previewLoading = false;
  }

  static const _audienceError =
      'Получатели или права изменились. Закройте окно и проверьте список заново.';

  void _audienceChanged() {
    if (!mounted) return;
    setState(() {
      _invalidatePreview();
      _error = _audienceError;
    });
  }

  void _policyChanged() {
    final next = widget.gisPolicy.value;
    if (!mounted || next == _policy) return;
    setState(() {
      _policy = next;
      // Явный запрет оператора сохраняем даже при смене общей настройки.
      if (_gisOverride == true) _gisOverride = null;
      _invalidatePreview();
      _error = 'Настройка ГИС для организации изменилась. Проверьте режим и обновите предпросмотр.';
    });
  }

  void _onTemplateChanged() {
    setState(() {
      _invalidatePreview();
      _error = null;
      if (_hasPreviewText) {
        _previewLoading = true;
        _previewDebounce = Timer(const Duration(milliseconds: 350), _loadPreview);
      }
    });
  }

  bool get _hasPreviewText => _isPayment ||
      (_msgCtrl.text.trim().isNotEmpty &&
       (_effectiveSendMode != 'two_step' || _greetingCtrl.text.trim().isNotEmpty));

  bool get _canLaunch =>
      _sameSession && _validAudience && !_sending && !_previewLoading && _hasPreviewText &&
      (!_isPayment || (_canPay && (_dryRun || _session?.isReady == true))) &&
      (_preview?.activeRecipients ?? 0) > 0 &&
      _previewCheckedKey == _currentPreviewKey && !_hasForbiddenCourtWords;

  void _handleConflict(Object error) {
    final reason = _formatWaNetworkError(error, prefix: 'Рассылка не запущена');
    final message = '$reason Проверьте настройки и обновите предпросмотр.';
    setState(() {
      _sending = false;
      if (_gisOverride == true) _gisOverride = null;
      _invalidatePreview();
      _error = _validAudience ? message : _audienceError;
    });
    if (_validAudience) unawaited(_refreshAfterConflict(message));
  }

  Future<void> _refreshAfterConflict(String message) async {
    final revision = await widget.refreshPolicy();
    if (!mounted || revision == null || revision != widget.audienceRevision.value ||
        !_sameSession || !widget.canCompose()) {
      return;
    }
    setState(() {
      // Only permit a new preview. Never recover the rejected launch token.
      _invalidatePreview();
      _checkedRevision = revision;
      _error = message;
    });
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    widget.gisPolicy.removeListener(_policyChanged);
    widget.audienceRevision.removeListener(_audienceChanged);
    _titleCtrl.dispose();
    _paymentTitleCtrl.dispose();
    _msgCtrl.dispose();
    _greetingCtrl.dispose();
    super.dispose();
  }

  void _insertVar(String token) {
    final sel = _msgCtrl.selection;
    final text = _msgCtrl.text;
    final insertAt = sel.isValid ? sel.start : text.length;
    final endAt = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(insertAt, endAt, token);
    _msgCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: insertAt + token.length),
    );
    _onTemplateChanged();
  }

  Future<void> _loadPreview() async {
    final tpl = _message;
    setState(() {
      _invalidatePreview();
      _error = !_sameSession
          ? 'Сеанс изменился. Откройте рассылку заново.'
          : !_validAudience
              ? _audienceError
          : _isPayment && !_canPay
              ? 'Нужны права на рассылки и создание лицевых счетов.'
          : !_hasPreviewText
              ? 'Заполните текст сообщения и приветствие для двух шагов.'
              : widget.ref.read(isOfflineProvider)
                  ? 'Нет сети. Обновите предпросмотр после подключения.'
                  : null;
      _previewLoading = _error == null;
    });
    if (!_previewLoading) return;
    final version = _previewVersion;
    final checkedKey = _currentPreviewKey;
    try {
      final resp =
          await widget.ref.read(whatsappBroadcastServiceProvider).previewCampaign(
                messageTemplate: tpl,
                greetingTemplate: _greeting,
                sendMode: _effectiveSendMode,
                campaignPurpose: _campaignPurpose,
                collectFields: _campaignPurpose == 'collect_dossier'
                    ? _collectFields.toList()
                    : null,
                includeExtraPhones: !_isPayment && _includeExtraPhones,
                accountIds: widget.accountIds,
                onlyDebtors: _isPayment || widget.onlyDebtors,
                onlyNotSentThisMonth: widget.onlyNotSentThisMonth,
                onlyMissingDossier: widget.onlyMissingDossier,
                debtMin: widget.debtMin,
                debtMax: widget.debtMax,
                boilerHouseId: widget.boilerHouseId,
                locationId: widget.locationId,
                search: widget.search,
                delayMinSec: _effectiveDelayMinSec,
                delayMaxSec: _effectiveDelayMaxSec,
                workStartHour: _workStartHour,
                workEndHour: _workEndHour,
                skipWeekends: _skipWeekends,
                dailyLimit: _dailyLimit,
                forceGreeting: _useGreeting,
                expectedGisPolicyVersion: _policy.version,
                allowGisOwnerMatchWithoutConsent: _effectiveGis,
              );
      if (!mounted || version != _previewVersion || !_sameSession) return;
      if (!_validAudience) {
        _audienceChanged();
        return;
      }
      if (widget.fromEditor && widget.accountIds != null &&
          resp.samples.any((s) => !widget.accountIds!.contains(s.accountId))) {
        setState(() {
          _invalidatePreview();
          _error = 'В предпросмотре есть ЛС вне выбранной аудитории.';
        });
        return;
      }
      // A server without payment campaigns must never silently launch an ordinary notice.
      if (_isPayment &&
          (resp.campaignPurpose != _campaignPurpose ||
              resp.effectiveSendMode != _effectiveSendMode ||
              resp.gisOwnerMatchCount != 0 ||
              resp.previewToken?.isNotEmpty != true ||
              (resp.activeRecipients > 0 &&
                  (resp.samples.isEmpty || !resp.totalDebt.isFinite || resp.totalDebt <= 0 ||
                      resp.samples.any((s) => s.gisOwnerMatchDirect || s.waUnsubscribed ||
                          s.renderedMessage.trim().isEmpty))))) {
        _handleConflict('Сервер не подтвердил персональную оплату ЖКУ.');
        return;
      }
      // Старый сервер не возвращал ни версию настройки, ни токен.
      if ((_policy.version != null && resp.gisPolicyVersion != _policy.version) ||
          (resp.gisPolicyVersion != null && (resp.previewToken?.isEmpty ?? true)) ||
          (_effectiveGis != null && resp.allowGisOwnerMatchWithoutConsent != _effectiveGis)) {
        _handleConflict('Сервер не подтвердил параметры рассылки.');
        return;
      }
      setState(() {
        _policy = (
          enabled: _effectiveGis == null ? resp.allowGisOwnerMatchWithoutConsent : _policy.enabled,
          version: resp.gisPolicyVersion,
        );
        _preview = resp;
        _previewCheckedKey = checkedKey;
        _previewLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || version != _previewVersion) return;
      if (e is DioException && e.response?.statusCode == 409) {
        _handleConflict(e);
        return;
      }
      setState(() {
        _previewLoading = false;
        _error = _formatWaNetworkError(e, prefix: 'Ошибка предпросмотра');
      });
    }
  }

  Future<void> _saveDraft() async {
    if (!_sameSession || !widget.canCompose()) return;
    final owner = widget.ref.read(whatsappDraftsProvider);
    if (owner == null || _sending || _isPayment) return;
    try {
      await owner.save(_msgCtrl.text, title: _titleCtrl.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Текст сохранён. Перед отправкой заново выберите получателей.')),
      );
      Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось сохранить текст сообщения.');
    }
  }

  Future<void> _launch() async {
    final preview = _preview;
    if (!_sameSession) {
      setState(() {
        _invalidatePreview();
        _error = 'Сеанс изменился. Откройте рассылку заново.';
      });
      return;
    }
    if (!_validAudience) {
      _audienceChanged();
      return;
    }
    if (preview == null || !_canLaunch) return;
    if (widget.ref.read(isOfflineProvider)) {
      setState(() {
        _invalidatePreview();
        _error = 'Нет сети. Сохраните текст как черновик и проверьте получателей после подключения.';
      });
      return;
    }
    final title = _title.text.trim();
    final msg = _message;
    if (title.isEmpty || msg.isEmpty) {
      setState(() => _error = 'Заполните название и текст сообщения');
      return;
    }
    if (!_isPayment && _effectiveSendMode == 'two_step' && _greetingCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Заполните текст приветствия для новых контактов');
      return;
    }

    if (_hasForbiddenCourtWords) {
      setState(() {
        _error =
            'В режиме «Сбор данных» запрещено упоминать суд, судебный приказ или взыскание. Уберите эти слова из текста.';
      });
      return;
    }
    if (_isPayment) {
      final approved = await confirmWhatsappPayment(
        context,
        preview: preview,
        audience: widget.filterDescription,
        schedule: _paymentSchedule,
        dryRun: _dryRun,
      );
      if (!mounted || !approved) return;
      if (!_canLaunch || !identical(preview, _preview) || widget.ref.read(isOfflineProvider)) {
        _handleConflict('Изменились условия отправки.');
        return;
      }
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final created =
          await widget.ref.read(whatsappBroadcastServiceProvider).createCampaign(
                title: title,
                messageTemplate: msg,
                greetingTemplate: _greeting,
                sendMode: _effectiveSendMode,
                campaignPurpose: _campaignPurpose,
                collectFields: _campaignPurpose == 'collect_dossier'
                    ? _collectFields.toList()
                    : null,
                includeExtraPhones: !_isPayment && _includeExtraPhones,
                accountIds: widget.accountIds,
                onlyDebtors: _isPayment || widget.onlyDebtors,
                onlyNotSentThisMonth: widget.onlyNotSentThisMonth,
                onlyMissingDossier: widget.onlyMissingDossier,
                debtMin: widget.debtMin,
                debtMax: widget.debtMax,
                boilerHouseId: widget.boilerHouseId,
                locationId: widget.locationId,
                search: widget.search,
                delayMinSec: _effectiveDelayMinSec,
                delayMaxSec: _effectiveDelayMaxSec,
                workStartHour: _workStartHour,
                workEndHour: _workEndHour,
                skipWeekends: _skipWeekends,
                dailyLimit: _dailyLimit,
                sendStopConfirmation: _sendStopConfirmation,
                dryRun: _dryRun,
                forceGreeting: _useGreeting,
                expectedGisPolicyVersion: preview.gisPolicyVersion,
                previewToken: preview.previewToken,
                allowGisOwnerMatchWithoutConsent: _effectiveGis,
                startImmediately: true,
              );
      if (!mounted || !_sameSession) return;
      final owner = widget.canCompose() ? widget.ref.read(whatsappDraftsProvider) : null;
      if (owner != null && !_dryRun && !_isPayment) {
        unawaited(owner.removeSent(msg).catchError((Object _) {}));
      }
      Navigator.pop(context, created);
    } on DioException catch (e) {
      if (!mounted) return;
      if (e.response?.statusCode == 409) {
        unawaited(_refreshSessionStatus());
        _handleConflict(e);
        return;
      }
      setState(() {
        _sending = false;
        _error = _formatWaNetworkError(e, prefix: 'Не удалось запустить рассылку');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _formatWaNetworkError(e, prefix: 'Не удалось запустить рассылку');
      });
    }
  }

  String _launchLabel(int count) {
    if (_sending) return 'Запуск...';
    if (_previewLoading) return 'Проверяем получателей…';
    if (_preview == null) return 'Обновите предпросмотр';
    if (count == 0) return 'Нет получателей для отправки';
    if (_dryRun) return 'Запустить тест Dry-run ($count адр.)';
    if (_isPayment) return 'Проверить рассылку ($count)';
    if (_instantMode) return 'Отправить мгновенно ($count адр.)';
    if (_allowGisOwnerMatchWithoutConsent) return 'Запустить рассылку ($count адр.)';
    return 'Запустить безопасную рассылку ($count адр.)';
  }

  String get _paymentSchedule {
    final estimate = _preview?.scheduleEstimate;
    final start = _workStartHour.toString().padLeft(2, '0');
    final details = 'Паузы $_delayMinMin–$_delayMaxMin мин · до $_dailyLimit в сутки · '
        '$start:00–$_workEndHour:00 МСК${_skipWeekends ? ' · по будням' : ''}';
    if (estimate == null || estimate.estimatedDurationMinutes <= 0) return details;
    return '$details\nСрок рассылки ${_formatEstimateFinish(estimate)}';
  }

  String _formatEstimateFinish(WhatsappScheduleEstimate est) {
    if (_instantMode) {
      return 'Отправка сразу после нажатия (без очереди и пауз)';
    }
    final fin = est.estimatedFinishAt != null
        ? DateTime.tryParse(est.estimatedFinishAt!)?.toLocal()
        : null;
    String two(int n) => n.toString().padLeft(2, '0');
    final finStr = fin != null
        ? '${two(fin.day)}.${two(fin.month)} в ${two(fin.hour)}:${two(fin.minute)}'
        : '';
    if (est.estimatedDays > 1) {
      return '≈ ${est.estimatedDays} дн.${finStr.isNotEmpty ? ' (до $finStr)' : ''}';
    }
    final hrs = est.estimatedDurationMinutes ~/ 60;
    final mins = est.estimatedDurationMinutes % 60;
    final durStr = hrs > 0 ? '$hrs ч $mins мин' : '$mins мин';
    return '≈ $durStr${finStr.isNotEmpty ? ' (до $finStr)' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final isCompact = screenW < 460;
    final totalRecipients = _preview?.activeRecipients ?? 0;
    final isWaReady = _session?.isReady == true;

    final secondaryTextColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
    final sectionTitleColor =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final tokenTextColor =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF005FCC);
    final dividerColor = cs.onSurface.withAlpha(isDark ? 30 : 22);
    final selectedChipBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final selectedChipFg =
        isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0B3D91);
    final selectedChipBorder = isDark
        ? const Color(0xFF60A5FA).withAlpha(160)
        : const Color(0xFF3B82F6).withAlpha(150);
    final unselectedChipBg =
        isDark ? const Color(0xFF1C2331) : cs.surface;
    final unselectedChipFg =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final unselectedChipBorder =
        cs.outline.withAlpha(isDark ? 120 : 105);
    final varsPanelBg =
        isDark ? const Color(0xFF151C29) : const Color(0xFFF8FAFC);
    final varsPanelBorder = cs.outline.withAlpha(isDark ? 85 : 75);

    final headerTitleStyle =
        (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontSize: isCompact ? 15.5 : 17,
      fontWeight: FontWeight.w700,
      height: 1.22,
      color: cs.onSurface,
    );
    final headerSubStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: secondaryTextColor,
    );
    final sectionLabelStyle =
        (theme.textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      height: 1.25,
      color: sectionTitleColor,
    );
    final chipLabelStyle =
        (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
      fontSize: isCompact ? 11.5 : 12,
      fontWeight: FontWeight.w500,
    );
    final varCaptionStyle =
        (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
      fontSize: isCompact ? 11.5 : 12,
      fontWeight: FontWeight.w600,
      color: unselectedChipFg,
    );
    final varTokenStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: isCompact ? 10.5 : 11,
      fontWeight: FontWeight.w500,
      color: tokenTextColor,
    );
    final helperTextStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      color: secondaryTextColor,
    );
    final headerBtnStyle = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    final chipShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
    );
    const compactChipDensity = VisualDensity(horizontal: -2, vertical: -2);

    Widget buildPurposeChip({
      required Key key,
      required IconData icon,
      required String label,
      required String purpose,
      bool fillWidth = false,
    }) {
      final selected = _campaignPurpose == purpose;
      void select() {
        if (!selected) _switchPurpose(purpose);
      }
      final fg = selected ? selectedChipFg : unselectedChipFg;
      final ic = selected ? selectedChipFg : tokenTextColor;
      if (isCompact) {
        return Semantics(
          button: true,
          selected: selected,
          child: Material(
            key: key,
            color: selected ? selectedChipBg : unselectedChipBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selected ? selectedChipBorder : unselectedChipBorder,
                width: selected ? 1.1 : 0.8,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: select,
              child: Container(
                width: fillWidth ? double.infinity : null,
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 7,
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize:
                      fillWidth ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      selected ? Icons.check_rounded : icon,
                      size: 14,
                      color: ic,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: chipLabelStyle.copyWith(
                          color: fg,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return ChoiceChip(
        key: key,
        showCheckmark: false,
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.check_rounded : icon,
              size: 15,
              color: ic,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: chipLabelStyle.copyWith(
                color: fg,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
        selected: selected,
        selectedColor: selectedChipBg,
        backgroundColor: unselectedChipBg,
        visualDensity: compactChipDensity,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
        shape: chipShape,
        side: BorderSide(
          color: selected ? selectedChipBorder : unselectedChipBorder,
        ),
        onSelected: (_) => select(),
      );
    }

    Widget buildCompactTemplateTile((String, String) tpl) {
      final (name, body) = tpl;
      final disabled = _campaignPurpose == 'collect_dossier';
      return Material(
        color: unselectedChipBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: unselectedChipBorder, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: disabled
              ? null
              : () {
                  _msgCtrl.text = body;
                  _loadPreview();
                },
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            alignment: Alignment.center,
            child: Text(
              name,
              textAlign: TextAlign.center,
              style: chipLabelStyle.copyWith(
                color: disabled ? secondaryTextColor : unselectedChipFg,
                fontWeight: FontWeight.w500,
                height: 1.22,
              ),
            ),
          ),
        ),
      );
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      maxChildSize: 0.96,
      minChildSize: 0.6,
      expand: false,
      builder: (ctx, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isCompact ? 16 : 20,
                  10,
                  8,
                  8,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IosSquircleIcon(
                      icon: Icons.chat_rounded,
                      color: _kWaGreen,
                      size: isCompact ? 34 : 38,
                    ),
                    SizedBox(width: isCompact ? 10 : 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _instantMode
                                ? 'Мгновенная отправка в WhatsApp'
                                : 'Безопасная рассылка в WhatsApp',
                            style: headerTitleStyle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _preview == null
                                ? widget.expectedRecipientsCount == null
                                    ? 'Число получателей покажет предпросмотр'
                                    : '${widget.expectedRecipientsCount} Л/С · ${widget.filterDescription}'
                                : 'Получателей: $totalRecipients · ${widget.filterDescription}',
                            style: headerSubStyle,
                            maxLines:
                                MediaQuery.sizeOf(context).height < 460 ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (!_isPayment && widget.ref.read(whatsappDraftsProvider) != null)
                      IconButton(
                        tooltip: 'Сохранить текст как черновик',
                        onPressed: _sending ? null : _saveDraft,
                        style: headerBtnStyle,
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        icon: const Icon(Icons.save_outlined),
                      ),
                    IconButton(
                      tooltip: 'Закрыть',
                      onPressed: () => Navigator.pop(context),
                      style: headerBtnStyle,
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: dividerColor),
              Expanded(
                child: Scrollbar(
                  controller: scrollCtrl,
                  child: ListView(
                    controller: scrollCtrl,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      10,
                      16,
                      20 + MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    children: [
                      if (!isWaReady && !_dryRun) ...[
                        IosGlassCard(
                          tintColor: AppTheme.orange(context),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                Icons.qr_code_2_rounded,
                                color: AppTheme.orange(context),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'WhatsApp не подключён — отсканируйте QR-код или включите тестовый режим Dry-run.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              FilledButton.tonal(
                                onPressed: () async {
                                  await widget.onRequestConnectQr();
                                  final fresh = await widget.ref
                                      .read(whatsappBroadcastServiceProvider)
                                      .getSessionStatus();
                                  if (mounted) setState(() => _session = fresh);
                                },
                                child: const Text('Подключить'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // ── Задание для бота ──
                      Text('Задание для бота', style: sectionLabelStyle),
                      const SizedBox(height: 6),
                      if (isCompact) ...[
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: buildPurposeChip(
                                  key: const Key('wa_purpose_debt'),
                                  icon: Icons.payments_outlined,
                                  label: 'Долги / уведомления',
                                  purpose: 'debt',
                                  fillWidth: true,
                                ),
                              ),
                              if (_canPay) ...[
                                const SizedBox(width: 6),
                                Expanded(
                                  child: buildPurposeChip(
                                    key: const Key('wa_purpose_payment'),
                                    icon: Icons.qr_code_2_rounded,
                                    label: 'Оплата ЖКУ',
                                    purpose: whatsappPaymentPurpose,
                                    fillWidth: true,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: buildPurposeChip(
                                  key: const Key('wa_purpose_collect_dossier'),
                                  icon: Icons.badge_outlined,
                                  label: 'Сбор данных (досье)',
                                  purpose: 'collect_dossier',
                                  fillWidth: true,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: buildPurposeChip(
                                  key: const Key('wa_purpose_announcement'),
                                  icon: Icons.campaign_outlined,
                                  label: 'Объявление',
                                  purpose: 'announcement',
                                  fillWidth: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: [
                            buildPurposeChip(
                              key: const Key('wa_purpose_debt'),
                              icon: Icons.payments_outlined,
                              label: 'Долги / уведомления',
                              purpose: 'debt',
                            ),
                            if (_canPay)
                              buildPurposeChip(
                                key: const Key('wa_purpose_payment'),
                                icon: Icons.qr_code_2_rounded,
                                label: 'Оплата ЖКУ',
                                purpose: whatsappPaymentPurpose,
                              ),
                            buildPurposeChip(
                              key: const Key('wa_purpose_collect_dossier'),
                              icon: Icons.badge_outlined,
                              label: 'Сбор данных (досье)',
                              purpose: 'collect_dossier',
                            ),
                            buildPurposeChip(
                              key: const Key('wa_purpose_announcement'),
                              icon: Icons.campaign_outlined,
                              label: 'Объявление',
                              purpose: 'announcement',
                            ),
                          ],
                        ),
                      if (_isPayment) ...[
                        const SizedBox(height: 10),
                        WhatsappPaymentPreview(
                          preview: _preview,
                          schedule: _paymentSchedule,
                          loading: _previewLoading,
                          error: _error,
                          onRefresh: _previewLoading || _sending ? null : _loadPreview,
                        ),
                      ],
                      if (_campaignPurpose == 'collect_dossier') ...[
                        const SizedBox(height: 10),
                        IosGlassCard(
                          tintColor: AppTheme.accent(context),
                          padding: const EdgeInsets.all(12),
                          child: Builder(
                            builder: (context) {
                              final isMinSelected = _collectFields.length <= 1;
                              final infoTextColor = isDark
                                  ? const Color(0xFFE2E8F0)
                                  : const Color(0xFF27303F);
                              final minRuleColor = isDark
                                  ? const Color(0xFFFDBA74)
                                  : const Color(0xFF9A4700);
                              final titleStyle =
                                  (theme.textTheme.titleSmall ??
                                          const TextStyle())
                                      .copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                                color: sectionTitleColor,
                              );
                              final warningStyle =
                                  (theme.textTheme.bodySmall ??
                                          const TextStyle())
                                      .copyWith(
                                fontSize: 12.5,
                                height: 1.38,
                                color: infoTextColor,
                              );
                              final ruleStyle =
                                  (theme.textTheme.bodySmall ??
                                          const TextStyle())
                                      .copyWith(
                                fontSize: 12,
                                height: 1.32,
                                fontWeight: isMinSelected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: isMinSelected
                                    ? minRuleColor
                                    : secondaryTextColor,
                              );
                              final countPillStyle =
                                  (theme.textTheme.labelSmall ??
                                          const TextStyle())
                                      .copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                color: selectedChipFg,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              );

                              void toggleField(String key, bool sel) {
                                setState(() {
                                  if (sel) {
                                    _collectFields.add(key);
                                  } else if (_collectFields.length > 1) {
                                    _collectFields.remove(key);
                                  }
                                });
                                _loadPreview();
                              }

                              int fieldWeight(String lbl) {
                                var units = 0.0;
                                for (final r in lbl.runes) {
                                  final ch = String.fromCharCode(r);
                                  final isUpper = ch == ch.toUpperCase() &&
                                      ch != ch.toLowerCase();
                                  units += isUpper ? 1.28 : 1.0;
                                }
                                return units.ceil() + 4;
                              }

                              final compactRows =
                                  <List<(String, String)>>[];
                              if (isCompact) {
                                var current = <(String, String)>[];
                                var currentWeight = 0;
                                for (final option in _collectFieldOptions) {
                                  final w = fieldWeight(option.$2);
                                  if (current.isNotEmpty &&
                                      (currentWeight + w > 38 ||
                                          current.length >= 3)) {
                                    compactRows.add(current);
                                    current = <(String, String)>[];
                                    currentWeight = 0;
                                  }
                                  current.add(option);
                                  currentWeight += w;
                                }
                                if (current.isNotEmpty) {
                                  compactRows.add(current);
                                }
                              }

                              Widget buildCompactFieldTile(
                                String key,
                                String lbl,
                              ) {
                                final selected = _collectFields.contains(key);
                                final isOnlySelected =
                                    selected && isMinSelected;
                                final fg = selected
                                    ? selectedChipFg
                                    : unselectedChipFg;
                                final iconColor = selected
                                    ? selectedChipFg
                                    : secondaryTextColor;
                                return Semantics(
                                  button: true,
                                  selected: selected,
                                  checked: selected,
                                  hint: isOnlySelected
                                      ? 'Минимум одно поле должно остаться выбранным'
                                      : null,
                                  child: Material(
                                    key: Key('wa_collect_field_$key'),
                                    color: selected
                                        ? selectedChipBg
                                        : unselectedChipBg,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                      side: BorderSide(
                                        color: selected
                                            ? selectedChipBorder
                                            : unselectedChipBorder,
                                        width: selected ? 1.1 : 0.85,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => toggleField(key, !selected),
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 36,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 6,
                                        ),
                                        alignment: Alignment.center,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              selected
                                                  ? Icons.check_box_rounded
                                                  : Icons
                                                      .check_box_outline_blank_rounded,
                                              size: 13.5,
                                              color: iconColor,
                                            ),
                                            const SizedBox(width: 3),
                                            Flexible(
                                              child: Text(
                                                lbl,
                                                textAlign: TextAlign.center,
                                                style: chipLabelStyle.copyWith(
                                                  fontSize: 11.5,
                                                  color: fg,
                                                  fontWeight: selected
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                  height: 1.18,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 1),
                                        child: Icon(
                                          Icons.privacy_tip_outlined,
                                          size: 17,
                                          color: tokenTextColor,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Сверка данных в офисе УК',
                                          style: titleStyle,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    'Рассылка направляет жильцов в офис управляющей компании. В WhatsApp бот не просит присылать документы или персональные данные.',
                                    style: warningStyle,
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Поля для сверки',
                                        style: sectionLabelStyle,
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: selectedChipBg,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: selectedChipBorder,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: Text(
                                          'Выбрано ${_collectFields.length} из ${_collectFieldOptions.length}',
                                          style: countPillStyle,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    isMinSelected
                                        ? 'Должно остаться минимум 1 поле. Выберите другое, чтобы снять текущее.'
                                        : 'Можно выбрать несколько полей. Минимум одно должно остаться.',
                                    style: ruleStyle,
                                  ),
                                  const SizedBox(height: 8),
                                  if (isCompact)
                                    Column(
                                      children: [
                                        for (var r = 0;
                                            r < compactRows.length;
                                            r++) ...[
                                          if (r > 0) const SizedBox(height: 6),
                                          IntrinsicHeight(
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                for (var c = 0;
                                                    c < compactRows[r].length;
                                                    c++) ...[
                                                  if (c > 0)
                                                    const SizedBox(width: 6),
                                                  Expanded(
                                                    flex: fieldWeight(
                                                      compactRows[r][c].$2,
                                                    ),
                                                    child:
                                                        buildCompactFieldTile(
                                                      compactRows[r][c].$1,
                                                      compactRows[r][c].$2,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    )
                                  else
                                    Wrap(
                                      spacing: 7,
                                      runSpacing: 6,
                                      children: [
                                        for (final (key, lbl)
                                            in _collectFieldOptions)
                                          FilterChip(
                                            key: Key('wa_collect_field_$key'),
                                            showCheckmark: false,
                                            label: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  _collectFields.contains(key)
                                                      ? Icons.check_box_rounded
                                                      : Icons
                                                          .check_box_outline_blank_rounded,
                                                  size: 16,
                                                  color: _collectFields
                                                          .contains(key)
                                                      ? selectedChipFg
                                                      : secondaryTextColor,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  lbl,
                                                  style:
                                                      chipLabelStyle.copyWith(
                                                    color: _collectFields
                                                            .contains(key)
                                                        ? selectedChipFg
                                                        : unselectedChipFg,
                                                    fontWeight: _collectFields
                                                            .contains(key)
                                                        ? FontWeight.w600
                                                        : FontWeight.w500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            selected:
                                                _collectFields.contains(key),
                                            selectedColor: selectedChipBg,
                                            backgroundColor: unselectedChipBg,
                                            visualDensity: compactChipDensity,
                                            materialTapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 5,
                                            ),
                                            labelPadding:
                                                const EdgeInsets.symmetric(
                                              horizontal: 2,
                                            ),
                                            shape: chipShape,
                                            side: BorderSide(
                                              color:
                                                  _collectFields.contains(key)
                                                      ? selectedChipBorder
                                                      : unselectedChipBorder,
                                            ),
                                            onSelected: (sel) =>
                                                toggleField(key, sel),
                                          ),
                                      ],
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                      if (_campaignPurpose == 'collect_dossier' &&
                          (_hasForbiddenCourtWords ||
                              _hasActiveServerCollectWarnings)) ...[
                        const SizedBox(height: 8),
                        IosGlassCard(
                          key: const Key('wa_collect_court_warning_banner'),
                          tintColor: AppTheme.red(context),
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Icon(
                                Icons.gpp_bad_rounded,
                                size: 18,
                                color: AppTheme.red(context),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _hasActiveServerCollectWarnings
                                      ? _preview!.collectWarnings.first
                                      : 'В тексте найдено упоминание суда/взыскания — уберите его перед запуском сбора данных!',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.red(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),

                      Text('Название рассылки', style: sectionLabelStyle),
                      const SizedBox(height: 5),
                      TextField(
                        key: const Key('wa_campaign_title_input'),
                        controller: _title,
                        minLines: 1,
                        maxLines: 2,
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      if (!_isPayment) ...[
                      // Быстрые шаблоны
                      Text('Быстрые шаблоны', style: sectionLabelStyle),
                      const SizedBox(height: 6),
                      if (isCompact)
                        Column(
                          children: [
                            for (var i = 0; i < _templates.length; i += 2) ...[
                              if (i > 0) const SizedBox(height: 6),
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: buildCompactTemplateTile(
                                        _templates[i],
                                      ),
                                    ),
                                    if (i + 1 < _templates.length) ...[
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: buildCompactTemplateTile(
                                          _templates[i + 1],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ],
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: [
                            for (final (name, body) in _templates)
                              ActionChip(
                                visualDensity: compactChipDensity,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                labelPadding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                backgroundColor: unselectedChipBg,
                                shape: chipShape,
                                side: BorderSide(color: unselectedChipBorder),
                                label: Text(
                                  name,
                                  style: chipLabelStyle.copyWith(
                                    color: _campaignPurpose == 'collect_dossier'
                                        ? secondaryTextColor
                                        : unselectedChipFg,
                                  ),
                                ),
                                onPressed: _campaignPurpose == 'collect_dossier'
                                    ? null
                                    : () {
                                        _msgCtrl.text = body;
                                        _loadPreview();
                                      },
                              ),
                          ],
                        ),
                      const SizedBox(height: 10),

                      Text('Основное сообщение', style: sectionLabelStyle),
                      const SizedBox(height: 5),
                      TextField(
                        key: const Key('wa_campaign_message_input'),
                        controller: _msgCtrl,
                        readOnly: _campaignPurpose == 'collect_dossier',
                        maxLines: 10,
                        minLines: 4,
                        onChanged: (_) => _onTemplateChanged(),
                        decoration: InputDecoration(
                          helperText: _campaignPurpose == 'collect_dossier'
                              ? 'Стандартный текст для сверки в офисе'
                              : '*жирный*, {Вариант 1|Вариант 2}',
                          helperStyle: helperTextStyle,
                          helperMaxLines: 3,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Вставка переменных
                      Container(
                        padding: EdgeInsets.all(isCompact ? 9 : 11),
                        decoration: BoxDecoration(
                          color: varsPanelBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: varsPanelBorder,
                            width: 0.8,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Подстановки',
                              style: sectionLabelStyle.copyWith(
                                fontSize: 12,
                                color: secondaryTextColor,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: isCompact ? 6 : 8,
                              runSpacing: isCompact ? 6 : 8,
                              children: [
                                for (final (token, caption) in _variables)
                                  ActionChip(
                                    visualDensity: compactChipDensity,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: isCompact ? 6 : 8,
                                      vertical: 4,
                                    ),
                                    labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    backgroundColor: unselectedChipBg,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    side: BorderSide(
                                      color: unselectedChipBorder,
                                      width: 0.8,
                                    ),
                                    label: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: caption,
                                            style: varCaptionStyle.copyWith(
                                              color: _campaignPurpose ==
                                                      'collect_dossier'
                                                  ? secondaryTextColor
                                                  : unselectedChipFg,
                                            ),
                                          ),
                                          TextSpan(
                                            text: ' $token',
                                            style: varTokenStyle.copyWith(
                                              color: _campaignPurpose ==
                                                      'collect_dossier'
                                                  ? secondaryTextColor
                                                  : tokenTextColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                      softWrap: true,
                                    ),
                                    onPressed:
                                        _campaignPurpose == 'collect_dossier'
                                            ? null
                                            : () => _insertVar(token),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      ],
                    // ── Блок режима и безопасных настроек рассылки (антибан) ──
                    IosGlassCard(
                      tintColor: (_dryRun || _instantMode)
                          ? AppTheme.orange(context)
                          : _kWaGreen,
                      padding: const EdgeInsets.all(12),
                      child: Builder(
                        builder: (context) {
                          final safeAccentColor = isDark
                              ? const Color(0xFF34D399)
                              : const Color(0xFF0B6B60);
                          final warnTextColor = isDark
                              ? const Color(0xFFFDBA74)
                              : const Color(0xFF9A4700);
                          final errorBg = isDark
                              ? const Color(0xFF361D22)
                              : const Color(0xFFFEF2F2);
                          final errorBorder = isDark
                              ? const Color(0xFFEF9A9A).withAlpha(140)
                              : const Color(0xFFDC2626).withAlpha(110);
                          final errorFg = isDark
                              ? const Color(0xFFFFB4AB)
                              : const Color(0xFFB71C1C);
                          final noteBoxBg = isDark
                              ? const Color(0xFF13222A)
                              : Colors.white.withAlpha(220);
                          final noteBoxBorder = isDark
                              ? Colors.white.withAlpha(30)
                              : const Color(0xFF0B6B60).withAlpha(50);
                          final noteTextStyle =
                              (theme.textTheme.bodySmall ?? const TextStyle())
                                  .copyWith(
                            fontSize: 12.5,
                            height: 1.4,
                            color: isDark
                                ? const Color(0xFFE2E8F0)
                                : const Color(0xFF27303F),
                          );
                          final cardTitleStyle =
                              (theme.textTheme.titleSmall ?? const TextStyle())
                                  .copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: sectionTitleColor,
                          );
                          final fieldLabelStyle =
                              (theme.textTheme.labelMedium ?? const TextStyle())
                                  .copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: sectionTitleColor,
                          );
                          final dropdownTextStyle =
                              (theme.textTheme.bodyMedium ?? const TextStyle())
                                  .copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          );
                          final switchTitleStyle =
                              (theme.textTheme.bodyMedium ?? const TextStyle())
                                  .copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: cs.onSurface,
                          );
                          final switchPlainTitleStyle =
                              switchTitleStyle.copyWith(
                            fontWeight: FontWeight.w500,
                          );
                          final switchSubStyle =
                              (theme.textTheme.bodySmall ?? const TextStyle())
                                  .copyWith(
                            fontSize: 12,
                            height: 1.38,
                            color: secondaryTextColor,
                          );
                          final dropdownBorder = OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: unselectedChipBorder),
                          );

                          InputDecoration buildDropdownDecoration() =>
                              InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: unselectedChipBg,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                border: dropdownBorder,
                                enabledBorder: dropdownBorder,
                              );

                          Widget buildLabeledField(String label, Widget field) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(label, style: fieldLabelStyle),
                                const SizedBox(height: 5),
                                field,
                              ],
                            );
                          }

                          Widget buildCompactPauseTile(
                            int minM,
                            int maxM,
                            String lbl,
                          ) {
                            final selected =
                                _delayMinMin == minM && _delayMaxMin == maxM;
                            final fg =
                                selected ? selectedChipFg : unselectedChipFg;
                            return Semantics(
                              button: true,
                              selected: selected,
                              child: Material(
                                color: selected
                                    ? selectedChipBg
                                    : unselectedChipBg,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: selected
                                        ? selectedChipBorder
                                        : unselectedChipBorder,
                                    width: selected ? 1.1 : 0.8,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () {
                                    setState(() {
                                      _delayMinMin = minM;
                                      _delayMaxMin = maxM;
                                    });
                                    _loadPreview();
                                  },
                                  child: Container(
                                    constraints:
                                        const BoxConstraints(minHeight: 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 6,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      lbl,
                                      textAlign: TextAlign.center,
                                      style: chipLabelStyle.copyWith(
                                        fontSize: 11.5,
                                        color: fg,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        height: 1.2,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }

                          final startHourField = buildLabeledField(
                            'С часа',
                            DropdownButtonFormField<int>(
                              initialValue: _workStartHour,
                              isExpanded: true,
                              isDense: true,
                              style: dropdownTextStyle,
                              iconEnabledColor: secondaryTextColor,
                              decoration: buildDropdownDecoration(),
                              items: [
                                for (int h = 6; h <= 14; h++)
                                  DropdownMenuItem(
                                    value: h,
                                    child: Text(
                                      '${h.toString().padLeft(2, '0')}:00',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v == null || v >= _workEndHour) return;
                                setState(() => _workStartHour = v);
                                _loadPreview();
                              },
                            ),
                          );

                          final endHourField = buildLabeledField(
                            'До часа',
                            DropdownButtonFormField<int>(
                              initialValue: _workEndHour,
                              isExpanded: true,
                              isDense: true,
                              style: dropdownTextStyle,
                              iconEnabledColor: secondaryTextColor,
                              decoration: buildDropdownDecoration(),
                              items: [
                                for (int h = 15; h <= 22; h++)
                                  DropdownMenuItem(
                                    value: h,
                                    child: Text(
                                      '${h.toString().padLeft(2, '0')}:00',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v == null || v <= _workStartHour) {
                                  return;
                                }
                                setState(() => _workEndHour = v);
                                _loadPreview();
                              },
                            ),
                          );

                          final dailyLimitField = buildLabeledField(
                            'Лимит / сутки',
                            DropdownButtonFormField<int>(
                              initialValue: _dailyLimit,
                              isExpanded: true,
                              isDense: true,
                              style: dropdownTextStyle,
                              iconEnabledColor: secondaryTextColor,
                              decoration: buildDropdownDecoration(),
                              items: const [
                                DropdownMenuItem(
                                  value: 10,
                                  child: Text(
                                    '10 / сут',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 15,
                                  child: Text(
                                    '15 / сут',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 20,
                                  child: Text(
                                    '20 / сут (рек.)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 35,
                                  child: Text(
                                    '35 / сут',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 50,
                                  child: Text(
                                    '50 / сут',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() => _dailyLimit = v);
                                _loadPreview();
                              },
                            ),
                          );

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Icon(
                                      _instantMode
                                          ? Icons.bolt_rounded
                                          : Icons.shield_rounded,
                                      size: 18,
                                      color: _instantMode
                                          ? warnTextColor
                                          : safeAccentColor,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      _instantMode
                                          ? 'Мгновенный режим отправки'
                                          : 'Безопасный режим и расписание (антибан)',
                                      style: cardTitleStyle,
                                    ),
                                  ),
                                ],
                              ),
                              if (_instantMode) ...[
                                const SizedBox(height: 8),
                                Container(
                                  key: const Key('wa_instant_mode_banner'),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color:
                                        AppTheme.orange(context).withAlpha(22),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AppTheme.orange(context)
                                          .withAlpha(110),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Сообщения уйдут сразу всем выбранным ($totalRecipients адр.) без пауз 25–65 мин, без рабочего окна и без двухшагового приветствия. Отписанные контакты всё равно исключаются.',
                                        style: noteTextStyle.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      TextButton.icon(
                                        key: const Key('wa_switch_to_safe_btn'),
                                        onPressed: () {
                                          setState(() => _instantMode = false);
                                          _loadPreview();
                                        },
                                        icon: Icon(
                                          Icons.shield_rounded,
                                          size: 16,
                                          color: safeAccentColor,
                                        ),
                                        label: Text(
                                          'Переключить на безопасную рассылку',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: safeAccentColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else ...[
                                const SizedBox(height: 10),
                                IosSegmentedControl<String>(
                                  segments: {
                                    'two_step': '2 шага',
                                    'opted_in_only':
                                        _allowGisOwnerMatchWithoutConsent
                                            ? 'Согласие или ГИС'
                                            : 'Только с согласием',
                                  },
                                  selected: _safeMode,
                                  columns: isCompact ? 1 : null,
                                  unselectedTextColor: secondaryTextColor,
                                  onChanged: (val) {
                                    setState(() {
                                      _safeMode = val;
                                      if (val != 'two_step') {
                                        _forceGreeting = false;
                                      }
                                    });
                                    _loadPreview();
                                  },
                                ),
                                const SizedBox(height: 10),
                                if (_allowGisOwnerMatchWithoutConsent)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Text(
                                      _useGreeting
                                          ? 'Номерам ГИС без согласия сначала уйдёт приветствие. Совпадение квартиры и ФИО не подтверждает принадлежность номера.'
                                          : 'При совпадении квартиры и ФИО номера ГИС получат основное сообщение без согласия и ответа. Совпадение не подтверждает принадлежность номера.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.38,
                                        fontWeight: FontWeight.w500,
                                        color: warnTextColor,
                                      ),
                                    ),
                                  ),
                                if (_isPayment)
                                  Text(
                                    _safeMode == 'two_step'
                                        ? 'Сначала спросим у новых контактов согласие. После ответа «Да» сообщение с оплатой встанет в ту же очередь.'
                                        : 'Отправим только контактам с согласием. Дополнительные номера и прямая отправка по совпадению в ГИС отключены.',
                                    style: switchSubStyle,
                                  ),
                                if (!_isPayment && _safeMode == 'two_step') ...[
                                  Text(
                                    'Шаг 1. Приветствие',
                                    style: sectionLabelStyle,
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    key: const Key('wa_greeting_input'),
                                    controller: _greetingCtrl,
                                    readOnly:
                                        _campaignPurpose == 'collect_dossier',
                                    maxLines: 5,
                                    minLines: 3,
                                    onChanged: (_) => _onTemplateChanged(),
                                    decoration: InputDecoration(
                                      helperText:
                                          'Для новых контактов. Не добавляйте ссылки.',
                                      helperStyle: helperTextStyle,
                                      helperMaxLines: 3,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: noteBoxBg,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: noteBoxBorder),
                                    ),
                                    child: Text(
                                      'Если ответит, что квартирант / снимает — запросим номер собственника (долг не отправим). '
                                      'На короткое «Нет» — уточним, снимает или ошибочный номер. '
                                      'На «продал / ошиблись / не живу» — извинение и передача оператору. '
                                      'На любой другой ответ уйдёт основное сообщение без повторного приветствия.',
                                      style: noteTextStyle,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SwitchListTile.adaptive(
                                    key: const Key('wa_force_greeting_switch'),
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    value: _forceGreeting,
                                    onChanged: (v) {
                                      setState(() => _forceGreeting = v);
                                      _loadPreview();
                                    },
                                    title: Text(
                                      'Отправлять Шаг 1 даже подтверждённым',
                                      style: switchTitleStyle,
                                    ),
                                    subtitle: Text(
                                      'Подтверждённые контакты обычно получают сразу Шаг 2 с «Здравствуйте!». Включите, чтобы сначала снова уточнить собственника.',
                                      style: switchSubStyle,
                                    ),
                                  ),
                                  if (_activeGreetingWarnings.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      key: const Key('wa_greeting_warning_box'),
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: errorBg,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: errorBorder),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            Icons.warning_amber_rounded,
                                            size: 17,
                                            color: errorFg,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              _activeGreetingWarnings
                                                  .join('\n'),
                                              style: TextStyle(
                                                fontSize: 12,
                                                height: 1.35,
                                                fontWeight: FontWeight.w600,
                                                color: errorFg,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                ],

                                // Случайная пауза (мин–макс)
                                Text(
                                  'Случайная пауза между сообщениями:',
                                  style: sectionLabelStyle,
                                ),
                                const SizedBox(height: 6),
                                if (isCompact)
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          flex: 10,
                                          child: buildCompactPauseTile(
                                            15,
                                            35,
                                            '15–35 мин',
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          flex: 14,
                                          child: buildCompactPauseTile(
                                            25,
                                            65,
                                            '25–65 мин (рек.)',
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          flex: 10,
                                          child: buildCompactPauseTile(
                                            45,
                                            90,
                                            '45–90 мин',
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      for (final (minM, maxM, lbl) in const [
                                        (15, 35, '15–35 мин'),
                                        (25, 65, '25–65 мин (рек.)'),
                                        (45, 90, '45–90 мин'),
                                      ])
                                        ChoiceChip(
                                          label: Text(
                                            lbl,
                                            style: chipLabelStyle.copyWith(
                                              color: (_delayMinMin == minM &&
                                                      _delayMaxMin == maxM)
                                                  ? selectedChipFg
                                                  : unselectedChipFg,
                                              fontWeight:
                                                  (_delayMinMin == minM &&
                                                          _delayMaxMin == maxM)
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          selected: _delayMinMin == minM &&
                                              _delayMaxMin == maxM,
                                          selectedColor: selectedChipBg,
                                          backgroundColor: unselectedChipBg,
                                          checkmarkColor: selectedChipFg,
                                          visualDensity: compactChipDensity,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          shape: chipShape,
                                          side: BorderSide(
                                            color: (_delayMinMin == minM &&
                                                    _delayMaxMin == maxM)
                                                ? selectedChipBorder
                                                : unselectedChipBorder,
                                          ),
                                          onSelected: (_) {
                                            setState(() {
                                              _delayMinMin = minM;
                                              _delayMaxMin = maxM;
                                            });
                                            _loadPreview();
                                          },
                                        ),
                                    ],
                                  ),
                                const SizedBox(height: 12),

                                // Рабочее окно и дневной лимит
                                if (isCompact) ...[
                                  Row(
                                    children: [
                                      Expanded(child: startHourField),
                                      const SizedBox(width: 8),
                                      Expanded(child: endHourField),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  dailyLimitField,
                                ] else
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 10,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 142,
                                        child: startHourField,
                                      ),
                                      SizedBox(
                                        width: 142,
                                        child: endHourField,
                                      ),
                                      SizedBox(
                                        width: 186,
                                        child: dailyLimitField,
                                      ),
                                    ],
                                  ),
                                const SizedBox(height: 8),
                                Text(
                                  _isPayment
                                      ? 'После каждых 5–8 сообщений делаем перерыв на 40–90 минут.'
                                      : 'Пакетная передышка: каждые 5–8 сообщ. пауза 40–90 мин · Ответы абонентам (Шаг 2) уходят через 15–60 сек сразу.',
                                  style: switchSubStyle,
                                ),
                                const SizedBox(height: 4),
                                SwitchListTile.adaptive(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    'Пропускать выходные (Сб–Вс)',
                                    style: switchPlainTitleStyle,
                                  ),
                                  value: _skipWeekends,
                                  onChanged: (v) {
                                    setState(() => _skipWeekends = v);
                                    _loadPreview();
                                  },
                                ),
                                SwitchListTile.adaptive(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    'Отправлять подтверждение при «стоп»',
                                    style: switchPlainTitleStyle,
                                  ),
                                  value: _sendStopConfirmation,
                                  onChanged: (v) =>
                                      setState(() => _sendStopConfirmation = v),
                                ),
                              ],

                              // Дополнительные контакты лицевого счёта.
                              if (!_isPayment) SwitchListTile.adaptive(
                                key:
                                    const Key('wa_include_extra_phones_switch'),
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(
                                  'Включать дополнительные номера',
                                  style: switchTitleStyle,
                                ),
                                subtitle: Text(
                                  'В том числе из ГИС ЖКХ при совпадении адреса и ФИО. Если прямая отправка ниже выключена, нужно согласие на конкретный номер в этой организации. Отписанные номера исключаются. '
                                  'Если основного номера нет, один подходящий дополнительный контакт может быть выбран и при выключенной опции.',
                                  style: switchSubStyle,
                                ),
                                value: _includeExtraPhones,
                                onChanged: (v) {
                                  setState(() => _includeExtraPhones = v);
                                  _loadPreview();
                                },
                              ),

                              if (!_isPayment) SwitchListTile.adaptive(
                                key: const Key('wa_allow_gis_direct_switch'),
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(
                                  'Без согласия по совпадению ГИС (адрес + ФИО) в этой рассылке',
                                  style: switchTitleStyle,
                                ),
                                subtitle: Text(
                                  '${_gisOverride == null ? 'Применяется настройка организации.' : 'Выбор только для этой рассылки.'} '
                                  'Совпадение не подтверждает принадлежность номера. Отписанные исключаются.',
                                  style: switchSubStyle,
                                ),
                                value: _allowGisOwnerMatchWithoutConsent,
                                onChanged: (v) {
                                  setState(() => _gisOverride = v);
                                  _loadPreview();
                                },
                              ),

                              // Dry-run switch
                              SwitchListTile.adaptive(
                                key: const Key('wa_dry_run_switch'),
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(
                                  'Dry-run (тестовый режим без реальной отправки)',
                                  style: switchTitleStyle,
                                ),
                                subtitle: Text(
                                  'Очередь, паузы и Spintax работают полностью, события пишутся в журнал',
                                  style: switchSubStyle,
                                ),
                                value: _dryRun,
                                onChanged: (v) => setState(() => _dryRun = v),
                              ),

                              if (_preview != null) ...[
                                Divider(height: 14, color: dividerColor),
                                Container(
                                  key: const Key('wa_schedule_estimate_card'),
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accent(context)
                                        .withAlpha(isDark ? 24 : 16),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AppTheme.accent(context)
                                          .withAlpha(isDark ? 70 : 45),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (_preview!.scheduleEstimate != null)
                                        Text(
                                          'Прогноз завершения: ${_formatEstimateFinish(_preview!.scheduleEstimate!)}',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: tokenTextColor,
                                          ),
                                        ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Новых: ${_preview!.coldCount} · С согласием: ${_preview!.optedInCount}'
                                        '${_preview!.gisOwnerMatchCount > 0 ? ' · По ГИС (адрес+ФИО): ${_preview!.gisOwnerMatchCount}' : ''}'
                                        '${_preview!.unsubscribedCount > 0 ? ' · Отписаны (исключены): ${_preview!.unsubscribedCount}' : ''}',
                                        style: switchSubStyle,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Живой предпросмотр
                    Builder(
                      builder: (context) {
                        final previewCardBg = isDark
                            ? const Color(0xFF0F352E)
                            : const Color(0xFFE9F8DF);
                        final previewCardBorder = isDark
                            ? const Color(0xFF2A6B5C)
                            : const Color(0xFF9FD88A);
                        final previewHeaderFg = isDark
                            ? const Color(0xFFD1FAE5)
                            : const Color(0xFF0A4D43);
                        final previewStep1Fg = isDark
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFF0B4AA2);
                        final previewStep2Fg = isDark
                            ? const Color(0xFFA7F3D0)
                            : const Color(0xFF0A4D43);
                        final previewBodyFg = isDark
                            ? const Color(0xFFF8FAFC)
                            : const Color(0xFF111827);
                        final previewDividerColor = isDark
                            ? Colors.white.withAlpha(36)
                            : const Color(0xFF0A4D43).withAlpha(46);

                        final gisWarnBg = isDark
                            ? const Color(0xFF332412)
                            : const Color(0xFFFFF7E6);
                        final gisWarnBorder = isDark
                            ? const Color(0xFFF59E0B).withAlpha(140)
                            : const Color(0xFFD97706).withAlpha(140);
                        final gisWarnFg = isDark
                            ? const Color(0xFFFDE68A)
                            : const Color(0xFF8A3C00);

                        final excludedBg = isDark
                            ? const Color(0xFF1E2430)
                            : const Color(0xFFF3F4F6);
                        final excludedBorder = isDark
                            ? const Color(0xFF475569)
                            : const Color(0xFFCBD5E1);
                        final excludedFg = isDark
                            ? const Color(0xFFE2E8F0)
                            : const Color(0xFF1F2937);
                        final excludedUnsubIcon = isDark
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFF991B1B);

                        final sectionTitle =
                            (theme.textTheme.titleSmall ?? const TextStyle())
                                .copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: sectionTitleColor,
                        );
                        final sampleHeaderStyle =
                            (theme.textTheme.bodyMedium ?? const TextStyle())
                                .copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.32,
                          color: previewHeaderFg,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        );
                        final step1Style =
                            (theme.textTheme.labelMedium ?? const TextStyle())
                                .copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          color: previewStep1Fg,
                        );
                        final step2Style =
                            (theme.textTheme.labelMedium ?? const TextStyle())
                                .copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          color: previewStep2Fg,
                        );
                        final bodyStyle =
                            (theme.textTheme.bodyMedium ?? const TextStyle())
                                .copyWith(
                          fontSize: 13,
                          height: 1.38,
                          color: previewBodyFg,
                        );

                        Widget buildGisNotice(String text) {
                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: gisWarnBg,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: gisWarnBorder),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    Icons.info_outline_rounded,
                                    size: 15,
                                    color: gisWarnFg,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    text,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      height: 1.35,
                                      color: gisWarnFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Предпросмотр сообщений',
                                    style: sectionTitle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton.icon(
                                  key: const Key('wa_refresh_preview'),
                                  onPressed: _previewLoading || _sending
                                      ? null
                                      : _loadPreview,
                                  style: TextButton.styleFrom(
                                    foregroundColor: tokenTextColor,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    minimumSize: const Size(0, 36),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Обновить',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (_previewLoading)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            else if (_preview != null &&
                                _preview!.samples.isNotEmpty) ...[
                              if (_preview!.samples.length < totalRecipients)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'Показано ${_preview!.samples.length} из $totalRecipients получателей',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: secondaryTextColor,
                                    ),
                                  ),
                                ),
                              ..._preview!.samples.map((s) {
                                // Старые серверы присылали и исключённые номера.
                                if (s.waUnsubscribed ||
                                    (_effectiveSendMode == 'opted_in_only' &&
                                        !s.waOptedIn &&
                                        !s.gisOwnerMatchDirect)) {
                                  return Container(
                                    width: double.infinity,
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: excludedBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: excludedBorder),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 1),
                                          child: Icon(
                                            Icons.block_rounded,
                                            size: 16,
                                            color: s.waUnsubscribed
                                                ? excludedUnsubIcon
                                                : secondaryTextColor,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            s.waUnsubscribed
                                                ? 'Отписка. Номер исключён из рассылки.'
                                                : 'Нет согласия. Номер исключён из рассылки.',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              height: 1.32,
                                              color: excludedFg,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: previewCardBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: previewCardBorder,
                                      width: 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${s.fio ?? 'Абонент'} · ${s.phoneDisplay ?? s.phone}',
                                        style: sampleHeaderStyle,
                                      ),
                                      if (s.greetingMessage != null &&
                                          s.greetingMessage!
                                              .trim()
                                              .isNotEmpty) ...[
                                        if (s.gisOwnerMatchDirect &&
                                            !s.waOptedIn)
                                          buildGisNotice(
                                            'Совпадение ГИС без согласия. Сначала уйдёт приветствие.',
                                          ),
                                        const SizedBox(height: 8),
                                        Text(
                                          _isPayment ? 'Шаг 1. Запрос согласия' : 'Шаг 1 (вопрос по адресу):',
                                          style: step1Style,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          s.greetingMessage!,
                                          style: bodyStyle,
                                        ),
                                        Divider(
                                          height: 16,
                                          color: previewDividerColor,
                                        ),
                                        Text(
                                          _isPayment ? 'Шаг 2. В очередь после ответа «Да»' : 'Шаг 2 (после ответа абонента):',
                                          style: step2Style,
                                        ),
                                        const SizedBox(height: 3),
                                      ] else if (_effectiveSendMode ==
                                              'two_step' &&
                                          s.waOptedIn) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          _isPayment
                                              ? 'Согласие есть. Основное сообщение отправим по очереди.'
                                              : 'Уже подтверждённый контакт — уйдёт сразу основное сообщение:',
                                          style: step2Style.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                      ] else if (s.gisOwnerMatchDirect &&
                                          !s.waOptedIn) ...[
                                        buildGisNotice(
                                          'Совпадение ГИС (адрес + ФИО) — уйдёт сразу основное сообщение без согласия и ответа:',
                                        ),
                                        const SizedBox(height: 6),
                                      ] else
                                        const SizedBox(height: 6),
                                      Text(
                                        s.renderedMessage,
                                        style: bodyStyle,
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],
                        );
                      },
                    ),

                    if (!_isPayment && _error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: AppTheme.red(context),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ),
              if ((_preview?.gisOwnerMatchCount ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Номеров ГИС без согласия в рассылке — ${_preview!.gisOwnerMatchCount}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppTheme.orange(context)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('wa_launch_campaign_btn'),
                    onPressed: _canLaunch ? _launch : null,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            _instantMode
                                ? Icons.bolt_rounded
                                : Icons.shield_rounded,
                          ),
                    label: Text(_launchLabel(totalRecipients)),
                    style: FilledButton.styleFrom(
                      backgroundColor: (_dryRun || _instantMode)
                          ? AppTheme.orange(context)
                          : _kWaDarkGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
//  Лист детального журнала доставок кампании
// ============================================================================

class _WhatsappCampaignDetailSheet extends ConsumerStatefulWidget {
  final WidgetRef ref;
  final int campaignId;
  final String initialTitle;

  const _WhatsappCampaignDetailSheet({
    required this.ref,
    required this.campaignId,
    required this.initialTitle,
  });

  @override
  ConsumerState<_WhatsappCampaignDetailSheet> createState() =>
      _WhatsappCampaignDetailSheetState();
}

class _WhatsappCampaignDetailSheetState
    extends ConsumerState<_WhatsappCampaignDetailSheet>
    with RealtimeScreenMixin<_WhatsappCampaignDetailSheet> {
  int _version = 0;
  WhatsappCampaignDetail? _detail;
  bool _loading = true;
  bool _acting = false;
  String _detailTab = 'recipients'; // recipients | events
  String? _statusFilter;

  @override
  void initState() {
    super.initState();
    subscribeRealtime(const {'whatsapp_campaign'}, readsFromServer: true, onEvents: (_) => _load());
    _load();
  }

  Future<void> _load() async {
    final version = ++_version;
    if (_detail == null) setState(() => _loading = true);
    try {
      final d = await widget.ref
          .read(whatsappBroadcastServiceProvider)
          .getCampaignDetail(
            widget.campaignId,
            statusFilter: _statusFilter,
            limit: 300,
          );
      if (!mounted || version != _version) return;
      setState(() {
        _detail = d;
        _loading = false;
      });
    } catch (_) {
      if (mounted && version == _version) setState(() => _loading = false);
    }
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_formatWaNetworkError(e, prefix: 'Ошибка')),
            backgroundColor: AppTheme.red(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  String _keepNumberSignTogether(String text) =>
      text.replaceAllMapped(RegExp(r'№\s+'), (_) => '№\u00A0');

  (String, Color) _recipientStatusPresentation(
    BuildContext context,
    String status,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return switch (status) {
      'sent' => (
          'Отправлено',
          isDark ? const Color(0xFF34D399) : const Color(0xFF0E6F63),
        ),
      'greeting_sent' => (
          'Ждёт ответ',
          isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC),
        ),
      'opted_in' => (
          'Подтвердил',
          isDark ? const Color(0xFF4ADE80) : const Color(0xFF157347),
        ),
      'wrong_address_reply' => (
          'Извинение (не собств.)',
          isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700),
        ),
      'tenant_reply' => (
          'Запрос номера собств.',
          isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700),
        ),
      'sending' => (
          'Отправляется...',
          isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC),
        ),
      'unsubscribed' => (
          'Отписался',
          isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700),
        ),
      'failed' => (
          'Ошибка',
          isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C),
        ),
      'cancelled' => (
          'Отменено',
          isDark ? const Color(0xFFCBD5E1) : const Color(0xFF4B5565),
        ),
      'skipped' => (
          'Пропущено',
          isDark ? const Color(0xFFCBD5E1) : const Color(0xFF4B5565),
        ),
      _ => (
          'В очереди',
          isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700),
        ),
    };
  }

  (String, Color) _eventPresentation(
    BuildContext context,
    String eventType,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final successColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF0E6F63);
    final errorColor =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C);
    final warningColor =
        isDark ? const Color(0xFFFDBA74) : const Color(0xFF9A4700);
    final infoColor =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC);
    final neutralColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF4B5565);

    return switch (eventType) {
      'completed' => ('Завершена', successColor),
      'main_sent' => ('Сообщение отправлено', successColor),
      'incoming_opt_in' => ('Подтверждение', successColor),
      'owner_phone_applied' => ('Номер обновлён', successColor),
      'resumed' => ('Возобновлена', successColor),
      'circuit_breaker' => ('Автопауза по ошибкам', errorColor),
      'send_error' => ('Ошибка отправки', errorColor),
      'stuck_sending_failed' => ('Таймаут отправки', errorColor),
      'incoming_stop' => ('Отписка', warningColor),
      'paused' => ('Пауза', warningColor),
      'daily_limit_reached' => ('Суточный лимит', warningColor),
      'batch_pause' => ('Пауза между партиями', warningColor),
      'greeting_expired' => ('Нет ответа', warningColor),
      'incoming_wrong_address' => ('Неверный адрес', warningColor),
      'incoming_tenant' => ('Ответ квартиранта', warningColor),
      'incoming_tenant_followup' => ('Уточнение квартиранта', warningColor),
      'incoming_bare_no' => ('Отказ абонента', warningColor),
      'owner_phone_reverted' => ('Откат номера', warningColor),
      'cancelled' => ('Отменена', neutralColor),
      'skipped_unsubscribed' => ('Пропущен (отписан)', neutralColor),
      'skipped_cold' => ('Пропущен (не подтв.)', neutralColor),
      'skipped_contact' => ('Контакт пропущен', neutralColor),
      'skipped_gis_contact' => ('Контакт ГИС пропущен', neutralColor),
      'skipped_reactive_reply' => ('Ответ пропущен', neutralColor),
      'created' => ('Создана', infoColor),
      'waiting_replies' => ('Ожидание ответов', infoColor),
      'greeting_sent' => ('Приветствие отправлено', infoColor),
      'retry_failed' => ('Повтор ошибок', infoColor),
      'step2_retry_scheduled' => ('Повтор шага 2', infoColor),
      'wrong_address_apology_sent' => ('Отправлено извинение', infoColor),
      'tenant_owner_phone_asked' => ('Запрос номера собств.', infoColor),
      'dry_run_greeting_sent' => ('Тест: приветствие', infoColor),
      'dry_run_main_sent' => ('Тест: сообщение', infoColor),
      'dry_run_wrong_address_apology_sent' => ('Тест: извинение', infoColor),
      'dry_run_tenant_owner_phone_asked' => ('Тест: запрос номера', infoColor),
      _ => (eventType, infoColor),
    };
  }

  String _formatEventTime(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}.${two(dt.month)} ${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  Widget _buildRecipientPhone(
    String phone,
    TextStyle phoneStyle,
    Color iconColor,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.phone_outlined, size: 13.5, color: iconColor),
        const SizedBox(width: 4),
        Flexible(child: Text(phone, style: phoneStyle)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final detail = _detail;
    final camp = detail?.campaign;

    final secondaryTextColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4554);
    final errorTextColor =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C);
    final errorBgColor =
        isDark ? const Color(0xFF361D22) : const Color(0xFFFEF2F2);
    final errorBorderColor =
        isDark ? const Color(0xFFFF8A80).withAlpha(90) : const Color(0xFFFCA5A5);

    final baseTitleStyle =
        (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      height: 1.24,
      color: cs.onSurface,
    );
    final chipBaseStyle =
        (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    final selectedChipBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final selectedChipFg =
        isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0B3D91);
    final selectedChipBorder = isDark
        ? const Color(0xFF60A5FA).withAlpha(160)
        : const Color(0xFF3B82F6).withAlpha(150);
    final unselectedChipBg =
        isDark ? const Color(0xFF1C2331) : cs.surface;
    final unselectedChipFg =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937);
    final unselectedChipBorder =
        cs.outline.withAlpha(isDark ? 120 : 105);

    final recipientTitleStyle =
        (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      fontSize: 13.5,
      height: 1.28,
      color: cs.onSurface,
    );
    final recipientPhoneStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w600,
      fontSize: 12.5,
      height: 1.28,
      color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1F2937),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final recipientMetaStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      height: 1.32,
      color: secondaryTextColor,
    );
    final recipientErrorStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.32,
      color: errorTextColor,
    );
    final eventTimeStyle =
        (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.25,
      color: secondaryTextColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final eventMessageStyle =
        (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: 13,
      height: 1.35,
      color: cs.onSurface,
    );
    final headerBtnStyle = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (ctx, scrollCtrl) => LayoutBuilder(
        builder: (layoutCtx, constraints) {
          final sheetWidth = constraints.maxWidth;
          final isCompact = sheetWidth < 460;
          final titleStyle = baseTitleStyle.copyWith(
            fontSize: isCompact ? 15.5 : 17,
          );
          final maxPillWidth =
              ((sheetWidth - 56) * 0.48).clamp(96.0, 220.0);

          return Container(
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(26)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      isCompact ? 10 : 12,
                      8,
                      6,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(top: isCompact ? 5 : 6),
                            child: Text(
                              _keepNumberSignTogether(
                                camp?.title ?? widget.initialTitle,
                              ),
                              style: titleStyle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed: _load,
                          tooltip: 'Обновить',
                          style: headerBtnStyle,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          tooltip: 'Закрыть',
                          style: headerBtnStyle,
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  if (camp != null) ...[
                    if (camp.isPaused &&
                        camp.pauseReason != null &&
                        camp.pauseReason!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.red(context).withAlpha(20),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.red(context).withAlpha(90),
                            ),
                          ),
                          child: Text(
                            camp.pauseReason!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.red(context),
                            ),
                          ),
                        ),
                      ),
                    if (camp.isActive || camp.isPaused)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Row(
                          children: [
                            if (camp.isActive)
                              OutlinedButton.icon(
                                onPressed: _acting
                                    ? null
                                    : () => _runAction(
                                          () => widget.ref
                                              .read(
                                                whatsappBroadcastServiceProvider,
                                              )
                                              .pauseCampaign(camp.id),
                                        ),
                                icon:
                                    const Icon(Icons.pause_rounded, size: 17),
                                label: const Text('Пауза'),
                              ),
                            if (camp.isPaused)
                              FilledButton.tonalIcon(
                                onPressed: _acting
                                    ? null
                                    : () => _runAction(
                                          () => widget.ref
                                              .read(
                                                whatsappBroadcastServiceProvider,
                                              )
                                              .resumeCampaign(camp.id),
                                        ),
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 17,
                                ),
                                label: const Text('Продолжить'),
                              ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: _acting
                                  ? null
                                  : () => _runAction(
                                        () => widget.ref
                                            .read(
                                              whatsappBroadcastServiceProvider,
                                            )
                                            .cancelCampaign(camp.id),
                                      ),
                              icon: const Icon(
                                Icons.stop_circle_outlined,
                                size: 17,
                              ),
                              label: const Text('Остановить'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.red(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: IosSegmentedControl<String>(
                      segments: {
                        'recipients':
                            'Получатели${detail != null ? ' (${detail.recipientsTotal})' : ''}',
                        'events':
                            'События${detail != null ? ' (${detail.events.length})' : ''}',
                      },
                      selected: _detailTab,
                      unselectedTextColor: secondaryTextColor,
                      onChanged: (v) => setState(() => _detailTab = v),
                    ),
                  ),
                  Expanded(
                    child: _detailTab == 'events'
                        ? (_loading
                            ? const Center(child: CircularProgressIndicator())
                            : (detail == null || detail.events.isEmpty)
                                ? Center(
                                    child: Text(
                                      'Событий пока нет',
                                      style: recipientMetaStyle,
                                    ),
                                  )
                                : Scrollbar(
                                    controller: scrollCtrl,
                                    child: ListView.separated(
                                      controller: scrollCtrl,
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        4,
                                        16,
                                        24,
                                      ),
                                      itemCount: detail.events.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 8),
                                      itemBuilder: (_, idx) {
                                        final ev = detail.events[idx];
                                        final (evLabel, evColor) =
                                            _eventPresentation(
                                          context,
                                          ev.eventType,
                                        );
                                        final evTime = ev.createdAt != null
                                            ? _formatEventTime(ev.createdAt!)
                                            : null;
                                        return IosGlassCard(
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              SizedBox(
                                                width: double.infinity,
                                                child: Wrap(
                                                  alignment: WrapAlignment
                                                      .spaceBetween,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  spacing: 8,
                                                  runSpacing: 4,
                                                  children: [
                                                    IosStatusPill(
                                                      label: evLabel,
                                                      color: evColor,
                                                      maxLines: null,
                                                    ),
                                                    if (evTime != null)
                                                      Text(
                                                        evTime,
                                                        style: eventTimeStyle,
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                ev.message,
                                                style: eventMessageStyle,
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ))
                        : Scrollbar(
                            controller: scrollCtrl,
                            child: CustomScrollView(
                              controller: scrollCtrl,
                              slivers: [
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    8,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 5,
                                      children: [
                                        for (final (code, lbl) in const [
                                          (null, 'Все'),
                                          ('queued', 'В очереди'),
                                          ('greeting_sent', 'Ждут ответ'),
                                          ('opted_in', 'Подтвердили'),
                                          ('sent', 'Отправлено'),
                                          ('unsubscribed', 'Отписались'),
                                          ('failed', 'Ошибки'),
                                          ('skipped', 'Пропущено'),
                                        ])
                                          ChoiceChip(
                                            label: Text(
                                              lbl,
                                              style: chipBaseStyle.copyWith(
                                                color: _statusFilter == code
                                                    ? selectedChipFg
                                                    : unselectedChipFg,
                                                fontWeight:
                                                    _statusFilter == code
                                                        ? FontWeight.w600
                                                        : FontWeight.w500,
                                              ),
                                            ),
                                            selected: _statusFilter == code,
                                            selectedColor: selectedChipBg,
                                            backgroundColor: unselectedChipBg,
                                            checkmarkColor: selectedChipFg,
                                            visualDensity:
                                                const VisualDensity(
                                              horizontal: -2,
                                              vertical: -2,
                                            ),
                                            materialTapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 3,
                                            ),
                                            labelPadding:
                                                const EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                            ),
                                            side: BorderSide(
                                              color: _statusFilter == code
                                                  ? selectedChipBorder
                                                  : unselectedChipBorder,
                                            ),
                                            onSelected: (_) {
                                              setState(
                                                () => _statusFilter = code,
                                              );
                                              _load();
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_loading)
                                  const SliverFillRemaining(
                                    hasScrollBody: false,
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  )
                                else if (detail == null ||
                                    detail.recipients.isEmpty)
                                  const SliverFillRemaining(
                                    hasScrollBody: false,
                                    child: Center(child: Text('Записей нет')),
                                  )
                                else
                                  SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      24,
                                    ),
                                    sliver: SliverList.separated(
                                      itemCount: detail.recipients.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 8),
                                      itemBuilder: (_, idx) {
                                        final r = detail.recipients[idx];
                                        final (lbl, clr) =
                                            _recipientStatusPresentation(
                                          context,
                                          r.status,
                                        );
                                        final fioText =
                                            _keepNumberSignTogether(
                                          r.fio ?? 'Абонент',
                                        );
                                        final rawPhone =
                                            (r.phoneDisplay ?? r.phone).trim();
                                        return IosGlassCard(
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Expanded(
                                                    child: isCompact
                                                        ? Text(
                                                            fioText,
                                                            style:
                                                                recipientTitleStyle,
                                                          )
                                                        : Wrap(
                                                            spacing: 12,
                                                            runSpacing: 4,
                                                            crossAxisAlignment:
                                                                WrapCrossAlignment
                                                                    .center,
                                                            children: [
                                                              Text(
                                                                fioText,
                                                                style:
                                                                    recipientTitleStyle,
                                                              ),
                                                              if (rawPhone
                                                                  .isNotEmpty)
                                                                _buildRecipientPhone(
                                                                  rawPhone,
                                                                  recipientPhoneStyle,
                                                                  secondaryTextColor,
                                                                ),
                                                            ],
                                                          ),
                                                  ),
                                                  SizedBox(
                                                    width: isCompact ? 10 : 12,
                                                  ),
                                                  ConstrainedBox(
                                                    constraints: BoxConstraints(
                                                      maxWidth: maxPillWidth,
                                                    ),
                                                    child: IosStatusPill(
                                                      label: lbl,
                                                      color: clr,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (isCompact &&
                                                  rawPhone.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                _buildRecipientPhone(
                                                  rawPhone,
                                                  recipientPhoneStyle,
                                                  secondaryTextColor,
                                                ),
                                              ],
                                              if (r.address != null &&
                                                  r.address!.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Wrap(
                                                  spacing: 12,
                                                  runSpacing: 2,
                                                  children: [
                                                    Text(
                                                      'Л/С ${r.accountNumber ?? '—'}',
                                                      style: recipientMetaStyle
                                                          .copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                    Text(
                                                      _keepNumberSignTogether(
                                                        r.address!,
                                                      ),
                                                      style: recipientMetaStyle,
                                                    ),
                                                  ],
                                                ),
                                              ],
                                              if (r.errorMessage != null &&
                                                  r.errorMessage!
                                                      .isNotEmpty) ...[
                                                const SizedBox(height: 6),
                                                Container(
                                                  width: double.infinity,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 9,
                                                    vertical: 6,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: errorBgColor,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      8,
                                                    ),
                                                    border: Border.all(
                                                      color: errorBorderColor,
                                                      width: 0.7,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(top: 1.5),
                                                        child: Icon(
                                                          Icons
                                                              .error_outline_rounded,
                                                          size: 14,
                                                          color: errorTextColor,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Expanded(
                                                        child: Text(
                                                          r.errorMessage!,
                                                          style:
                                                              recipientErrorStyle,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}


// ============================================================================
//  Модальный лист настройки прокси для WhatsApp (смена на лету при истечении)
// ============================================================================

class _ParsedProxyPreview {
  final bool valid;
  final bool isWarning;
  final String? schemeLabel;
  final String? hostPort;
  final String? username;
  final String? message;

  const _ParsedProxyPreview({
    required this.valid,
    this.isWarning = false,
    this.schemeLabel,
    this.hostPort,
    this.username,
    this.message,
  });
}

class _WhatsappProxySheet extends StatefulWidget {
  final WidgetRef ref;
  final WhatsappProxyConfig? initialProxy;

  const _WhatsappProxySheet({
    required this.ref,
    this.initialProxy,
  });

  @override
  State<_WhatsappProxySheet> createState() => _WhatsappProxySheetState();
}

class _WhatsappProxySheetState extends State<_WhatsappProxySheet> {
  final TextEditingController _proxyCtrl = TextEditingController();
  WhatsappProxyConfig? _current;
  String _scheme = 'auto'; // auto | http | socks5
  bool _loading = false;
  bool _testing = false;
  bool _saving = false;
  bool _proxyConflict = false;
  bool _helpExpanded = false;
  String? _testSuccess;
  String? _error;

  @override
  void initState() {
    super.initState();
    _current = widget.initialProxy;
    _refreshCurrent();
  }

  @override
  void dispose() {
    _proxyCtrl.dispose();
    super.dispose();
  }

  _ParsedProxyPreview? _inspectInput(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    final lower = s.toLowerCase();
    // 1. Telegram MTproto защита (частая ошибка при покупке прокси)
    if (lower.startsWith('tg://') ||
        lower.contains('t.me/proxy') ||
        lower.contains('secret=') ||
        lower.contains('mtproto')) {
      return const _ParsedProxyPreview(
        valid: false,
        isWarning: true,
        message:
            'Это Telegram MTproto прокси — он не подходит для WhatsApp. Нужен зарубежный IPv4 (SOCKS5 или HTTP/HTTPS).',
      );
    }

    // 2. IPv6 предупреждение
    if (s.contains('[') && s.contains(']') || RegExp(r'::').hasMatch(s)) {
      return const _ParsedProxyPreview(
        valid: false,
        isWarning: true,
        message:
            'Обнаружен IPv6-адрес. Для стабильной работы WhatsApp нужен зарубежный IPv4 прокси.',
      );
    }

    String defaultProtoLabel() => switch (_scheme) {
          'http' => 'HTTP(S)',
          'socks5' => 'SOCKS5',
          _ => 'Авто',
        };

    // 3. URL формат: socks5://user:pass@ip:port или http://user:pass@ip:port
    if (lower.startsWith('socks5://') ||
        lower.startsWith('socks5h://') ||
        lower.startsWith('http://') ||
        lower.startsWith('https://')) {
      final uri = Uri.tryParse(s);
      if (uri != null && uri.host.isNotEmpty && uri.port > 0 && uri.port <= 65535) {
        final proto = uri.scheme.startsWith('socks') ? 'SOCKS5' : 'HTTP(S)';
        String? user;
        if (uri.userInfo.isNotEmpty) {
          user = uri.userInfo.split(':').first;
        }
        return _ParsedProxyPreview(
          valid: true,
          schemeLabel: proto,
          hostPort: '${uri.host}:${uri.port}',
          username: (user != null && user.isNotEmpty) ? user : null,
        );
      }
      return const _ParsedProxyPreview(
        valid: false,
        isWarning: true,
        message: 'Проверьте URL прокси: ожидается socks5://логин:пароль@ip:порт',
      );
    }

    // 4. Формат login:pass@ip:port
    if (s.contains('@')) {
      final atIdx = s.lastIndexOf('@');
      final left = s.substring(0, atIdx).trim();
      final right = s.substring(atIdx + 1).trim();
      final hp = right.split(':');
      final port = hp.length == 2 ? int.tryParse(hp[1]) : null;
      if (hp.length == 2 && hp[0].isNotEmpty && port != null && port > 0 && port <= 65535) {
        final user = left.split(':').first.trim();
        return _ParsedProxyPreview(
          valid: true,
          schemeLabel: defaultProtoLabel(),
          hostPort: '${hp[0]}:$port',
          username: user.isNotEmpty ? user : null,
        );
      }
    }

    // 5. Формат ip:port:secret (MTproto в 3 поля с длинным секретом)
    final parts = s.split(':');
    if (parts.length == 3) {
      final port = int.tryParse(parts[1]);
      if (port != null && parts[2].length >= 16) {
        return const _ParsedProxyPreview(
          valid: false,
          isWarning: true,
          message:
              'Похоже на Telegram MTproto (3 поля с secret). Для WhatsApp нужен IPv4 формата ip:port:логин:пароль.',
        );
      }
    }

    // 6. Формат ip:port:login:pass (самый частый формат на px6.net и аналогах)
    if (parts.length >= 4) {
      final host = parts[0].trim();
      final port = int.tryParse(parts[1].trim());
      final user = parts[2].trim();
      if (host.isNotEmpty && port != null && port > 0 && port <= 65535) {
        return _ParsedProxyPreview(
          valid: true,
          schemeLabel: defaultProtoLabel(),
          hostPort: '$host:$port',
          username: user.isNotEmpty ? user : null,
        );
      }
    }

    // 7. Формат ip:port без пароля
    if (parts.length == 2) {
      final host = parts[0].trim();
      final port = int.tryParse(parts[1].trim());
      if (host.isNotEmpty && port != null && port > 0 && port <= 65535) {
        return _ParsedProxyPreview(
          valid: true,
          schemeLabel: defaultProtoLabel(),
          hostPort: '$host:$port',
        );
      }
    }

    return const _ParsedProxyPreview(
      valid: false,
      message: 'Укажите адрес с портом, например: 170.246.55.161:9084:логин:пароль',
    );
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = (data?.text ?? '').trim();
      if (raw.isEmpty) {
        if (!mounted) return;
        setState(() => _error = 'Буфер обмена пуст — сначала скопируйте строку прокси');
        return;
      }
      // Если скопировано несколько строк — ищем первую строку, похожую на прокси
      final lines = raw
          .split(RegExp(r'\r?\n'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      String chosen = lines.first;
      for (final line in lines) {
        final preview = _inspectInput(line);
        if (preview != null && preview.valid) {
          chosen = line;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _proxyCtrl.text = chosen;
        _proxyCtrl.selection = TextSelection.collapsed(offset: chosen.length);
        _error = null;
        _testSuccess = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось прочитать буфер обмена — вставьте вручную (Ctrl+V / Cmd+V)');
    }
  }

  Future<void> _refreshCurrent() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final cfg =
          await widget.ref.read(whatsappBroadcastServiceProvider).getProxyConfig();
      if (!mounted) return;
      setState(() {
        _current = cfg;
        _loading = false;
        _proxyConflict = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_proxyConflict) _error = 'Не удалось загрузить актуальные настройки прокси.';
      });
    }
  }

  Future<void> _testProxy() async {
    final input = _proxyCtrl.text.trim();
    if (input.isEmpty && _current?.configured != true) {
      setState(() => _error = 'Вставьте строку прокси для проверки');
      return;
    }
    setState(() {
      _testing = true;
      _error = null;
      _testSuccess = null;
    });
    try {
      final res =
          await widget.ref.read(whatsappBroadcastServiceProvider).testProxy(
                proxy: input.isNotEmpty ? input : null,
                scheme: _scheme,
              );
      if (!mounted) return;
      final latency = res['latency_ms'];
      final proto = (res['scheme'] ?? _scheme).toString().toUpperCase();
      final targetLabel = input.isNotEmpty ? 'Новый прокси работает' : 'Текущий прокси работает';
      setState(() {
        _testing = false;
        _testSuccess =
            '$targetLabel · WhatsApp доступен ($proto${latency != null ? ' · $latency мс' : ''})';
      });
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      if (!mounted) return;
      setState(() {
        _testing = false;
        _error = detail ?? 'Проверка не прошла: ${e.message}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _error = 'Ошибка проверки: $e';
      });
    }
  }

  Future<void> _save({bool clear = false}) async {
    if (_loading || _saving || _testing || _proxyConflict) return;
    final input = clear ? '' : _proxyCtrl.text.trim();
    if (!clear && input.isEmpty) {
      setState(() => _error = 'Вставьте новый прокси (например 170.246.55.161:9084:login:pass)');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _testSuccess = null;
    });
    try {
      await widget.ref.read(whatsappBroadcastServiceProvider).updateProxyConfig(
            proxy: input,
            scheme: _scheme,
            testBeforeSave: !clear,
            restartSession: true,
            ifUnmodifiedSince: _current?.updatedAt,
          );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      if (!mounted) return;
      setState(() {
        _saving = false;
        _proxyConflict = e.response?.statusCode == 409;
        _error = _proxyConflict ? null : detail ?? 'Не удалось сохранить прокси: ${e.message}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Ошибка сохранения: $e';
      });
    }
  }

  String _schemeHint() => switch (_scheme) {
        'http' => 'Принудительный HTTP(S)-туннель. Выбирайте, если провайдер выдал только HTTP-порт.',
        'socks5' => 'Принудительный SOCKS5. Подходит для большинства зарубежных IPv4 прокси.',
        _ => 'Рекомендуется: сервер сам определит SOCKS5 или HTTP(S) во время проверки.',
      };

  Widget _buildInfoChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    Color? color,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tint = color ?? cs.onSurface.withAlpha(185);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tint.withAlpha(24),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tint.withAlpha(65), width: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: tint),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: tint,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuideBullet(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String body,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bodyColor = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final titleColor = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 12.5,
                  height: 1.35,
                  color: bodyColor,
                ),
                children: [
                  TextSpan(
                    text: '$title: ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  TextSpan(text: body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final screenWidth = mq.size.width;
    final textScale = mq.textScaler.scale(1.0);
    final narrow = screenWidth < 380;
    final hPad = narrow ? 14.0 : 20.0;
    final bottomInset = mq.viewInsets.bottom;
    final maxSheetHeight = (mq.size.height - bottomInset) * 0.88;
    final inputText = _proxyCtrl.text.trim();
    final hasInput = inputText.isNotEmpty;
    final preview = _inspectInput(inputText);
    final isConfigured = _current?.configured == true;
    final sourceLabel = switch (_current?.source) {
      'org' => 'Личный прокси организации',
      'env' => 'Общий прокси сервера',
      _ => 'Не настроен',
    };

    final secondaryText = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final hintColor = isDark
        ? const Color(0xFFA8B4C4)
        : const Color(0xFF4B5565);
    final unselectedSegColor = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF3E4554);
    final actionBlue = isDark
        ? AppTheme.accent(context)
        : const Color(0xFF005FCC);
    final warningAccent = isDark
        ? AppTheme.orange(context)
        : const Color(0xFFB25900);
    final activeGreen = isDark ? _kWaGreen : const Color(0xFF146C2E);
    final saveGreenBg = const Color(0xFF0F766E);
    final buttonTextStyle = theme.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 600,
            maxHeight: maxSheetHeight.clamp(280.0, 760.0),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border(
                top: BorderSide(
                  color: (isDark ? Colors.white : Colors.black).withAlpha(22),
                  width: 0.8,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isDark ? 110 : 35),
                  blurRadius: 28,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Закреплённая шапка
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      12,
                      narrow ? 6 : 12,
                      10,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: cs.onSurface.withAlpha(55),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            IosSquircleIcon(
                              icon: Icons.vpn_lock_rounded,
                              color: _kWaDarkGreen,
                              size: narrow ? 36 : 42,
                            ),
                            SizedBox(width: narrow ? 10 : 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Прокси для WhatsApp',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontSize: narrow ? 16.5 : 17.5,
                                              fontWeight: FontWeight.w700,
                                              color: cs.onSurface,
                                            ),
                                      ),
                                      // Когда прокси не настроен, статус
                                      // подробно указан в карточке ниже —
                                      // не дублируем его и не сжимаем заголовок.
                                      if (!_loading && isConfigured)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: activeGreen.withAlpha(
                                              isDark ? 36 : 24,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              99,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: activeGreen,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                'Активен',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: activeGreen,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'QR-код, приём ответов и рассылка идут через защищённый туннель',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 12.5,
                                      height: 1.3,
                                      color: secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Закрыть',
                              constraints: narrow
                                  ? const BoxConstraints(
                                      minWidth: 40,
                                      minHeight: 40,
                                    )
                                  : null,
                              padding: narrow ? EdgeInsets.zero : null,
                              onPressed: () => Navigator.pop(context, false),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Прокручиваемое тело настроек и подсказок
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [

                    // Карточка текущего прокси
                    IosGlassCard(
                      tintColor: isConfigured
                          ? activeGreen
                          : warningAccent,
                      padding: const EdgeInsets.all(14),
                      child: _loading
                          ? const Row(
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text('Загружаем настройки прокси...'),
                                ),
                              ],
                            )
                          : isConfigured
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.verified_user_rounded,
                                          size: 16,
                                          color: activeGreen,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            sourceLabel,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (_current?.scheme != null &&
                                            _current!.scheme!.isNotEmpty)
                                          _buildInfoChip(
                                            context,
                                            icon: Icons.swap_horiz_rounded,
                                            label: _current!.scheme!.toUpperCase(),
                                            color: activeGreen,
                                          ),
                                        if (_current?.summary != null &&
                                            _current!.summary!.isNotEmpty)
                                          _buildInfoChip(
                                            context,
                                            icon: Icons.dns_rounded,
                                            label: _current!.summary!,
                                            color: actionBlue,
                                          ),
                                        if (_current?.username != null &&
                                            _current!.username!.isNotEmpty)
                                          _buildInfoChip(
                                            context,
                                            icon: Icons.person_outline_rounded,
                                            label: _current!.username!,
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      _current?.source == 'env'
                                          ? 'Используется общий прокси сервера. Чтобы назначить отдельный IP для этой организации — вставьте его ниже.'
                                          : 'Когда срок прокси истечёт, просто вставьте новую строку ниже — старый заменится без перезапуска сервера.',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontSize: 12.5,
                                        height: 1.35,
                                        color: secondaryText,
                                      ),
                                    ),
                                  ],
                                )
                              : Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: Icon(
                                        Icons.info_outline_rounded,
                                        size: 18,
                                        color: warningAccent,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Прокси пока не настроен',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: cs.onSurface,
                                                ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Без зарубежного IPv4 прокси (SOCKS5 или HTTP) QR-код WhatsApp может не загружаться.',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  fontSize: 12.5,
                                                  height: 1.35,
                                                  color: secondaryText,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                    ),
                    const SizedBox(height: 16),

                    // Шаг 1: ввод нового прокси
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '1. Строка нового прокси',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          key: const Key('wa_proxy_paste_btn'),
                          onPressed: (_testing || _saving) ? null : _pasteFromClipboard,
                          icon: const Icon(Icons.content_paste_rounded, size: 15),
                          label: Text(
                            'Вставить',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: actionBlue,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: actionBlue,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    TextField(
                      key: const Key('wa_proxy_input'),
                      controller: _proxyCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (_) => setState(() {
                        _error = null;
                        _testSuccess = null;
                      }),
                      style: const TextStyle(fontSize: 13.5, fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        hintText: '170.246.55.161:9084:login:password',
                        hintStyle: TextStyle(
                          fontSize: 13.5,
                          fontFamily: 'monospace',
                          color: hintColor,
                        ),
                        prefixIcon: Icon(
                          Icons.link_rounded,
                          size: 19,
                          color: hintColor,
                        ),
                        suffixIcon: hasInput
                            ? IconButton(
                                tooltip: 'Очистить',
                                icon: Icon(
                                  Icons.cancel_rounded,
                                  size: 18,
                                  color: hintColor,
                                ),
                                onPressed: () => setState(() {
                                  _proxyCtrl.clear();
                                  _error = null;
                                  _testSuccess = null;
                                }),
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),

                    // Живой разбор вставленной строки
                    if (preview != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: (preview.valid
                                  ? activeGreen
                                  : (preview.isWarning
                                      ? warningAccent
                                      : cs.onSurface))
                              .withAlpha(22),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (preview.valid
                                    ? activeGreen
                                    : (preview.isWarning
                                        ? warningAccent
                                        : cs.onSurface))
                                .withAlpha(70),
                            width: 0.75,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              preview.valid
                                  ? Icons.check_circle_outline_rounded
                                  : (preview.isWarning
                                      ? Icons.warning_amber_rounded
                                      : Icons.help_outline_rounded),
                              size: 16,
                              color: preview.valid
                                  ? activeGreen
                                  : (preview.isWarning
                                      ? warningAccent
                                      : secondaryText),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                preview.valid
                                    ? 'Распознано: ${preview.schemeLabel} · ${preview.hostPort}'
                                        '${preview.username != null ? ' · логин ${preview.username}' : ' · без логина'}'
                                    : (preview.message ?? ''),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: preview.valid
                                      ? activeGreen
                                      : (preview.isWarning
                                          ? warningAccent
                                          : secondaryText),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Шаг 2: протокол + понятная подсказка
                    Text(
                      '2. Протокол подключения',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    IosSegmentedControl<String>(
                      segments: const {
                        'auto': 'Авто (рек.)',
                        'http': 'HTTP(S)',
                        'socks5': 'SOCKS5',
                      },
                      selected: _scheme,
                      unselectedTextColor: unselectedSegColor,
                      onChanged: (v) => setState(() => _scheme = v),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _schemeHint(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        height: 1.35,
                        color: secondaryText,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Раскрываемая шпаргалка «Какой прокси купить и форматы»
                    IosGlassCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          InkWell(
                            key: const Key('wa_proxy_help_toggle'),
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => _helpExpanded = !_helpExpanded),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.tips_and_updates_outlined,
                                    size: 17,
                                    color: actionBlue,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Подсказка: какой прокси подходит и форматы ввода',
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    _helpExpanded
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                    color: secondaryText,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_helpExpanded) ...[
                            Divider(
                              height: 1,
                              color: cs.onSurface.withAlpha(22),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildGuideBullet(
                                    context,
                                    icon: Icons.check_circle_rounded,
                                    color: activeGreen,
                                    title: 'Тип',
                                    body:
                                        'IPv4 · SOCKS5 или HTTP(S) (например на px6.net — IPv4 или IPv4 Shared).',
                                  ),
                                  _buildGuideBullet(
                                    context,
                                    icon: Icons.public_rounded,
                                    color: actionBlue,
                                    title: 'Страна',
                                    body:
                                        'Зарубежная (США, Нидерланды, Германия и т.д.). Российские IP не подходят.',
                                  ),
                                  _buildGuideBullet(
                                    context,
                                    icon: Icons.block_rounded,
                                    color: isDark
                                        ? const Color(0xFFFF8A80)
                                        : const Color(0xFFB71C1C),
                                    title: 'Не подходят',
                                    body: 'Telegram MTproto (tg://proxy…) и IPv6.',
                                  ),
                                  _buildGuideBullet(
                                    context,
                                    icon: Icons.business_rounded,
                                    color: warningAccent,
                                    title: 'Несколько компаний',
                                    body:
                                        'Каждой организации можно задать свой отдельный IP — так ниже риск блокировки.',
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Поддерживаемые форматы строки:',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final fmt in const [
                                        'ip:port:login:pass',
                                        'socks5://login:pass@ip:port',
                                        'http://login:pass@ip:port',
                                        'ip:port',
                                      ])
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: cs.onSurface.withAlpha(16),
                                            borderRadius: BorderRadius.circular(7),
                                          ),
                                          child: Text(
                                            fmt,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontFamily: 'monospace',
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    if (_testSuccess != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: activeGreen.withAlpha(28),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: activeGreen.withAlpha(95)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: activeGreen,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _testSuccess!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: activeGreen,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppTheme.red(context).withAlpha(24),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.red(context).withAlpha(90),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: AppTheme.red(context),
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.red(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    ],
                  ),
                ),
              ),

              // Закреплённая нижняя панель действий — всегда видна без прокрутки
              Container(
                padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 16),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: cs.onSurface.withAlpha(22),
                      width: 0.75,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_proxyConflict) ...[
                      Text(
                        'Настройки прокси уже изменены или удалены. Ваши изменения не сохранены. '
                        'Обновите настройки и проверьте их перед сохранением.',
                        style: TextStyle(color: AppTheme.red(context)),
                      ),
                      TextButton.icon(
                        key: const Key('wa_proxy_reload_btn'),
                        onPressed: _loading ? null : _refreshCurrent,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Обновить настройки'),
                      ),
                    ] else
                      LayoutBuilder(
                        builder: (context, box) {
                          final testLabel = hasInput
                              ? 'Проверить'
                              : (isConfigured
                                    ? 'Проверить текущий'
                                    : 'Проверить');
                          final stackFooter =
                              box.maxWidth < (textScale * 380);
                          final testButton = OutlinedButton.icon(
                            key: const Key('wa_proxy_test_btn'),
                            onPressed: (_testing || _saving)
                                ? null
                                : _testProxy,
                            icon: _testing
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.network_check_rounded,
                                    size: 18,
                                  ),
                            label: Text(testLabel),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: actionBlue,
                              side: BorderSide(
                                color: isDark
                                    ? Colors.white.withAlpha(68)
                                    : const Color(0xFFB3C0D1),
                                width: 1.1,
                              ),
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: buttonTextStyle,
                            ),
                          );
                          final saveButton = FilledButton.icon(
                            key: const Key('wa_proxy_save_btn'),
                            onPressed: (_loading || _testing || _saving)
                                ? null
                                : () => _save(),
                            icon: _saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_rounded, size: 18),
                            label: Text(
                              _saving
                                  ? 'Проверка и сохранение...'
                                  : 'Сохранить и применить',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: saveGreenBg,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: buttonTextStyle,
                            ),
                          );
                          if (stackFooter) {
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                saveButton,
                                const SizedBox(height: 8),
                                testButton,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              testButton,
                              const SizedBox(width: 10),
                              Expanded(child: saveButton),
                            ],
                          );
                        },
                      ),
                    if (!_proxyConflict && isConfigured && _current?.source == 'org') ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        key: const Key('wa_proxy_clear_btn'),
                        onPressed: (_loading || _testing || _saving)
                            ? null
                            : () => _save(clear: true),
                        icon: const Icon(Icons.link_off_rounded, size: 16),
                        label: const Text('Сбросить личный прокси организации'),
                        style: TextButton.styleFrom(
                          foregroundColor: isDark
                              ? const Color(0xFFFF8A80)
                              : const Color(0xFFB71C1C),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);
  }
}
