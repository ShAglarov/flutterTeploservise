import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../models/permission_key.dart';
import '../services/permission_service.dart';
import '../utils/app_theme.dart';
import '../widgets/ios_ui.dart';
import 'destinations.dart';
import 'finance_guide.dart';

/// Each destination has a single tap target. Move the icon outside the title
/// row on very narrow screens so a large text size still leaves room for words.
class FinanceLink extends StatelessWidget {
  const FinanceLink({
    super.key,
    required this.title,
    required this.hint,
    required this.icon,
    required this.onTap,
    this.color,
    this.accent = false,
  });
  final String title, hint;
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  final bool accent;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = color ?? AppTheme.accent(context);
    return Semantics(
      button: true,
      child: IosGlassCard(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        tintColor: accent ? ink : null,
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow =
                box.maxWidth < 220 ||
                MediaQuery.textScalerOf(context).scale(16) > 22;
            final leading = IosSquircleIcon(
              icon: icon,
              color: ink,
              soft: true,
              size: 38,
            );
            final label = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.28,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
            final arrow = Icon(
              CupertinoIcons.chevron_right,
              size: 17,
              color: theme.colorScheme.onSurfaceVariant,
            );
            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [leading, const Spacer(), arrow]),
                  const SizedBox(height: 8),
                  label,
                ],
              );
            }
            return Row(
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(child: label),
                const SizedBox(width: 8),
                arrow,
              ],
            );
          },
        ),
      ),
    );
  }
}

class FinanceTools extends StatelessWidget {
  const FinanceTools(this.access, {super.key});
  final PermissionSnapshot access;

  @override
  Widget build(BuildContext context) {
    final has = access.hasPermission;
    final canRead = has(PermissionKey.financeRead);
    final insights = FinanceAnalysisMenu.available(access);
    Widget link(MoneyPage page, String hint, Color color) => FinanceLink(
      title: page.label,
      hint: hint,
      icon: page.icon,
      color: color,
      onTap: () => Navigator.of(context).pushNamed('/finance/${page.name}'),
    );
    Widget group(String title, List<Widget> children) => children.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IosSectionHeader(
                title,
                padding: const EdgeInsets.fromLTRB(5, 12, 5, 9),
              ),
              LayoutBuilder(
                builder: (context, box) {
                  if (box.maxWidth < 680 ||
                      MediaQuery.textScalerOf(context).scale(16) > 20) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < children.length; i += 2)
                        if (i + 1 == children.length)
                          children[i]
                        else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: children[i]),
                              const SizedBox(width: 12),
                              Expanded(child: children[i + 1]),
                            ],
                          ),
                    ],
                  );
                },
              ),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        group('Отчётность и анализ', [
          if (canRead)
            FinanceLink(
              title: 'Годовые отчёты',
              hint: 'Бухгалтерская отчётность, деятельность УК и отчёт по дому',
              icon: CupertinoIcons.calendar,
              color: AppTheme.systemIndigo,
              onTap: () => Navigator.of(context).pushNamed('/finance/year'),
            ),
          if (MoneyPage.reports.allowed(access))
            link(
              MoneyPage.reports,
              'Сверить доходы и расходы за период, выгрузить итоги',
              AppTheme.accent(context),
            ),
          if (canRead)
            FinanceLink(
              title: 'Кассы и кассиры',
              hint:
                  'Остатки, оплаты жителей, расходы и переводы по каждой кассе',
              icon: Icons.point_of_sale_rounded,
              color: Colors.teal,
              onTap: () =>
                  Navigator.of(context).pushNamed('/finance/cash-desks'),
            ),
          if (MoneyPage.readiness.allowed(access))
            link(
              MoneyPage.readiness,
              'Найти незавершённые операции перед закрытием',
              AppTheme.accent(context),
            ),
          if (insights) const FinanceAnalysisLink(),
        ]),
        group('Ежедневная работа', [
          if (MoneyPage.tasks.allowed(access))
            link(
              MoneyPage.tasks,
              'Найти свои задачи и настроить напоминания',
              Colors.deepOrange,
            ),
          if (MoneyPage.shifts.allowed(access))
            link(
              MoneyPage.shifts,
              'Найти смену, проверить поступления и сдачу денег',
              Colors.teal,
            ),
          if (MoneyPage.bank.allowed(access))
            link(
              MoneyPage.bank,
              'Сопоставить выписку с операциями и разобрать расхождения',
              AppTheme.systemIndigo,
            ),
          if (MoneyPage.accounts.allowed(access))
            link(
              MoneyPage.accounts,
              'Посмотреть остатки и проверить, где учитываются деньги',
              Colors.teal,
            ),
        ]),
        if (canRead)
          group('Платежи и обязательства', [
            FinanceLink(
              title: 'Платёжный календарь',
              hint: 'Хватит ли денег на ближайшие 7 или 30 дней',
              icon: Icons.date_range_outlined,
              onTap: () => Navigator.of(context).pushNamed('/finance/calendar'),
            ),
            FinanceLink(
              title: 'Обязательства и поступления',
              hint: 'Уточнить сроки выплат и ожидаемых поступлений',
              icon: Icons.event_note_outlined,
              onTap: () =>
                  Navigator.of(context).pushNamed('/finance/obligations'),
            ),
            FinanceLink(
              title: 'Сверка с РСО',
              hint: 'Проверить поступления по дому и услуге',
              icon: Icons.apartment_outlined,
              onTap: () => Navigator.of(context).pushNamed('/finance/rso'),
            ),
          ]),
        group('Контроль и настройка', [
          if (MoneyPage.periods.allowed(access))
            link(
              MoneyPage.periods,
              'Проверить границы периода и доступные действия',
              Colors.deepOrange,
            ),
          if (MoneyPage.settings.allowed(access))
            link(
              MoneyPage.settings,
              'Указать правила организации и параметры учёта',
              Colors.blueGrey,
            ),
          if (MoneyPage.purchaseSettings.allowed(access))
            link(
              MoneyPage.purchaseSettings,
              'Назначить согласующих и настроить каталог товаров',
              AppTheme.systemIndigo,
            ),
        ]),
      ],
    );
  }
}

class FinanceAnalysisLink extends StatelessWidget {
  const FinanceAnalysisLink({super.key});
  @override
  Widget build(BuildContext context) => FinanceLink(
    title: 'Финансы в Pulse AI',
    hint: 'Выбрать раздел и проверить сводку до отправки на анализ',
    icon: CupertinoIcons.sparkles,
    color: AppTheme.systemIndigo,
    accent: true,
    onTap: () => Navigator.of(context).pushNamed(FinanceAnalysisMenu.route),
  );
}

class FinanceAnalysisMenu extends StatelessWidget {
  const FinanceAnalysisMenu(this.access, {super.key});
  final PermissionSnapshot access;
  static const route = '/finance/analysis';
  static const topics = {
    'overview': (
      'Обзор финансов',
      'Как менялись доходы и расходы?',
      CupertinoIcons.chart_pie,
    ),
    'journal': (
      'Журнал операций',
      'Какие движения денег стоит проверить?',
      CupertinoIcons.list_bullet,
    ),
    'accounts': (
      'Кассы и счета',
      'Где проверить доступные остатки?',
      CupertinoIcons.creditcard,
    ),
    'bank': (
      'Банк и сверка',
      'Что осталось сопоставить с выпиской?',
      CupertinoIcons.building_2_fill,
    ),
    'receipts': (
      'Касса и смены',
      'На какие смены обратить внимание?',
      CupertinoIcons.tray_full,
    ),
    'tasks': (
      'Мои задачи',
      'Какие задачи выполнить в первую очередь?',
      CupertinoIcons.check_mark_circled,
    ),
    'purchases': (
      'Закупки',
      'Какие этапы требуют внимания?',
      CupertinoIcons.bag,
    ),
    'payroll': (
      'Штат и ГПХ',
      'Что проверить в расчётах с сотрудниками?',
      CupertinoIcons.person_2,
    ),
    'reports': (
      'Сверка итогов',
      'Что проверить перед подготовкой отчётов?',
      CupertinoIcons.doc_text_search,
    ),
    'annual': (
      'Бухгалтерская отчётность',
      'Что проверить в годовой форме?',
      CupertinoIcons.calendar,
    ),
    'activity': (
      'Деятельность УК',
      'Какие итоги года требуют пояснения?',
      CupertinoIcons.chart_bar,
    ),
    'building_year': (
      'Отчёты по домам',
      'Как идёт подготовка отчётов за год?',
      CupertinoIcons.house,
    ),
  };

  static bool available(PermissionSnapshot access) =>
      MoneyPage.tabs(access, hasUk: true).isNotEmpty &&
      topics.keys.any((topic) => FinanceInsightRequest(topic).allowed(access));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Финансы в Pulse AI')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                child: Text(
                  'Выберите задачу. Сначала вы увидите показатели текущей организации. Запросить разбор можно отдельно.',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              for (final entry in topics.entries)
                if (FinanceInsightRequest(entry.key).allowed(access))
                  FinanceLink(
                    key: ValueKey('finance-topic-${entry.key}'),
                    title: entry.value.$1,
                    hint: entry.value.$2,
                    icon: entry.value.$3,
                    onTap: () => Navigator.of(context).pushNamed(
                      FinanceInsightRequest.route,
                      arguments: FinanceInsightRequest(
                        entry.key,
                        fromMenu: true,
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
