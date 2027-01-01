import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/permission_key.dart';
import '../../providers/connectivity_provider.dart';
import '../../screens/settings/settings_catalog.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import 'api.dart';
import 'tasks_push.dart' show advanceAudience;

const advancePath = '/finance/advances';
const advanceTitle = 'Подотчёт и закупки';
const advanceAssistantPath = '$advancePath?section=assist';

const _searchRoles = {
  'advance.create',
  'advance.buy',
  'advance.approve',
  'advance.cash',
  'advance.account',
  'advance.bank',
  'advance.read',
};

bool canSearchAdvances(Set<String> grants) => grants.any(_searchRoles.contains);
bool canUseAssist(Set<String> grants) =>
    canSearchAdvances(grants) || grants.contains('advance.records');

/// Entry guard for a dedicated advance screen. Fetch no list of applications.
final advanceMenuProvider = FutureProvider.autoDispose<Set<String>>((
  ref,
) async {
  final org = ref.watch(currentOrganizationProvider);
  ref.watch(tenantSessionProvider);
  final mode = ref.watch(currentOrganizationFunctionProvider);
  final permissions = ref.watch(permissionStateProvider);
  if (org == null || org <= 0 ||
      !advanceAudience(permissions, mode.apiValue)) {
    return const {};
  }
  // The consumer owns recovery. Listening on MapScreen used to start a
  // request even when nobody had opened advances or enabled Spotlight.
  var retry = true;
  ref.listen<bool>(isOfflineProvider, (previous, offline) {
    if (previous == true && !offline && retry) ref.invalidateSelf();
  });
  if (ref.read(isOfflineProvider)) return const {};
  final api = ref.watch(advanceApiProvider);
  try {
    final result = await api.get('', query: {'context_only': true});
    retry = false;
    final context = result is Map ? result['context'] : null;
    if (context is! Map ||
        context['organization_id'] != org ||
        context['rights'] is! List) {
      return const {};
    }
    return Set.unmodifiable(
      (context['rights'] as List).whereType<String>().where(
        (s) => s.startsWith('advance.'),
      ),
    );
  } on AdvanceException catch (error) {
    retry = error.statusCode == null || error.statusCode! >= 500;
    return const {};
  }
});

/// A menu is a hint, not an access grant. Build it synchronously from the
/// current permission snapshot. Opening a destination still checks the server.
Set<String> advanceMenu(WidgetRef ref) {
  final org = ref.watch(currentOrganizationProvider);
  ref.watch(tenantSessionProvider);
  final snapshot = ref.watch(permissionStateProvider);
  final mode = ref.watch(currentOrganizationFunctionProvider);
  if (!snapshot.isLoaded || org == null || org <= 0) return const {};
  return PermissionKey.effectiveAdvanceRights(
    snapshot.permissions,
    mode.apiValue,
  );
}

/// Both settings and the operator palette use this catalogue. A match can
/// only navigate, including for words such as “выгрузка” or “выдать”.
SettingsSubgroup? advanceSearchGroup(Set<String> grants) {
  if (grants.isEmpty) return null;
  bool any(List<String> roles) =>
      roles.any((key) => grants.contains('advance.$key'));
  final buyer = any(['buy', 'create']);
  final review = any(['account', 'approve', 'read']);
  final cash = grants.contains('advance.cash');
  final accounting = grants.contains('advance.account');
  final forms =
      canSearchAdvances(grants) || grants.contains('advance.material');
  final records = grants.contains('advance.records');
  final export = grants.contains('advance.export') && (forms || records);
  SettingsEntry link(
    String section,
    String title,
    String subtitle,
    IconData icon,
    List<String> keywords, {
    bool visible = false,
  }) => SettingsEntry(
    id: 'advance_${section.isEmpty ? "home" : section}',
    title: title,
    subtitle: subtitle,
    icon: icon,
    iconColor: Colors.teal,
    routeName: section.isEmpty ? advancePath : '$advancePath?section=$section',
    keywords: keywords,
    searchOnly: !visible,
    quickSearch: section.isEmpty,
  );
  return SettingsSubgroup(
    title: 'Подотчёт',
    requireEntryMatch: true,
    entries: [
      link(
        '',
        advanceTitle,
        'Заявки, документы и задачи по вашей роли',
        CupertinoIcons.bag,
        [
          'под отчёт',
          'подотчёт',
          'аванс',
          'заявки',
          'закупка',
          if (buyer || review) ...[
            'взять деньги',
            'хознужды',
            'лампочки',
            'служебка',
          ],
          if (forms) ...[
            'приказ',
            'АО-1',
            'АО 1',
            'авансовый',
            'ПКО',
            'РКО',
            'возврат',
          ],
        ],
        visible: true,
      ),
      if (records)
        link(
          'records',
          'Документы организации',
          'Акты, обращения и письма',
          CupertinoIcons.folder,
          ['акты', 'письма', 'архив', 'переписка', 'входящие', 'исходящие'],
          visible: true,
        ),
      if (buyer)
        link(
          'mine',
          'Мои заявки',
          'Хознужды и покупки по поручению',
          CupertinoIcons.person,
          ['взять деньги', 'под отчёт', 'лампочки', 'служебка', 'подотчёт'],
        ),
      if (grants.contains('advance.approve'))
        link(
          'approval',
          'На согласовании',
          'Заявки, приказы и авансовые отчёты',
          CupertinoIcons.check_mark_circled,
          ['приказ', 'подпись', 'директор'],
        ),
      if (cash)
        link(
          'issue',
          'К выдаче',
          'Наличные по подписанным документам',
          CupertinoIcons.money_dollar_circle,
          ['РКО', 'выдать', 'кассир'],
        ),
      if (cash || accounting)
        link(
          'return',
          cash ? 'Принять остаток' : 'Возврат подотчёта',
          'Неиспользованные средства',
          CupertinoIcons.arrow_turn_down_left,
          ['ПКО', 'сдача', 'возврат'],
        ),
      if (accounting) ...[
        link(
          'check',
          'Проверить авансовые отчёты',
          'Смета, чеки и принятые расходы',
          CupertinoIcons.doc_text_search,
          ['АО-1', 'оригиналы', 'авансовый'],
        ),
        link(
          'reimburse',
          'Возмещение',
          'Расчёты с сотрудниками',
          CupertinoIcons.creditcard,
          ['перерасход', 'личные деньги'],
        ),
        link(
          'overdue',
          'Просрочено',
          'Нарушенные сроки по заявкам',
          CupertinoIcons.clock,
          ['просрочка', 'долг', 'срок отчёта'],
        ),
      ],
      if (forms)
        link(
          'forms',
          'Документы по заявке',
          'Печатные формы и версии',
          CupertinoIcons.doc_on_doc,
          ['архив', 'приказ', 'служебка', 'АО-1', 'авансовый', 'ПКО', 'РКО'],
        ),
      if (export)
        link(
          'export',
          'Выгрузка документов',
          'Пакет разрешённых документов',
          CupertinoIcons.archivebox,
          ['архив', 'выгрузка', 'zip', 'пакет'],
        ),
      if (canUseAssist(grants))
        link(
          'assist',
          'Подотчёт в Pulse AI',
          'Подсказки по доступным документам',
          CupertinoIcons.sparkles,
          [
            'пульс аи',
            'ии',
            'pulseai',
            if (records) 'проект письма',
            if (canSearchAdvances(grants)) ...[
              'похожие заявки',
              'смета',
              'поиск закупок',
            ],
          ],
        ),
      link(
        'tasks',
        'Задачи по подотчёту',
        'Сроки и напоминания',
        CupertinoIcons.bell,
        ['подотчёт', 'уведомления'],
      ),
    ],
  );
}
