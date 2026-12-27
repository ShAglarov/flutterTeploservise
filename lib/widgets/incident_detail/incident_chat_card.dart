import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/incident_models.dart';
import '../../models/permission_key.dart';
import '../../providers/chat_providers.dart';
import '../../providers/connectivity_provider.dart';
import '../../screens/incident_chat_screen.dart';
import '../../services/chat_hidden_users_service.dart';
import '../../services/comment_service.dart';
import '../../services/incident_whatsapp_delivery.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../services/user_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/chat_resilience.dart';
import '../../utils/error_message_mapper.dart';
import '../../utils/offline_write.dart';
import '../base_card.dart';
import '../chat_report_dialog.dart';
import '../incident_ai_reply.dart';
import '../incident_text_editor.dart';
import '../ios_ui.dart';
import '../resilient_ui.dart';
import '../user_avatar_widget.dart';
import '../user_profile_sheet.dart';
import 'chat_attachment.dart';
import 'chat_attachment_picker.dart';
import 'incident_dark_action_theme.dart';
import 'incident_whatsapp.dart';
import 'whatsapp_delivery_badge.dart';

class IncidentChatCard extends ConsumerStatefulWidget {
  final int incidentId;

  const IncidentChatCard({super.key, required this.incidentId});

  @override
  ConsumerState<IncidentChatCard> createState() => _IncidentChatCardState();
}

class _IncidentChatCardState extends ConsumerState<IncidentChatCard> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  bool _sending = false;
  PlatformFile? _pending;
  final Set<int> _temporarilyRevealedIds = {};
  bool _restoringDraft = false;
  IncidentComment? _editingComment;
  String? _savedDraftBeforeEdit;

  int get _orgId => ref.read(currentOrganizationProvider) ?? 0;

  @override
  void initState() {
    super.initState();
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
  void didUpdateWidget(covariant IncidentChatCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.incidentId != widget.incidentId) {
      _pending = null;
      _editingComment = null;
      _savedDraftBeforeEdit = null;
      _controller.clear();
      _restoreDraft();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onDraftChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _openFullScreenChat() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => IncidentChatScreen(incidentId: widget.incidentId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(incidentChatProvider(widget.incidentId));
    final myId = ref.watch(currentUserIdProvider);
    final permissions = ref.watch(permissionStateProvider);
    final canCreate = permissions.hasPermission(PermissionKey.incidentCommentCreate);
    final canDeleteAny = permissions.hasPermission(PermissionKey.incidentCommentDelete);
    final accent = AppTheme.accent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final actionBlue = IncidentDarkActions.actionBlue(context);
    final count = chatState.value?.length ?? 0;

    final openButton = Material(
      color: isDark ? actionBlue.withAlpha(32) : accent.withAlpha(18),
      borderRadius: BorderRadius.circular(AppTheme.pillCornerRadius),
      child: InkWell(
        onTap: _openFullScreenChat,
        borderRadius: BorderRadius.circular(AppTheme.pillCornerRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.pillCornerRadius),
            border: Border.all(
              color: isDark ? actionBlue.withAlpha(115) : accent.withAlpha(48),
              width: isDark ? 0.85 : 0.7,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Открыть',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: actionBlue,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 17, color: actionBlue),
            ],
          ),
        ),
      ),
    );
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final card = BaseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Заголовок карточки ──
          LayoutBuilder(
            builder: (context, headerBox) {
              final compactHeader = headerBox.maxWidth < 340 * textScale;
              if (!compactHeader) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IosSquircleIcon(
                          icon: Icons.chat_bubble_rounded,
                          color: accent,
                          size: 32,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Чат и история',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                    color: onSurface,
                                  ),
                                ),
                              ),
                              if (count > 0) ...[
                                const SizedBox(width: 8),
                                IosStatusPill(
                                  label: '$count',
                                  color: actionBlue,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        openButton,
                      ],
                    ),
                    IncidentWhatsappButton(incidentId: widget.incidentId),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IosSquircleIcon(
                        icon: Icons.chat_bubble_rounded,
                        color: accent,
                        size: 30,
                        iconSize: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Чат и история',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                height: 1.2,
                                color: onSurface,
                              ),
                            ),
                            if (count > 0)
                              IosStatusPill(label: '$count', color: actionBlue),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      openButton,
                      IncidentWhatsappButton(incidentId: widget.incidentId),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          if (ref.watch(isOfflineProvider)) ...[
            OfflineFreshnessBadge(
              cachedAt: ref.watch(chatFreshnessProvider(widget.incidentId)).value,
              onRefresh: () => ref
                  .read(incidentChatProvider(widget.incidentId).notifier)
                  .catchUp(fullIfEmpty: true),
            ),
            const SizedBox(height: 8),
          ],

          // ── Тело чата ──
          chatState.when(
            data: (comments) {
              if (comments.isEmpty) {
                return _buildEmptyState(context, accent, onSurface);
              }
              return _buildMessageList(
                context,
                comments: comments,
                myId: myId,
                canCreate: canCreate,
                canDeleteAny: canDeleteAny,
              );
            },
            loading: () => _buildStatusShell(
              context,
              child: const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
            error: (err, _) => _buildStatusShell(
              context,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 28,
                      color: AppTheme.red(context),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Не удалось загрузить сообщения',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () =>
                          ref.invalidate(incidentChatProvider(widget.incidentId)),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // ── Поле ввода или read-only плашка ──
          if (canCreate) ...[
            if (_editingComment != null)
              _buildEditingBanner(context, actionBlue, onSurface),
            LayoutBuilder(
              builder: (composerCtx, box) {
                final compactComposer = box.maxWidth < 340 * textScale;
                final composerTheme = Theme.of(composerCtx);
                final bar = IncidentComposerBar(
                  key: ValueKey(widget.incidentId),
                  controller: _controller,
                  enabled: !_sending,
                  child: IncidentAiReplyButton(
                    incidentId: widget.incidentId,
                    controller: _controller,
                    enabled: !_sending,
                  ),
                );
                if (!compactComposer) return bar;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Theme(
                    data: composerTheme.copyWith(
                      textButtonTheme: TextButtonThemeData(
                        style:
                            (composerTheme.textButtonTheme.style ??
                                    const ButtonStyle())
                                .copyWith(
                                  padding: const WidgetStatePropertyAll(
                                    EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                  ),
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size(0, 36),
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                      ),
                      iconButtonTheme: IconButtonThemeData(
                        style:
                            (composerTheme.iconButtonTheme.style ??
                                    const ButtonStyle())
                                .copyWith(
                                  padding: const WidgetStatePropertyAll(
                                    EdgeInsets.all(6),
                                  ),
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size(36, 36),
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                      ),
                    ),
                    child: bar,
                  ),
                );
              },
            ),
            if (_pending != null && _editingComment == null)
              _buildPendingAttachment(context, _pending!),
            _buildInputRow(context, accent, onSurface, isDark),
          ] else
            _buildReadOnlyBanner(context, onSurface),
        ],
      ),
    );
    return IncidentDarkActions.wrapTheme(context: context, child: card);
  }

  Widget _buildStatusShell(BuildContext context, {required Widget child}) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 148),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.glassBorder(context), width: 0.7),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }

  Widget _buildEmptyState(BuildContext context, Color accent, Color onSurface) {
    return _buildStatusShell(
      context,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IosSquircleIcon(
              icon: Icons.chat_bubble_outline_rounded,
              color: accent,
              size: 42,
              iconSize: 21,
            ),
            const SizedBox(height: 10),
            Text(
              'Пока нет сообщений',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Напишите комментарий или обновите статус',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: onSurface.withAlpha(135),
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(
    BuildContext context, {
    required List<IncidentComment> comments,
    required int? myId,
    required bool canCreate,
    required bool canDeleteAny,
  }) {
    final isNarrow = MediaQuery.sizeOf(context).width < 420;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 340),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.glassBorder(context), width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: IncidentChatHistory(
        key: ValueKey(widget.incidentId),
        shrinkWrap: true,
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 6 : 10,
          vertical: 10,
        ),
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
                if (showDate) _buildDateSeparator(context, comment.createdAt),
                _buildSystemMessage(context, comment),
              ],
            );
          }

          final isMine = myId != null &&
              comment.userId != null &&
              comment.userId == myId;

          final prev = index > 0 ? comments[index - 1] : null;
          final showAuthorHeader = !isMine &&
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
              if (showDate) _buildDateSeparator(context, comment.createdAt),
              Consumer(
                builder: (context, deliveryRef, _) => _buildBubble(
                  context,
                  comment,
                  isMine: isMine,
                  showAvatar: showAuthorHeader,
                  canEdit: canEdit,
                  canDelete: canDelete,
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
      ),
    );
  }

  Widget _buildDateSeparator(BuildContext context, String dateStr) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final label = _formatDateLabel(dateStr);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: AppTheme.subtleFill(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.glassBorder(context), width: 0.6),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: onSurface.withAlpha(135),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSystemMessage(BuildContext context, IncidentComment comment) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final timeStr = _formatTime(comment.createdAt);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                size: 13,
                color: onSurface.withAlpha(130),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  timeStr.isNotEmpty ? '${comment.text} · $timeStr' : comment.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.3,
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

  Widget _buildWhatsappAvatar(
    BuildContext context,
    IncidentComment comment,
    double radius,
  ) {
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
    BuildContext context,
    IncidentComment comment, {
    required bool isMine,
    required bool showAvatar,
    required bool canEdit,
    required bool canDelete,
    WhatsappDeliverySummary? whatsappDelivery,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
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
        padding: const EdgeInsets.only(top: 4, bottom: 2, right: 40),
        child: Container(
          key: Key('chat_card_hidden_placeholder_${comment.id}'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
                size: 14,
                color: onSurface.withAlpha(125),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Сообщение скрыто',
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withAlpha(140),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                key: Key('chat_card_reveal_btn_${comment.id}'),
                onTap: () => setState(() => _temporarilyRevealedIds.add(comment.id)),
                child: Text(
                  'Показать',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: IncidentDarkActions.actionBlue(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final bubbleColor = isMine
        ? accent
        : isDark
            ? AppTheme.subtleFill(context)
            : colorScheme.surface;

    final textColor = isMine ? Colors.white : onSurface;
    final nameColor = isDark ? const Color(0xFF5AC8FA) : accent;
    final timeColor = isMine
        ? Colors.white.withAlpha(228)
        : (isDark ? const Color(0xFFBDC3D1) : const Color(0xFF4E535F));
    final isNarrow = MediaQuery.sizeOf(context).width < 420;
    final sideInset = isNarrow ? 10.0 : 40.0;
    final avatarRadius = isNarrow ? 12.0 : 14.0;
    final residentTextColor = isDark
        ? AppTheme.systemMint
        : (Color.lerp(AppTheme.systemMint, onSurface, 0.42) ?? AppTheme.systemMint);

    final deleteButton = canDelete && AppTheme.isDesktopPlatform
        ? Tooltip(
            message: 'Удалить сообщение',
            child: InkWell(
              onTap: () => _confirmDelete(comment),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.delete_outline_rounded,
                  size: 15,
                  color: onSurface.withAlpha(105),
                ),
              ),
            ),
          )
        : null;

    final canReport = !isMine &&
        !comment.isPendingLocal &&
        !comment.isFailedLocal &&
        comment.id > 0;
    final canCopy = comment.chatCaption.trim().isNotEmpty;

    final reportButton = canReport && AppTheme.isDesktopPlatform
        ? Tooltip(
            message: 'Пожаловаться администратору',
            child: InkWell(
              key: Key('chat_card_report_btn_${comment.id}'),
              onTap: () => _reportComment(comment),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.flag_outlined,
                  size: 15,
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
        top: showAvatar ? 8 : 3,
        bottom: 2,
        left: isMine ? sideInset : 0,
        right: isMine ? 0 : sideInset,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMine) ...[
            if (showAvatar)
              comment.isWhatsappComment
                  ? _buildWhatsappAvatar(context, comment, avatarRadius)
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
                padding: EdgeInsets.symmetric(
                  horizontal: isNarrow ? 10 : 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isMine ? 18 : 4),
                    bottomRight: Radius.circular(isMine ? 4 : 18),
                  ),
                  border: isMine
                      ? null
                      : Border.all(
                          color: AppTheme.glassBorder(context),
                          width: 0.7,
                        ),
                  boxShadow: !isDark && !isMine
                      ? [
                          BoxShadow(
                            color: Colors.black.withAlpha(8),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: IntrinsicWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isMine && showAvatar)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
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
                                    fontSize: 11.5,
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
                          compact: true,
                          framed: true,
                          onAccent: isMine,
                        ),
                      if (comment.chatCaption.isNotEmpty)
                        Text(
                          comment.chatCaption,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.32,
                            color: textColor,
                          ),
                        ),
                      const SizedBox(height: 3),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 4,
                          children: [
                            if (canCopy)
                              Tooltip(
                                message: 'Копировать сообщение',
                                child: InkWell(
                                  key: Key('chat_card_copy_btn_${comment.id}'),
                                  onTap: () => _copyComment(comment),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Icon(
                                      Icons.copy_rounded,
                                      size: 14.5,
                                      color: timeColor,
                                    ),
                                  ),
                                ),
                              ),
                            if (canEdit)
                              Tooltip(
                                message: 'Редактировать сообщение',
                                child: InkWell(
                                  key: Key('chat_card_edit_btn_${comment.id}'),
                                  onTap: () => _startEditing(comment),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 14.5,
                                      color: timeColor,
                                    ),
                                  ),
                                ),
                              ),
                            if (canCopy || canEdit) const SizedBox(width: 4),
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
                            if (comment.isPendingLocal) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Icons.schedule_rounded,
                                size: 12,
                                color: timeColor,
                              ),
                            ] else if (comment.isFailedLocal) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Icons.error_outline_rounded,
                                size: 12,
                                color: AppTheme.red(context),
                              ),
                            ] else if (whatsappDelivery != null) ...[
                              WhatsappDeliveryBadge(
                                summary: whatsappDelivery,
                                onAccent: isMine,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (comment.isFailedLocal && comment.localOutboxId != null) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          runSpacing: 6,
                          children: [
                            InkWell(
                              onTap: () => ref
                                  .read(incidentChatProvider(widget.incidentId).notifier)
                                  .retryPendingMessage(comment.localOutboxId!),
                              child: Text(
                                'Повторить',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: IncidentDarkActions.actionBlue(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              onTap: () => ref
                                  .read(incidentChatProvider(widget.incidentId).notifier)
                                  .deletePendingMessage(comment.localOutboxId!),
                              child: Text(
                                'Удалить',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.red(context),
                                ),
                              ),
                            ),
                          ],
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

  Widget _buildPendingAttachment(BuildContext context, PlatformFile file) {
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

    const badgeSize = 32.0;
    const closeSize = 36.0;
    final compactHeight = MediaQuery.sizeOf(context).height < 420;
    final maxLines = compactHeight ? 2 : 3;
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
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorder, width: 1.15),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: badgeSize,
            height: badgeSize,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: badgeBorder, width: 0.85),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: badgeSize),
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
            icon: Icon(Icons.close_rounded, size: 20, color: onSurface),
            style: IconButton.styleFrom(
              backgroundColor: onSurface.withAlpha(isDark ? 26 : 16),
              side: BorderSide(
                color: onSurface.withAlpha(isDark ? 52 : 34),
                width: 0.9,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              fixedSize: const Size.square(closeSize),
              minimumSize: const Size.square(closeSize),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditingBanner(BuildContext context, Color accent, Color onSurface) {
    final editing = _editingComment!;
    return Container(
      key: const Key('chat_card_editing_banner'),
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
            key: const Key('chat_card_edit_cancel_btn'),
            tooltip: 'Отменить редактирование',
            onPressed: _sending ? null : _cancelEditing,
            icon: Icon(Icons.close_rounded, size: 17, color: onSurface.withAlpha(160)),
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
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
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canCopy)
              ListTile(
                key: const ValueKey('chat_card_action_copy'),
                leading: Icon(Icons.copy_rounded, color: AppTheme.accent(ctx)),
                title: const Text('Копировать текст'),
                onTap: () => Navigator.pop(ctx, 'copy'),
              ),
            if (canEdit)
              ListTile(
                key: const ValueKey('chat_card_action_edit'),
                leading: Icon(Icons.edit_outlined, color: AppTheme.accent(ctx)),
                title: const Text('Редактировать сообщение'),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
            if (canReport)
              ListTile(
                key: const ValueKey('chat_card_action_report'),
                leading: Icon(Icons.flag_outlined, color: AppTheme.orange(ctx)),
                title: const Text('Пожаловаться администратору'),
                onTap: () => Navigator.pop(ctx, 'report'),
              ),
            if (authorKey != null)
              ListTile(
                key: const ValueKey('chat_card_action_hide_user'),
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
                key: const ValueKey('chat_card_action_delete'),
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

  Widget _buildInputRow(
    BuildContext context,
    Color accent,
    Color onSurface,
    bool isDark,
  ) {
    final destination = widget.incidentId;
    final hintColor = isDark
        ? const Color(0xFF9EA6B8)
        : const Color(0xFF5A6070);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        final isEmpty = value.text.isEmpty;
        final hasText = value.text.trim().isNotEmpty;
        final hasAttachment = _editingComment == null && _pending != null;
        final active = (hasText || hasAttachment) && !_sending;
        final btnBottom = isEmpty ? 0.0 : 3.0;

        return Row(
          crossAxisAlignment: isEmpty
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.end,
          children: [
            if (widget.incidentId > 0 && _editingComment == null) ...[
              Padding(
                padding: EdgeInsets.only(bottom: btnBottom),
                child: ChatAttachmentButton(
                  key: const Key('chat_card_attach_btn'),
                  selected: _pending != null,
                  onPicked: _sending
                      ? null
                      : (file) {
                          if (widget.incidentId == destination) {
                            setState(() => _pending = file);
                          }
                        },
                ),
              ),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.subtleFill(context),
                  borderRadius: BorderRadius.circular(
                    AppTheme.pillCornerRadius,
                  ),
                  border: Border.all(
                    color: AppTheme.glassBorder(context),
                    width: 0.75,
                  ),
                ),
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  enabled: !_sending,
                  minLines: 1,
                  maxLines: 10,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 16,
                    height: 1.4,
                  ),
                  decoration: InputDecoration(
                    filled: false,
                    isDense: true,
                    hintText: _editingComment != null
                        ? 'Изменить сообщение...'
                        : 'Написать сообщение...',
                    hintStyle: TextStyle(
                      color: hintColor,
                      fontSize: 14.5,
                      height: 1.35,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 38,
              height: 38,
              margin: EdgeInsets.only(bottom: btnBottom),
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
                  key: const Key('chat_card_send_btn'),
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
                            _editingComment != null
                                ? Icons.check_rounded
                                : Icons.arrow_upward_rounded,
                            size: 20,
                            color: active
                                ? Colors.white
                                : onSurface.withAlpha(90),
                          ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildReadOnlyBanner(BuildContext context, Color onSurface) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.glassBorder(context), width: 0.7),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 15,
            color: onSurface.withAlpha(120),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Нет права на добавление комментариев — только чтение',
              style: TextStyle(
                fontSize: 12.5,
                color: onSurface.withAlpha(140),
              ),
            ),
          ),
        ],
      ),
    );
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

    try {
      await ref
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
    } catch (e) {
      if (!mounted ||
          widget.incidentId != destination ||
          session != TenantService.sessionGeneration) {
        return;
      }
      setState(() => _pending = attachment);
      if (_controller.text.isEmpty) {
        _controller.text = text;
        _controller.selection = TextSelection.collapsed(offset: text.length);
      }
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

  Future<void> _confirmDelete(IncidentComment comment) async {
    final confirmed = await showIosConfirmDialog(
      context,
      title: 'Удалить сообщение?',
      message: 'Сообщение будет удалено у всех участников.',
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

  String _formatDateLabel(String dateStr) {
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final messageDate = DateTime(dt.year, dt.month, dt.day);

      if (messageDate == today) return 'Сегодня';
      if (messageDate == today.subtract(const Duration(days: 1))) {
        return 'Вчера';
      }
      return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}';
    } catch (_) {
      return dateStr;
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
