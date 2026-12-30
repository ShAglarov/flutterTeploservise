part of 'screens.dart';

/// Same destinations in the menu and the form. Addresses and amounts never
/// leave the permission-guarded report route when the menu is open.
enum _Chapter {
  home('Дом и управляющая организация', Icons.apartment_rounded),
  maintenance(
    '1. Содержание общего имущества',
    Icons.cleaning_services_outlined,
  ),
  repairs('2. Текущий ремонт', Icons.handyman_outlined),
  management('3. Управление домом', Icons.business_center_outlined),
  claims('4. Работа с должниками', Icons.gavel_rounded),
  payments('5. Начисления и поступления', Icons.receipt_long_outlined);

  const _Chapter(this.title, this.icon);
  final String title;
  final IconData icon;
}

class _Notice extends StatelessWidget {
  const _Notice(
    this.text, {
    this.icon = Icons.info_outline_rounded,
    this.error = false,
  });
  final String text;
  final IconData icon;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = error ? theme.colorScheme.error : theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tone.withValues(alpha: .085),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: tone),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
            ],
          ),
        ),
      ),
    );
  }
}

const _signed = {'repair_opening', 'repair_closing', 'opening', 'closing'};
const _money = {
  'repair_due',
  'cost',
  'management',
  'recovered',
  'charged',
  'received',
};
const _quantity = {'area', 'planned', 'done'};

TextInputType _keyboard(String name) => switch (name) {
  'phone' => TextInputType.phone,
  'email' => TextInputType.emailAddress,
  'ogrn' || 'inn' || 'claims' || 'lawsuits' => TextInputType.number,
  'published_on' => TextInputType.datetime,
  _ when _signed.contains(name) => const TextInputType.numberWithOptions(
    decimal: true,
    signed: true,
  ),
  _ when _money.contains(name) || _quantity.contains(name) || name == 'price' =>
    const TextInputType.numberWithOptions(decimal: true),
  _ => TextInputType.text,
};

// Explain server validation without disclosing raw field paths or changing
// any of the values typed by the user.
String _correction(String name) => switch (name) {
  'published_on' => 'Проверьте день, месяц и год. Например, 15.03.2026.',
  'inn' => 'Введите 10 или 12 цифр без пробелов.',
  'ogrn' => 'Введите 13 или 15 цифр без пробелов.',
  'email' => 'Укажите адрес вида mail@example.ru или оставьте поле пустым.',
  'claims' || 'lawsuits' => 'Укажите целое число от нуля, без пробелов.',
  'area' =>
    'Укажите площадь больше нуля с точностью до трёх знаков после запятой.',
  'price' => 'Введите цену от нуля, до четырёх знаков после запятой.',
  'unit' => 'Укажите краткое обозначение до 24 символов, например м².',
  _ when _quantity.contains(name) =>
    'Введите количество от нуля, до трёх знаков после запятой.',
  _ when _money.contains(name) =>
    'Введите сумму от нуля с точностью до копейки, например 1250,50.',
  _ when _signed.contains(name) =>
    'Введите сумму с точностью до копейки. Перед отрицательной суммой поставьте минус.',
  _ => 'Введите до 220 символов в одну строку.',
};

/// Resolve the first invalid field against the very form that was submitted.
/// Never point to another row when the backend returns an unfamiliar path.
typedef _Issue = ({_Chapter chapter, _Row target, String field});

_Issue? _issueFor(_Row form, List location) {
  final start = location.indexOf('form');
  if (start < 0 || start + 1 >= location.length) return null;
  final keys = location.sublist(start + 1);
  final key = keys.last;
  if (key is! String || !_labels.containsKey(key)) return null;
  if (keys.length == 1) {
    final chapter = switch (key) {
      'repair_opening' || 'repair_due' || 'repair_closing' => _Chapter.repairs,
      'management' => _Chapter.management,
      'claims' || 'lawsuits' || 'recovered' => _Chapter.claims,
      _ => _Chapter.home,
    };
    return (chapter: chapter, target: form, field: key);
  }
  if (keys.length == 2 && const ['owners', 'tenants'].contains(keys.first)) {
    return (
      chapter: _Chapter.payments,
      target: form[keys.first] as _Row,
      field: key,
    );
  }
  if (keys.length == 3 &&
      const ['maintenance', 'repairs'].contains(keys.first)) {
    final index = keys[1];
    final rows = form[keys.first] as List;
    if (index is! int || index < 0 || index >= rows.length) return null;
    return (
      chapter: keys.first == 'maintenance'
          ? _Chapter.maintenance
          : _Chapter.repairs,
      target: rows[index] as _Row,
      field: key,
    );
  }
  return null;
}
