import 'package:flutter/material.dart';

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
      String title,
      String source,
      String explanation,
    ) {
      return Card.outlined(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.pushNamed(context, '/finance/$path'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: colors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleMedium),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, size: 20),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  source,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(explanation, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Годовые отчёты')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('По организации', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  report(
                    'annual',
                    Icons.balance_rounded,
                    'Бухгалтерская отчётность',
                    'По данным бухгалтерского учёта',
                    'Баланс, финансовые результаты, пояснения и приложения. Выберите год и форму. Для заполнения нужны регистры бухгалтерии.',
                  ),
                  report(
                    'activity',
                    Icons.stacked_bar_chart_rounded,
                    'Финансово-хозяйственная деятельность',
                    'По журналу операций Teploservis',
                    'Движение денег за год, источники, статьи и распределение по домам. Проверьте полноту сведений по кассам и банку.',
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
                    'Отчёт об управлении домом',
                    'Приказ Минстроя России № 728/пр',
                    'Работы по содержанию и ремонту, стоимость управления, взыскания, начисления и поступления за выбранный год.',
                  ),
                  if (!canManage)
                    const Text(
                      'Для изменения отчётных данных нужно право настройки финансов.',
                    ),
                  if (!canExport)
                    const Text(
                      'Для сохранения файла нужно право выгрузки финансовых отчётов.',
                    ),
                  const SizedBox(height: 10),
                  Text(
                    'Подписание и размещение выполняются отдельно. Выгрузка не отправляет документы в ФНС или ГИС ЖКХ.',
                    style: theme.textTheme.bodySmall,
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
