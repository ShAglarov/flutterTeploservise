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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: disabled == null && !busy ? _generate : null,
          icon: busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome_outlined, size: 18),
          label: Text(
            busy
                ? 'Готовим суть…'
                : widget.incident.gisBriefSource == 'pulse'
                ? 'Обновить с Pulse AI'
                : 'Сформировать с Pulse AI',
          ),
        ),
        if (_verification case final frame?) GoogleVerificationPane(frame),
        if (disabled != null || _error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              disabled ?? _error!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: disabled == null
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
