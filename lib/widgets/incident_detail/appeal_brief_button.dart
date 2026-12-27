import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../models/incident_models.dart';
import '../../models/permission_key.dart';
import '../../providers/connectivity_provider.dart';
import '../../repositories/sync_repository.dart';
import '../../services/incident_ai_reply_service.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/appeal_brief.dart';
import '../google_verification_pane.dart';

/// One confirmed request for this letter, independent of automatic processing
/// of newly imported appeals. The server checks browser and organization policy.
class AppealBriefButton extends ConsumerStatefulWidget {
  const AppealBriefButton({super.key, required this.incident});

  final IncidentResponse incident;

  @override
  ConsumerState<AppealBriefButton> createState() => _AppealBriefButtonState();
}

class _AppealBriefButtonState extends ConsumerState<AppealBriefButton> {
  CancelToken? _request;
  bool _sending = false;
  IncidentAiVerificationFrame? _verification;
  String? _error;

  bool _allowed(PermissionSnapshot permissions) =>
      widget.incident.isGisAppeal &&
      widget.incident.id > 0 &&
      !preparingAppealBrief(widget.incident.gisBriefSource) &&
      (widget.incident.gisText?.trim().isNotEmpty ?? false) &&
      permissions.hasPermission(PermissionKey.incidentRead) &&
      permissions.hasPermission(PermissionKey.incidentUpdate);

  void _reset() {
    _request?.cancel();
    _request = null;
    _sending = false;
    _verification = null;
    _error = null;
  }

  @override
  void didUpdateWidget(AppealBriefButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.incident;
    final current = widget.incident;
    if (old.id != current.id ||
        old.gisAppealGuid != current.gisAppealGuid ||
        old.gisText != current.gisText ||
        preparingAppealBrief(current.gisBriefSource)) {
      _reset();
    }
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_request != null ||
        ref.read(isOfflineProvider) ||
        !_allowed(ref.read(permissionStateProvider))) {
      return;
    }
    final incident = widget.incident;
    final identity = ref.read(offlineIdentityProvider);
    final organization = ref.read(currentOrganizationProvider);
    final session = TenantService.sessionGeneration;
    final request = CancelToken();
    bool active() =>
        mounted &&
        request == _request &&
        !request.isCancelled &&
        identity == ref.read(offlineIdentityProvider) &&
        organization == ref.read(currentOrganizationProvider) &&
        session == TenantService.sessionGeneration &&
        _allowed(ref.read(permissionStateProvider));
    _request = request;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(
            incident.gisBriefSource == 'pulse'
                ? 'Обновить суть обращения?'
                : 'Сформировать суть обращения?',
          ),
          content: const Text(
            'В Google AI будет передан только обезличенный текст этого обращения. '
            'Pulse AI обновит тему и суть. Заметка сотрудника и ответ жителю сохранятся.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                incident.gisBriefSource == 'pulse'
                    ? 'Обновить'
                    : 'Сформировать',
              ),
            ),
          ],
        ),
      );
      if (confirmed != true ||
          !active() ||
          ref.read(isOfflineProvider) ||
          widget.incident.localPendingAck == true) {
        return;
      }
      setState(() {
        _sending = true;
        _error = null;
      });
      final repository = ref.read(syncRepositoryProvider);
      final result = await ref
          .read(incidentAiReplyServiceProvider)
          .generateAppealBrief(
            incident.id,
            cancelToken: request,
            onVerification: (frame) {
              if (active()) setState(() => _verification = frame);
            },
          );
      if (!active() || repository != ref.read(syncRepositoryProvider)) return;
      if (appealBrief(
        isAppeal: true,
        summary: result.summary,
        original: incident.gisText,
        source: 'pulse',
      ).summary.isEmpty) {
        throw const FormatException();
      }
      final applied = await repository.applyAppealBrief(incident, result);
      if (!active()) return;
      if (!applied) {
        _error =
            'Обращение изменилось. Обновите карточку, чтобы увидеть актуальную суть.';
      }
    } catch (error) {
      if (active()) _error = IncidentAiReplyService.errorMessage(error);
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _request = null;
          _sending = false;
          _verification = null;
        });
      }
    }
  }

  Widget _buildLabel(BuildContext context, String label) {
    return LayoutBuilder(
      builder: (labelCtx, labelBox) {
        final maxWidth = labelBox.maxWidth;
        if (!maxWidth.isFinite || maxWidth <= 0) return Text(label);
        const keepWithPreposition = ' с Pulse AI';
        const keepBrand = ' Pulse AI';
        final splitIdx = label.endsWith(keepWithPreposition)
            ? label.length - keepWithPreposition.length
            : (label.endsWith(keepBrand)
                  ? label.length - keepBrand.length
                  : -1);
        if (splitIdx <= 0) return Text(label);

        final style = DefaultTextStyle.of(labelCtx).style;
        final scaler = MediaQuery.textScalerOf(labelCtx);
        final dir = Directionality.of(labelCtx);

        double measure(String value) {
          final tp = TextPainter(
            text: TextSpan(text: value, style: style),
            maxLines: 1,
            textScaler: scaler,
            textDirection: dir,
          );
          try {
            tp.layout();
            return tp.width;
          } finally {
            tp.dispose();
          }
        }

        if (measure(label) <= maxWidth) return Text(label);

        final prefix = label.substring(0, splitIdx);
        final tail = label.substring(splitIdx + 1);
        final prefixWidth = measure(prefix);
        final tailWidth = measure(tail);
        final targetWidth = (prefixWidth > tailWidth ? prefixWidth : tailWidth)
            .ceilToDouble() +
            1;
        if (targetWidth >= maxWidth) return Text(label);
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: targetWidth),
          child: Text(label),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(currentOrganizationProvider, (_, _) => setState(_reset));
    ref.listen(tenantSessionProvider, (_, _) => setState(_reset));
    ref.listen(offlineIdentityProvider, (_, _) => setState(_reset));
    ref.listen(permissionStateProvider, (_, next) {
      if (!_allowed(next)) setState(_reset);
    });
    if (!_allowed(ref.watch(permissionStateProvider))) {
      return const SizedBox.shrink();
    }
    final busy = _sending;
    final disabled = ref.watch(isOfflineProvider)
        ? 'Для работы с Pulse AI нужен интернет.'
        : widget.incident.localPendingAck == true
        ? 'Дождитесь синхронизации изменений.'
        : null;
    final label = busy
        ? 'Готовим суть…'
        : widget.incident.gisBriefSource == 'pulse'
        ? 'Обновить с Pulse AI'
        : 'Сформировать с Pulse AI';
    return LayoutBuilder(
      builder: (ctx, box) {
        final fullWidth =
            box.maxWidth < 360 * MediaQuery.textScalerOf(ctx).scale(1.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                minimumSize: Size(fullWidth ? double.infinity : 0, 42),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: disabled == null && !busy ? _generate : null,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_outlined, size: 18),
              label: _buildLabel(ctx, label),
            ),
            if (_verification case final frame?) GoogleVerificationPane(frame),
            if (disabled != null || _error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    disabled ?? _error!,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: disabled == null
                          ? Theme.of(ctx).colorScheme.error
                          : Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
