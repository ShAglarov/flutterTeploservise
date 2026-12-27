import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/incident_models.dart';
import '../models/permission_key.dart';
import '../providers/chat_providers.dart';
import '../providers/connectivity_provider.dart';
import '../services/chat_hidden_users_service.dart';
import '../services/chat_read_service.dart';
import '../services/comment_service.dart';
import '../services/incident_whatsapp_delivery.dart';
import '../services/permission_service.dart';
import '../services/tenant_service.dart';
import '../services/user_service.dart';
import '../utils/app_theme.dart';
import '../utils/chat_resilience.dart';
import '../utils/error_message_mapper.dart';
import '../utils/offline_write.dart';
import '../widgets/chat_report_dialog.dart';
import '../widgets/incident_ai_reply.dart';
import '../widgets/incident_detail/chat_attachment.dart';
import '../widgets/incident_detail/chat_attachment_picker.dart';
import '../widgets/incident_detail/incident_whatsapp.dart';
import '../widgets/incident_detail/whatsapp_delivery_badge.dart';
import '../widgets/incident_text_editor.dart';
import '../widgets/ios_ui.dart';
import '../widgets/resilient_ui.dart';
import '../widgets/user_avatar_widget.dart';
import '../widgets/user_profile_sheet.dart';

/// Полноэкранный чат для инцидента — iOS 27.2.1 Liquid Glass iMessage-style
/// с полной поддержкой Resilient Online-First (SWR-кэш, офлайн-outbox,
/// постоянное хранение вложений, черновики и WebSocket catch-up).
class IncidentChatScreen extends ConsumerStatefulWidget {
  final int incidentId;

  const IncidentChatScreen({super.key, required this.incidentId});

  @override
  ConsumerState<IncidentChatScreen> createState() => _IncidentChatScreenState();
}

class _IncidentChatScreenState extends ConsumerState<IncidentChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  bool _sending = false;
  PlatformFile? _pending;
  bool _restoringDraft = false;
  IncidentComment? _editingComment;
  String? _savedDraftBeforeEdit;
  final Set<int> _temporarilyRevealedIds = {};
  late final UnreadCountsNotifier _unreadNotifier;

  int get _orgId => ref.read(currentOrganizationProvider) ?? 0;

  @override
  void initState() {
    super.initState();
    _unreadNotifier = ref.read(unreadCountsProvider.notifier);
    Future.microtask(() {
      _unreadNotifier.enterIncident(widget.incidentId);
    });
    _controller.addListener(_onDraftChanged);
    _restoreDraft();
  }

  Future<void> _restoreDraft() async {
    _restoringDraft = true;
    try {
      final draft = await ChatDraftStorage.load(
        organizationId: _orgId,
        incidentId: widget.incidentId,
      );
      if (mounted && draft.isNotEmpty && _controller.text.isEmpty) {
        _controller.text = draft;
        _controller.selection = TextSelection.collapsed(offset: draft.length);
      }
    } finally {
      _restoringDraft = false;
    }
  }

  void _onDraftChanged() {
    if (_restoringDraft || _editingComment != null) return;
    ChatDraftStorage.save(
      organizationId: _orgId,
      incidentId: widget.incidentId,
      text: _controller.text,
    );
  }

  @override
  void didUpdateWidget(covariant IncidentChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.incidentId != widget.incidentId) {
      _unreadNotifier.leaveIncident(oldWidget.incidentId);
      Future.microtask(() {
        _unreadNotifier.enterIncident(widget.incidentId);
      });
      _pending = null;
      _editingComment = null;
      _savedDraftBeforeEdit = null;
      _controller.clear();
      _restoreDraft();
    }
  }

  @override
  void dispose() {
    _unreadNotifier.leaveIncident(widget.incidentId);
    _controller.removeListener(_onDraftChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  int? get _currentUserId => ref.watch(currentUserIdProvider);

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(incidentChatProvider(widget.incidentId));
    final isOffline = ref.watch(isOfflineProvider);
    final cachedAt = ref.watch(chatFreshnessProvider(widget.incidentId)).value;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final myId = _currentUserId;
    final permissions = ref.watch(permissionStateProvider);
    final canCreate = permissions.hasPermission(PermissionKey.incidentCommentCreate);
    final canDeleteAny = permissions.hasPermission(PermissionKey.incidentCommentDelete);
    final loadedCount = chatState.value?.length;
    final screenSize = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = screenSize.height - viewInsetsBottom;
    final isShortWindow = screenSize.height < 460;
    final isCramped = availableHeight < 420;
    final isNarrowWidth = screenSize.width < 420;
    final compactHeader = !isShortWindow && screenSize.width < 380 * textScale;
    final secondaryTextColor =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);

    void onRefreshChat() => ref
        .read(incidentChatProvider(widget.incidentId).notifier)
        .catchUp(fullIfEmpty: true);

    Widget buildOfflineBanner({required bool compact, bool inScroll = false}) {
      if (!compact) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: IosAdaptiveBody(
            maxWidth: 860,
            addDesktopPadding: false,
            child: OfflineFreshnessBadge(
              cachedAt: cachedAt,
              onRefresh: onRefreshChat,
            ),
          ),
        );
      }
      final orange = AppTheme.orange(context);
      final cs = theme.colorScheme;
      final label = cachedAt != null
          ? 'Локальная копия от ${OfflineFreshnessBadge.formatTime(cachedAt)}'
          : 'Данные из локального кэша';
      final card = IosGlassCard(
        tintColor: orange,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Row(
          children: [
            Icon(Icons.history_rounded, size: 15, color: orange),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface.withAlpha(230),
                ),
              ),
            ),
            TextButton(
              onPressed: onRefreshChat,
              style: TextButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
              ),
              child: const Text('Обновить'),
            ),
          ],
        ),
      );
      if (inScroll) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: card,
        );
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: IosAdaptiveBody(
          maxWidth: 860,
          addDesktopPadding: false,
          child: card,
        ),
      );
    }

    Widget buildEmptyChatState(BoxConstraints box) {
      final subtitle = isOffline
          ? 'Нет сети · сообщения появятся после загрузки или отправки'
          : (canCreate
              ? 'Напишите первое сообщение по инциденту'
              : 'Сообщений по инциденту пока нет');
      final compactEmpty = box.maxHeight < 220;
      final content = compactEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: box.maxWidth >= 340
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          IosSquircleIcon(
                            icon: Icons.chat_bubble_outline_rounded,
                            color: accent,
                            size: 38,
                            iconSize: 20,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Нет сообщений',
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurface,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: TextStyle(
                                    color: secondaryTextColor,
                                    fontSize: 13,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IosSquircleIcon(
                            icon: Icons.chat_bubble_outline_rounded,
                            color: accent,
                            size: 36,
                            iconSize: 19,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Нет сообщений',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: theme.colorScheme.onSurface,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: secondaryTextColor,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
              ),
            )
          : IosEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              iconColor: accent,
              title: 'Нет сообщений',
              subtitle: subtitle,
              subtitleColor: secondaryTextColor,
            );
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(child: content),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        toolbarHeight: isShortWindow
            ? 40
            : (compactHeader && textScale > 1.2 ? 60 : null),
        titleSpacing: compactHeader
            ? (ModalRoute.of(context)?.canPop == true ? 4 : 12)
            : null,
        title: compactHeader
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Чат',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      if (loadedCount != null && loadedCount > 0) ...[
                        const SizedBox(width: 6),
                        IosStatusPill(
                          label: '$loadedCount',
                          color: accent,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'Инцидент #${widget.incidentId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                      color: secondaryTextColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'Чат • Инцидент #${widget.incidentId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (loadedCount != null && loadedCount > 0) ...[
                    const SizedBox(width: 8),
                    IosStatusPill(
                      label: '$loadedCount',
                      color: accent,
                    ),
                  ],
                ],
              ),
        actions: [
          IncidentWhatsappButton(incidentId: widget.incidentId, compact: true),
          IconButton(
            tooltip: 'Догрузить сообщения',
            icon: const Icon(Icons.refresh_rounded),
            padding: compactHeader ? const EdgeInsets.all(6) : null,
            constraints: compactHeader
                ? const BoxConstraints(minWidth: 38, minHeight: 38)
                : null,
            onPressed: onRefreshChat,
          ),
        ],
        centerTitle: !compactHeader,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.8),
          child: Divider(height: 0.8, color: AppTheme.glassBorder(context)),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, bodyBox) {
          final ultraCompact = bodyBox.maxHeight < 150;
          final pinOfflineBanner = isOffline && !ultraCompact;
          final inlineOfflineBanner = isOffline && ultraCompact;
          return Column(
            children: [
              if (pinOfflineBanner)
                KeyedSubtree(
                  key: const ValueKey('chat_offline_banner'),
                  child: buildOfflineBanner(compact: isCramped),
                ),
              Expanded(
                child: IosAmbientBackdrop(
                  child: LayoutBuilder(
                    builder: (context, chatBox) => Column(
                      children: [
                        Expanded(
                          key: const ValueKey('chat_body_expanded'),
                          child: IosAdaptiveBody(
                            maxWidth: 860,
                            addDesktopPadding: false,
                            useAmbientBackdrop: false,
                            child: chatState.when(
                    data: (comments) {
                      if (comments.isEmpty) {
                        return LayoutBuilder(
                          builder: (context, emptyBox) {
                            if (inlineOfflineBanner) {
                              return SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    buildOfflineBanner(
                                      compact: true,
                                      inScroll: true,
                                    ),
                                    buildEmptyChatState(
                                      BoxConstraints(
                                        maxWidth: emptyBox.maxWidth,
                                        maxHeight: 0,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }
                            return buildEmptyChatState(emptyBox);
                          },
                        );
                      }
                      final history = IncidentChatHistory(
                        key: ValueKey(widget.incidentId),
                        padding: ultraCompact
                            ? EdgeInsets.fromLTRB(
                                isNarrowWidth ? 8 : 12,
                                2,
                                isNarrowWidth ? 8 : 12,
                                2,
                              )
                            : EdgeInsets.fromLTRB(
                                isNarrowWidth ? 8 : 12,
                                12,
                                isNarrowWidth ? 8 : 12,
                                10,
                              ),
                        header: inlineOfflineBanner
                            ? buildOfflineBanner(compact: true, inScroll: true)
                            : null,
                        itemCount: comments.length,
                        itemBuilder: (context, index) {
                          final comment = comments[index];
                          final showDate = index == 0 ||
                              _shouldShowDateSeparator(
                                comments[index - 1].createdAt,
                                comment.createdAt,
                              );

                          if (comment.isSystemMessage) {
                            return Column(
                              children: [
                                if (showDate)
                                  _buildDateSeparator(
                                    comment.createdAt,
                                    compact: isCramped,
                                  ),
                                _buildSystemMessage(comment),
                              ],
                            );
                          }

                          final isMine = (myId != null &&
                                  comment.userId != null &&
                                  comment.userId == myId) ||
                              comment.localOutboxId != null;

                          final prev = index > 0 ? comments[index - 1] : null;
                          final showAvatar = !isMine &&
                              (prev == null ||
                                  showDate ||
                                  prev.isSystemMessage ||
                                  comment.isWhatsappComment ||
                                  prev.senderName != comment.senderName ||
                                  prev.userId != comment.userId ||
                                  prev.residentId != comment.residentId);

                          final canDelete = isMine || canDeleteAny;
                          final canEdit = isMine &&
                              canCreate &&
                              !comment.isPendingLocal &&
                              !comment.isFailedLocal &&
                              comment.id > 0;

                          return Column(
                            children: [
                              if (showDate)
                                _buildDateSeparator(
                                  comment.createdAt,
                                  compact: isCramped,
                                ),
                              Consumer(
                                builder: (context, deliveryRef, _) => _buildBubble(
                                  comment,
                                  isMine: isMine,
                                  showAvatar: showAvatar,
                                  canEdit: canEdit,
                                  canDelete: canDelete,
                                  compact: ultraCompact,
                                  whatsappDelivery: watchWhatsappDelivery(
                                    deliveryRef,
                                    widget.incidentId,
                                    comments,
                                    index,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      );
                      return history;
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => LayoutBuilder(
                      builder: (context, errBox) => SingleChildScrollView(
                        padding: inlineOfflineBanner
                            ? const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              )
                            : EdgeInsets.zero,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: errBox.maxHeight),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (inlineOfflineBanner)
                                buildOfflineBanner(
                                  compact: true,
                                  inScroll: true,
                                ),
                              OfflineEmptyStateCard(
                                message: ErrorMessageMapper.map(err),
                                onRetry: () => ref.invalidate(
                                  incidentChatProvider(widget.incidentId),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
                        KeyedSubtree(
                          key: const ValueKey('chat_input_bar'),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: chatBox.maxHeight,
                            ),
                            child: SingleChildScrollView(
                              child: canCreate
                                  ? _buildInputBar(
                                      isDark,
                                      compact: isCramped,
                                      ultraCompact: ultraCompact,
                                    )
                                  : _buildReadOnlyBar(compact: isCramped),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildInputBar(
    bool isDark, {
    bool compact = false,
    bool ultraCompact = false,
  }) {
    final destination = widget.incidentId;
    final accent = AppTheme.accent(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final onSurface = colorScheme.onSurface;
    final availableHeight = MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final actionBtnSize = ultraCompact ? 30.0 : 38.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        left: 10,
        right: 10,
        top: ultraCompact ? 2 : (compact ? 4 : 8),
        bottom: MediaQuery.of(context).padding.bottom +
            (ultraCompact ? 2 : (compact ? 4 : 8)),
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppTheme.glassBorder(context), width: 0.7),
        ),
      ),
      child: IosAdaptiveBody(
        maxWidth: 860,
        addDesktopPadding: false,
        useAmbientBackdrop: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_editingComment != null)
              _buildEditingBanner(accent, onSurface),
            Theme(
              data: ultraCompact
                  ? theme.copyWith(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      textButtonTheme: TextButtonThemeData(
                        style: (theme.textButtonTheme.style ??
                                const ButtonStyle())
                            .copyWith(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              minimumSize: const WidgetStatePropertyAll(
                                Size(0, 24),
                              ),
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                              ),
                            ),
                      ),
                      iconButtonTheme: IconButtonThemeData(
                        style: (theme.iconButtonTheme.style ??
                                const ButtonStyle())
                            .copyWith(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              minimumSize: const WidgetStatePropertyAll(
                                Size(28, 24),
                              ),
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.zero,
                              ),
                            ),
                      ),
                    )
                  : (compact
                      ? theme.copyWith(
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        )
                      : theme),
              child: IncidentComposerBar(
                key: ValueKey(widget.incidentId),
                controller: _controller,
                enabled: !_sending,
                child: IncidentAiReplyButton(
                  incidentId: widget.incidentId,
                  controller: _controller,
                  enabled: !_sending,
                ),
              ),
            ),
            if (_pending != null && _editingComment == null)
              _buildPendingAttachment(
                _pending!,
                compact: compact,
                ultraCompact: ultraCompact,
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (widget.incidentId > 0 && _editingComment == null)
                  ChatAttachmentButton(
                    key: const Key('chat_attach_btn'),
                    selected: _pending != null,
                    size: actionBtnSize,
                    onPicked: _sending ? null : (file) {
                      if (widget.incidentId == destination) {
                        setState(() => _pending = file);
                      }
                    },
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    constraints: BoxConstraints(
                      maxHeight: (availableHeight * (compact ? 0.25 : 0.30))
                          .clamp(ultraCompact ? 34.0 : (compact ? 40.0 : 54.0), 236.0),
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.subtleFill(context),
                      borderRadius: BorderRadius.circular(AppTheme.pillCornerRadius),
                      border: Border.all(
                        color: AppTheme.glassBorder(context),
                        width: 0.75,
                      ),
                    ),
                    child: TextField(
                      key: const Key('chat_message_input'),
                      controller: _controller,
                      focusNode: _focusNode,
                      enabled: !_sending,
                      minLines: 1,
                      maxLines: 10,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      style: TextStyle(
                        color: onSurface,
                        fontSize: 15.5,
                      ),
                      decoration: InputDecoration(
                        filled: false,
                        isDense: compact || ultraCompact,
                        hintText: _editingComment != null
                            ? 'Изменить сообщение...'
                            : 'Сообщение...',
                        hintStyle: TextStyle(
                          color: onSurface.withAlpha(95),
                          fontSize: 15.5,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: ultraCompact ? 12 : 14,
                          vertical: ultraCompact ? 3 : (compact ? 7 : 10),
                        ),
                      ),
                      textInputAction: TextInputAction.newline,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _controller,
                  builder: (context, value, _) {
                    final isEditing = _editingComment != null;
                    final hasPayload = value.text.trim().isNotEmpty ||
                        (!isEditing && _pending != null);
                    final active = hasPayload && !_sending;

                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: actionBtnSize,
                      height: actionBtnSize,
                      margin: const EdgeInsets.only(bottom: 1),
                      decoration: BoxDecoration(
                        color: active
                            ? accent
                            : (isDark
                                ? Colors.white.withAlpha(22)
                                : Colors.black.withAlpha(16)),
                        shape: BoxShape.circle,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: const Key('chat_send_btn'),
                          onTap: active ? _send : null,
                          customBorder: const CircleBorder(),
                          child: Center(
                            child: _sending
                                ? SizedBox(
                                    width: 17,
                                    height: 17,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: accent,
                                    ),
                                  )
                                : Icon(
                                    isEditing
                                        ? Icons.check_rounded
                                        : Icons.arrow_upward_rounded,
                                    color: active
                                        ? Colors.white
                                        : onSurface.withAlpha(90),
                                    size: 20,
                                  ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReadOnlyBar({bool compact = false}) {
    final colorScheme = Theme.of(context).colorScheme;
    final onSurface = colorScheme.onSurface;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: compact ? 8 : 12,
        bottom: MediaQuery.of(context).padding.bottom + (compact ? 8 : 12),
      ),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppTheme.glassBorder(context), width: 0.7),
        ),
      ),
      child: IosAdaptiveBody(
        maxWidth: 860,
        addDesktopPadding: false,
        useAmbientBackdrop: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: onSurface.withAlpha(115),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Нет права на добавление комментариев — только чтение',
                style: TextStyle(
                  fontSize: 13,
                  color: onSurface.withAlpha(140),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateSeparator(String dateStr, {bool compact = false}) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    String label;
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final messageDate = DateTime(dt.year, dt.month, dt.day);

      if (messageDate == today) {
        label = 'Сегодня';
      } else if (messageDate == today.subtract(const Duration(days: 1))) {
        label = 'Вчера';
      } else {
        label =
            '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}';
      }
    } catch (_) {
      label = dateStr;
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 5 : 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.subtleFill(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.glassBorder(context), width: 0.6),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: onSurface.withAlpha(135),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSystemMessage(IncidentComment comment) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final timeStr = _formatTime(comment.createdAt);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 20),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: AppTheme.subtleFill(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.glassBorder(context), width: 0.65),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: onSurface.withAlpha(130),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  timeStr.isNotEmpty ? '${comment.text} · $timeStr' : comment.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                    color: onSurface.withAlpha(165),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _shouldShowDateSeparator(String prev, String current) {
    try {
      final prevDt = DateTime.parse(prev).toLocal();
      final currDt = DateTime.parse(current).toLocal();
      return prevDt.day != currDt.day ||
          prevDt.month != currDt.month ||
          prevDt.year != currDt.year;
    } catch (_) {
      return false;
    }
  }

  Widget _buildWhatsappAvatar(IncidentComment comment, double radius) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1F7A4C) : const Color(0xFF16A34A);
    final border = isDark
        ? const Color(0xFF5CE07F).withAlpha(110)
        : const Color(0xFF15803D).withAlpha(90);
    return GestureDetector(
      onTap: () => _openUserProfile(comment),
      child: Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: border, width: 0.9),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.chat_rounded,
          size: radius * 1.15,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildBubble(
    IncidentComment comment, {
    required bool isMine,
    required bool showAvatar,
    required bool canEdit,
    required bool canDelete,
    WhatsappDeliverySummary? whatsappDelivery,
    bool compact = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final red = AppTheme.red(context);
    final colorScheme = Theme.of(context).colorScheme;
    final onSurface = colorScheme.onSurface;

    final hiddenUsers = ref.watch(chatHiddenUsersProvider);
    final authorKey = ChatHiddenUsersNotifier.authorKeyForComment(comment);
    final isHiddenAuthor = !isMine &&
        authorKey != null &&
        hiddenUsers.containsKey(authorKey) &&
        !_temporarilyRevealedIds.contains(comment.id);

    if (isHiddenAuthor) {
      return Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 2, right: 60),
        child: Container(
          key: Key('chat_hidden_placeholder_${comment.id}'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.subtleFill(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.glassBorder(context), width: 0.7),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.visibility_off_outlined,
                size: 15,
                color: onSurface.withAlpha(125),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Сообщение скрыто',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: onSurface.withAlpha(140),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                key: Key('chat_reveal_btn_${comment.id}'),
                onTap: () => setState(() => _temporarilyRevealedIds.add(comment.id)),
                child: Text(
                  'Показать',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isFailed = comment.isFailedLocal;
    final isPending = comment.isPendingLocal;
    final failedInk = isDark
        ? const Color(0xFFFFB4AE)
        : const Color(0xFFB42318);

    final bubbleColor = isFailed
        ? Color.alphaBlend(
            red.withAlpha(isDark ? 38 : 24),
            isDark ? colorScheme.surfaceContainerHighest : colorScheme.surface,
          )
        : (isMine
            ? accent.withAlpha(isPending ? 210 : 255)
            : isDark
                ? colorScheme.surfaceContainerHighest
                : colorScheme.surface);

    final textColor = isFailed
        ? onSurface
        : (isMine ? Colors.white : onSurface);
    final nameColor = isMine
        ? Colors.white.withAlpha(200)
        : (isDark ? const Color(0xFF5AC8FA) : accent);
    final timeColor = isFailed
        ? (isDark ? const Color(0xFFD6DAE3) : const Color(0xFF4E535F))
        : (isMine
              ? Colors.white.withAlpha(228)
              : (isDark ? const Color(0xFFBDC3D1) : const Color(0xFF4E535F)));
    final isNarrow = MediaQuery.sizeOf(context).width < 420;
    final sideInset = isNarrow ? 16.0 : 60.0;
    final avatarRadius = isNarrow ? 13.0 : 16.0;
    final residentTextColor = isDark
        ? AppTheme.systemMint
        : (Color.lerp(AppTheme.systemMint, onSurface, 0.42) ?? AppTheme.systemMint);

    final canReport = !isMine && !isPending && !isFailed && comment.id > 0;
    final canCopy = comment.chatCaption.trim().isNotEmpty;

    final deleteButton = canDelete && AppTheme.isDesktopPlatform
        ? Tooltip(
            message: 'Удалить сообщение',
            child: InkWell(
              onTap: () => _confirmDelete(comment),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: onSurface.withAlpha(105),
                ),
              ),
            ),
          )
        : null;

    final reportButton = canReport && AppTheme.isDesktopPlatform
        ? Tooltip(
            message: 'Пожаловаться администратору',
            child: InkWell(
              key: Key('chat_report_btn_${comment.id}'),
              onTap: () => _reportComment(comment),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Icon(
                  Icons.flag_outlined,
                  size: 16,
                  color: onSurface.withAlpha(105),
                ),
              ),
            ),
          )
        : null;

    final VoidCallback? onBubbleContextMenu = (canCopy || canEdit || canDelete || canReport)
        ? () => _showMessageActions(
              comment,
              canCopy: canCopy,
              canEdit: canEdit,
              canDelete: canDelete,
              canReport: canReport,
            )
        : null;

    return Padding(
      padding: EdgeInsets.only(
        top: showAvatar ? 8 : 2,
        bottom: 2,
        left: isMine ? sideInset : 0,
        right: isMine ? 0 : sideInset,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMine) ...[
            if (showAvatar)
              comment.isWhatsappComment
                  ? _buildWhatsappAvatar(comment, avatarRadius)
                  : UserAvatarWidget(
                      avatarUrl:
                          comment.author?.avatarUrl ??
                          comment.residentAuthor?.avatarUrl,
                      displayName: comment.displayName,
                      userId: comment.userId,
                      radius: avatarRadius,
                      onTap: () => _openUserProfile(comment),
                    )
            else
              SizedBox(width: avatarRadius * 2),
            SizedBox(width: isNarrow ? 5 : 6),
          ],
          if (isMine && deleteButton != null) ...[
            deleteButton,
            const SizedBox(width: 4),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: onBubbleContextMenu,
              onSecondaryTap: onBubbleContextMenu,
              child: Container(
                key: comment.localOutboxId != null
                    ? Key('chat_outbox_bubble_${comment.localOutboxId}')
                    : null,
                padding: EdgeInsets.symmetric(
                  horizontal: isNarrow ? 11 : 14,
                  vertical: compact ? 5 : 8,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isMine ? 18 : 4),
                    bottomRight: Radius.circular(isMine ? 4 : 18),
                  ),
                  border: isFailed
                      ? Border.all(
                          color: red.withAlpha(isDark ? 165 : 135),
                          width: 1.1,
                        )
                      : (isMine
                          ? null
                          : Border.all(
                              color: AppTheme.glassBorder(context),
                              width: 0.7,
                            )),
                  boxShadow: isDark || isMine
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withAlpha(8),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                ),
                child: IntrinsicWidth(
                  child: Column(
                    crossAxisAlignment: (isPending || isFailed)
                        ? CrossAxisAlignment.stretch
                        : CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isMine && showAvatar)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  comment.displayName,
                                  maxLines: comment.isWhatsappComment ? null : 1,
                                  overflow: comment.isWhatsappComment
                                      ? TextOverflow.visible
                                      : TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: nameColor,
                                  ),
                                ),
                              ),
                              if (comment.isResidentComment && !comment.isWhatsappComment) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.systemMint
                                        .withAlpha(isDark ? 45 : 30),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'жилец',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: residentTextColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      if (comment.hasAttachment)
                        ChatAttachment(
                          comment: comment,
                          color: textColor,
                          framed: true,
                          onAccent: isMine && !isFailed,
                        ),
                      if (comment.chatCaption.isNotEmpty)
                        Text(
                          comment.chatCaption,
                          style: TextStyle(
                            fontSize: 15.5,
                            color: textColor,
                            height: 1.32,
                          ),
                        ),
                      SizedBox(height: compact ? 2 : (isPending || isFailed ? 6 : 3)),
                      Align(
                        alignment: Alignment.centerRight,
                        child: (isPending || isFailed)
                            ? Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 5,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (canCopy)
                                        Tooltip(
                                          message: 'Копировать сообщение',
                                          child: InkWell(
                                            key: Key('chat_copy_btn_${comment.id}'),
                                            onTap: () => _copyComment(comment),
                                            borderRadius: BorderRadius.circular(10),
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 4,
                                                vertical: 2,
                                              ),
                                              child: Icon(
                                                Icons.copy_rounded,
                                                size: 15,
                                                color: timeColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (canCopy) const SizedBox(width: 4),
                                      if (comment.isEdited) ...[
                                        Text(
                                          'изм.',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontStyle: FontStyle.italic,
                                            color: timeColor,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      Text(
                                        _formatTime(comment.createdAt),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: timeColor,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (isPending)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withAlpha(
                                          isDark ? 56 : 52,
                                        ),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: Colors.white.withAlpha(64),
                                          width: 0.75,
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.schedule_rounded,
                                            key: Key('chat_pending_clock_icon'),
                                            size: 12.5,
                                            color: Colors.white,
                                          ),
                                          SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              'Ожидает отправки',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                height: 1.15,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: red.withAlpha(isDark ? 52 : 28),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: red.withAlpha(
                                            isDark ? 145 : 95,
                                          ),
                                          width: 0.85,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.error_outline_rounded,
                                            key: const Key(
                                              'chat_failed_error_icon',
                                            ),
                                            size: 13,
                                            color: failedInk,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              'Ошибка отправки',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                height: 1.15,
                                                color: failedInk,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              )
                            : Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                runSpacing: 4,
                                children: [
                                  if (canCopy)
                                    Tooltip(
                                      message: 'Копировать сообщение',
                                      child: InkWell(
                                        key: Key('chat_copy_btn_${comment.id}'),
                                        onTap: () => _copyComment(comment),
                                        borderRadius: BorderRadius.circular(10),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 2,
                                          ),
                                          child: Icon(
                                            Icons.copy_rounded,
                                            size: 15,
                                            color: timeColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (canEdit)
                                    Tooltip(
                                      message: 'Редактировать сообщение',
                                      child: InkWell(
                                        key: Key('chat_edit_btn_${comment.id}'),
                                        onTap: () => _startEditing(comment),
                                        borderRadius: BorderRadius.circular(10),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 2,
                                          ),
                                          child: Icon(
                                            Icons.edit_outlined,
                                            size: 15,
                                            color: timeColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (canCopy || canEdit)
                                    const SizedBox(width: 4),
                                  if (comment.isEdited) ...[
                                    Text(
                                      'изм.',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontStyle: FontStyle.italic,
                                        color: timeColor,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    _formatTime(comment.createdAt),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: timeColor,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  if (whatsappDelivery != null)
                                    WhatsappDeliveryBadge(
                                      summary: whatsappDelivery,
                                      onAccent: isMine,
                                    ),
                                ],
                              ),
                      ),
                      if (isFailed && comment.localOutboxId != null) ...[
                        if (comment.localOutboxError != null &&
                            comment.localOutboxError!.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            comment.localOutboxError!,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.3,
                              color: failedInk,
                            ),
                          ),
                        ],
                        Container(
                          margin: EdgeInsets.only(top: compact ? 5 : 8),
                          padding: EdgeInsets.only(top: compact ? 5 : 8),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(
                                color: isDark
                                    ? Colors.white.withAlpha(28)
                                    : red.withAlpha(48),
                                width: 0.75,
                              ),
                            ),
                          ),
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              FilledButton.icon(
                                key: Key('chat_retry_${comment.localOutboxId}'),
                                onPressed: () => ref
                                    .read(
                                      incidentChatProvider(
                                        widget.incidentId,
                                      ).notifier,
                                    )
                                    .retryPendingMessage(
                                      comment.localOutboxId!,
                                    ),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 15,
                                ),
                                label: const Text(
                                  'Повторить',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: compact ? 4 : 7,
                                  ),
                                  minimumSize: Size(0, compact ? 28 : 34),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                key: Key(
                                  'chat_delete_${comment.localOutboxId}',
                                ),
                                onPressed: () => ref
                                    .read(
                                      incidentChatProvider(
                                        widget.incidentId,
                                      ).notifier,
                                    )
                                    .deletePendingMessage(
                                      comment.localOutboxId!,
                                    ),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 15,
                                  color: failedInk,
                                ),
                                label: Text(
                                  'Удалить',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: failedInk,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: failedInk,
                                  backgroundColor: isDark
                                      ? Colors.white.withAlpha(10)
                                      : Colors.white.withAlpha(185),
                                  side: BorderSide(
                                    color: isDark
                                        ? const Color(0xFFFF8A80).withAlpha(140)
                                        : const Color(0xFFB42318).withAlpha(115),
                                    width: 1,
                                  ),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: compact ? 4 : 7,
                                  ),
                                  minimumSize: Size(0, compact ? 28 : 34),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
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
            ),
          ),
          if (!isMine && reportButton != null) ...[
            const SizedBox(width: 4),
            reportButton,
          ],
          if (!isMine && deleteButton != null) ...[
            const SizedBox(width: 4),
            deleteButton,
          ],
        ],
      ),
    );
  }

  String _fitPendingFileName({
    required String text,
    required TextStyle style,
    required double maxWidth,
    required int maxLines,
    required TextScaler textScaler,
    required TextDirection textDirection,
    required bool preserveExtension,
  }) {
    if (maxWidth <= 0 || text.isEmpty) return text;
    bool fits(String candidate) {
      final tp = TextPainter(
        text: TextSpan(text: candidate, style: style),
        maxLines: maxLines,
        textScaler: textScaler,
        textDirection: textDirection,
      );
      try {
        tp.layout(maxWidth: maxWidth);
        return !tp.didExceedMaxLines;
      } finally {
        tp.dispose();
      }
    }

    if (fits(text)) return text;

    final dot = preserveExtension ? text.lastIndexOf('.') : -1;
    final hasExt = dot > 0 && dot < text.length - 1 && text.length - dot <= 10;
    final ext = hasExt ? text.substring(dot) : '';
    final stemChars = (hasExt ? text.substring(0, dot) : text).characters
        .toList();
    if (stemChars.isEmpty) return text;

    bool isBoundary(String ch) => ch == ' ' || ch == '_' || ch == '-';

    var tailCount = stemChars.length > 6
        ? (stemChars.length ~/ 3).clamp(4, 16)
        : 0;
    if (tailCount > 0) {
      final start = stemChars.length - tailCount;
      for (var i = start; i <= stemChars.length - 4; i++) {
        if (i > 0 &&
            isBoundary(stemChars[i - 1]) &&
            !isBoundary(stemChars[i])) {
          tailCount = stemChars.length - i;
          break;
        }
      }
    }
    while (tailCount > 0) {
      final tail = stemChars
          .sublist(stemChars.length - tailCount)
          .join()
          .trimLeft();
      if (fits('…$tail$ext')) break;
      tailCount--;
    }
    final tail = tailCount > 0
        ? stemChars.sublist(stemChars.length - tailCount).join().trimLeft()
        : '';
    final tailSep = tail.isNotEmpty &&
            stemChars.length > tailCount &&
            stemChars[stemChars.length - tailCount - 1] == ' '
        ? ' '
        : '';
    final maxHead = stemChars.length - tailCount;
    var lo = 0;
    var hi = maxHead;
    var best = 0;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      final head = stemChars.sublist(0, mid).join().trimRight();
      final candidate = '$head…$tailSep$tail$ext';
      if (fits(candidate)) {
        best = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    var snapped = best;
    if (best > 0 && best < stemChars.length && !isBoundary(stemChars[best])) {
      for (var i = best - 1; i > 0 && best - i <= 12; i--) {
        if (isBoundary(stemChars[i])) {
          snapped = i;
          break;
        }
      }
    }
    final head = stemChars.sublist(0, snapped).join().trimRight();
    final headSep =
        snapped < best && head.isNotEmpty && stemChars[snapped] == ' '
        ? ' '
        : '';
    final result = '$head$headSep…$tailSep$tail$ext';
    if (fits(result)) return result;
    final fallbackHead = stemChars.sublist(0, best).join().trimRight();
    final fallback = '$fallbackHead…$tailSep$tail$ext';
    return fits(fallback) ? fallback : (ext.isNotEmpty ? '…$ext' : fallback);
  }

  Widget _buildPendingAttachment(
    PlatformFile file, {
    required bool compact,
    required bool ultraCompact,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final onSurface = colorScheme.onSurface;
    final accent = AppTheme.accent(context);

    final rawName = file.name;
    final isVoice = rawName == 'voice.wav';
    final displayName = isVoice ? 'Голосовое сообщение' : rawName;
    final dot = rawName.lastIndexOf('.');
    final extLower = (!isVoice && dot > 0 && dot < rawName.length - 1)
        ? rawName.substring(dot + 1).toLowerCase()
        : '';

    final (IconData icon, Color badgeBg, Color badgeBorder, Color iconColor) =
        isVoice
        ? (
            Icons.mic_rounded,
            (isDark ? const Color(0xFF34D399) : const Color(0xFF15803D))
                .withAlpha(isDark ? 36 : 20),
            (isDark ? const Color(0xFF34D399) : const Color(0xFF15803D))
                .withAlpha(isDark ? 96 : 72),
            isDark ? const Color(0xFF5CE07F) : const Color(0xFF15803D),
          )
        : chatAudioExtensions.contains(extLower)
        ? (
            Icons.audio_file_rounded,
            (isDark ? const Color(0xFF34D399) : const Color(0xFF15803D))
                .withAlpha(isDark ? 36 : 20),
            (isDark ? const Color(0xFF34D399) : const Color(0xFF15803D))
                .withAlpha(isDark ? 96 : 72),
            isDark ? const Color(0xFF5CE07F) : const Color(0xFF15803D),
          )
        : chatVideoExtensions.contains(extLower)
        ? (
            Icons.video_file_rounded,
            (isDark ? const Color(0xFFA78BFA) : const Color(0xFF6D28D9))
                .withAlpha(isDark ? 38 : 20),
            (isDark ? const Color(0xFFA78BFA) : const Color(0xFF6D28D9))
                .withAlpha(isDark ? 96 : 72),
            isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9),
          )
        : const {
            'jpg',
            'jpeg',
            'png',
            'webp',
            'heic',
            'heif',
            'gif',
          }.contains(extLower)
        ? (
            Icons.image_rounded,
            (isDark ? const Color(0xFF5AC8FA) : const Color(0xFF0284C7))
                .withAlpha(isDark ? 36 : 20),
            (isDark ? const Color(0xFF5AC8FA) : const Color(0xFF0284C7))
                .withAlpha(isDark ? 96 : 72),
            isDark ? const Color(0xFF5AC8FA) : const Color(0xFF0284C7),
          )
        : extLower == 'pdf'
        ? (
            Icons.picture_as_pdf_rounded,
            (isDark ? const Color(0xFFFF7B72) : const Color(0xFFDC2626))
                .withAlpha(isDark ? 38 : 20),
            (isDark ? const Color(0xFFFF7B72) : const Color(0xFFDC2626))
                .withAlpha(isDark ? 105 : 76),
            isDark ? const Color(0xFFFF8E85) : const Color(0xFFDC2626),
          )
        : (
            Icons.insert_drive_file_rounded,
            (isDark ? const Color(0xFFFFB340) : const Color(0xFFC2410C))
                .withAlpha(isDark ? 36 : 20),
            (isDark ? const Color(0xFFFFB340) : const Color(0xFFC2410C))
                .withAlpha(isDark ? 96 : 72),
            isDark ? const Color(0xFFFFB340) : const Color(0xFFC2410C),
          );

    final badgeSize = ultraCompact ? 26.0 : 32.0;
    final closeSize = ultraCompact ? 30.0 : 36.0;
    final maxLines = ultraCompact ? 1 : (compact ? 2 : 3);
    final nameStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      height: 1.26,
      color: onSurface,
    );

    final cardBg = isDark
        ? Color.alphaBlend(
            accent.withAlpha(24),
            colorScheme.surfaceContainerHighest,
          )
        : Color.alphaBlend(accent.withAlpha(16), colorScheme.surface);
    final cardBorder = isDark
        ? const Color(0xFF5AC8FA).withAlpha(140)
        : accent.withAlpha(135);

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: ultraCompact ? 4 : 8),
      padding: EdgeInsets.fromLTRB(
        ultraCompact ? 8 : 10,
        ultraCompact ? 4 : 7,
        ultraCompact ? 6 : 8,
        ultraCompact ? 4 : 7,
      ),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorder, width: 1.15),
      ),
      child: Row(
        crossAxisAlignment: ultraCompact
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Container(
            width: badgeSize,
            height: badgeSize,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(ultraCompact ? 7 : 9),
              border: Border.all(color: badgeBorder, width: 0.85),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: ultraCompact ? 16 : 19, color: iconColor),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: badgeSize),
              child: Align(
                alignment: Alignment.centerLeft,
                child: LayoutBuilder(
                  builder: (ctx, box) {
                    final effectiveStyle = DefaultTextStyle.of(
                      ctx,
                    ).style.merge(nameStyle);
                    final fitted = _fitPendingFileName(
                      text: displayName,
                      style: effectiveStyle,
                      maxWidth: box.maxWidth,
                      maxLines: maxLines,
                      textScaler: MediaQuery.textScalerOf(ctx),
                      textDirection: Directionality.of(ctx),
                      preserveExtension: !isVoice,
                    );
                    return Text(
                      fitted,
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      style: nameStyle,
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Убрать вложение',
            onPressed: () => setState(() => _pending = null),
            icon: Icon(
              Icons.close_rounded,
              size: ultraCompact ? 17 : 20,
              color: onSurface,
            ),
            style: IconButton.styleFrom(
              backgroundColor: onSurface.withAlpha(isDark ? 26 : 16),
              side: BorderSide(
                color: onSurface.withAlpha(isDark ? 52 : 34),
                width: 0.9,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ultraCompact ? 8 : 10),
              ),
              fixedSize: Size.square(closeSize),
              minimumSize: Size.square(closeSize),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditingBanner(Color accent, Color onSurface) {
    final editing = _editingComment!;
    return Container(
      key: const Key('chat_editing_banner'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withAlpha(70)),
      ),
      child: Row(
        children: [
          Icon(Icons.edit_rounded, size: 15, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Редактирование сообщения',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                Text(
                  editing.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withAlpha(165),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('chat_edit_cancel_btn'),
            tooltip: 'Отменить редактирование',
            onPressed: _sending ? null : _cancelEditing,
            icon: Icon(Icons.close_rounded, size: 18, color: onSurface.withAlpha(160)),
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  Future<void> _copyComment(IncidentComment comment) async {
    if (comment.chatCaption.trim().isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: comment.chatCaption));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Сообщение скопировано'),
            duration: Duration(milliseconds: 1500),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Не удалось скопировать текст'),
            backgroundColor: AppTheme.red(context),
          ),
        );
    }
  }

  void _startEditing(IncidentComment comment) {
    if (_sending) return;
    final previousDraft =
        _editingComment == null ? _controller.text : _savedDraftBeforeEdit;
    setState(() {
      _savedDraftBeforeEdit = previousDraft;
      _editingComment = comment;
    });
    _restoringDraft = true;
    _controller.text = comment.chatCaption;
    _controller.selection = TextSelection.collapsed(offset: comment.chatCaption.length);
    _restoringDraft = false;
    _focusNode.requestFocus();
  }

  void _cancelEditing() {
    if (_editingComment == null) return;
    final restored = _savedDraftBeforeEdit ?? '';
    setState(() {
      _editingComment = null;
      _savedDraftBeforeEdit = null;
    });
    _restoringDraft = true;
    _controller.text = restored;
    _controller.selection = TextSelection.collapsed(offset: restored.length);
    _restoringDraft = false;
  }

  Future<void> _showMessageActions(
    IncidentComment comment, {
    required bool canCopy,
    required bool canEdit,
    required bool canDelete,
    required bool canReport,
  }) async {
    final authorKey = canReport
        ? ChatHiddenUsersNotifier.authorKeyForComment(comment)
        : null;

    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canCopy)
                  ListTile(
                    key: const ValueKey('chat_action_copy'),
                    leading: Icon(Icons.copy_rounded, color: AppTheme.accent(ctx)),
                    title: const Text('Копировать текст'),
                    onTap: () => Navigator.pop(ctx, 'copy'),
                  ),
                if (canEdit)
                  ListTile(
                    key: const ValueKey('chat_action_edit'),
                    leading: Icon(Icons.edit_outlined, color: AppTheme.accent(ctx)),
                    title: const Text('Редактировать сообщение'),
                    onTap: () => Navigator.pop(ctx, 'edit'),
                  ),
                if (canReport)
                  ListTile(
                    key: const ValueKey('chat_action_report'),
                    leading: Icon(Icons.flag_outlined, color: AppTheme.orange(ctx)),
                    title: const Text('Пожаловаться администратору'),
                    onTap: () => Navigator.pop(ctx, 'report'),
                  ),
                if (authorKey != null)
                  ListTile(
                    key: const ValueKey('chat_action_hide_user'),
                    leading: Icon(
                      Icons.visibility_off_outlined,
                      color: Theme.of(ctx).colorScheme.onSurface.withAlpha(175),
                    ),
                    title: const Text('Скрыть сообщения пользователя'),
                    subtitle: Text(comment.displayName),
                    onTap: () => Navigator.pop(ctx, 'hide_user'),
                  ),
                if (canDelete)
                  ListTile(
                    key: const ValueKey('chat_action_delete'),
                    leading: Icon(Icons.delete_outline_rounded, color: AppTheme.red(ctx)),
                    title: Text(
                      'Удалить сообщение',
                      style: TextStyle(color: AppTheme.red(ctx)),
                    ),
                    onTap: () => Navigator.pop(ctx, 'delete'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'copy') {
      await _copyComment(comment);
    } else if (action == 'edit') {
      _startEditing(comment);
    } else if (action == 'report') {
      await _reportComment(comment);
    } else if (action == 'hide_user' && authorKey != null) {
      await _hideUserMessages(comment, authorKey);
    } else if (action == 'delete') {
      await _confirmDelete(comment);
    }
  }

  Future<void> _hideUserMessages(
    IncidentComment comment,
    String authorKey,
  ) async {
    final confirmed = await showIosConfirmDialog(
      context,
      title: 'Скрыть сообщения пользователя?',
      message:
          'Сообщения пользователя «${comment.displayName}» будут скрыты только на вашем устройстве. Вернуть их можно в «Настройки → О приложении и приватность → Скрытые пользователи».',
      confirmLabel: 'Скрыть',
      icon: Icons.visibility_off_outlined,
    );
    if (!confirmed || !mounted) return;
    await ref.read(chatHiddenUsersProvider.notifier).hideAuthor(
          authorKey: authorKey,
          displayName: comment.displayName,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Сообщения «${comment.displayName}» скрыты'),
        action: SnackBarAction(
          label: 'Отменить',
          onPressed: () {
            ref.read(chatHiddenUsersProvider.notifier).unhideAuthor(authorKey);
          },
        ),
      ),
    );
  }

  Future<void> _reportComment(IncidentComment comment) async {
    final reason = await showChatReportDialog(
      context,
      authorName: comment.displayName,
    );
    if (reason == null || !mounted) return;

    try {
      await ref.read(commentServiceProvider).reportComment(
            widget.incidentId,
            comment.id,
            reason: reason,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Жалоба отправлена администратору организации'),
          backgroundColor: AppTheme.green(context),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось отправить жалобу: ${ErrorMessageMapper.map(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Future<void> _confirmDelete(IncidentComment comment) async {
    final isLocalOnly = comment.isPendingLocal || comment.isFailedLocal;
    final confirmed = await showIosConfirmDialog(
      context,
      title: isLocalOnly ? 'Удалить неотправленное сообщение?' : 'Удалить сообщение?',
      message: isLocalOnly
          ? 'Сообщение будет удалено из локальной очереди и не отправится на сервер.'
          : 'Сообщение будет удалено у всех участников.',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;

    if (_editingComment?.id == comment.id) {
      _cancelEditing();
    }

    try {
      await ref
          .read(incidentChatProvider(widget.incidentId).notifier)
          .deleteComment(comment.id, outboxId: comment.localOutboxId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось удалить: ${ErrorMessageMapper.map(e)}'),
          backgroundColor: AppTheme.red(context),
        ),
      );
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    final editing = _editingComment;
    if (editing != null) {
      final text = _controller.text.trim();
      if (text.isEmpty) return;
      if (text == editing.text.trim()) {
        _cancelEditing();
        return;
      }
      setState(() => _sending = true);
      try {
        await ref
            .read(incidentChatProvider(widget.incidentId).notifier)
            .editComment(editing.id, text);
        if (!mounted) return;
        _cancelEditing();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Сообщение изменено'),
              duration: Duration(milliseconds: 1500),
            ),
          );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось изменить: ${ErrorMessageMapper.map(e)}'),
            backgroundColor: AppTheme.red(context),
          ),
        );
      } finally {
        if (mounted) setState(() => _sending = false);
      }
      return;
    }

    final text = _controller.text.trim();
    final attachment = _pending;
    if (text.isEmpty && attachment == null) return;
    final destination = widget.incidentId;
    final organization = _orgId;
    final session = TenantService.sessionGeneration;

    setState(() {
      _sending = true;
      _pending = null;
    });
    _restoringDraft = true;
    _controller.clear();
    _restoringDraft = false;
    _focusNode.requestFocus();

    try {
      final outcome = await ref
          .read(incidentChatProvider(widget.incidentId).notifier)
          .sendComment(
            text,
            attachmentPath: attachment?.path,
            attachmentBytes: attachment?.bytes,
            attachmentName: attachment?.name,
          );
      await ChatDraftStorage.clear(
        organizationId: organization,
        incidentId: destination,
      );
      if (outcome == WriteOutcome.queued && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Сохранено локально · отправится при появлении сети'),
            backgroundColor: AppTheme.orange(context),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      // Возвращаем текст и вложение при ошибке, чтобы ничего не пропало.
      if (!mounted ||
          widget.incidentId != destination ||
          session != TenantService.sessionGeneration) {
        return;
      }
      if (_controller.text.isEmpty && text.isNotEmpty) {
        _controller.text = text;
        _controller.selection = TextSelection.collapsed(offset: text.length);
      }
      setState(() => _pending = attachment);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is OfflineWriteNotPermitted
                ? offlineNotPermittedMessage
                : 'Не удалось отправить: ${ErrorMessageMapper.map(e)}',
          ),
          backgroundColor: AppTheme.red(context),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  void _openUserProfile(IncidentComment comment) {
    if (comment.userId == null || comment.userId == 0) return;
    final usersMap = ref.read(usersMapProvider).value ?? {};
    final user = usersMap[comment.userId];
    if (user != null) {
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (_) => UserProfileSheet(user: user),
      );
    }
  }

  String _formatTime(String createdAt) {
    try {
      final dt = DateTime.parse(createdAt).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }
}

/// Общая прокрутка для чата в карточке и на отдельном экране.
class IncidentChatHistory extends StatefulWidget {
  const IncidentChatHistory({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.padding,
    this.header,
    this.shrinkWrap = false,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsets padding;
  final Widget? header;
  final bool shrinkWrap;

  @override
  State<IncidentChatHistory> createState() => _IncidentChatHistoryState();
}

class _IncidentChatHistoryState extends State<IncidentChatHistory> {
  final _scroll = ScrollController();
  var _nearEnd = true;
  var _pending = 0;
  int _scrollRequest = 0;
  double? _lastViewportExtent;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _toEnd(animated: false);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final nearEnd = _scroll.position.extentAfter <= 80;
    if (nearEnd == _nearEnd) return;
    setState(() {
      _nearEnd = nearEnd;
      if (nearEnd) _pending = 0;
    });
  }

  @override
  void didUpdateWidget(IncidentChatHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    final added = widget.itemCount - oldWidget.itemCount;
    if (added > 0) {
      if (_nearEnd) {
        _toEnd();
      } else {
        _pending += added;
      }
    } else if ((widget.header != null) != (oldWidget.header != null) &&
        _nearEnd) {
      _toEnd(animated: false);
    }
  }

  void _toEnd({bool animated = true}) {
    final request = ++_scrollRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scroll.hasClients || request != _scrollRequest) return;
      final target = _scroll.position.maxScrollExtent;
      if (animated) {
        await _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scroll.jumpTo(target);
      }
      // Пока длинное сообщение ещё не построено, ListView только оценивает
      // его высоту. Уточняем конец после раскладки, если читатель не ушёл.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients || request != _scrollRequest) return;
        final pos = _scroll.position;
        if (pos.extentAfter > 1) _scroll.jumpTo(pos.maxScrollExtent);
      });
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasHeader = widget.header != null;
    final totalCount = widget.itemCount + (hasHeader ? 1 : 0);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.hasBoundedHeight) {
          final viewportHeight = constraints.maxHeight;
          final prevViewport = _lastViewportExtent;
          _lastViewportExtent = viewportHeight;
          if (prevViewport != null &&
              viewportHeight < prevViewport - 1 &&
              _nearEnd) {
            _toEnd(animated: false);
          }
        }
        final compactJump =
            constraints.hasBoundedHeight && constraints.maxHeight < 90;
        return Stack(
          children: [
            NotificationListener<UserScrollNotification>(
              onNotification: (event) {
                if (event.depth == 0 &&
                    event.direction != ScrollDirection.idle) {
                  ++_scrollRequest;
                }
                return false;
              },
              child: ListView.builder(
                controller: _scroll,
                shrinkWrap: widget.shrinkWrap,
                padding: widget.padding,
                itemCount: totalCount,
                itemBuilder: (context, index) {
                  if (hasHeader) {
                    if (index == 0) return widget.header!;
                    return widget.itemBuilder(context, index - 1);
                  }
                  return widget.itemBuilder(context, index);
                },
              ),
            ),
            if (!_nearEnd)
              Positioned(
                right: compactJump ? 8 : 12,
                bottom: compactJump ? 2 : 12,
                child: FilledButton.tonalIcon(
                  key: const Key('chat_jump_to_latest_btn'),
                  style: compactJump
                      ? FilledButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 24),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : null,
                  onPressed: _toEnd,
                  icon: Icon(
                    Icons.arrow_downward_rounded,
                    size: compactJump ? 14 : 16,
                  ),
                  label: Text(_pending > 0 ? 'Новые ($_pending)' : 'В конец'),
                ),
              ),
          ],
        );
      },
    );
  }
}
