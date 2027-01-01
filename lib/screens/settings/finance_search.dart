import 'package:flutter/material.dart';

import '../../finance/destinations.dart';
import '../../finance/finance_links.dart';
import '../../models/permission_key.dart';
import '../../services/permission_service.dart';
import 'settings_catalog.dart';

/// Ярлыки открывают те же маршруты, что и «Доходы и расходы». В обычном
/// списке настроек остаётся только вход в сам раздел.
SettingsSubgroup? financeSearchGroup(
  PermissionSnapshot rights, {
  required bool hasUk,
}) {
  if (MoneyPage.tabs(rights, hasUk: hasUk).isEmpty) return null;
  final has = rights.hasPermission;
  final cashier = has(PermissionKey.financeCashier);
  final staff = const [
    PermissionKey.payrollRead,
    PermissionKey.payrollManage,
    PermissionKey.payrollPay,
  ].any(has);
  final export = has(PermissionKey.financeExport);
  final entries = <SettingsEntry>[];

  void add(
    MoneyPage page,
    String subtitle,
    List<String> keywords, {
    String? title,
    String? route,
    IconData? icon,
    Color color = Colors.teal,
    bool quickSearch = false,
  }) {
    if (!page.allowed(rights)) return;
    final path = route ?? '/finance/${page.name}';
    entries.add(
      SettingsEntry(
        id: 'uk_finance_${path.split('/').last}',
        title: title ?? page.label,
        subtitle: subtitle,
        icon: icon ?? page.icon,
        iconColor: color,
        keywords: ['финансы УК', ...keywords],
        routeName: path,
        quickSearch: quickSearch,
        searchOnly: true,
      ),
    );
  }

  add(
    MoneyPage.overview,
    'Доступные средства, последние операции и итоги за период',
    ['сводка', 'баланс', 'остатки', 'движение денег'],
    title: 'Обзор финансов',
  );
  add(
    MoneyPage.reports,
    'Свободные деньги и сроки выплат на 7 или 30 дней',
    ['прогноз', 'кассовый разрыв', 'дефицит', 'нехватка денег', 'резервы'],
    title: 'Платёжный календарь',
    route: '/finance/calendar',
    icon: Icons.date_range_outlined,
  );
  add(
    MoneyPage.reports,
    'Сроки выплат и ожидаемые поступления',
    ['реестр обязательств', 'ожидаемый приход', 'план платежей'],
    title: 'Обязательства и поступления',
    route: '/finance/obligations',
    icon: Icons.event_note_outlined,
  );
  add(
    MoneyPage.reports,
    'Счета поставщиков, начисления и оплаты по домам и услугам',
    ['счёт РСО', 'ресурсоснабжение', 'разница начислений'],
    title: 'Сверка с РСО',
    route: '/finance/rso',
    icon: Icons.apartment_outlined,
  );
  add(
    MoneyPage.journal,
    'Поступления, расходы и переводы между счетами',
    [
      'история',
      'приход',
      'расход',
      'движение денег',
      'операции',
      'проводки',
      'журнал и счета',
    ],
    title: 'Журнал операций',
  );
  add(
    MoneyPage.shifts,
    'Смены и выдачи, поступления и сдача денег',
    [
      'кассир',
      'кассу',
      'кассы',
      'смена',
      'смену',
      'выдача',
      if (cashier) 'открыть смену',
      if (cashier) 'закрыть смену',
      'наличные',
      'чеки',
      'статус оплаты по QR',
      'статус оплаты по куар',
      'инкассация',
    ],
    title: 'Касса и смены',
    quickSearch: true,
  );
  if (cashier ||
      has(PermissionKey.financeRead) ||
      has(PermissionKey.financeReconcile)) {
    add(
      MoneyPage.shifts,
      'Обороты с января и перенесённый остаток',
      [
        'обнулить кассу',
        'обнуление кассы',
        'переход в новый год',
        'перенос остатка',
      ],
      title: 'Касса за год',
      route: '/finance/cash-year',
      icon: Icons.calendar_today_outlined,
    );
  }
  add(
    MoneyPage.reports,
    'Наличные, расходы, переводы и выручка каждого кассира',
    ['оборот касс', 'оплаты по кассирам', 'кассовый аппарат', 'доход кассира'],
    title: 'Кассы и кассиры',
    route: '/finance/cash-desks',
    icon: Icons.point_of_sale_rounded,
  );
  add(
    MoneyPage.settings,
    'Выберите кассу для показа безналичных поступлений',
    ['банковская касса', 'куда зачислять', 'настройка зачислений'],
    title: 'Поступления банка',
    route: '/finance/bank-routing',
    icon: Icons.account_balance_outlined,
  );
  if (MoneyPage.accounts.allowed(rights)) {
    add(MoneyPage.accounts, 'Остатки денег по кассам и банковским счетам', [
      'счёт',
      'балансы',
      'начальный остаток',
      'расчётный счёт',
      'журнал и счета',
      if (cashier) 'пересчёт наличных',
      if (has(PermissionKey.financeRead) && has(PermissionKey.financePost)) ...[
        'передать весь остаток',
        'объединить кассы',
      ],
      if (has(PermissionKey.financeManage)) 'добавить кассу или счёт',
    ]);
  } else if (cashier) {
    add(
      MoneyPage.shifts,
      'Указать сумму по акту для назначенной кассы',
      ['остаток', 'пересчитать', 'касса'],
      title: 'Пересчёт наличных',
      icon: MoneyPage.accounts.icon,
      route: '/finance/counts',
    );
  }
  add(
    MoneyPage.bank,
    'Выписка, сопоставление операций и расхождения',
    [
      'банковская выписка',
      'выписку',
      'сверить',
      'сверка банка',
      'полная выписка',
      'сверка дня',
      'пропуски выписки',
      'обороты банка',
      'выписка по счёту',
      'зачисления',
      'переводы',
    ],
    color: Colors.indigo,
  );
  add(
    MoneyPage.tasks,
    'Мои задачи по финансам и настройки уведомлений',
    ['задача', 'сроки', 'напомнить', 'напоминание', 'уведомления', 'пуш'],
    title: 'Задачи и напоминания',
    color: Colors.deepOrange,
  );
  add(
    MoneyPage.purchases,
    'Заявки на закупку, согласование и связь с инцидентами',
    [
      'покупки',
      'товары',
      'материалы',
      'инциденты',
      'закупка',
      'заявка',
      'поставщики',
    ],
    title: 'Закупки и инциденты',
    color: Colors.deepOrange,
  );
  add(
    MoneyPage.payroll,
    staff
        ? 'Сотрудники, договоры, начисления и выплаты'
        : 'Выдачи сотрудникам через кассу',
    [
      'зарплата',
      'зарплаты',
      'выплата',
      'заработная плата',
      if (staff) ...[
        'штат',
        'гпх',
        'ведомости',
        if (has(PermissionKey.payrollRead) ||
            has(PermissionKey.payrollManage)) ...[
          'удержания',
          'страховые взносы',
          'взносы работодателя',
        ],
        'сотрудников',
        'расчёты с сотрудниками',
      ],
    ],
    title: staff ? 'Штат и ГПХ' : 'Выплаты сотрудникам',
    color: Colors.indigo,
  );
  add(
    MoneyPage.reports,
    export
        ? 'Сверка итогов за период и выгрузка в XLSX или PDF'
        : 'Доходы, расходы и расхождения за выбранный период',
    [
      'отчёт',
      'сверить',
      'итоги',
      'сводка',
      'сверка итогов',
      if (export) 'экспорт excel эксель скачать',
    ],
    title: export ? 'Отчёты и выгрузка' : 'Отчёты и сверка итогов',
    color: Colors.indigo,
  );
  add(
    MoneyPage.reports,
    'Три формы за год по организации и по дому',
    [
      'годовой отчёт',
      'отчётность',
      'годовая',
      'за год',
      'годовой комплект',
      'комплект за год',
    ],
    title: 'Годовые отчёты',
    quickSearch: true,
    icon: Icons.calendar_month_outlined,
    route: '/finance/year',
    color: Colors.indigo,
  );
  add(
    MoneyPage.reports,
    export
        ? 'Баланс и финансовые результаты. В истории доступны PDF и Excel'
        : 'Баланс, финансовые результаты, пояснения и история версий',
    [
      'годовой',
      'годовые',
      'бух',
      'бух.',
      'бухотчётность',
      'бухотчёты',
      'бухгалтерской отчётности',
      'бухгалтерский баланс',
      'бухгалтерские отчёты',
      'бухгалтерия',
      'за год',
      'финансовых результатах',
      if (export) 'скачать выгрузка экспорт xlsx эксель редактируемая копия',
    ],
    title: 'Годовая бухгалтерская отчётность',
    route: '/finance/annual',
    icon: Icons.balance_rounded,
    color: Colors.indigo,
  );
  add(
    MoneyPage.reports,
    'Годовой отчёт о поступлениях и расходах УК по журналу операций',
    [
      'фхд',
      'архив ФХД',
      'история ФХД',
      'финансово хозяйственная',
      'финансово-хозяйственной деятельности',
      'деятельность УК',
      'отчёты за год',
      'годовые',
      if (export) 'скачать pdf',
    ],
    title: 'Финансово-хозяйственная деятельность',
    route: '/finance/activity',
    icon: Icons.stacked_bar_chart_rounded,
  );
  add(
    MoneyPage.reports,
    'Отчёт об управлении домом для собственников по форме 728/пр',
    [
      'мкд',
      'адрес',
      'управление домом',
      'отчёт управляющей компании',
      'отчёты по домам',
      'годовые',
      'за год',
      'жильцы',
      'минстрой',
      'гис жкх',
      if (export) 'скачать pdf',
    ],
    title: 'Годовой отчёт по дому',
    route: '/finance/building-year',
    icon: Icons.apartment_rounded,
    color: Colors.indigo,
  );
  add(MoneyPage.periods, 'Границы периода и история закрытий', [
    'месяц',
    'периоды',
    'проверка закрытия',
    'перенос на следующий месяц',
    if (has(PermissionKey.financeClose)) 'закрыть месяц',
    if (has(PermissionKey.financeReopen)) 'открыть период заново',
  ]);
  add(MoneyPage.readiness, 'Незавершённые операции перед закрытием периода', [
    'готовность',
    'проверить',
    'сверить учёт',
  ]);
  add(MoneyPage.settings, 'Часовой пояс и режим проведения операций', [
    'время',
    'город',
    'часовая зона',
    'настройка финансов',
  ]);
  add(
    MoneyPage.settings,
    'Правила использования средств, закупок и выплат',
    ['учётная политика', 'правила учёта', 'настройки учёта'],
    title: 'Правила организации',
    icon: Icons.rule_rounded,
    route: '/finance/policy',
  );
  add(
    MoneyPage.purchaseSettings,
    'Бюджеты домов, каталог товаров и назначение согласующих',
    [
      'настройка закупок',
      'бюджет дома',
      'лимит статьи',
      'бюджеты домов',
      'согласование',
      'согласующие',
      'справочник товаров',
    ],
    color: Colors.indigo,
  );
  if (FinanceAnalysisMenu.available(rights)) {
    entries.add(
      const SettingsEntry(
        id: 'uk_finance_analysis',
        title: 'Финансы в Pulse AI',
        subtitle: 'Выбор темы и просмотр сводки перед отправкой на анализ',
        keywords: [
          'ии',
          'пульсай',
          'пульс аи',
          'pulseai',
          'ии-аналитика',
          'пульс',
          'аи',
          'ай',
          'аналитика финансов',
          'финансовый анализ',
          'ук',
        ],
        icon: Icons.auto_awesome_outlined,
        iconColor: Colors.indigo,
        searchOnly: true,
        routeName: FinanceAnalysisMenu.route,
        quickSearch: true,
      ),
    );
  }
  return SettingsSubgroup(
    title: 'Доходы и расходы',
    entries: entries,
    requireEntryMatch: true,
  );
}
