import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import 'annual/screens.dart';
import 'finance_guide.dart';

/// Public routes always re-check the live finance permissions before opening a form.
class YearReports extends StatelessWidget {
  const YearReports({
    super.key,
    required this.canManage,
    required this.canExport,
  });

  final bool canManage;
  final bool canExport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget report(
      String path,
      IconData icon,
      Color accent,
      String title,
      String source,
      String explanation,
    ) {
      final stacked =
          MediaQuery.textScalerOf(context).scale(16) > 21 ||
          MediaQuery.sizeOf(context).width < 360;
      final heading = Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      );
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          child: InkWell(
            key: ValueKey('year-$path'),
            onTap: () {
              if (path == 'bundles') {
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const AnnualBundleScreen(),
                  ),
                );
              } else {
                Navigator.pushNamed(context, '/finance/$path');
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(9),
                          child: Icon(icon, color: accent, size: 23),
                        ),
                      ),
                      if (stacked)
                        const Spacer()
                      else ...[
                        const SizedBox(width: 12),
                        Expanded(child: heading),
                      ],
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                  if (stacked) ...[const SizedBox(height: 8), heading],
                  const SizedBox(height: 8),
                  Text(explanation, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  Text(
                    source,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Годовые отчёты'),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FinanceGuide(
                    topic: 'reports',
                    title: 'Какой отчёт выбрать?',
                    hint:
                        'Откройте нужную форму и выберите год. Для отчёта по дому сначала укажите адрес.',
                    steps: [
                      'Бухгалтерский баланс и финансовые результаты заполняйте по регистрам бухгалтерии.',
                      'Чтобы увидеть, откуда поступили деньги и на что их потратили, откройте отчёт о деятельности УК.',
                      'Для собственников выберите отчёт об управлении домом. Сверьте работы, начисления и поступления по адресу.',
                      'Проверьте итоговые суммы перед выгрузкой. Документы нужно подписать и разместить отдельно.',
                    ],
                    showAi: false,
                  ),
                  report(
                    'bundles',
                    Icons.folder_copy_outlined,
                    AppTheme.green(context),
                    'Общий комплект за год',
                    'Версии, изменения и выгрузка',
                    'Соберите бухгалтерскую форму, ФХД и отчёты домов. Сверьте закрытие декабря перед выпуском.',
                  ),
                  Text('По организации', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  report(
                    'annual',
                    Icons.balance_rounded,
                    colors.primary,
                    'Бухгалтерская отчётность',
                    'Источник — регистры бухгалтерии',
                    'Заполните баланс, отчёт о финансовых результатах и пояснения.',
                  ),
                  report(
                    'activity',
                    Icons.stacked_bar_chart_rounded,
                    AppTheme.green(context),
                    'Финансово-хозяйственная деятельность',
                    'Источник — журнал операций',
                    'Сверьте поступления и расходы по кассам, счетам и домам.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'По многоквартирному дому',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  report(
                    'building-year',
                    Icons.apartment_rounded,
                    AppTheme.systemIndigo,
                    'Отчёт об управлении домом',
                    'Приказ Минстроя России № 728/пр',
                    'Подготовьте для собственников перечень работ, стоимость управления, начисления и поступления за год.',
                  ),
                  if (!canManage || !canExport)
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ваши права',
                              style: theme.textTheme.titleMedium,
                            ),
                            if (!canManage) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Для изменения отчётных данных нужно право «Настройка касс и счетов».',
                              ),
                            ],
                            if (!canExport) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Для сохранения файла нужно право «Выгрузка отчётов».',
                              ),
                            ],
                            const SizedBox(height: 8),
                            const Text(
                              'Попросите администратора открыть «Управление пользователями» в настройках, выбрать вашу карточку и нажать «Права доступа».',
                            ),
                          ],
                        ),
                      ),
                    ),
                  Text(
                    'Подпишите и отправьте документы отдельно. При выгрузке Pulse только сохраняет файл.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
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
