# 01 · Матрица зависимостей

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Направление от импортирующей библиотеки к импортированной. Вес — число уникальных упорядоченных пар файлов с import или export. Повторный импорт и одновременный экспорт одной цели не увеличивают вес. Все альтернативы URI объединены. Части включены в свою библиотеку. Проект не разбит на отдельные пакеты по этим границам.

## Физические слои

Буква «·» означает ноль. Диагональ считает зависимости между файлами внутри каталога. Строка main.dart относится к файлу в корне lib.

| Источник ↓ | database | finance | help | main.dart | management_registry | models | providers | repositories | screens | services | utils | widgets | Всего |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| database | 5 | · | · | · | · | · | · | · | · | 2 | 1 | · | 8 |
| finance | 6 | 192 | · | · | · | 12 | 9 | 2 | 9 | 62 | 30 | 12 | 334 |
| help | · | · | · | · | · | · | · | · | · | · | · | · | 0 |
| main.dart | 1 | 6 | · | · | · | · | 8 | 2 | 9 | 27 | 8 | 5 | 66 |
| management_registry | 4 | · | · | · | 41 | 16 | 10 | · | 2 | 25 | 7 | 5 | 110 |
| models | 1 | · | · | · | · | 18 | · | 1 | · | · | 22 | · | 42 |
| providers | 15 | · | · | · | 1 | 36 | 23 | 8 | · | 91 | 29 | · | 203 |
| repositories | 3 | · | · | · | · | 9 | 2 | 4 | · | 11 | 8 | · | 37 |
| screens | 16 | 27 | 1 | · | 7 | 169 | 115 | 14 | 328 | 382 | 374 | 433 | 1866 |
| services | 29 | 2 | · | · | · | 99 | 19 | 20 | · | 361 | 121 | · | 651 |
| utils | 2 | · | · | · | · | 21 | · | · | · | 5 | 39 | · | 67 |
| widgets | 9 | 1 | · | · | 16 | 198 | 77 | 19 | 24 | 258 | 279 | 291 | 1172 |

## Функциональные группы

`K` Общие механизмы · `A` Доступ и администрирование · `H` Дома, карты и инфраструктура · `I` Инциденты и коммуникации · `B` Абоненты и расчёты · `D` Интеграции и документы · `P` Поиск, анализ и проверка · `F` Финансовый контур

| Источник ↓ | K | A | H | I | B | D | P | F | Всего |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| K | 373 | 61 | 45 | 26 | 14 | 5 | 1 | 9 | 534 |
| A | 201 | 178 | 15 | 7 | 36 | 11 | 1 | 5 | 454 |
| H | 344 | 85 | 406 | 41 | 4 | 16 | 2 | 5 | 903 |
| I | 241 | 110 | 63 | 205 | 2 | 13 | 15 | 3 | 652 |
| B | 473 | 115 | 51 | 14 | 275 | 36 | 2 | 14 | 980 |
| D | 225 | 47 | 17 | 10 | 27 | 175 | 6 | · | 507 |
| P | 37 | 35 | 10 | 12 | 6 | 2 | 86 | 4 | 192 |
| F | 64 | 64 | · | 5 | 5 | 3 | 1 | 192 | 334 |

## Связи 59 областей

Матрица дана в разреженном виде. Пропущенная пара имеет оба значения 0. Для каждой цели показано число пар библиотек по директивам **I** и число пар физических файлов по разрешённым ссылкам **R**. Внутренние пары сохранены. R учитывает также ссылки между частями и обращения через выведенный тип или переэкспорт. Ссылки подсчитаны независимым проходом по SimpleIdentifier и NamedType без import, export и комментариев. Это зависимости в исходном коде без оценки частоты вызова.

Указано по одному проверяемому примеру на направление. В колонке I путь ведёт на строку директивы, в колонке R — на использование указанного символа. Код J справа ведёт к месту объявления по данным разрешения Dart. Все прочие директивы перечислены у соответствующего файла в каталоге.

[A01](#a01) · [A02](#a02) · [A03](#a03) · [A04](#a04) · [A05](#a05) · [A06](#a06) · [B01](#b01) · [B02](#b02) · [B03](#b03) · [B04](#b04) · [B05](#b05) · [B06](#b06) · [B07](#b07) · [B08](#b08) · [B09](#b09) · [B10](#b10) · [D01](#d01) · [D02](#d02) · [D03](#d03) · [D04](#d04) · [F00](#f00) · [F01](#f01) · [F02](#f02) · [F03](#f03) · [F04](#f04) · [F05](#f05) · [F06](#f06) · [F07](#f07) · [F08](#f08) · [F09](#f09) · [F10](#f10) · [F11](#f11) · [H01](#h01) · [H02](#h02) · [H03](#h03) · [H04](#h04) · [H05](#h05) · [H06](#h06) · [H07](#h07) · [H08](#h08) · [I01](#i01) · [I02](#i02) · [I03](#i03) · [I04](#i04) · [I05](#i05) · [I06](#i06) · [K01](#k01) · [K02](#k02) · [K03](#k03) · [K04](#k04) · [K05](#k05) · [K06](#k06) · [K07](#k07) · [K08](#k08) · [K09](#k09) · [K10](#k10) · [P01](#p01) · [P02](#p02) · [P03](#p03)

<a id="a01"></a>
### A01 · Сессия, пользователи, профиль и права

[Файлы](01_catalog_a.md#a01) · Импортируют или экспортируют эту область [A02](#a02), [A03](#a03), [A04](#a04), [A05](#a05), [B01](#b01), [B02](#b02), [B03](#b03), [B05](#b05), [B06](#b06), [B07](#b07), [B08](#b08), [B09](#b09), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F00](#f00), [F01](#f01), [F02](#f02), [F03](#f03), [F04](#f04), [F05](#f05), [F06](#f06), [F07](#f07), [F08](#f08), [F09](#f09), [F10](#f10), [F11](#f11), [H01](#h01), [H02](#h02), [H04](#h04), [H05](#h05), [H06](#h06), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [I06](#i06), [K01](#k01), [K02](#k02), [K03](#k03), [K05](#k05), [K06](#k06), [K07](#k07), [K08](#k08), [K09](#k09), [P01](#p01), [P02](#p02), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 58 | 74 | [J199:2](01_catalog_a.md#j199) → [J235](01_catalog_a.md#j235) | [J199:22](01_catalog_a.md#j199) → [J235](01_catalog_a.md#j235) `UserRole.fromJson` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 11 | 13 | [J242:7](01_catalog_a.md#j242) → [J224](01_catalog_a.md#j224) | [J242:103](01_catalog_a.md#j242) → [J543](01_catalog_a.md#j543) `CurrentOrganization.set` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 3 | 3 | [J344:9](01_catalog_a.md#j344) → [J556](01_catalog_a.md#j556) | [J344:388](01_catalog_a.md#j344) → [J418](01_catalog_a.md#j418) `VpnHelpScreen` |
| [A05](01_catalog_a.md#a05) · Рабочая геолокация и расписание | 2 | 2 | [J242:12](01_catalog_a.md#j242) → [J551](01_catalog_a.md#j551) | [J242:183](01_catalog_a.md#j242) → [J551](01_catalog_a.md#j551) `WorkLocationService.disconnect` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 1 | 1 | [J242:16](01_catalog_a.md#j242) → [J259](01_catalog_h.md#j259) | [J242:94](01_catalog_a.md#j242) → [J260](01_catalog_h.md#j260) `mapDataProvider` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 1 | 1 | [J279:5](01_catalog_a.md#j279) → [J440](01_catalog_i.md#j440) | [J279:100](01_catalog_a.md#j279) → [J440](01_catalog_i.md#j440) `ChatHiddenUsersNotifier.clearAll` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 1 | 1 | [J695:6](01_catalog_a.md#j695) → [J460](01_catalog_i.md#j460) | [J695:11](01_catalog_a.md#j695) → [J460](01_catalog_i.md#j460) `IncidentAiVerificationFrame` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 15 | 15 | [J279:10](01_catalog_a.md#j279) → [J558](01_catalog_k.md#j558) | [J279:71](01_catalog_a.md#j279) → [J753](01_catalog_k.md#j753) `showIosConfirmDialog` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 24 | 24 | [J242:6](01_catalog_a.md#j242) → [J248](01_catalog_k.md#j248) | [J242:115](01_catalog_a.md#j242) → [J437](01_catalog_k.md#j437) `tokenRefreshCoordinatorProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 6 | 6 | [J242:26](01_catalog_a.md#j242) → [J006](01_catalog_k.md#j006) | [J242:102](01_catalog_a.md#j242) → [J006](01_catalog_k.md#j006) `OfflineIdentityNotifier.clear` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 7 | 7 | [J242:14](01_catalog_a.md#j242) → [J435](01_catalog_k.md#j435) | [J242:198](01_catalog_a.md#j242) → [J435](01_catalog_k.md#j435) `BackgroundProcessGate.transitionTo` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 7 | 7 | [J242:23](01_catalog_a.md#j242) → [J521](01_catalog_k.md#j521) | [J242:111](01_catalog_a.md#j242) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K07](01_catalog_k.md#k07) · Уведомления и платформенные push-сервисы | 3 | 3 | [J242:9](01_catalog_a.md#j242) → [J485](01_catalog_k.md#j485) | [J242:170](01_catalog_a.md#j242) → [J548](01_catalog_k.md#j548) `WindowsNotificationService.stop` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J363:20](01_catalog_a.md#j363) → [J595](01_catalog_k.md#j595) | [J363:303](01_catalog_a.md#j363) → [J595](01_catalog_k.md#j595) `handleMediaPickerError` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 10 | 10 | [J242:13](01_catalog_a.md#j242) → [J602](01_catalog_k.md#j602) | [J242:126](01_catalog_a.md#j242) → [J557](01_catalog_k.md#j557) `logDebug` |
| [K10](01_catalog_k.md#k10) · Обновления и установщики | 2 | 2 | [J344:6](01_catalog_a.md#j344) → [J471](01_catalog_k.md#j471) | [J344:404](01_catalog_a.md#j344) → [J778](01_catalog_k.md#j778) `NativeUpdatePanel.supported` |

<a id="a02"></a>
### A02 · Организации, реквизиты и выбор контекста

[Файлы](01_catalog_a.md#a02) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [A04](#a04), [A05](#a05), [A06](#a06), [B01](#b01), [B02](#b02), [B03](#b03), [B05](#b05), [B07](#b07), [B08](#b08), [B09](#b09), [B10](#b10), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F00](#f00), [F02](#f02), [F04](#f04), [F05](#f05), [F06](#f06), [F07](#f07), [F09](#f09), [F10](#f10), [H01](#h01), [H02](#h02), [H04](#h04), [H05](#h05), [H06](#h06), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [K01](#k01), [K03](#k03), [K04](#k04), [K05](#k05), [K06](#k06), [K07](#k07), [P01](#p01), [P02](#p02), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J357:7](01_catalog_a.md#j357) → [J506](01_catalog_a.md#j506) | [J357:648](01_catalog_a.md#j357) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 15 | 16 | [J266:4](01_catalog_a.md#j266) → [J224](01_catalog_a.md#j224) | [J266:11](01_catalog_a.md#j266) → [J224](01_catalog_a.md#j224) `OrganizationResponse` |
| [A06](01_catalog_a.md#a06) · Резервные копии, выгрузки и фоновые задания | 1 | 1 | [J359:14](01_catalog_a.md#j359) → [J298](01_catalog_a.md#j298) | [J359:310](01_catalog_a.md#j359) → [J298](01_catalog_a.md#j298) `BackupsScreen` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 2 | 2 | [J357:8](01_catalog_a.md#j357) → [J535](01_catalog_b.md#j535) | [J357:650](01_catalog_a.md#j357) → [J535](01_catalog_b.md#j535) `canManageSber` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 3 | 3 | [J358:11](01_catalog_a.md#j358) → [J526](01_catalog_h.md#j526) | [J358:633](01_catalog_a.md#j358) → [J526](01_catalog_h.md#j526) `registryAccessSummaryProvider` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 10 | 10 | [J357:12](01_catalog_a.md#j357) → [J558](01_catalog_k.md#j558) | [J357:102](01_catalog_a.md#j357) → [J558](01_catalog_k.md#j558) `AppTheme.green` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 6 | 6 | [J357:11](01_catalog_a.md#j357) → [J437](01_catalog_k.md#j437) | [J357:59](01_catalog_a.md#j357) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J266:3](01_catalog_a.md#j266) → [J006](01_catalog_k.md#j006) | [J266:12](01_catalog_a.md#j266) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J357:15](01_catalog_a.md#j357) → [J600](01_catalog_k.md#j600) | [J357:127](01_catalog_a.md#j357) → [J600](01_catalog_k.md#j600) `offlineWriteOptions` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 4 | 4 | [J266:6](01_catalog_a.md#j266) → [J519](01_catalog_k.md#j519) | [J266:13](01_catalog_a.md#j266) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J543:6](01_catalog_a.md#j543) → [J557](01_catalog_k.md#j557) | [J543:67](01_catalog_a.md#j543) → [J557](01_catalog_k.md#j557) `logDebug` |

<a id="a03"></a>
### A03 · Настройки, справка и юридические сведения

[Файлы](01_catalog_a.md#a03) · Импортируют или экспортируют эту область [A01](#a01), [B01](#b01), [B03](#b03), [B06](#b06), [B07](#b07), [D01](#d01), [F06](#f06), [H01](#h01), [K01](#k01), [K10](#k10), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 19 | 20 | [J284:5](01_catalog_a.md#j284) → [J227](01_catalog_a.md#j227) | [J284:105](01_catalog_a.md#j284) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 6 | 6 | [J414:11](01_catalog_a.md#j414) → [J224](01_catalog_a.md#j224) | [J414:818](01_catalog_a.md#j414) → [J543](01_catalog_a.md#j543) `TenantService.isSuperadmin` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 15 | 23 | [J284:4](01_catalog_a.md#j284) → [J157](01_catalog_a.md#j157) | [J156:3](01_catalog_a.md#j156) → [J157](01_catalog_a.md#j157) `GuideArticle` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 2 | 2 | [J414:66](01_catalog_a.md#j414) → [J288](01_catalog_a.md#j288) | [J414:1070](01_catalog_a.md#j414) → [J289](01_catalog_a.md#j289) `ActivityMonitorScreen` |
| [A05](01_catalog_a.md#a05) · Рабочая геолокация и расписание | 3 | 4 | [J414:21](01_catalog_a.md#j414) → [J272](01_catalog_a.md#j272) | [J414:2025](01_catalog_a.md#j414) → [J423](01_catalog_a.md#j423) `myWorkLocationProvider` |
| [A06](01_catalog_a.md#a06) · Резервные копии, выгрузки и фоновые задания | 1 | 2 | [J414:38](01_catalog_a.md#j414) → [J450](01_catalog_a.md#j450) | [J414:671](01_catalog_a.md#j414) → [J450](01_catalog_a.md#j450) `fullDumpServiceProvider` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 3 | 3 | [J414:59](01_catalog_a.md#j414) → [J286](01_catalog_b.md#j286) | [J414:1056](01_catalog_a.md#j414) → [J354](01_catalog_b.md#j354) `OffBalanceScreen` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 4 | 4 | [J414:81](01_catalog_a.md#j414) → [J405](01_catalog_b.md#j405) | [J414:808](01_catalog_a.md#j414) → [J268](01_catalog_b.md#j268) `pendingResidentRegistrationsCountProvider` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 6 | 6 | [J284:11](01_catalog_a.md#j284) → [J300](01_catalog_b.md#j300) | [J284:129](01_catalog_a.md#j284) → [J407](01_catalog_b.md#j407) `ResourceRulesScreen` |
| [B04](01_catalog_b.md#b04) · Льготы и субсидии | 2 | 2 | [J414:92](01_catalog_a.md#j414) → [J299](01_catalog_b.md#j299) | [J414:1218](01_catalog_a.md#j414) → [J299](01_catalog_b.md#j299) `BenefitsScreen` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 4 | 4 | [J284:8](01_catalog_a.md#j284) → [J596](01_catalog_b.md#j596) | [J284:130](01_catalog_a.md#j284) → [J350](01_catalog_b.md#j350) `MeterBulkReadingsScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 3 | 3 | [J284:14](01_catalog_a.md#j284) → [J371](01_catalog_b.md#j371) | [J284:132](01_catalog_a.md#j284) → [J371](01_catalog_b.md#j371) `ReceiptGenerationScreen` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 3 | 3 | [J414:36](01_catalog_a.md#j414) → [J535](01_catalog_b.md#j535) | [J414:1018](01_catalog_a.md#j414) → [J535](01_catalog_b.md#j535) `canManageSber` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 2 | 2 | [J414:50](01_catalog_a.md#j414) → [J677](01_catalog_b.md#j677) | [J414:183](01_catalog_a.md#j414) → [J677](01_catalog_b.md#j677) `pickDefaultDebtBackfillAnchor` |
| [B10](01_catalog_b.md#b10) · Финансовый аудит начислений | 1 | 1 | [J414:100](01_catalog_a.md#j414) → [J297](01_catalog_b.md#j297) | [J414:1084](01_catalog_a.md#j414) → [J297](01_catalog_b.md#j297) `AuditFinanceScreen` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 3 | 3 | [J284:12](01_catalog_a.md#j284) → [J328](01_catalog_d.md#j328) | [J284:135](01_catalog_a.md#j284) → [J328](01_catalog_d.md#j328) `GisScreen` |
| [D02](01_catalog_d.md#d02) · Центр импорта и файлы XLS | 3 | 3 | [J414:74](01_catalog_a.md#j414) → [J318](01_catalog_d.md#j318) | [J414:1104](01_catalog_a.md#j414) → [J334](01_catalog_d.md#j334) `ImportXlsScreen` |
| [D03](01_catalog_d.md#d03) · Сравнение и сопоставление адресов | 1 | 1 | [J414:102](01_catalog_a.md#j414) → [J292](01_catalog_d.md#j292) | [J414:1729](01_catalog_a.md#j414) → [J292](01_catalog_d.md#j292) `AddressCompareScreen` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 4 | 4 | [J414:89](01_catalog_a.md#j414) → [J403](01_catalog_d.md#j403) | [J414:1322](01_catalog_a.md#j414) → [J403](01_catalog_d.md#j403) `ReportsScreen` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 3 | 3 | [J409:3](01_catalog_a.md#j409) → [J069](01_catalog_f.md#j069) | [J409:15](01_catalog_a.md#j409) → [J069](01_catalog_f.md#j069) `MoneyPage.tabs` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 1 | 1 | [J414:15](01_catalog_a.md#j414) → [J020](01_catalog_f.md#j020) | [J414:1089](01_catalog_a.md#j414) → [J020](01_catalog_f.md#j020) `advanceSearchGroup` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 2 | 3 | [J414:19](01_catalog_a.md#j414) → [J259](01_catalog_h.md#j259) | [J414:1871](01_catalog_a.md#j414) → [J261](01_catalog_h.md#j261) `mapShowPipesProvider` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 3 | 3 | [J414:12](01_catalog_a.md#j414) → [J219](01_catalog_h.md#j219) | [J414:1529](01_catalog_a.md#j414) → [J410](01_catalog_h.md#j410) `HouseExportScreen.title` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 2 | 2 | [J414:106](01_catalog_a.md#j414) → [J167](01_catalog_h.md#j167) | [J414:1742](01_catalog_a.md#j414) → [J167](01_catalog_h.md#j167) `HouseDuplicatesScreen` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 1 | 1 | [J414:26](01_catalog_a.md#j414) → [J438](01_catalog_h.md#j438) | [J414:5080](01_catalog_a.md#j414) → [J438](01_catalog_h.md#j438) `BoilerHouseService.reassignManager` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 1 | 1 | [J414:104](01_catalog_a.md#j414) → [J330](01_catalog_i.md#j330) | [J414:2179](01_catalog_a.md#j414) → [J330](01_catalog_i.md#j330) `HiddenUsersScreen` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 2 | 2 | [J414:51](01_catalog_a.md#j414) → [J723](01_catalog_i.md#j723) | [J414:1508](01_catalog_a.md#j414) → [J723](01_catalog_i.md#j723) `IncidentAiPermissions.canConfigureIncidentAi` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 1 | 1 | [J414:84](01_catalog_a.md#j414) → [J420](01_catalog_i.md#j420) | [J414:1695](01_catalog_a.md#j414) → [J420](01_catalog_i.md#j420) `WhatsappBroadcastScreen` |
| [I06](01_catalog_i.md#i06) · Объявления | 1 | 1 | [J414:83](01_catalog_a.md#j414) → [J295](01_catalog_i.md#j295) | [J414:1682](01_catalog_a.md#j414) → [J295](01_catalog_i.md#j295) `AnnouncementsManagementScreen` |
| [K01](01_catalog_k.md#k01) · Запуск, оболочка и вкладки | 1 | 0 | [J414:84](01_catalog_a.md#j414) → [J419](01_catalog_k.md#j419) | — |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 13 | 14 | [J284:7](01_catalog_a.md#j284) → [J558](01_catalog_k.md#j558) | [J284:38](01_catalog_a.md#j284) → [J558](01_catalog_k.md#j558) `AppTheme` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 6 | 6 | [J414:27](01_catalog_a.md#j414) → [J248](01_catalog_k.md#j248) | [J414:173](01_catalog_a.md#j414) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 7 | 7 | [J284:10](01_catalog_a.md#j284) → [J779](01_catalog_k.md#j779) | [J284:133](01_catalog_a.md#j284) → [J779](01_catalog_k.md#j779) `OfflineGuard` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 2 | 2 | [J414:46](01_catalog_a.md#j414) → [J610](01_catalog_k.md#j610) | [J414:3554](01_catalog_a.md#j414) → [J821](01_catalog_k.md#j821) `showWebSocketDiagnosticsSheet` |
| [K07](01_catalog_k.md#k07) · Уведомления и платформенные push-сервисы | 2 | 2 | [J414:57](01_catalog_a.md#j414) → [J829](01_catalog_k.md#j829) | [J414:2067](01_catalog_a.md#j414) → [J341](01_catalog_k.md#j341) `IosPushSettingsPanel` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 2 | 2 | [J414:41](01_catalog_a.md#j414) → [J507](01_catalog_k.md#j507) | [J414:212](01_catalog_a.md#j414) → [J507](01_catalog_k.md#j507) `printServiceProvider` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 2 | [J414:45](01_catalog_a.md#j414) → [J602](01_catalog_k.md#j602) | [J414:2025](01_catalog_a.md#j414) → [J602](01_catalog_k.md#j602) `AppPlatform.isMobile` |
| [K10](01_catalog_k.md#k10) · Обновления и установщики | 6 | 6 | [J342:6](01_catalog_a.md#j342) → [J471](01_catalog_k.md#j471) | [J342:547](01_catalog_a.md#j342) → [J778](01_catalog_k.md#j778) `NativeUpdatePanel.supported` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 1 | 1 | [J414:90](01_catalog_a.md#j414) → [J293](01_catalog_p.md#j293) | [J414:822](01_catalog_a.md#j414) → [J293](01_catalog_p.md#j293) `canOpenAiAnalytics` |

<a id="a04"></a>
### A04 · Действия сотрудников, активность и присутствие

[Файлы](01_catalog_a.md#a04) · Импортируют или экспортируют эту область [A03](#a03), [B05](#b05), [B06](#b06), [B10](#b10), [H01](#h01), [I01](#i01), [K02](#k02), [K05](#k05), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 5 | 5 | [J288:8](01_catalog_a.md#j288) → [J227](01_catalog_a.md#j227) | [J288:120](01_catalog_a.md#j288) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 2 | 2 | [J237:6](01_catalog_a.md#j237) → [J543](01_catalog_a.md#j543) | [J237:14](01_catalog_a.md#j237) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 11 | 16 | [J237:3](01_catalog_a.md#j237) → [J191](01_catalog_a.md#j191) | [J192:19](01_catalog_a.md#j192) → [J193](01_catalog_a.md#j193) `_$ActivityChangeFromJson` |
| [A06](01_catalog_a.md#a06) · Резервные копии, выгрузки и фоновые задания | 1 | 1 | [J288:21](01_catalog_a.md#j288) → [J356](01_catalog_a.md#j356) | [J288:510](01_catalog_a.md#j288) → [J356](01_catalog_a.md#j356) `OperationJobsScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J289:27](01_catalog_a.md#j289) → [J360](01_catalog_b.md#j360) | [J289:1325](01_catalog_a.md#j289) → [J360](01_catalog_b.md#j360) `PaymentDocumentsScreen` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 3 | 3 | [J289:11](01_catalog_a.md#j289) → [J217](01_catalog_b.md#j217) | [J289:153](01_catalog_a.md#j289) → [J217](01_catalog_b.md#j217) `LegalCaseSummary.fromJson` |
| [B10](01_catalog_b.md#b10) · Финансовый аудит начислений | 2 | 2 | [J288:10](01_catalog_a.md#j288) → [J573](01_catalog_b.md#j573) | [J288:904](01_catalog_a.md#j288) → [J686](01_catalog_b.md#j686) `FinanceAuditCard` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 1 | 1 | [J288:9](01_catalog_a.md#j288) → [J207](01_catalog_f.md#j207) | [J288:901](01_catalog_a.md#j288) → [J207](01_catalog_f.md#j207) `financeEntities` |
| [H08](01_catalog_h.md#h08) · Оборудование, компоненты и дефекты | 1 | 1 | [J553:4](01_catalog_a.md#j553) → [J206](01_catalog_h.md#j206) | [J553:223](01_catalog_a.md#j553) → [J206](01_catalog_h.md#j206) `EquipmentCatalogs.unitStatusLabels` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 6 | 6 | [J191:7](01_catalog_a.md#j191) → [J558](01_catalog_k.md#j558) | [J191:308](01_catalog_a.md#j191) → [J558](01_catalog_k.md#j558) `AppTheme.systemPurple` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 5 | 5 | [J289:13](01_catalog_a.md#j289) → [J437](01_catalog_k.md#j437) | [J289:331](01_catalog_a.md#j289) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 3 | 3 | [J237:2](01_catalog_a.md#j237) → [J006](01_catalog_k.md#j006) | [J237:13](01_catalog_a.md#j237) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J289:21](01_catalog_a.md#j289) → [J600](01_catalog_k.md#j600) | [J289:1530](01_catalog_a.md#j289) → [J600](01_catalog_k.md#j600) `offlineWriteOptions` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 6 | 6 | [J237:5](01_catalog_a.md#j237) → [J519](01_catalog_k.md#j519) | [J237:15](01_catalog_a.md#j237) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J289:14](01_catalog_a.md#j289) → [J447](01_catalog_k.md#j447) | [J289:396](01_catalog_a.md#j289) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 2 | [J289:19](01_catalog_a.md#j289) → [J597](01_catalog_k.md#j597) | [J289:411](01_catalog_a.md#j289) → [J602](01_catalog_k.md#j602) `AppPlatform` |

<a id="a05"></a>
### A05 · Рабочая геолокация и расписание

[Файлы](01_catalog_a.md#a05) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [H01](#h01), [K01](#k01), [K06](#k06), [K07](#k07).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 7 | 10 | [J272:6](01_catalog_a.md#j272) → [J199](01_catalog_a.md#j199) | [J272:13](01_catalog_a.md#j272) → [J199](01_catalog_a.md#j199) `APIUserResponse` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J551:16](01_catalog_a.md#j551) → [J543](01_catalog_a.md#j543) | [J551:170](01_catalog_a.md#j551) → [J543](01_catalog_a.md#j543) `TenantService` |
| [A05](01_catalog_a.md#a05) · Рабочая геолокация и расписание | 6 | 7 | [J272:9](01_catalog_a.md#j272) → [J551](01_catalog_a.md#j551) | [J272:31](01_catalog_a.md#j272) → [J551](01_catalog_a.md#j551) `mayRequestWorkLocation` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 2 | 3 | [J830:6](01_catalog_a.md#j830) → [J245](01_catalog_h.md#j245) | [J830:278](01_catalog_a.md#j830) → [J262](01_catalog_h.md#j262) `resolvedMapTileSourceProvider` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 1 | 1 | [J830:11](01_catalog_a.md#j830) → [J558](01_catalog_k.md#j558) | [J830:279](01_catalog_a.md#j830) → [J558](01_catalog_k.md#j558) `AppTheme` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 4 | 4 | [J272:10](01_catalog_a.md#j272) → [J248](01_catalog_k.md#j248) | [J272:73](01_catalog_a.md#j272) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 3 | 3 | [J272:5](01_catalog_a.md#j272) → [J006](01_catalog_k.md#j006) | [J272:14](01_catalog_a.md#j272) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J551:12](01_catalog_a.md#j551) → [J493](01_catalog_k.md#j493) | [J551:149](01_catalog_a.md#j551) → [J493](01_catalog_k.md#j493) `offlineNoStoreExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 1 | [J551:14](01_catalog_a.md#j551) → [J522](01_catalog_k.md#j522) | [J551:148](01_catalog_a.md#j551) → [J522](01_catalog_k.md#j522) `httpOnlyExtraKey` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 4 | 4 | [J423:9](01_catalog_a.md#j423) → [J602](01_catalog_k.md#j602) | [J423:419](01_catalog_a.md#j423) → [J602](01_catalog_k.md#j602) `AppPlatform.isMobile` |

<a id="a06"></a>
### A06 · Резервные копии, выгрузки и фоновые задания

[Файлы](01_catalog_a.md#a06) · Импортируют или экспортируют эту область [A02](#a02), [A03](#a03), [A04](#a04), [D02](#d02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 3 | 3 | [J298:6](01_catalog_a.md#j298) → [J224](01_catalog_a.md#j224) | [J298:48](01_catalog_a.md#j298) → [J224](01_catalog_a.md#j224) `OrganizationResponse` |
| [A06](01_catalog_a.md#a06) · Резервные копии, выгрузки и фоновые задания | 5 | 5 | [J298:7](01_catalog_a.md#j298) → [J436](01_catalog_a.md#j436) | [J298:20](01_catalog_a.md#j298) → [J436](01_catalog_a.md#j436) `BackupList` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 5 | 5 | [J298:15](01_catalog_a.md#j298) → [J558](01_catalog_k.md#j558) | [J298:158](01_catalog_a.md#j298) → [J674](01_catalog_k.md#j674) `showControlledDialog` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 5 | 5 | [J298:8](01_catalog_a.md#j298) → [J248](01_catalog_k.md#j248) | [J298:126](01_catalog_a.md#j298) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 4 | 4 | [J298:5](01_catalog_a.md#j298) → [J006](01_catalog_k.md#j006) | [J298:21](01_catalog_a.md#j298) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J298:10](01_catalog_a.md#j298) → [J276](01_catalog_k.md#j276) | [J298:127](01_catalog_a.md#j298) → [J276](01_catalog_k.md#j276) `outboxActorScopeProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 2 | 2 | [J298:13](01_catalog_a.md#j298) → [J519](01_catalog_k.md#j519) | [J298:22](01_catalog_a.md#j298) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 3 | 3 | [J448:13](01_catalog_a.md#j448) → [J447](01_catalog_k.md#j447) | [J448:348](01_catalog_a.md#j448) → [J447](01_catalog_k.md#j447) `FileExportHelper` |

<a id="b01"></a>
### B01 · Лицевые счета и массовые изменения

[Файлы](01_catalog_b.md#b01) · Импортируют или экспортируют эту область [A03](#a03), [B02](#b02), [B03](#b03), [B06](#b06), [B07](#b07), [D01](#d01), [D02](#d02), [H02](#h02), [I05](#i05), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 14 | 14 | [J275:4](01_catalog_b.md#j275) → [J227](01_catalog_a.md#j227) | [J275:18](01_catalog_b.md#j275) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 3 | 4 | [J286:18](01_catalog_b.md#j286) → [J543](01_catalog_a.md#j543) | [J286:271](01_catalog_b.md#j286) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 2 | 4 | [J280:22](01_catalog_b.md#j280) → [J284](01_catalog_a.md#j284) | [J280:399](01_catalog_b.md#j280) → [J284](01_catalog_a.md#j284) `AccountantHelpButton` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 16 | 16 | [J275:11](01_catalog_b.md#j275) → [J274](01_catalog_b.md#j274) | [J275:16](01_catalog_b.md#j275) → [J274](01_catalog_b.md#j274) `offlineAccountsProvider` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 6 | 6 | [J280:21](01_catalog_b.md#j280) → [J281](01_catalog_b.md#j281) | [J280:460](01_catalog_b.md#j280) → [J281](01_catalog_b.md#j281) `AccountDossier360Screen` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 2 | 2 | [J280:23](01_catalog_b.md#j280) → [J407](01_catalog_b.md#j407) | [J280:438](01_catalog_b.md#j280) → [J407](01_catalog_b.md#j407) `ResourceRulesScreen` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 2 | 2 | [J282:35](01_catalog_b.md#j282) → [J313](01_catalog_b.md#j313) | [J282:1487](01_catalog_b.md#j282) → [J303](01_catalog_b.md#j303) `CashierDetailScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J286:46](01_catalog_b.md#j286) → [J360](01_catalog_b.md#j360) | [J286:1552](01_catalog_b.md#j286) → [J360](01_catalog_b.md#j360) `PaymentDocumentsScreen` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 7 | 7 | [J280:6](01_catalog_b.md#j280) → [J217](01_catalog_b.md#j217) | [J280:81](01_catalog_b.md#j280) → [J217](01_catalog_b.md#j217) `LegalCaseSummary` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 21 | 22 | [J280:5](01_catalog_b.md#j280) → [J208](01_catalog_d.md#j208) | [J280:79](01_catalog_b.md#j280) → [J208](01_catalog_d.md#j208) `GisRoom` |
| [D02](01_catalog_d.md#d02) · Центр импорта и файлы XLS | 9 | 9 | [J285:8](01_catalog_b.md#j285) → [J212](01_catalog_d.md#j212) | [J285:89](01_catalog_b.md#j285) → [J212](01_catalog_d.md#j212) `ImportUpdatePolicy` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 16 | 18 | [J274:2](01_catalog_b.md#j274) → [J219](01_catalog_h.md#j219) | [J274:28](01_catalog_b.md#j274) → [J219](01_catalog_h.md#j219) `AccountCreate` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 1 | 2 | [J354:11](01_catalog_b.md#j354) → [J438](01_catalog_h.md#j438) | [J354:392](01_catalog_b.md#j354) → [J438](01_catalog_h.md#j438) `BoilerHouseService.getAllBoilerHouses` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 4 | 4 | [J282:8](01_catalog_b.md#j282) → [J236](01_catalog_i.md#j236) | [J282:105](01_catalog_b.md#j282) → [J236](01_catalog_i.md#j236) `AccountPhoneItem` |
| [I06](01_catalog_i.md#i06) · Объявления | 3 | 3 | [J280:24](01_catalog_b.md#j280) → [J294](01_catalog_i.md#j294) | [J280:550](01_catalog_b.md#j280) → [J294](01_catalog_i.md#j294) `AnnouncementEditorScreen` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 28 | 28 | [J280:13](01_catalog_b.md#j280) → [J558](01_catalog_k.md#j558) | [J280:261](01_catalog_b.md#j280) → [J558](01_catalog_k.md#j558) `AppTheme.green` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 16 | 16 | [J275:5](01_catalog_b.md#j275) → [J248](01_catalog_k.md#j248) | [J275:20](01_catalog_b.md#j275) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 16 | 16 | [J274:3](01_catalog_b.md#j274) → [J495](01_catalog_k.md#j495) | [J274:8](01_catalog_b.md#j274) → [J278](01_catalog_k.md#j278) `syncRepositoryProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 12 | 13 | [J280:12](01_catalog_b.md#j280) → [J519](01_catalog_k.md#j519) | [J280:78](01_catalog_b.md#j280) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 7 | 7 | [J280:8](01_catalog_b.md#j280) → [J447](01_catalog_k.md#j447) | [J280:211](01_catalog_b.md#j280) → [J791](01_catalog_k.md#j791) `PrivateDocumentViewerScreen` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 3 | 4 | [J282:24](01_catalog_b.md#j282) → [J614](01_catalog_k.md#j614) | [J282:116](01_catalog_b.md#j282) → [J614](01_catalog_k.md#j614) `formatRuPhoneDisplay` |

<a id="b02"></a>
### B02 · Досье, жильцы и регистрация

[Файлы](01_catalog_b.md#b02) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [B06](#b06), [B09](#b09), [D02](#d02), [I05](#i05), [K01](#k01), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 8 | 8 | [J281:7](01_catalog_b.md#j281) → [J227](01_catalog_a.md#j227) | [J281:316](01_catalog_b.md#j281) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 3 | 3 | [J268:5](01_catalog_b.md#j268) → [J543](01_catalog_a.md#j543) | [J268:12](01_catalog_b.md#j268) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 1 | 1 | [J281:13](01_catalog_b.md#j281) → [J632](01_catalog_b.md#j632) | [J281:180](01_catalog_b.md#j281) → [J632](01_catalog_b.md#j632) `showAccountPhoneDialog` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 14 | 14 | [J281:6](01_catalog_b.md#j281) → [J190](01_catalog_b.md#j190) | [J281:45](01_catalog_b.md#j281) → [J190](01_catalog_b.md#j190) `AccountDossier360Response` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J811:14](01_catalog_b.md#j811) → [J679](01_catalog_b.md#j679) | [J811:206](01_catalog_b.md#j811) → [J679](01_catalog_b.md#j679) `DocumentHouseOptions.firstPage` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 3 | 3 | [J405:4](01_catalog_b.md#j405) → [J217](01_catalog_b.md#j217) | [J405:487](01_catalog_b.md#j405) → [J217](01_catalog_b.md#j217) `LegalCaseSummary.tryFromDynamic` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 1 | [J811:13](01_catalog_b.md#j811) → [J570](01_catalog_h.md#j570) | [J811:1561](01_catalog_b.md#j811) → [J554](01_catalog_h.md#j554) `AddressSearchQuery` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 1 | 1 | [J281:15](01_catalog_b.md#j281) → [J337](01_catalog_i.md#j337) | [J281:1331](01_catalog_b.md#j281) → [J337](01_catalog_i.md#j337) `IncidentDetailScreen` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 1 | 2 | [J190:2](01_catalog_b.md#j190) → [J236](01_catalog_i.md#j236) | [J190:103](01_catalog_b.md#j190) → [J236](01_catalog_i.md#j236) `AccountPhoneItem` |
| [I06](01_catalog_i.md#i06) · Объявления | 1 | 1 | [J404:20](01_catalog_b.md#j404) → [J294](01_catalog_i.md#j294) | [J404:702](01_catalog_b.md#j404) → [J294](01_catalog_i.md#j294) `AnnouncementEditorScreen` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 12 | 12 | [J281:12](01_catalog_b.md#j281) → [J558](01_catalog_k.md#j558) | [J281:206](01_catalog_b.md#j281) → [J558](01_catalog_k.md#j558) `AppTheme.red` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 10 | 10 | [J190:1](01_catalog_b.md#j190) → [J555](01_catalog_k.md#j555) | [J190:74](01_catalog_b.md#j190) → [J555](01_catalog_k.md#j555) `asIntOrNull` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J424:7](01_catalog_b.md#j424) → [J493](01_catalog_k.md#j493) | [J424:46](01_catalog_b.md#j424) → [J493](01_catalog_k.md#j493) `offlineBypassExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 10 | 10 | [J268:4](01_catalog_b.md#j268) → [J519](01_catalog_k.md#j519) | [J268:13](01_catalog_b.md#j268) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J404:18](01_catalog_b.md#j404) → [J791](01_catalog_k.md#j791) | [J404:685](01_catalog_b.md#j404) → [J791](01_catalog_k.md#j791) `PrivateDocumentViewerScreen` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 3 | [J405:11](01_catalog_b.md#j405) → [J614](01_catalog_k.md#j614) | [J281:701](01_catalog_b.md#j281) → [J614](01_catalog_k.md#j614) `formatRuPhoneDisplay` |

<a id="b03"></a>
### B03 · Начисления, тарифы, перерасчёты и закрытие месяца

[Файлы](01_catalog_b.md#b03) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [B04](#b04), [B05](#b05), [B06](#b06), [B07](#b07), [B09](#b09), [D04](#d04), [K05](#k05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 11 | 11 | [J315:5](01_catalog_b.md#j315) → [J227](01_catalog_a.md#j227) | [J315:151](01_catalog_b.md#j315) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 6 | 6 | [J300:11](01_catalog_b.md#j300) → [J543](01_catalog_a.md#j543) | [J300:114](01_catalog_b.md#j300) → [J543](01_catalog_a.md#j543) `TenantService` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 5 | 10 | [J300:12](01_catalog_b.md#j300) → [J284](01_catalog_a.md#j284) | [J300:1241](01_catalog_b.md#j300) → [J284](01_catalog_a.md#j284) `AccountantHelpButton` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 2 | 2 | [J315:18](01_catalog_b.md#j315) → [J280](01_catalog_b.md#j280) | [J315:174](01_catalog_b.md#j315) → [J280](01_catalog_b.md#j280) `AccountDetailsScreen` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 26 | 26 | [J300:9](01_catalog_b.md#j300) → [J486](01_catalog_b.md#j486) | [J300:32](01_catalog_b.md#j300) → [J529](01_catalog_b.md#j529) `BillingRow` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 11 | 11 | [J315:4](01_catalog_b.md#j315) → [J223](01_catalog_b.md#j223) | [J315:140](01_catalog_b.md#j315) → [J223](01_catalog_b.md#j223) `MeterUiHelper` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 2 | 2 | [J300:20](01_catalog_b.md#j300) → [J667](01_catalog_b.md#j667) | [J300:542](01_catalog_b.md#j300) → [J667](01_catalog_b.md#j667) `CashierFinancialGuard` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J324:15](01_catalog_b.md#j324) → [J679](01_catalog_b.md#j679) | [J324:724](01_catalog_b.md#j324) → [J679](01_catalog_b.md#j679) `pickDocumentHouse` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 1 | 1 | [J300:21](01_catalog_b.md#j300) → [J677](01_catalog_b.md#j677) | [J300:984](01_catalog_b.md#j300) → [J677](01_catalog_b.md#j677) `pickDefaultDebtBackfillAnchor` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 1 | 1 | [J353:19](01_catalog_b.md#j353) → [J283](01_catalog_d.md#j283) | [J353:130](01_catalog_b.md#j353) → [J283](01_catalog_d.md#j283) `AccountGisScreen` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 11 | 11 | [J300:7](01_catalog_b.md#j300) → [J219](01_catalog_h.md#j219) | [J300:1644](01_catalog_b.md#j300) → [J717](01_catalog_h.md#j717) `showPagedHouseFilter` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 29 | 29 | [J296:7](01_catalog_b.md#j296) → [J558](01_catalog_k.md#j558) | [J296:70](01_catalog_b.md#j296) → [J558](01_catalog_k.md#j558) `AppTheme.red` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 29 | 29 | [J296:5](01_catalog_b.md#j296) → [J437](01_catalog_k.md#j437) | [J296:48](01_catalog_b.md#j296) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 0 | 2 | — | [J490:215](01_catalog_b.md#j490) → [J005](01_catalog_k.md#j005) `OfflineOutboxDb.operationType` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 11 | 11 | [J324:7](01_catalog_b.md#j324) → [J600](01_catalog_k.md#j600) | [J324:552](01_catalog_b.md#j324) → [J600](01_catalog_k.md#j600) `offlineWriteOptions` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 10 | 16 | [J296:10](01_catalog_b.md#j296) → [J610](01_catalog_k.md#j610) | [J296:23](01_catalog_b.md#j296) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J296:6](01_catalog_b.md#j296) → [J447](01_catalog_k.md#j447) | [J296:641](01_catalog_b.md#j296) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 3 | 3 | [J296:9](01_catalog_b.md#j296) → [J597](01_catalog_k.md#j597) | [J296:176](01_catalog_b.md#j296) → [J597](01_catalog_k.md#j597) `pluralRu` |

<a id="b04"></a>
### B04 · Льготы и субсидии

[Файлы](01_catalog_b.md#b04) · Импортируют или экспортируют эту область [A03](#a03), [D04](#d04).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 4 | 4 | [J299:6](01_catalog_b.md#j299) → [J560](01_catalog_b.md#j560) | [J299:483](01_catalog_b.md#j299) → [J560](01_catalog_b.md#j560) `validateBillingForm` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 2 | [J415:6](01_catalog_b.md#j415) → [J717](01_catalog_h.md#j717) | [J415:639](01_catalog_b.md#j415) → [J717](01_catalog_h.md#j717) `firstHouseMenuPage` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 9 | 9 | [J299:5](01_catalog_b.md#j299) → [J558](01_catalog_k.md#j558) | [J299:168](01_catalog_b.md#j299) → [J558](01_catalog_k.md#j558) `AppTheme.systemMint` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 3 | 3 | [J299:4](01_catalog_b.md#j299) → [J437](01_catalog_k.md#j437) | [J299:90](01_catalog_b.md#j299) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 2 | 2 | [J299:8](01_catalog_b.md#j299) → [J600](01_catalog_k.md#j600) | [J299:517](01_catalog_b.md#j299) → [J600](01_catalog_k.md#j600) `offlineWriteOptions` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 4 | 6 | [J299:9](01_catalog_b.md#j299) → [J609](01_catalog_k.md#j609) | [J299:26](01_catalog_b.md#j299) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J415:9](01_catalog_b.md#j415) → [J597](01_catalog_k.md#j597) | [J415:861](01_catalog_b.md#j415) → [J597](01_catalog_k.md#j597) `formatDateRu` |

<a id="b05"></a>
### B05 · Приборы учёта и показания

[Файлы](01_catalog_b.md#b05) · Импортируют или экспортируют эту область [A03](#a03), [B03](#b03), [B06](#b06), [B07](#b07), [B10](#b10), [D01](#d01), [D02](#d02), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 6 | 6 | [J350:19](01_catalog_b.md#j350) → [J227](01_catalog_a.md#j227) | [J350:842](01_catalog_b.md#j350) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J484:20](01_catalog_b.md#j484) → [J543](01_catalog_a.md#j543) | [J484:125](01_catalog_b.md#j484) → [J543](01_catalog_a.md#j543) `TenantService` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 2 | 2 | [J351:11](01_catalog_b.md#j351) → [J191](01_catalog_a.md#j191) | [J351:39](01_catalog_b.md#j351) → [J191](01_catalog_a.md#j191) `ActionLogEntry` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 3 | 3 | [J350:23](01_catalog_b.md#j350) → [J529](01_catalog_b.md#j529) | [J350:820](01_catalog_b.md#j350) → [J529](01_catalog_b.md#j529) `BillingRow` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 55 | 56 | [J223:11](01_catalog_b.md#j223) → [J596](01_catalog_b.md#j596) | [J223:263](01_catalog_b.md#j223) → [J596](01_catalog_b.md#j596) `MeterNumber.tryParse` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 6 | 11 | [J350:29](01_catalog_b.md#j350) → [J717](01_catalog_h.md#j717) | [J350:1030](01_catalog_b.md#j350) → [J717](01_catalog_h.md#j717) `HousePickerButton` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 19 | 19 | [J350:26](01_catalog_b.md#j350) → [J558](01_catalog_k.md#j558) | [J350:175](01_catalog_b.md#j350) → [J753](01_catalog_k.md#j753) `showIosConfirmDialog` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 3 | 3 | [J263:8](01_catalog_b.md#j263) → [J437](01_catalog_k.md#j437) | [J263:48](01_catalog_b.md#j263) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J263:6](01_catalog_b.md#j263) → [J006](01_catalog_k.md#j006) | [J263:39](01_catalog_b.md#j263) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J484:15](01_catalog_b.md#j484) → [J600](01_catalog_k.md#j600) | [J484:299](01_catalog_b.md#j484) → [J600](01_catalog_k.md#j600) `offlineWriteOptions` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 15 | 17 | [J263:10](01_catalog_b.md#j263) → [J519](01_catalog_k.md#j519) | [J263:13](01_catalog_b.md#j263) → [J519](01_catalog_k.md#j519) `RealtimeDomainEvent` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 4 | 4 | [J484:16](01_catalog_b.md#j484) → [J615](01_catalog_k.md#j615) | [J484:603](01_catalog_b.md#j484) → [J615](01_catalog_k.md#j615) `fileTimeStamp` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 1 | 1 | [J350:31](01_catalog_b.md#j350) → [J781](01_catalog_p.md#j781) | [J350:1009](01_catalog_b.md#j350) → [J781](01_catalog_p.md#j781) `SubmitShortcut` |

<a id="b06"></a>
### B06 · Карточка кассира и операции по ЛС

[Файлы](01_catalog_b.md#b06) · Импортируют или экспортируют эту область [B01](#b01), [B03](#b03), [B07](#b07), [D04](#d04), [F00](#f00), [F02](#f02), [K03](#k03), [K05](#k05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 2 | 2 | [J303:12](01_catalog_b.md#j303) → [J227](01_catalog_a.md#j227) | [J303:410](01_catalog_b.md#j303) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 2 | 3 | [J303:42](01_catalog_b.md#j303) → [J284](01_catalog_a.md#j284) | [J303:1063](01_catalog_b.md#j303) → [J284](01_catalog_a.md#j284) `openAccountantHelp` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 1 | 1 | [J312:5](01_catalog_b.md#j312) → [J191](01_catalog_a.md#j191) | [J312:1207](01_catalog_b.md#j312) → [J191](01_catalog_a.md#j191) `ActionLogEntry` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 2 | 1 | [J303:32](01_catalog_b.md#j303) → [J632](01_catalog_b.md#j632) | [J303:557](01_catalog_b.md#j303) → [J632](01_catalog_b.md#j632) `showAccountPhoneDialog` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 2 | 2 | [J303:41](01_catalog_b.md#j303) → [J281](01_catalog_b.md#j281) | [J303:1004](01_catalog_b.md#j303) → [J404](01_catalog_b.md#j404) `ResidentDossierScreen` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 3 | 3 | [J303:13](01_catalog_b.md#j303) → [J529](01_catalog_b.md#j529) | [J303:1483](01_catalog_b.md#j303) → [J529](01_catalog_b.md#j529) `billingDetails` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 10 | 10 | [J205:7](01_catalog_b.md#j205) → [J596](01_catalog_b.md#j596) | [J205:474](01_catalog_b.md#j205) → [J596](01_catalog_b.md#j596) `MeterNumber` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 23 | 22 | [J303:10](01_catalog_b.md#j303) → [J205](01_catalog_b.md#j205) | [J303:72](01_catalog_b.md#j303) → [J205](01_catalog_b.md#j205) `CashierDocumentDetails` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 5 | 6 | [J303:23](01_catalog_b.md#j303) → [J523](01_catalog_b.md#j523) | [J303:431](01_catalog_b.md#j303) → [J523](01_catalog_b.md#j523) `ReceiptPdfGenerator` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 3 | 3 | [J205:6](01_catalog_b.md#j205) → [J582](01_catalog_b.md#j582) | [J205:2289](01_catalog_b.md#j205) → [J582](01_catalog_b.md#j582) `OfflineQrResult` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 6 | 7 | [J205:9](01_catalog_b.md#j205) → [J217](01_catalog_b.md#j217) | [J205:512](01_catalog_b.md#j205) → [J217](01_catalog_b.md#j217) `LegalCaseSummary` |
| [B10](01_catalog_b.md#b10) · Финансовый аудит начислений | 2 | 2 | [J312:8](01_catalog_b.md#j312) → [J573](01_catalog_b.md#j573) | [J312:23](01_catalog_b.md#j312) → [J573](01_catalog_b.md#j573) `FinanceAudit.reversalTarget` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 1 | 1 | [J307:8](01_catalog_b.md#j307) → [J070](01_catalog_f.md#j070) | [J307:363](01_catalog_b.md#j307) → [J070](01_catalog_f.md#j070) `parseMoney` |
| [F02](01_catalog_f.md#f02) · Приём платежей, кассовые смены и год кассы | 6 | 6 | [J303:9](01_catalog_b.md#j303) → [J129](01_catalog_f.md#j129) | [J303:149](01_catalog_b.md#j303) → [J129](01_catalog_f.md#j129) `cashierSessionProvider` |
| [I06](01_catalog_i.md#i06) · Объявления | 1 | 1 | [J303:43](01_catalog_b.md#j303) → [J294](01_catalog_i.md#j294) | [J303:1035](01_catalog_b.md#j303) → [J294](01_catalog_i.md#j294) `AnnouncementEditorScreen` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 31 | 31 | [J303:27](01_catalog_b.md#j303) → [J558](01_catalog_k.md#j558) | [J303:450](01_catalog_b.md#j303) → [J558](01_catalog_k.md#j558) `AppTheme.green` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 11 | 11 | [J205:4](01_catalog_b.md#j205) → [J555](01_catalog_k.md#j555) | [J205:11](01_catalog_b.md#j205) → [J555](01_catalog_k.md#j555) `asDoubleOrNull` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 2 | 4 | [J205:3](01_catalog_b.md#j205) → [J004](01_catalog_k.md#j004) | [J205:698](01_catalog_b.md#j205) → [J005](01_catalog_k.md#j005) `OfflineOutboxDb` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 13 | 14 | [J205:5](01_catalog_b.md#j205) → [J276](01_catalog_k.md#j276) | [J205:723](01_catalog_b.md#j205) → [J276](01_catalog_k.md#j276) `OutboxOperationType.cashierPayment` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 6 | 6 | [J303:25](01_catalog_b.md#j303) → [J519](01_catalog_k.md#j519) | [J303:70](01_catalog_b.md#j303) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 6 | 6 | [J303:19](01_catalog_b.md#j303) → [J447](01_catalog_k.md#j447) | [J303:440](01_catalog_b.md#j303) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 11 | 12 | [J205:8](01_catalog_b.md#j205) → [J597](01_catalog_k.md#j597) | [J205:1356](01_catalog_b.md#j205) → [J597](01_catalog_k.md#j597) `monthsRu` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 1 | 1 | [J307:23](01_catalog_b.md#j307) → [J781](01_catalog_p.md#j781) | [J307:1369](01_catalog_b.md#j307) → [J781](01_catalog_p.md#j781) `SubmitShortcut` |

<a id="b07"></a>
### B07 · Платёжные документы, квитанции и сверка

[Файлы](01_catalog_b.md#b07) · Импортируют или экспортируют эту область [A03](#a03), [A04](#a04), [B01](#b01), [B02](#b02), [B03](#b03), [B06](#b06), [B09](#b09), [D01](#d01), [D02](#d02), [D04](#d04), [F02](#f02), [K01](#k01), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 13 | 14 | [J360:13](01_catalog_b.md#j360) → [J227](01_catalog_a.md#j227) | [J360:874](01_catalog_b.md#j360) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 2 | 3 | [J360:26](01_catalog_b.md#j360) → [J543](01_catalog_a.md#j543) | [J360:2911](01_catalog_b.md#j360) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 3 | 5 | [J360:48](01_catalog_b.md#j360) → [J284](01_catalog_a.md#j284) | [J360:2940](01_catalog_b.md#j360) → [J314](01_catalog_a.md#j314) `CashierHelpScreen` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 1 | 1 | [J360:51](01_catalog_b.md#j360) → [J354](01_catalog_b.md#j354) | [J360:2971](01_catalog_b.md#j360) → [J354](01_catalog_b.md#j354) `OffBalanceScreen` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 1 | 1 | [J360:14](01_catalog_b.md#j360) → [J668](01_catalog_b.md#j668) | [J360:3986](01_catalog_b.md#j360) → [J668](01_catalog_b.md#j668) `showChargeBreakdown` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 1 | 1 | [J523:7](01_catalog_b.md#j523) → [J596](01_catalog_b.md#j596) | [J523:1765](01_catalog_b.md#j523) → [J596](01_catalog_b.md#j596) `MeterNumber` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 4 | 4 | [J360:49](01_catalog_b.md#j360) → [J313](01_catalog_b.md#j313) | [J360:3924](01_catalog_b.md#j360) → [J303](01_catalog_b.md#j303) `CashierDetailScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 19 | 21 | [J360:47](01_catalog_b.md#j360) → [J785](01_catalog_b.md#j785) | [J225:169](01_catalog_b.md#j225) → [J226](01_catalog_b.md#j226) `_$PaymentDocumentFromJson` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 4 | 4 | [J360:52](01_catalog_b.md#j360) → [J368](01_catalog_b.md#j368) | [J360:2930](01_catalog_b.md#j360) → [J368](01_catalog_b.md#j368) `QrReviewScreen` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 3 | 3 | [J360:12](01_catalog_b.md#j360) → [J217](01_catalog_b.md#j217) | [J360:628](01_catalog_b.md#j360) → [J217](01_catalog_b.md#j217) `LegalCaseSummary.tryFromDynamic` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 4 | 4 | [J360:38](01_catalog_b.md#j360) → [J690](01_catalog_d.md#j690) | [J360:550](01_catalog_b.md#j360) → [J692](01_catalog_d.md#j692) `pickAndOpenPaymentDocsXlsImport` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 14 | 16 | [J360:55](01_catalog_b.md#j360) → [J570](01_catalog_h.md#j570) | [J360:608](01_catalog_b.md#j360) → [J554](01_catalog_h.md#j554) `AddressSearchQuery` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 22 | 22 | [J232:4](01_catalog_b.md#j232) → [J558](01_catalog_k.md#j558) | [J232:86](01_catalog_b.md#j232) → [J558](01_catalog_k.md#j558) `AppTheme.orange` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 14 | 14 | [J232:3](01_catalog_b.md#j232) → [J555](01_catalog_k.md#j555) | [J232:237](01_catalog_b.md#j232) → [J555](01_catalog_k.md#j555) `asDoubleOrNull` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 0 | 1 | — | [J360:3858](01_catalog_b.md#j360) → [J005](01_catalog_k.md#j005) `OfflineOutboxDb.docId` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 9 | 9 | [J360:16](01_catalog_b.md#j360) → [J265](01_catalog_k.md#j265) | [J360:605](01_catalog_b.md#j360) → [J504](01_catalog_k.md#j504) `OutboxSyncActivity` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 11 | 12 | [J360:24](01_catalog_b.md#j360) → [J519](01_catalog_k.md#j519) | [J360:482](01_catalog_b.md#j360) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 8 | 8 | [J360:20](01_catalog_b.md#j360) → [J447](01_catalog_k.md#j447) | [J360:1330](01_catalog_b.md#j360) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 6 | 6 | [J360:31](01_catalog_b.md#j360) → [J597](01_catalog_k.md#j597) | [J360:1407](01_catalog_b.md#j360) → [J602](01_catalog_k.md#j602) `AppPlatform` |

<a id="b08"></a>
### B08 · QR-платежи, счета и подключение Сбера

[Файлы](01_catalog_b.md#b08) · Импортируют или экспортируют эту область [A02](#a02), [A03](#a03), [B06](#b06), [B07](#b07), [F02](#f02), [K01](#k01), [K05](#k05), [K07](#k07).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 12 | 12 | [J365:7](01_catalog_b.md#j365) → [J227](01_catalog_a.md#j227) | [J365:50](01_catalog_b.md#j365) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 5 | 10 | [J367:6](01_catalog_b.md#j367) → [J543](01_catalog_a.md#j543) | [J367:38](01_catalog_b.md#j367) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 11 | 10 | [J365:10](01_catalog_b.md#j365) → [J516](01_catalog_b.md#j516) | [J365:27](01_catalog_b.md#j365) → [J516](01_catalog_b.md#j516) `QrPaymentsService` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 4 | 4 | [J365:4](01_catalog_b.md#j365) → [J070](01_catalog_f.md#j070) | [J365:35](01_catalog_b.md#j365) → [J082](01_catalog_f.md#j082) `FinanceLiveState` |
| [F02](01_catalog_f.md#f02) · Приём платежей, кассовые смены и год кассы | 1 | 1 | [J365:6](01_catalog_b.md#j365) → [J132](01_catalog_f.md#j132) | [J365:213](01_catalog_b.md#j365) → [J132](01_catalog_f.md#j132) `ReceiptHint` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 12 | 12 | [J365:8](01_catalog_b.md#j365) → [J248](01_catalog_k.md#j248) | [J365:52](01_catalog_b.md#j365) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 2 | 2 | [J505:7](01_catalog_b.md#j505) → [J493](01_catalog_k.md#j493) | [J505:114](01_catalog_b.md#j505) → [J493](01_catalog_k.md#j493) `offlineBypassExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 2 | 2 | [J505:9](01_catalog_b.md#j505) → [J522](01_catalog_k.md#j522) | [J505:113](01_catalog_b.md#j505) → [J522](01_catalog_k.md#j522) `httpOnlyExtraKey` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 5 | 5 | [J365:11](01_catalog_b.md#j365) → [J597](01_catalog_k.md#j597) | [J365:227](01_catalog_b.md#j365) → [J597](01_catalog_k.md#j597) `formatDateRu` |

<a id="b09"></a>
### B09 · Задолженность и юридические дела

[Файлы](01_catalog_b.md#b09) · Импортируют или экспортируют эту область [A03](#a03), [A04](#a04), [B01](#b01), [B02](#b02), [B03](#b03), [B06](#b06), [B07](#b07), [B10](#b10), [D02](#d02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 6 | 6 | [J319:16](01_catalog_b.md#j319) → [J227](01_catalog_a.md#j227) | [J319:628](01_catalog_b.md#j319) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J320:9](01_catalog_b.md#j320) → [J357](01_catalog_a.md#j357) | [J320:187](01_catalog_b.md#j320) → [J357](01_catalog_a.md#j357) `OrgRequisitesScreen` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 1 | 1 | [J320:8](01_catalog_b.md#j320) → [J322](01_catalog_b.md#j322) | [J320:200](01_catalog_b.md#j320) → [J322](01_catalog_b.md#j322) `DossierReviewQueueScreen` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 1 | 1 | [J677:6](01_catalog_b.md#j677) → [J491](01_catalog_b.md#j491) | [J677:202](01_catalog_b.md#j677) → [J491](01_catalog_b.md#j491) `OfflineBillingHistory` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J320:10](01_catalog_b.md#j320) → [J360](01_catalog_b.md#j360) | [J320:275](01_catalog_b.md#j320) → [J360](01_catalog_b.md#j360) `PaymentDocumentsScreen` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 9 | 9 | [J319:15](01_catalog_b.md#j319) → [J217](01_catalog_b.md#j217) | [J319:335](01_catalog_b.md#j319) → [J217](01_catalog_b.md#j217) `LegalCaseSummary.fromJson` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 1 | 1 | [J320:11](01_catalog_b.md#j320) → [J403](01_catalog_d.md#j403) | [J320:539](01_catalog_b.md#j320) → [J403](01_catalog_d.md#j403) `ReportsScreen` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 2 | [J319:32](01_catalog_b.md#j319) → [J570](01_catalog_h.md#j570) | [J319:2523](01_catalog_b.md#j319) → [J570](01_catalog_h.md#j570) `DirectoryRow` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 1 | 1 | [J319:31](01_catalog_b.md#j319) → [J420](01_catalog_i.md#j420) | [J319:650](01_catalog_b.md#j319) → [J420](01_catalog_i.md#j420) `WhatsappBroadcastScreen` |
| [I06](01_catalog_i.md#i06) · Объявления | 2 | 2 | [J319:29](01_catalog_b.md#j319) → [J295](01_catalog_i.md#j295) | [J319:2152](01_catalog_b.md#j319) → [J295](01_catalog_i.md#j295) `AnnouncementsManagementScreen` |
| [K01](01_catalog_k.md#k01) · Запуск, оболочка и вкладки | 2 | 0 | [J319:31](01_catalog_b.md#j319) → [J419](01_catalog_k.md#j419) | — |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 13 | 13 | [J217:4](01_catalog_b.md#j217) → [J558](01_catalog_k.md#j558) | [J217:50](01_catalog_b.md#j217) → [J558](01_catalog_k.md#j558) `AppTheme.orange` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 6 | 6 | [J217:3](01_catalog_b.md#j217) → [J555](01_catalog_k.md#j555) | [J217:303](01_catalog_b.md#j217) → [J555](01_catalog_k.md#j555) `asIntOrNull` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J677:7](01_catalog_b.md#j677) → [J495](01_catalog_k.md#j495) | [J677:203](01_catalog_b.md#j677) → [J495](01_catalog_k.md#j495) `offlineCacheStoreProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 4 | 4 | [J319:20](01_catalog_b.md#j319) → [J519](01_catalog_k.md#j519) | [J319:230](01_catalog_b.md#j319) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 4 | 4 | [J319:18](01_catalog_b.md#j319) → [J447](01_catalog_k.md#j447) | [J319:204](01_catalog_b.md#j319) → [J615](01_catalog_k.md#j615) `safeFileName` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J677:11](01_catalog_b.md#j677) → [J597](01_catalog_k.md#j597) | [J677:153](01_catalog_b.md#j677) → [J597](01_catalog_k.md#j597) `monthsRu` |

<a id="b10"></a>
### B10 · Финансовый аудит начислений

[Файлы](01_catalog_b.md#b10) · Импортируют или экспортируют эту область [A03](#a03), [A04](#a04), [B06](#b06).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J297:7](01_catalog_b.md#j297) → [J543](01_catalog_a.md#j543) | [J297:128](01_catalog_b.md#j297) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 6 | 8 | [J297:4](01_catalog_b.md#j297) → [J191](01_catalog_a.md#j191) | [J297:37](01_catalog_b.md#j297) → [J191](01_catalog_a.md#j191) `ActionLogEntry` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 1 | 1 | [J573:6](01_catalog_b.md#j573) → [J223](01_catalog_b.md#j223) | [J573:471](01_catalog_b.md#j573) → [J223](01_catalog_b.md#j223) `MeterUiHelper.unitLabel` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 1 | 1 | [J573:5](01_catalog_b.md#j573) → [J217](01_catalog_b.md#j217) | [J575:109](01_catalog_b.md#j575) → [J217](01_catalog_b.md#j217) `LegalCaseStage` |
| [B10](01_catalog_b.md#b10) · Финансовый аудит начислений | 3 | 7 | [J297:9](01_catalog_b.md#j297) → [J573](01_catalog_b.md#j573) | [J297:603](01_catalog_b.md#j297) → [J686](01_catalog_b.md#j686) `FinanceAuditCard` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 2 | 2 | [J297:8](01_catalog_b.md#j297) → [J207](01_catalog_f.md#j207) | [J297:30](01_catalog_b.md#j297) → [J207](01_catalog_f.md#j207) `financeEntities` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 5 | 5 | [J297:10](01_catalog_b.md#j297) → [J558](01_catalog_k.md#j558) | [J297:313](01_catalog_b.md#j297) → [J753](01_catalog_k.md#j753) `IosCircleIconButton` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 1 | 1 | [J297:11](01_catalog_b.md#j297) → [J572](01_catalog_k.md#j572) | [J297:251](01_catalog_b.md#j297) → [J572](01_catalog_k.md#j572) `ErrorMessageMapper` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 1 | [J297:12](01_catalog_b.md#j297) → [J610](01_catalog_k.md#j610) | [J297:29](01_catalog_b.md#j297) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J573:8](01_catalog_b.md#j573) → [J597](01_catalog_k.md#j597) | [J573:239](01_catalog_b.md#j573) → [J597](01_catalog_k.md#j597) `formatRub` |

<a id="d01"></a>
### D01 · ГИС ЖКХ, выгрузки, исполнители и досудебная работа

[Файлы](01_catalog_d.md#d01) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [B03](#b03), [B07](#b07), [D02](#d02), [F00](#f00), [F01](#f01), [F07](#f07), [H02](#h02), [I01](#i01), [I04](#i04), [K02](#k02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 17 | 18 | [J283:6](01_catalog_d.md#j283) → [J227](01_catalog_a.md#j227) | [J283:597](01_catalog_d.md#j283) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 9 | 9 | [J325:15](01_catalog_d.md#j325) → [J543](01_catalog_a.md#j543) | [J325:40](01_catalog_d.md#j325) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 1 | 2 | [J328:34](01_catalog_d.md#j328) → [J284](01_catalog_a.md#j284) | [J328:1454](01_catalog_d.md#j328) → [J284](01_catalog_a.md#j284) `AccountantHelpButton` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 4 | 4 | [J283:10](01_catalog_d.md#j283) → [J274](01_catalog_b.md#j274) | [J283:536](01_catalog_d.md#j283) → [J274](01_catalog_b.md#j274) `OfflineAccounts.update` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 3 | 3 | [J328:31](01_catalog_d.md#j328) → [J769](01_catalog_b.md#j769) | [J328:1325](01_catalog_d.md#j328) → [J352](01_catalog_b.md#j352) `MetersScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 2 | 2 | [J328:39](01_catalog_d.md#j328) → [J360](01_catalog_b.md#j360) | [J328:1316](01_catalog_d.md#j328) → [J360](01_catalog_b.md#j360) `PaymentDocumentsScreen` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 44 | 47 | [J283:7](01_catalog_d.md#j283) → [J208](01_catalog_d.md#j208) | [J209:34](01_catalog_d.md#j209) → [J210](01_catalog_d.md#j210) `_$GisPretrialAccountFromJson` |
| [D02](01_catalog_d.md#d02) · Центр импорта и файлы XLS | 11 | 11 | [J328:9](01_catalog_d.md#j328) → [J212](01_catalog_d.md#j212) | [J328:1660](01_catalog_d.md#j328) → [J212](01_catalog_d.md#j212) `ImportScenario` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 1 | 1 | [J328:40](01_catalog_d.md#j328) → [J375](01_catalog_d.md#j375) | [J328:1319](01_catalog_d.md#j328) → [J375](01_catalog_d.md#j375) `PaymentsRegisterScreen` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 4 | 4 | [J283:5](01_catalog_d.md#j283) → [J219](01_catalog_h.md#j219) | [J283:32](01_catalog_d.md#j283) → [J219](01_catalog_h.md#j219) `AccountResponse` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 2 | 2 | [J328:8](01_catalog_d.md#j328) → [J203](01_catalog_h.md#j203) | [J328:103](01_catalog_d.md#j328) → [J203](01_catalog_h.md#j203) `BoilerHouseResponse` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 8 | 8 | [J328:38](01_catalog_d.md#j328) → [J339](01_catalog_i.md#j339) | [J328:1321](01_catalog_d.md#j328) → [J339](01_catalog_i.md#j339) `IncidentListScreen` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 1 | 1 | [J737:19](01_catalog_d.md#j737) → [J726](01_catalog_i.md#j726) | [J737:1295](01_catalog_d.md#j737) → [J726](01_catalog_i.md#j726) `IncidentAiReplyButton` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 33 | 33 | [J283:16](01_catalog_d.md#j283) → [J558](01_catalog_k.md#j558) | [J283:43](01_catalog_d.md#j283) → [J760](01_catalog_k.md#j760) `LiveConflictController` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 20 | 20 | [J208:16](01_catalog_d.md#j208) → [J555](01_catalog_k.md#j555) | [J208:158](01_catalog_d.md#j208) → [J555](01_catalog_k.md#j555) `asIntOrNull` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 8 | 8 | [J325:10](01_catalog_d.md#j325) → [J006](01_catalog_k.md#j006) | [J325:260](01_catalog_d.md#j325) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 13 | 13 | [J283:9](01_catalog_d.md#j283) → [J265](01_catalog_k.md#j265) | [J283:527](01_catalog_d.md#j283) → [J600](01_catalog_k.md#j600) `offlineAwareWrite` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 9 | 11 | [J283:15](01_catalog_d.md#j283) → [J519](01_catalog_k.md#j519) | [J283:41](01_catalog_d.md#j283) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 12 | 12 | [J325:19](01_catalog_d.md#j325) → [J621](01_catalog_k.md#j621) | [J325:55](01_catalog_d.md#j325) → [J622](01_catalog_k.md#j622) `triggerWebDownload` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 2 | [J738:6](01_catalog_d.md#j738) → [J597](01_catalog_k.md#j597) | [J738:287](01_catalog_d.md#j738) → [J597](01_catalog_k.md#j597) `formatRub` |

<a id="d02"></a>
### D02 · Центр импорта и файлы XLS

[Файлы](01_catalog_d.md#d02) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [D01](#d01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 3 | 3 | [J332:13](01_catalog_d.md#j332) → [J227](01_catalog_a.md#j227) | [J332:455](01_catalog_d.md#j332) → [J227](01_catalog_a.md#j227) `PermissionKey.dataImport` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J332:26](01_catalog_d.md#j332) → [J543](01_catalog_a.md#j543) | [J332:527](01_catalog_d.md#j332) → [J543](01_catalog_a.md#j543) `tenantSessionProvider` |
| [A06](01_catalog_a.md#a06) · Резервные копии, выгрузки и фоновые задания | 1 | 1 | [J332:40](01_catalog_d.md#j332) → [J356](01_catalog_a.md#j356) | [J332:1928](01_catalog_d.md#j332) → [J356](01_catalog_a.md#j356) `OperationJobsScreen` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 5 | 5 | [J332:15](01_catalog_d.md#j332) → [J425](01_catalog_b.md#j425) | [J332:96](01_catalog_d.md#j332) → [J775](01_catalog_b.md#j775) `BoilerHouseOption` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 1 | 2 | [J332:14](01_catalog_d.md#j332) → [J424](01_catalog_b.md#j424) | [J332:3249](01_catalog_d.md#j332) → [J424](01_catalog_b.md#j424) `accountDossier360ServiceProvider` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 1 | 1 | [J332:39](01_catalog_d.md#j332) → [J769](01_catalog_b.md#j769) | [J332:1975](01_catalog_d.md#j332) → [J769](01_catalog_b.md#j769) `showMeterGisExchangeSheet` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 2 | 2 | [J332:41](01_catalog_d.md#j332) → [J370](01_catalog_b.md#j370) | [J332:1987](01_catalog_d.md#j332) → [J372](01_catalog_b.md#j372) `ReceiptReconcileScreen` |
| [B09](01_catalog_b.md#b09) · Задолженность и юридические дела | 1 | 1 | [J332:34](01_catalog_d.md#j332) → [J677](01_catalog_b.md#j677) | [J332:4086](01_catalog_d.md#j332) → [J677](01_catalog_b.md#j677) `showDebtBackfillDialog` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 4 | 4 | [J332:21](01_catalog_d.md#j332) → [J455](01_catalog_d.md#j455) | [J332:64](01_catalog_d.md#j332) → [J689](01_catalog_d.md#j689) `GisAppealSync` |
| [D02](01_catalog_d.md#d02) · Центр импорта и файлы XLS | 20 | 20 | [J318:3](01_catalog_d.md#j318) → [J212](01_catalog_d.md#j212) | [J318:14](01_catalog_d.md#j318) → [J332](01_catalog_d.md#j332) `ImportCenterScreen` |
| [D03](01_catalog_d.md#d03) · Сравнение и сопоставление адресов | 2 | 2 | [J332:46](01_catalog_d.md#j332) → [J292](01_catalog_d.md#j292) | [J332:4275](01_catalog_d.md#j332) → [J292](01_catalog_d.md#j292) `AddressCompareScreen` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 1 | [J722:11](01_catalog_d.md#j722) → [J570](01_catalog_h.md#j570) | [J722:172](01_catalog_d.md#j722) → [J554](01_catalog_h.md#j554) `AddressSearchQuery` |
| [K01](01_catalog_k.md#k01) · Запуск, оболочка и вкладки | 1 | 0 | [J332:46](01_catalog_d.md#j332) → [J419](01_catalog_k.md#j419) | — |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 7 | 7 | [J332:27](01_catalog_d.md#j332) → [J558](01_catalog_k.md#j558) | [J332:535](01_catalog_d.md#j332) → [J753](01_catalog_k.md#j753) `IosAdaptiveBody` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 8 | 8 | [J332:10](01_catalog_d.md#j332) → [J248](01_catalog_k.md#j248) | [J332:455](01_catalog_d.md#j332) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 3 | 3 | [J332:8](01_catalog_d.md#j332) → [J006](01_catalog_k.md#j006) | [J332:529](01_catalog_d.md#j332) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 4 | 4 | [J332:11](01_catalog_d.md#j332) → [J499](01_catalog_k.md#j499) | [J332:1120](01_catalog_d.md#j332) → [J499](01_catalog_k.md#j499) `offlineQueuedExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 1 | [J332:31](01_catalog_d.md#j332) → [J610](01_catalog_k.md#j610) | [J332:89](01_catalog_d.md#j332) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 6 | 7 | [J332:20](01_catalog_d.md#j332) → [J447](01_catalog_k.md#j447) | [J332:65](01_catalog_d.md#j332) → [J621](01_catalog_k.md#j621) `UploadFile` |

<a id="d03"></a>
### D03 · Сравнение и сопоставление адресов

[Файлы](01_catalog_d.md#d03) · Импортируют или экспортируют эту область [A03](#a03), [D02](#d02), [H02](#h02), [H05](#h05), [K01](#k01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 5 | 5 | [J292:16](01_catalog_d.md#j292) → [J227](01_catalog_a.md#j227) | [J292:202](01_catalog_d.md#j292) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J292:24](01_catalog_d.md#j292) → [J543](01_catalog_a.md#j543) | [J292:193](01_catalog_d.md#j292) → [J543](01_catalog_a.md#j543) `TenantService` |
| [D03](01_catalog_d.md#d03) · Сравнение и сопоставление адресов | 18 | 18 | [J292:15](01_catalog_d.md#j292) → [J194](01_catalog_d.md#j194) | [J292:92](01_catalog_d.md#j292) → [J194](01_catalog_d.md#j194) `MatcherTemplatesSummary` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 3 | 3 | [J292:34](01_catalog_d.md#j292) → [J641](01_catalog_h.md#j641) | [J292:1293](01_catalog_d.md#j292) → [J641](01_catalog_h.md#j641) `AddressReferenceLookup` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 1 | 1 | [J292:13](01_catalog_d.md#j292) → [J170](01_catalog_h.md#j170) | [J292:4540](01_catalog_d.md#j292) → [J170](01_catalog_h.md#j170) `registryImportForComparison` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 14 | 14 | [J292:25](01_catalog_d.md#j292) → [J558](01_catalog_k.md#j558) | [J292:481](01_catalog_d.md#j292) → [J558](01_catalog_k.md#j558) `AppTheme.orange` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 5 | 5 | [J292:17](01_catalog_d.md#j292) → [J248](01_catalog_k.md#j248) | [J292:141](01_catalog_d.md#j292) → [J567](01_catalog_k.md#j567) `AppConstants` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 2 | [J343:6](01_catalog_d.md#j343) → [J004](01_catalog_k.md#j004) | [J343:92](01_catalog_d.md#j343) → [J004](01_catalog_k.md#j004) `databaseProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J428:12](01_catalog_d.md#j428) → [J493](01_catalog_k.md#j493) | [J428:28](01_catalog_d.md#j428) → [J493](01_catalog_k.md#j493) `offlineNoStoreExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 3 | 3 | [J292:21](01_catalog_d.md#j292) → [J519](01_catalog_k.md#j519) | [J292:81](01_catalog_d.md#j292) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 3 | 3 | [J292:19](01_catalog_d.md#j292) → [J447](01_catalog_k.md#j447) | [J292:3316](01_catalog_d.md#j292) → [J447](01_catalog_k.md#j447) `FileExportHelper.exportBytes` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 1 | 1 | [J292:35](01_catalog_d.md#j292) → [J642](01_catalog_p.md#j642) | [J292:2725](01_catalog_d.md#j292) → [J642](01_catalog_p.md#j642) `showAiDataConsentDialog` |

<a id="d04"></a>
### D04 · Общие отчёты, секции и реестры продаж

[Файлы](01_catalog_d.md#d04) · Импортируют или экспортируют эту область [A03](#a03), [B09](#b09), [D01](#d01), [H01](#h01), [K01](#k01), [K05](#k05), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 6 | 6 | [J375:14](01_catalog_d.md#j375) → [J506](01_catalog_a.md#j506) | [J375:1069](01_catalog_d.md#j375) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 3 | 5 | [J375:13](01_catalog_d.md#j375) → [J543](01_catalog_a.md#j543) | [J375:872](01_catalog_d.md#j375) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 1 | 1 | [J481:4](01_catalog_d.md#j481) → [J618](01_catalog_b.md#j618) | [J477:104](01_catalog_d.md#j477) → [J618](01_catalog_b.md#j618) `resolveTariffRate` |
| [B04](01_catalog_b.md#b04) · Льготы и субсидии | 1 | 1 | [J403:22](01_catalog_d.md#j403) → [J299](01_catalog_b.md#j299) | [J403:4005](01_catalog_d.md#j403) → [J299](01_catalog_b.md#j299) `BenefitsScreen` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 4 | 4 | [J374:10](01_catalog_d.md#j374) → [J303](01_catalog_b.md#j303) | [J374:1525](01_catalog_d.md#j374) → [J303](01_catalog_b.md#j303) `CashierDetailScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 2 | 2 | [J382:11](01_catalog_d.md#j382) → [J679](01_catalog_b.md#j679) | [J382:91](01_catalog_d.md#j382) → [J679](01_catalog_b.md#j679) `reportHousePath` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 75 | 73 | [J317:5](01_catalog_d.md#j317) → [J374](01_catalog_d.md#j374) | [J374:28](01_catalog_d.md#j374) → [J377](01_catalog_d.md#j377) `ReportFetchers` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 6 | 9 | [J382:7](01_catalog_d.md#j382) → [J566](01_catalog_h.md#j566) | [J382:256](01_catalog_d.md#j382) → [J554](01_catalog_h.md#j554) `AddressSearchQuery` |
| [I04](01_catalog_i.md#i04) · Печать и отчёты по инцидентам | 1 | 1 | [J481:6](01_catalog_d.md#j481) → [J478](01_catalog_i.md#j478) | [J481:106](01_catalog_d.md#j481) → [J478](01_catalog_i.md#j478) `localIncidentReport` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 40 | 40 | [J374:7](01_catalog_d.md#j374) → [J753](01_catalog_k.md#j753) | [J374:318](01_catalog_d.md#j374) → [J753](01_catalog_k.md#j753) `IosCircleIconButton` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 11 | 11 | [J374:5](01_catalog_d.md#j374) → [J437](01_catalog_k.md#j437) | [J374:187](01_catalog_d.md#j374) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J402:10](01_catalog_d.md#j402) → [J006](01_catalog_k.md#j006) | [J402:86](01_catalog_d.md#j402) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 5 | 7 | [J479:12](01_catalog_d.md#j479) → [J493](01_catalog_k.md#j493) | [J477:4](01_catalog_d.md#j477) → [J495](01_catalog_k.md#j495) `OfflineCacheStore` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 7 | 9 | [J374:9](01_catalog_d.md#j374) → [J610](01_catalog_k.md#j610) | [J374:28](01_catalog_d.md#j374) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 5 | 5 | [J374:6](01_catalog_d.md#j374) → [J447](01_catalog_k.md#j447) | [J374:1493](01_catalog_d.md#j374) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 2 | [J387:5](01_catalog_d.md#j387) → [J597](01_catalog_k.md#j597) | [J387:138](01_catalog_d.md#j387) → [J597](01_catalog_k.md#j597) `pluralRu` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 2 | 2 | [J402:14](01_catalog_d.md#j402) → [J511](01_catalog_p.md#j511) | [J402:59](01_catalog_d.md#j402) → [J511](01_catalog_p.md#j511) `QueryFile` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 3 | 3 | [J403:9](01_catalog_d.md#j403) → [J196](01_catalog_p.md#j196) | [J403:355](01_catalog_d.md#j403) → [J293](01_catalog_p.md#j293) `AiAnalyticsScreen` |

<a id="f00"></a>
### F00 · Финансы, навигация, API, политика, календарь и синхронизация

[Файлы](01_catalog_f.md#f00) · Импортируют или экспортируют эту область [A03](#a03), [A04](#a04), [B06](#b06), [B08](#b08), [B10](#b10), [F01](#f01), [F02](#f02), [F03](#f03), [F04](#f04), [F05](#f05), [F06](#f06), [F07](#f07), [F08](#f08), [F09](#f09), [F10](#f10), [F11](#f11), [H01](#h01), [K01](#k01), [K05](#k05), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 16 | 17 | [J069:3](01_catalog_f.md#j069) → [J227](01_catalog_a.md#j227) | [J069:27](01_catalog_f.md#j069) → [J506](01_catalog_a.md#j506) `PermissionSnapshot` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 3 | 6 | [J070:25](01_catalog_f.md#j070) → [J543](01_catalog_a.md#j543) | [J070:34](01_catalog_f.md#j070) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 1 | 1 | [J073:6](01_catalog_f.md#j073) → [J303](01_catalog_b.md#j303) | [J073:108](01_catalog_f.md#j073) → [J303](01_catalog_b.md#j303) `CashierDetailScreen` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 1 | 1 | [J081:6](01_catalog_f.md#j081) → [J577](01_catalog_d.md#j577) | [J081:406](01_catalog_f.md#j081) → [J577](01_catalog_d.md#j577) `gisTimezones` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 36 | 45 | [J070:10](01_catalog_f.md#j070) → [J076](01_catalog_f.md#j076) | [J070:93](01_catalog_f.md#j070) → [J083](01_catalog_f.md#j083) `FinanceVault` |
| [F01](01_catalog_f.md#f01) · Денежный журнал и счета | 1 | 3 | [J073:27](01_catalog_f.md#j073) → [J094](01_catalog_f.md#j094) | [J073:104](01_catalog_f.md#j073) → [J086](01_catalog_f.md#j086) `AccountsScreen` |
| [F02](01_catalog_f.md#f02) · Приём платежей, кассовые смены и год кассы | 1 | 2 | [J073:31](01_catalog_f.md#j073) → [J133](01_catalog_f.md#j133) | [J073:139](01_catalog_f.md#j073) → [J126](01_catalog_f.md#j126) `CashYearScreen` |
| [F03](01_catalog_f.md#f03) · Банк, выписки и сверка | 1 | 1 | [J073:11](01_catalog_f.md#j073) → [J062](01_catalog_f.md#j062) | [J073:138](01_catalog_f.md#j073) → [J062](01_catalog_f.md#j062) `BankScreen` |
| [F04](01_catalog_f.md#f04) · Сотрудники, начисления и зарплата | 2 | 2 | [J073:28](01_catalog_f.md#j073) → [J107](01_catalog_f.md#j107) | [J073:142](01_catalog_f.md#j073) → [J107](01_catalog_f.md#j107) `PayrollScreen` |
| [F05](01_catalog_f.md#f05) · Закупки, согласование и бюджет | 1 | 1 | [J073:30](01_catalog_f.md#j073) → [J123](01_catalog_f.md#j123) | [J073:147](01_catalog_f.md#j073) → [J123](01_catalog_f.md#j123) `PurchasesScreen` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 2 | 2 | [J073:9](01_catalog_f.md#j073) → [J020](01_catalog_f.md#j020) | [J073:38](01_catalog_f.md#j073) → [J020](01_catalog_f.md#j020) `advancePath` |
| [F07](01_catalog_f.md#f07) · Финансовые задачи, обязательства и напоминания | 2 | 2 | [J073:16](01_catalog_f.md#j073) → [J150](01_catalog_f.md#j150) | [J073:128](01_catalog_f.md#j073) → [J150](01_catalog_f.md#j150) `ObligationsScreen` |
| [F08](01_catalog_f.md#f08) · Финансовые отчёты и аналитика РСО | 2 | 2 | [J073:15](01_catalog_f.md#j073) → [J143](01_catalog_f.md#j143) | [J073:129](01_catalog_f.md#j073) → [J145](01_catalog_f.md#j145) `RsoReconciliationScreen` |
| [F09](01_catalog_f.md#f09) · Годовая финансово-хозяйственная деятельность | 1 | 1 | [J073:25](01_catalog_f.md#j073) → [J012](01_catalog_f.md#j012) | [J073:131](01_catalog_f.md#j073) → [J012](01_catalog_f.md#j012) `ActivityReportScreen` |
| [F10](01_catalog_f.md#f10) · Годовая отчётность и комплекты | 2 | 2 | [J073:24](01_catalog_f.md#j073) → [J056](01_catalog_f.md#j056) | [J073:130](01_catalog_f.md#j073) → [J056](01_catalog_f.md#j056) `AnnualReportScreen` |
| [F11](01_catalog_f.md#f11) · Годовой отчёт УК по дому | 1 | 1 | [J073:26](01_catalog_f.md#j073) → [J068](01_catalog_f.md#j068) | [J073:132](01_catalog_f.md#j073) → [J068](01_catalog_f.md#j068) `BuildingYearScreen` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 1 | 1 | [J073:5](01_catalog_f.md#j073) → [J337](01_catalog_i.md#j337) | [J073:112](01_catalog_f.md#j073) → [J337](01_catalog_i.md#j337) `IncidentDetailScreen` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 1 | 1 | [J074:9](01_catalog_f.md#j074) → [J460](01_catalog_i.md#j460) | [J074:51](01_catalog_f.md#j074) → [J460](01_catalog_i.md#j460) `IncidentAiVerificationFrame` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 7 | 7 | [J072:7](01_catalog_f.md#j072) → [J558](01_catalog_k.md#j558) | [J072:120](01_catalog_f.md#j072) → [J558](01_catalog_k.md#j558) `AppTheme.cardCornerRadius` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 5 | 8 | [J070:8](01_catalog_f.md#j070) → [J248](01_catalog_k.md#j248) | [J070:47](01_catalog_f.md#j070) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J070:19](01_catalog_f.md#j070) → [J006](01_catalog_k.md#j006) | [J070:37](01_catalog_f.md#j070) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 2 | 2 | [J070:9](01_catalog_f.md#j070) → [J265](01_catalog_k.md#j265) | [J070:99](01_catalog_f.md#j070) → [J265](01_catalog_k.md#j265) `canReadOfflineProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 1 | [J070:23](01_catalog_f.md#j070) → [J522](01_catalog_k.md#j522) | [J070:229](01_catalog_f.md#j070) → [J522](01_catalog_k.md#j522) `httpOnlyExtraKey` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 1 | 1 | [J074:6](01_catalog_f.md#j074) → [J196](01_catalog_p.md#j196) | [J074:49](01_catalog_f.md#j074) → [J196](01_catalog_p.md#j196) `AiReportPreview` |

<a id="f01"></a>
### F01 · Денежный журнал и счета

[Файлы](01_catalog_f.md#f01) · Импортируют или экспортируют эту область [F00](#f00).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 2 | 7 | [J090:12](01_catalog_f.md#j090) → [J506](01_catalog_a.md#j506) | [J086:143](01_catalog_f.md#j086) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 1 | 1 | [J094:6](01_catalog_f.md#j094) → [J577](01_catalog_d.md#j577) | [J093:116](01_catalog_f.md#j093) → [J577](01_catalog_d.md#j577) `GisTimezone.city` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 6 | 20 | [J090:13](01_catalog_f.md#j090) → [J070](01_catalog_f.md#j070) | [J086:47](01_catalog_f.md#j086) → [J070](01_catalog_f.md#j070) `formatMoney` |
| [F01](01_catalog_f.md#f01) · Денежный журнал и счета | 4 | 27 | [J090:16](01_catalog_f.md#j090) → [J091](01_catalog_f.md#j091) | [J086:20](01_catalog_f.md#j086) → [J090](01_catalog_f.md#j090) `_day` |

<a id="f02"></a>
### F02 · Приём платежей, кассовые смены и год кассы

[Файлы](01_catalog_f.md#f02) · Импортируют или экспортируют эту область [B06](#b06), [B08](#b08), [F00](#f00), [F06](#f06), [K01](#k01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 4 | 9 | [J128:6](01_catalog_f.md#j128) → [J506](01_catalog_a.md#j506) | [J125:24](01_catalog_f.md#j125) → [J506](01_catalog_a.md#j506) `PermissionSnapshot` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 2 | [J129:8](01_catalog_f.md#j129) → [J543](01_catalog_a.md#j543) | [J129:17](01_catalog_f.md#j129) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 2 | 2 | [J129:5](01_catalog_f.md#j129) → [J205](01_catalog_b.md#j205) | [J129:199](01_catalog_f.md#j129) → [J205](01_catalog_b.md#j205) `CashierServiceRow` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J133:14](01_catalog_f.md#j133) → [J360](01_catalog_b.md#j360) | [J134:549](01_catalog_f.md#j134) → [J360](01_catalog_b.md#j360) `PaymentDocumentsScreen` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 1 | 1 | [J133:15](01_catalog_f.md#j133) → [J368](01_catalog_b.md#j368) | [J130:196](01_catalog_f.md#j130) → [J368](01_catalog_b.md#j368) `QrReviewScreen` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 7 | 19 | [J128:7](01_catalog_f.md#j128) → [J070](01_catalog_f.md#j070) | [J125:30](01_catalog_f.md#j125) → [J070](01_catalog_f.md#j070) `FinanceApi` |
| [F02](01_catalog_f.md#f02) · Приём платежей, кассовые смены и год кассы | 5 | 32 | [J128:9](01_catalog_f.md#j128) → [J129](01_catalog_f.md#j129) | [J125:31](01_catalog_f.md#j125) → [J133](01_catalog_f.md#j133) `_Row` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 1 | 1 | [J133:20](01_catalog_f.md#j133) → [J020](01_catalog_f.md#j020) | [J134:422](01_catalog_f.md#j134) → [J020](01_catalog_f.md#j020) `advanceMenu` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 3 | 3 | [J132:3](01_catalog_f.md#j132) → [J558](01_catalog_k.md#j558) | [J131:52](01_catalog_f.md#j131) → [J558](01_catalog_k.md#j558) `AppTheme.cardCornerRadius` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 2 | 2 | [J128:5](01_catalog_f.md#j128) → [J248](01_catalog_k.md#j248) | [J128:127](01_catalog_f.md#j128) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 0 | 1 | — | [J134:62](01_catalog_f.md#j134) → [J005](01_catalog_k.md#j005) `OfflineOutboxDb.userId` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 2 | 2 | [J133:12](01_catalog_f.md#j133) → [J276](01_catalog_k.md#j276) | [J134:56](01_catalog_f.md#j134) → [J276](01_catalog_k.md#j276) `outboxActorScopeProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 2 | [J133:19](01_catalog_f.md#j133) → [J791](01_catalog_k.md#j791) | [J125:95](01_catalog_f.md#j125) → [J791](01_catalog_k.md#j791) `PrivateDocumentViewerScreen` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J129:9](01_catalog_f.md#j129) → [J597](01_catalog_k.md#j597) | [J129:383](01_catalog_f.md#j129) → [J597](01_catalog_k.md#j597) `formatDateRu` |

<a id="f03"></a>
### F03 · Банк, выписки и сверка

[Файлы](01_catalog_f.md#f03) · Импортируют или экспортируют эту область [F00](#f00).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J062:8](01_catalog_f.md#j062) → [J506](01_catalog_a.md#j506) | [J062:49](01_catalog_f.md#j062) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 4 | 15 | [J062:11](01_catalog_f.md#j062) → [J069](01_catalog_f.md#j069) | [J057:15](01_catalog_f.md#j057) → [J070](01_catalog_f.md#j070) `parseMoney` |
| [F03](01_catalog_f.md#f03) · Банк, выписки и сверка | 0 | 38 | — | [J057:5](01_catalog_f.md#j057) → [J065](01_catalog_f.md#j065) `_Json` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 2 | 6 | [J062:9](01_catalog_f.md#j062) → [J558](01_catalog_k.md#j558) | [J059:711](01_catalog_f.md#j059) → [J558](01_catalog_k.md#j558) `AppTheme` |

<a id="f04"></a>
### F04 · Сотрудники, начисления и зарплата

[Файлы](01_catalog_f.md#f04) · Импортируют или экспортируют эту область [F00](#f00), [F07](#f07).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 3 | 4 | [J105:10](01_catalog_f.md#j105) → [J506](01_catalog_a.md#j506) | [J103:8](01_catalog_f.md#j103) → [J536](01_catalog_a.md#j536) `SecureStorageService` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J105:12](01_catalog_f.md#j105) → [J543](01_catalog_a.md#j543) | [J105:87](01_catalog_f.md#j105) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 5 | 27 | [J105:13](01_catalog_f.md#j105) → [J070](01_catalog_f.md#j070) | [J095:5](01_catalog_f.md#j095) → [J070](01_catalog_f.md#j070) `FinanceApi` |
| [F04](01_catalog_f.md#f04) · Сотрудники, начисления и зарплата | 3 | 55 | [J105:15](01_catalog_f.md#j105) → [J109](01_catalog_f.md#j109) | [J095:18](01_catalog_f.md#j095) → [J099](01_catalog_f.md#j099) `_unavailable` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 2 | 4 | [J107:13](01_catalog_f.md#j107) → [J558](01_catalog_k.md#j558) | [J097:234](01_catalog_f.md#j097) → [J558](01_catalog_k.md#j558) `AppTheme.accent` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 2 | [J105:9](01_catalog_f.md#j105) → [J006](01_catalog_k.md#j006) | [J103:11](01_catalog_f.md#j103) → [J006](01_catalog_k.md#j006) `OfflineIdentity` |

<a id="f05"></a>
### F05 · Закупки, согласование и бюджет

[Файлы](01_catalog_f.md#f05) · Импортируют или экспортируют эту область [F00](#f00), [F06](#f06), [I01](#i01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 5 | 8 | [J117:13](01_catalog_f.md#j117) → [J506](01_catalog_a.md#j506) | [J115:269](01_catalog_f.md#j115) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 2 | [J120:10](01_catalog_f.md#j120) → [J543](01_catalog_a.md#j543) | [J120:91](01_catalog_f.md#j120) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 9 | 29 | [J114:3](01_catalog_f.md#j114) → [J070](01_catalog_f.md#j070) | [J110:12](01_catalog_f.md#j110) → [J082](01_catalog_f.md#j082) `FinanceLiveState` |
| [F05](01_catalog_f.md#f05) · Закупки, согласование и бюджет | 7 | 50 | [J117:17](01_catalog_f.md#j117) → [J121](01_catalog_f.md#j121) | [J110:5](01_catalog_f.md#j110) → [J123](01_catalog_f.md#j123) `_Session` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 3 | 6 | [J120:8](01_catalog_f.md#j120) → [J255](01_catalog_i.md#j255) | [J119:139](01_catalog_f.md#j119) → [J255](01_catalog_i.md#j255) `allIncidentsProvider` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 1 | 1 | [J120:6](01_catalog_f.md#j120) → [J248](01_catalog_k.md#j248) | [J120:122](01_catalog_f.md#j120) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J123:10](01_catalog_f.md#j123) → [J006](01_catalog_k.md#j006) | [J123:208](01_catalog_f.md#j123) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J117:14](01_catalog_f.md#j117) → [J791](01_catalog_k.md#j791) | [J117:102](01_catalog_f.md#j117) → [J791](01_catalog_k.md#j791) `PrivateDocumentViewerScreen` |

<a id="f06"></a>
### F06 · Подотчёт, ТМЦ, акты и документы

[Файлы](01_catalog_f.md#f06) · Импортируют или экспортируют эту область [A03](#a03), [F00](#f00), [F02](#f02), [H01](#h01), [H02](#h02), [K01](#k01), [K07](#k07), [P01](#p01), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 6 | 6 | [J014:9](01_catalog_f.md#j014) → [J506](01_catalog_a.md#j506) | [J016:277](01_catalog_f.md#j016) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 10 | 12 | [J014:10](01_catalog_f.md#j014) → [J543](01_catalog_a.md#j543) | [J016:275](01_catalog_f.md#j016) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 1 | 2 | [J020:6](01_catalog_f.md#j020) → [J411](01_catalog_a.md#j411) | [J020:73](01_catalog_f.md#j020) → [J411](01_catalog_a.md#j411) `SettingsSubgroup` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 16 | 21 | [J013:3](01_catalog_f.md#j013) → [J070](01_catalog_f.md#j070) | [J013:166](01_catalog_f.md#j013) → [J070](01_catalog_f.md#j070) `formatMoney` |
| [F02](01_catalog_f.md#f02) · Приём платежей, кассовые смены и год кассы | 1 | 3 | [J026:5](01_catalog_f.md#j026) → [J132](01_catalog_f.md#j132) | [J026:81](01_catalog_f.md#j026) → [J132](01_catalog_f.md#j132) `ReceiptLabel` |
| [F05](01_catalog_f.md#f05) · Закупки, согласование и бюджет | 3 | 5 | [J025:4](01_catalog_f.md#j025) → [J121](01_catalog_f.md#j121) | [J025:398](01_catalog_f.md#j025) → [J121](01_catalog_f.md#j121) `PurchaseEmpty` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 44 | 86 | [J013:4](01_catalog_f.md#j013) → [J018](01_catalog_f.md#j018) | [J013:10](01_catalog_f.md#j013) → [J018](01_catalog_f.md#j018) `AdvanceScope` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 1 | 1 | [J045:9](01_catalog_f.md#j045) → [J753](01_catalog_k.md#j753) | [J045:317](01_catalog_f.md#j045) → [J753](01_catalog_k.md#j753) `IosGlassCard` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 6 | 6 | [J014:8](01_catalog_f.md#j014) → [J437](01_catalog_k.md#j437) | [J015:174](01_catalog_f.md#j015) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 3 | 3 | [J014:7](01_catalog_f.md#j014) → [J006](01_catalog_k.md#j006) | [J015:160](01_catalog_f.md#j015) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 5 | 5 | [J018:16](01_catalog_f.md#j018) → [J615](01_catalog_k.md#j615) | [J018:217](01_catalog_f.md#j018) → [J615](01_catalog_k.md#j615) `safeFileName` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J032:10](01_catalog_f.md#j032) → [J602](01_catalog_k.md#j602) | [J032:448](01_catalog_f.md#j032) → [J602](01_catalog_k.md#j602) `AppPlatform` |

<a id="f07"></a>
### F07 · Финансовые задачи, обязательства и напоминания

[Файлы](01_catalog_f.md#f07) · Импортируют или экспортируют эту область [F00](#f00), [K01](#k01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 3 | 4 | [J150:8](01_catalog_f.md#j150) → [J506](01_catalog_a.md#j506) | [J149:44](01_catalog_f.md#j149) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 2 | [J150:9](01_catalog_f.md#j150) → [J543](01_catalog_a.md#j543) | [J150:40](01_catalog_f.md#j150) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 1 | 1 | [J153:12](01_catalog_f.md#j153) → [J577](01_catalog_d.md#j577) | [J154:55](01_catalog_f.md#j154) → [J577](01_catalog_d.md#j577) `GisTimezone.city` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 10 | 16 | [J150:12](01_catalog_f.md#j150) → [J070](01_catalog_f.md#j070) | [J149:11](01_catalog_f.md#j149) → [J070](01_catalog_f.md#j070) `FinanceApi` |
| [F04](01_catalog_f.md#f04) · Сотрудники, начисления и зарплата | 2 | 2 | [J153:19](01_catalog_f.md#j153) → [J107](01_catalog_f.md#j107) | [J153:300](01_catalog_f.md#j153) → [J107](01_catalog_f.md#j107) `PayrollScreen` |
| [F07](01_catalog_f.md#f07) · Финансовые задачи, обязательства и напоминания | 0 | 10 | — | [J148:175](01_catalog_f.md#j148) → [J153](01_catalog_f.md#j153) `_changed` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 4 | 8 | [J150:10](01_catalog_f.md#j150) → [J558](01_catalog_k.md#j558) | [J148:71](01_catalog_f.md#j148) → [J558](01_catalog_k.md#j558) `AppTheme.dialogCornerRadius` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 1 | 1 | [J153:13](01_catalog_f.md#j153) → [J598](01_catalog_k.md#j598) | [J153:251](01_catalog_f.md#j153) → [J598](01_catalog_k.md#j598) `isNetworkError` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 0 | 1 | — | [J153:365](01_catalog_f.md#j153) → [J005](01_catalog_k.md#j005) `OfflineOutboxDb.userId` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J153:7](01_catalog_f.md#j153) → [J265](01_catalog_k.md#j265) | [J153:267](01_catalog_f.md#j153) → [J265](01_catalog_k.md#j265) `canReadOfflineProvider` |

<a id="f08"></a>
### F08 · Финансовые отчёты и аналитика РСО

[Файлы](01_catalog_f.md#f08) · Импортируют или экспортируют эту область [F00](#f00).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 7 | [J146:10](01_catalog_f.md#j146) → [J506](01_catalog_a.md#j506) | [J138:14](01_catalog_f.md#j138) → [J506](01_catalog_a.md#j506) `PermissionSnapshot` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 3 | 20 | [J146:13](01_catalog_f.md#j146) → [J070](01_catalog_f.md#j070) | [J135:35](01_catalog_f.md#j135) → [J070](01_catalog_f.md#j070) `formatMoney` |
| [F08](01_catalog_f.md#f08) · Финансовые отчёты и аналитика РСО | 1 | 48 | [J143:1](01_catalog_f.md#j143) → [J146](01_catalog_f.md#j146) | [J135:3](01_catalog_f.md#j135) → [J136](01_catalog_f.md#j136) `_Json` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 1 | 3 | [J146:11](01_catalog_f.md#j146) → [J558](01_catalog_k.md#j558) | [J137:252](01_catalog_f.md#j137) → [J558](01_catalog_k.md#j558) `AppTheme.subtleFill` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 2 | [J146:12](01_catalog_f.md#j146) → [J622](01_catalog_k.md#j622) | [J145:156](01_catalog_f.md#j145) → [J622](01_catalog_k.md#j622) `triggerWebDownload` |

<a id="f09"></a>
### F09 · Годовая финансово-хозяйственная деятельность

[Файлы](01_catalog_f.md#f09) · Импортируют или экспортируют эту область [F00](#f00).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 2 | [J012:9](01_catalog_f.md#j012) → [J506](01_catalog_a.md#j506) | [J007:77](01_catalog_f.md#j007) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 4 | [J012:10](01_catalog_f.md#j012) → [J543](01_catalog_a.md#j543) | [J007:72](01_catalog_f.md#j007) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 3 | 7 | [J012:13](01_catalog_f.md#j012) → [J070](01_catalog_f.md#j070) | [J007:14](01_catalog_f.md#j007) → [J070](01_catalog_f.md#j070) `FinanceApi` |
| [F09](01_catalog_f.md#f09) · Годовая финансово-хозяйственная деятельность | 0 | 14 | — | [J007:13](01_catalog_f.md#j007) → [J008](01_catalog_f.md#j008) `_Report` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 1 | 2 | [J012:11](01_catalog_f.md#j012) → [J558](01_catalog_k.md#j558) | [J010:60](01_catalog_f.md#j010) → [J558](01_catalog_k.md#j558) `AppTheme.subtleFill` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J012:12](01_catalog_f.md#j012) → [J622](01_catalog_k.md#j622) | [J012:224](01_catalog_f.md#j012) → [J622](01_catalog_k.md#j622) `triggerWebDownload` |

<a id="f10"></a>
### F10 · Годовая отчётность и комплекты

[Файлы](01_catalog_f.md#f10) · Импортируют или экспортируют эту область [F00](#f00).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J056:11](01_catalog_f.md#j056) → [J506](01_catalog_a.md#j506) | [J056:33](01_catalog_f.md#j056) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 2 | [J056:12](01_catalog_f.md#j056) → [J543](01_catalog_a.md#j543) | [J049:9](01_catalog_f.md#j049) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 3 | 9 | [J056:15](01_catalog_f.md#j056) → [J070](01_catalog_f.md#j070) | [J048:668](01_catalog_f.md#j048) → [J070](01_catalog_f.md#j070) `FinanceApi.get` |
| [F10](01_catalog_f.md#f10) · Годовая отчётность и комплекты | 0 | 31 | — | [J048:10](01_catalog_f.md#j048) → [J056](01_catalog_f.md#j056) `_Json` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 1 | 5 | [J056:13](01_catalog_f.md#j056) → [J558](01_catalog_k.md#j558) | [J050:185](01_catalog_f.md#j050) → [J558](01_catalog_k.md#j558) `AppTheme` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 2 | [J056:14](01_catalog_f.md#j056) → [J622](01_catalog_k.md#j622) | [J049:549](01_catalog_f.md#j049) → [J622](01_catalog_k.md#j622) `triggerWebDownload` |

<a id="f11"></a>
### F11 · Годовой отчёт УК по дому

[Файлы](01_catalog_f.md#f11) · Импортируют или экспортируют эту область [F00](#f00).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J068:11](01_catalog_f.md#j068) → [J506](01_catalog_a.md#j506) | [J068:29](01_catalog_f.md#j068) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 3 | 5 | [J068:13](01_catalog_f.md#j068) → [J070](01_catalog_f.md#j070) | [J066:23](01_catalog_f.md#j066) → [J082](01_catalog_f.md#j082) `FinanceSync` |
| [F11](01_catalog_f.md#f11) · Годовой отчёт УК по дому | 0 | 4 | — | [J066:3](01_catalog_f.md#j066) → [J068](01_catalog_f.md#j068) `_Row` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J068:12](01_catalog_f.md#j068) → [J622](01_catalog_k.md#j622) | [J068:631](01_catalog_f.md#j068) → [J622](01_catalog_k.md#j622) `triggerWebDownload` |

<a id="h01"></a>
### H01 · Карта, метки и тайлы

[Файлы](01_catalog_h.md#h01) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [A05](#a05), [H02](#h02), [H06](#h06), [I01](#i01), [K01](#k01), [K05](#k05), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 9 | 10 | [J259:12](01_catalog_h.md#j259) → [J227](01_catalog_a.md#j227) | [J259:388](01_catalog_h.md#j259) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 2 | 4 | [J259:19](01_catalog_h.md#j259) → [J543](01_catalog_a.md#j543) | [J259:189](01_catalog_h.md#j259) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 1 | 1 | [J349:26](01_catalog_h.md#j349) → [J414](01_catalog_a.md#j414) | [J349:4968](01_catalog_h.md#j349) → [J414](01_catalog_a.md#j414) `SettingsScreen` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 1 | 1 | [J349:24](01_catalog_h.md#j349) → [J288](01_catalog_a.md#j288) | [J349:4053](01_catalog_h.md#j349) → [J288](01_catalog_a.md#j288) `ActionLogListScreen` |
| [A05](01_catalog_a.md#a05) · Рабочая геолокация и расписание | 2 | 3 | [J349:58](01_catalog_h.md#j349) → [J272](01_catalog_a.md#j272) | [J349:4012](01_catalog_h.md#j349) → [J272](01_catalog_a.md#j272) `workLocationViewerProvider` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 2 | 2 | [J349:29](01_catalog_h.md#j349) → [J403](01_catalog_d.md#j403) | [J349:5026](01_catalog_h.md#j349) → [J403](01_catalog_d.md#j403) `ReportsScreen` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 2 | 2 | [J349:16](01_catalog_h.md#j349) → [J069](01_catalog_f.md#j069) | [J349:4980](01_catalog_h.md#j349) → [J069](01_catalog_f.md#j069) `MoneyPage` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 2 | 2 | [J349:14](01_catalog_h.md#j349) → [J020](01_catalog_f.md#j020) | [J349:3466](01_catalog_h.md#j349) → [J020](01_catalog_f.md#j020) `advanceMenuProvider` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 12 | 19 | [J349:18](01_catalog_h.md#j349) → [J245](01_catalog_h.md#j245) | [J259:159](01_catalog_h.md#j259) → [J260](01_catalog_h.md#j260) `_$MapData` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 23 | 25 | [J259:9](01_catalog_h.md#j259) → [J219](01_catalog_h.md#j219) | [J259:30](01_catalog_h.md#j259) → [J219](01_catalog_h.md#j219) `SavedLocationResponse` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 8 | 9 | [J259:1](01_catalog_h.md#j259) → [J173](01_catalog_h.md#j173) | [J259:523](01_catalog_h.md#j259) → [J173](01_catalog_h.md#j173) `registryMapProvider` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 13 | 14 | [J259:7](01_catalog_h.md#j259) → [J203](01_catalog_h.md#j203) | [J259:29](01_catalog_h.md#j259) → [J203](01_catalog_h.md#j203) `BoilerHouseResponse` |
| [H07](01_catalog_h.md#h07) · Тепловые сети и редактор схем | 16 | 16 | [J259:8](01_catalog_h.md#j259) → [J211](01_catalog_h.md#j211) | [J259:44](01_catalog_h.md#j259) → [J211](01_catalog_h.md#j211) `NetworkNodeModel` |
| [H08](01_catalog_h.md#h08) · Оборудование, компоненты и дефекты | 1 | 1 | [J349:90](01_catalog_h.md#j349) → [J446](01_catalog_h.md#j446) | [J349:5829](01_catalog_h.md#j349) → [J446](01_catalog_h.md#j446) `boilerHouseEquipmentSummaryProvider` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 12 | 12 | [J259:11](01_catalog_h.md#j259) → [J215](01_catalog_i.md#j215) | [J259:32](01_catalog_h.md#j259) → [J215](01_catalog_i.md#j215) `IncidentResponse` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 1 | 1 | [J349:78](01_catalog_h.md#j349) → [J441](01_catalog_i.md#j441) | [J349:645](01_catalog_h.md#j349) → [J441](01_catalog_i.md#j441) `UnreadCountsNotifier.fetchAll` |
| [I04](01_catalog_i.md#i04) · Печать и отчёты по инцидентам | 1 | 1 | [J349:28](01_catalog_h.md#j349) → [J340](01_catalog_i.md#j340) | [J349:5008](01_catalog_h.md#j349) → [J340](01_catalog_i.md#j340) `IncidentReportsScreen` |
| [K01](01_catalog_k.md#k01) · Запуск, оболочка и вкладки | 1 | 0 | [J349:29](01_catalog_h.md#j349) → [J419](01_catalog_k.md#j419) | — |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 7 | 7 | [J259:22](01_catalog_h.md#j259) → [J620](01_catalog_k.md#j620) | [J259:171](01_catalog_h.md#j259) → [J620](01_catalog_k.md#j620) `UIUpdateCoalescer` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 5 | 5 | [J259:23](01_catalog_h.md#j259) → [J248](01_catalog_k.md#j248) | [J259:301](01_catalog_h.md#j259) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 2 | 3 | [J259:6](01_catalog_h.md#j259) → [J006](01_catalog_k.md#j006) | [J259:184](01_catalog_h.md#j259) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 7 | 7 | [J259:13](01_catalog_h.md#j259) → [J278](01_catalog_k.md#j278) | [J259:188](01_catalog_h.md#j259) → [J278](01_catalog_k.md#j278) `syncRepositoryProvider` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 3 | 3 | [J245:10](01_catalog_h.md#j245) → [J557](01_catalog_k.md#j557) | [J245:22](01_catalog_h.md#j245) → [J557](01_catalog_k.md#j557) `logDebug` |
| [K10](01_catalog_k.md#k10) · Обновления и установщики | 1 | 1 | [J349:19](01_catalog_h.md#j349) → [J241](01_catalog_k.md#j241) | [J349:4530](01_catalog_h.md#j349) → [J241](01_catalog_k.md#j241) `appUpdateVersionProvider` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 1 | 1 | [J349:27](01_catalog_h.md#j349) → [J316](01_catalog_p.md#j316) | [J349:4917](01_catalog_h.md#j349) → [J316](01_catalog_p.md#j316) `canUseMapFromPalette` |

<a id="h02"></a>
### H02 · Адресная книга, дома, подъезды и карточка объекта

[Файлы](01_catalog_h.md#h02) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [B02](#b02), [B03](#b03), [B04](#b04), [B05](#b05), [B07](#b07), [B09](#b09), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [H01](#h01), [H04](#h04), [H05](#h05), [H06](#h06), [H07](#h07), [I01](#i01), [I03](#i03), [I05](#i05), [I06](#i06), [K01](#k01), [K03](#k03), [K05](#k05), [P01](#p01), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 24 | 25 | [J249:4](01_catalog_h.md#j249) → [J227](01_catalog_a.md#j227) | [J249:13](01_catalog_h.md#j249) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 7 | 13 | [J291:13](01_catalog_h.md#j291) → [J543](01_catalog_a.md#j543) | [J291:80](01_catalog_h.md#j291) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 4 | 4 | [J291:15](01_catalog_h.md#j291) → [J666](01_catalog_b.md#j666) | [J291:642](01_catalog_h.md#j291) → [J354](01_catalog_b.md#j354) `OffBalanceScreen` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 12 | 12 | [J291:14](01_catalog_h.md#j291) → [J577](01_catalog_d.md#j577) | [J291:723](01_catalog_h.md#j291) → [J577](01_catalog_d.md#j577) `gisStates` |
| [D03](01_catalog_d.md#d03) · Сравнение и сопоставление адресов | 1 | 1 | [J641:5](01_catalog_h.md#j641) → [J194](01_catalog_d.md#j194) | [J641:9](01_catalog_h.md#j641) → [J194](01_catalog_d.md#j194) `MatcherReferenceItem` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 1 | 1 | [J706:6](01_catalog_h.md#j706) → [J020](01_catalog_f.md#j020) | [J706:909](01_catalog_h.md#j706) → [J020](01_catalog_f.md#j020) `canSearchAdvances` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 4 | 5 | [J291:23](01_catalog_h.md#j291) → [J767](01_catalog_h.md#j767) | [J291:1102](01_catalog_h.md#j291) → [J767](01_catalog_h.md#j767) `MergedPrimaryRow` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 63 | 67 | [J249:3](01_catalog_h.md#j249) → [J219](01_catalog_h.md#j219) | [J219:142](01_catalog_h.md#j219) → [J220](01_catalog_h.md#j220) `_$SavedLocationResponseFromJson` |
| [H03](01_catalog_h.md#h03) · Работы, планы и фиксация по дому | 3 | 3 | [J714:34](01_catalog_h.md#j714) → [J721](01_catalog_h.md#j721) | [J714:3385](01_catalog_h.md#j714) → [J721](01_catalog_h.md#j721) `HouseWorksScreen` |
| [H04](01_catalog_h.md#h04) · Справочник управляющих компаний | 1 | 1 | [J714:33](01_catalog_h.md#j714) → [J762](01_catalog_h.md#j762) | [J714:1475](01_catalog_h.md#j714) → [J762](01_catalog_h.md#j762) `ManagementCompanySelectionDialog` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 10 | 12 | [J291:1](01_catalog_h.md#j291) → [J173](01_catalog_h.md#j173) | [J291:804](01_catalog_h.md#j291) → [J173](01_catalog_h.md#j173) `registryMapProvider` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 6 | 6 | [J457:11](01_catalog_h.md#j457) → [J203](01_catalog_h.md#j203) | [J457:210](01_catalog_h.md#j457) → [J203](01_catalog_h.md#j203) `BoilerHouseResponse` |
| [H07](01_catalog_h.md#h07) · Тепловые сети и редактор схем | 4 | 4 | [J482:3](01_catalog_h.md#j482) → [J583](01_catalog_h.md#j583) | [J482:500](01_catalog_h.md#j482) → [J583](01_catalog_h.md#j583) `kBoilerBuildingPolygonKey` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 11 | 13 | [J219:3](01_catalog_h.md#j219) → [J215](01_catalog_i.md#j215) | [J219:85](01_catalog_h.md#j219) → [J215](01_catalog_i.md#j215) `PhotoInfo` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 1 | 1 | [J410:11](01_catalog_h.md#j410) → [J460](01_catalog_i.md#j460) | [J410:51](01_catalog_h.md#j410) → [J460](01_catalog_i.md#j460) `incidentAiReplyServiceProvider` |
| [I06](01_catalog_i.md#i06) · Объявления | 2 | 2 | [J331:16](01_catalog_h.md#j331) → [J294](01_catalog_i.md#j294) | [J331:158](01_catalog_h.md#j331) → [J294](01_catalog_i.md#j294) `AnnouncementEditorScreen` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 34 | 34 | [J291:16](01_catalog_h.md#j291) → [J558](01_catalog_k.md#j558) | [J291:329](01_catalog_h.md#j291) → [J558](01_catalog_k.md#j558) `AppTheme.green` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 18 | 19 | [J219:2](01_catalog_h.md#j219) → [J555](01_catalog_k.md#j555) | [J219:44](01_catalog_h.md#j219) → [J555](01_catalog_k.md#j555) `readApiIdentifier` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J410:7](01_catalog_h.md#j410) → [J006](01_catalog_k.md#j006) | [J410:50](01_catalog_h.md#j410) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 11 | 11 | [J482:10](01_catalog_h.md#j482) → [J278](01_catalog_k.md#j278) | [J482:28](01_catalog_h.md#j482) → [J278](01_catalog_k.md#j278) `syncRepositoryProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 15 | 16 | [J249:7](01_catalog_h.md#j249) → [J519](01_catalog_k.md#j519) | [J249:24](01_catalog_h.md#j249) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 9 | 9 | [J410:15](01_catalog_h.md#j410) → [J622](01_catalog_k.md#j622) | [J410:123](01_catalog_h.md#j410) → [J622](01_catalog_k.md#j622) `triggerWebDownload` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 5 | 5 | [J457:14](01_catalog_h.md#j457) → [J602](01_catalog_k.md#j602) | [J457:366](01_catalog_h.md#j457) → [J602](01_catalog_k.md#j602) `AppPlatform` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 1 | 1 | [J410:13](01_catalog_h.md#j410) → [J511](01_catalog_p.md#j511) | [J410:123](01_catalog_h.md#j410) → [J511](01_catalog_p.md#j511) `QueryFile` |

<a id="h03"></a>
### H03 · Работы, планы и фиксация по дому

[Файлы](01_catalog_h.md#h03) · Импортируют или экспортируют эту область [H02](#h02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [H03](01_catalog_h.md#h03) · Работы, планы и фиксация по дому | 2 | 2 | [J720:13](01_catalog_h.md#j720) → [J580](01_catalog_h.md#j580) | [J720:72](01_catalog_h.md#j720) → [J580](01_catalog_h.md#j580) `gisWorkReady` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 9 | 9 | [J719:12](01_catalog_h.md#j719) → [J558](01_catalog_k.md#j558) | [J719:108](01_catalog_h.md#j719) → [J760](01_catalog_k.md#j760) `LiveConflictController` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 3 | 3 | [J719:10](01_catalog_h.md#j719) → [J437](01_catalog_k.md#j437) | [J719:187](01_catalog_h.md#j719) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 6 | 6 | [J719:11](01_catalog_h.md#j719) → [J519](01_catalog_k.md#j519) | [J719:96](01_catalog_h.md#j719) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |

<a id="h04"></a>
### H04 · Справочник управляющих компаний

[Файлы](01_catalog_h.md#h04) · Импортируют или экспортируют эту область [H02](#h02), [K05](#k05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 2 | 2 | [J348:4](01_catalog_h.md#j348) → [J227](01_catalog_a.md#j227) | [J348:33](01_catalog_h.md#j348) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J258:8](01_catalog_h.md#j258) → [J543](01_catalog_a.md#j543) | [J258:14](01_catalog_h.md#j258) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 1 | [J762:8](01_catalog_h.md#j762) → [J570](01_catalog_h.md#j570) | [J762:85](01_catalog_h.md#j762) → [J554](01_catalog_h.md#j554) `AddressSearchQuery` |
| [H04](01_catalog_h.md#h04) · Справочник управляющих компаний | 14 | 16 | [J258:5](01_catalog_h.md#j258) → [J221](01_catalog_h.md#j221) | [J221:36](01_catalog_h.md#j221) → [J222](01_catalog_h.md#j222) `_$ManagementCompanyResponseFromJson` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 9 | 9 | [J346:10](01_catalog_h.md#j346) → [J558](01_catalog_k.md#j558) | [J346:91](01_catalog_h.md#j346) → [J558](01_catalog_k.md#j558) `AppTheme.red` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 7 | 7 | [J347:4](01_catalog_h.md#j347) → [J248](01_catalog_k.md#j248) | [J347:110](01_catalog_h.md#j347) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J258:4](01_catalog_h.md#j258) → [J006](01_catalog_k.md#j006) | [J258:13](01_catalog_h.md#j258) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 4 | 4 | [J347:5](01_catalog_h.md#j347) → [J265](01_catalog_k.md#j265) | [J347:111](01_catalog_h.md#j347) → [J265](01_catalog_k.md#j265) `writeAccessProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 4 | 4 | [J258:7](01_catalog_h.md#j258) → [J519](01_catalog_k.md#j519) | [J258:15](01_catalog_h.md#j258) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |

<a id="h05"></a>
### H05 · Реестр УК, мониторинг и размещение ГИС

[Файлы](01_catalog_h.md#h05) · Импортируют или экспортируют эту область [A02](#a02), [A03](#a03), [D03](#d03), [H01](#h01), [H02](#h02), [H06](#h06), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 20 | 34 | [J162:8](01_catalog_h.md#j162) → [J227](01_catalog_a.md#j227) | [J162:15](01_catalog_h.md#j162) → [J506](01_catalog_a.md#j506) `PermissionSnapshot` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 6 | 6 | [J166:14](01_catalog_h.md#j166) → [J543](01_catalog_a.md#j543) | [J166:888](01_catalog_h.md#j166) → [J543](01_catalog_a.md#j543) `TenantService` |
| [D03](01_catalog_d.md#d03) · Сравнение и сопоставление адресов | 1 | 1 | [J170:13](01_catalog_h.md#j170) → [J292](01_catalog_d.md#j292) | [J184:1006](01_catalog_h.md#j184) → [J292](01_catalog_d.md#j292) `AddressCompareScreen` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 8 | 9 | [J166:11](01_catalog_h.md#j166) → [J482](01_catalog_h.md#j482) | [J166:2023](01_catalog_h.md#j166) → [J482](01_catalog_h.md#j482) `locationServiceProvider` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 42 | 133 | [J162:12](01_catalog_h.md#j162) → [J173](01_catalog_h.md#j173) | [J162:16](01_catalog_h.md#j162) → [J173](01_catalog_h.md#j173) `readsRegistryMap` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 0 | 1 | — | [J174:109](01_catalog_h.md#j174) → [J215](01_catalog_i.md#j215) `PhotoInfo.toJson` |
| [K01](01_catalog_k.md#k01) · Запуск, оболочка и вкладки | 1 | 0 | [J170:14](01_catalog_h.md#j170) → [J419](01_catalog_k.md#j419) | — |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 11 | 30 | [J162:11](01_catalog_h.md#j162) → [J753](01_catalog_k.md#j753) | [J162:1115](01_catalog_h.md#j162) → [J753](01_catalog_k.md#j753) `IosSearchBar` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 17 | 24 | [J162:9](01_catalog_h.md#j162) → [J248](01_catalog_k.md#j248) | [J162:24](01_catalog_h.md#j162) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 6 | 6 | [J170:10](01_catalog_h.md#j170) → [J006](01_catalog_k.md#j006) | [J170:233](01_catalog_h.md#j170) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J173:10](01_catalog_h.md#j173) → [J495](01_catalog_k.md#j495) | [J173:349](01_catalog_h.md#j173) → [J495](01_catalog_k.md#j495) `offlineCacheStoreProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 3 | 3 | [J166:13](01_catalog_h.md#j166) → [J519](01_catalog_k.md#j519) | [J166:129](01_catalog_h.md#j166) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 2 | 3 | [J166:10](01_catalog_h.md#j166) → [J447](01_catalog_k.md#j447) | [J166:908](01_catalog_h.md#j166) → [J447](01_catalog_k.md#j447) `FileExportHelper` |

<a id="h06"></a>
### H06 · Котельные, телеметрия и цифровой двойник

[Файлы](01_catalog_h.md#h06) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [D01](#d01), [H01](#h01), [H02](#h02), [H07](#h07), [I01](#i01), [K01](#k01), [K05](#k05), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 6 | 7 | [J301:17](01_catalog_h.md#j301) → [J227](01_catalog_a.md#j227) | [J301:149](01_catalog_h.md#j301) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J244:17](01_catalog_h.md#j244) → [J543](01_catalog_a.md#j543) | [J244:102](01_catalog_h.md#j244) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 5 | 6 | [J648:10](01_catalog_h.md#j648) → [J764](01_catalog_h.md#j764) | [J648:244](01_catalog_h.md#j648) → [J260](01_catalog_h.md#j260) `mapDataProvider` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 12 | 16 | [J302:30](01_catalog_h.md#j302) → [J570](01_catalog_h.md#j570) | [J302:290](01_catalog_h.md#j302) → [J554](01_catalog_h.md#j554) `AddressSearchQuery` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 2 | 2 | [J648:8](01_catalog_h.md#j648) → [J173](01_catalog_h.md#j173) | [J648:310](01_catalog_h.md#j648) → [J173](01_catalog_h.md#j173) `registryMapProvider` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 77 | 79 | [J244:12](01_catalog_h.md#j244) → [J234](01_catalog_h.md#j234) | [J203:49](01_catalog_h.md#j203) → [J204](01_catalog_h.md#j204) `_$BoilerHouseResponseFromJson` |
| [H07](01_catalog_h.md#h07) · Тепловые сети и редактор схем | 11 | 11 | [J438:8](01_catalog_h.md#j438) → [J583](01_catalog_h.md#j583) | [J438:118](01_catalog_h.md#j438) → [J583](01_catalog_h.md#j583) `kBoilerBuildingPolygonKey` |
| [H08](01_catalog_h.md#h08) · Оборудование, компоненты и дефекты | 14 | 14 | [J244:13](01_catalog_h.md#j244) → [J446](01_catalog_h.md#j446) | [J244:23](01_catalog_h.md#j244) → [J446](01_catalog_h.md#j446) `equipmentEvents` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 8 | 9 | [J203:3](01_catalog_h.md#j203) → [J215](01_catalog_i.md#j215) | [J203:25](01_catalog_h.md#j203) → [J215](01_catalog_i.md#j215) `PhotoInfo` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 41 | 41 | [J301:21](01_catalog_h.md#j301) → [J558](01_catalog_k.md#j558) | [J301:176](01_catalog_h.md#j301) → [J558](01_catalog_k.md#j558) `AppTheme.pageHorizontalPadding` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 17 | 18 | [J203:2](01_catalog_h.md#j203) → [J555](01_catalog_k.md#j555) | [J203:22](01_catalog_h.md#j203) → [J555](01_catalog_k.md#j555) `readApiIdentifier` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 2 | 3 | [J244:11](01_catalog_h.md#j244) → [J006](01_catalog_k.md#j006) | [J244:101](01_catalog_h.md#j244) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 10 | 10 | [J244:18](01_catalog_h.md#j244) → [J435](01_catalog_k.md#j435) | [J244:134](01_catalog_h.md#j244) → [J435](01_catalog_k.md#j435) `BackgroundProcessGate.isBackgroundWorkAllowed` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 14 | 16 | [J244:14](01_catalog_h.md#j244) → [J519](01_catalog_k.md#j519) | [J244:29](01_catalog_h.md#j244) → [J519](01_catalog_k.md#j519) `RealtimeEventBus.onEntitiesCoalesced` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 8 | 8 | [J321:22](01_catalog_h.md#j321) → [J447](01_catalog_k.md#j447) | [J321:120](01_catalog_h.md#j321) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 2 | [J438:13](01_catalog_h.md#j438) → [J445](01_catalog_k.md#j445) | [J438:20](01_catalog_h.md#j438) → [J445](01_catalog_k.md#j445) `deviceIdServiceProvider` |

<a id="h07"></a>
### H07 · Тепловые сети и редактор схем

[Файлы](01_catalog_h.md#h07) · Импортируют или экспортируют эту область [H01](#h01), [H02](#h02), [H06](#h06), [I01](#i01), [I04](#i04), [K05](#k05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 5 | 6 | [J264:22](01_catalog_h.md#j264) → [J219](01_catalog_h.md#j219) | [J264:246](01_catalog_h.md#j264) → [J219](01_catalog_h.md#j219) `HouseBuildingKind` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 3 | 3 | [J264:20](01_catalog_h.md#j264) → [J203](01_catalog_h.md#j203) | [J264:186](01_catalog_h.md#j264) → [J203](01_catalog_h.md#j203) `BoilerHouseResponse.id` |
| [H07](01_catalog_h.md#h07) · Тепловые сети и редактор схем | 33 | 33 | [J264:21](01_catalog_h.md#j264) → [J211](01_catalog_h.md#j211) | [J264:51](01_catalog_h.md#j264) → [J211](01_catalog_h.md#j211) `PipeMaterial` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 3 | 3 | [J456:12](01_catalog_h.md#j456) → [J215](01_catalog_i.md#j215) | [J456:329](01_catalog_h.md#j456) → [J215](01_catalog_i.md#j215) `IncidentResponse` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 9 | 9 | [J696:20](01_catalog_h.md#j696) → [J558](01_catalog_k.md#j558) | [J696:847](01_catalog_h.md#j696) → [J558](01_catalog_k.md#j558) `AppTheme.accent` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 4 | 4 | [J264:23](01_catalog_h.md#j264) → [J248](01_catalog_k.md#j248) | [J264:2018](01_catalog_h.md#j264) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J264:19](01_catalog_h.md#j264) → [J006](01_catalog_k.md#j006) | [J264:565](01_catalog_h.md#j264) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 7 | 7 | [J264:24](01_catalog_h.md#j264) → [J278](01_catalog_k.md#j278) | [J264:594](01_catalog_h.md#j264) → [J278](01_catalog_k.md#j278) `SyncRepository.activeSegment` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 5 | 5 | [J264:26](01_catalog_h.md#j264) → [J519](01_catalog_k.md#j519) | [J264:569](01_catalog_h.md#j264) → [J519](01_catalog_k.md#j519) `RealtimeEventBus.onEntitiesCoalesced` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 1 | 1 | [J701:20](01_catalog_h.md#j701) → [J447](01_catalog_k.md#j447) | [J701:458](01_catalog_h.md#j701) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J456:16](01_catalog_h.md#j456) → [J445](01_catalog_k.md#j445) | [J456:22](01_catalog_h.md#j456) → [J445](01_catalog_k.md#j445) `deviceIdServiceProvider` |

<a id="h08"></a>
### H08 · Оборудование, компоненты и дефекты

[Файлы](01_catalog_h.md#h08) · Импортируют или экспортируют эту область [A04](#a04), [H01](#h01), [H06](#h06), [I01](#i01), [I04](#i04), [K05](#k05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 2 | 2 | [J681:18](01_catalog_h.md#j681) → [J227](01_catalog_a.md#j227) | [J681:455](01_catalog_h.md#j681) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J446:21](01_catalog_h.md#j446) → [J543](01_catalog_a.md#j543) | [J446:63](01_catalog_h.md#j446) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [H08](01_catalog_h.md#h08) · Оборудование, компоненты и дефекты | 13 | 13 | [J446:13](01_catalog_h.md#j446) → [J206](01_catalog_h.md#j206) | [J446:61](01_catalog_h.md#j446) → [J206](01_catalog_h.md#j206) `BoilerHouseEquipmentSummaryModel` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 2 | 2 | [J446:14](01_catalog_h.md#j446) → [J215](01_catalog_i.md#j215) | [J446:564](01_catalog_h.md#j446) → [J215](01_catalog_i.md#j215) `IncidentResponse` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 6 | 6 | [J681:23](01_catalog_h.md#j681) → [J558](01_catalog_k.md#j558) | [J681:504](01_catalog_h.md#j681) → [J753](01_catalog_k.md#j753) `IosStatusPill` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 1 | 1 | [J446:17](01_catalog_h.md#j446) → [J437](01_catalog_k.md#j437) | [J446:24](01_catalog_h.md#j446) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J446:12](01_catalog_h.md#j446) → [J006](01_catalog_k.md#j006) | [J446:62](01_catalog_h.md#j446) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J446:15](01_catalog_h.md#j446) → [J278](01_catalog_k.md#j278) | [J446:25](01_catalog_h.md#j446) → [J278](01_catalog_k.md#j278) `syncRepositoryProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 5 | 5 | [J446:20](01_catalog_h.md#j446) → [J519](01_catalog_k.md#j519) | [J446:32](01_catalog_h.md#j446) → [J519](01_catalog_k.md#j519) `RealtimeDomainEvent` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J446:18](01_catalog_h.md#j446) → [J445](01_catalog_k.md#j445) | [J446:26](01_catalog_h.md#j446) → [J445](01_catalog_k.md#j445) `deviceIdServiceProvider` |

<a id="i01"></a>
### I01 · Инциденты, обращения и их карточки

[Файлы](01_catalog_i.md#i01) · Импортируют или экспортируют эту область [B02](#b02), [D01](#d01), [F00](#f00), [F05](#f05), [H01](#h01), [H02](#h02), [H06](#h06), [H07](#h07), [H08](#h08), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [K01](#k01), [K02](#k02), [K05](#k05), [K07](#k07), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 35 | 38 | [J251:19](01_catalog_i.md#j251) → [J227](01_catalog_a.md#j227) | [J251:1523](01_catalog_i.md#j251) → [J506](01_catalog_a.md#j506) `PermissionSnapshot.hasPermission` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 13 | 21 | [J251:12](01_catalog_i.md#j251) → [J543](01_catalog_a.md#j543) | [J251:1073](01_catalog_i.md#j251) → [J543](01_catalog_a.md#j543) `currentOrganizationFunctionProvider` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 2 | 2 | [J740:5](01_catalog_i.md#j740) → [J192](01_catalog_a.md#j192) | [J740:30](01_catalog_i.md#j740) → [J239](01_catalog_a.md#j239) `incidentActivityFeedProvider` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 12 | 12 | [J255:15](01_catalog_i.md#j255) → [J576](01_catalog_d.md#j576) | [J255:309](01_catalog_i.md#j255) → [J576](01_catalog_d.md#j576) `gisAppealTime` |
| [F05](01_catalog_f.md#f05) · Закупки, согласование и бюджет | 3 | 3 | [J337:6](01_catalog_i.md#j337) → [J120](01_catalog_f.md#j120) | [J337:294](01_catalog_i.md#j337) → [J120](01_catalog_f.md#j120) `reviewIncidentPurchases` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 2 | 4 | [J338:10](01_catalog_i.md#j338) → [J259](01_catalog_h.md#j259) | [J338:204](01_catalog_i.md#j338) → [J260](01_catalog_h.md#j260) `mapDataProvider` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 15 | 17 | [J251:9](01_catalog_i.md#j251) → [J219](01_catalog_h.md#j219) | [J251:1005](01_catalog_i.md#j251) → [J219](01_catalog_h.md#j219) `SavedLocationResponse` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 15 | 20 | [J251:13](01_catalog_i.md#j251) → [J244](01_catalog_h.md#j244) | [J251:1579](01_catalog_i.md#j251) → [J244](01_catalog_h.md#j244) `TelemetryOverviewNotifier.refresh` |
| [H07](01_catalog_h.md#h07) · Тепловые сети и редактор схем | 8 | 8 | [J251:8](01_catalog_i.md#j251) → [J211](01_catalog_h.md#j211) | [J251:256](01_catalog_i.md#j251) → [J211](01_catalog_h.md#j211) `TemporaryRepairType` |
| [H08](01_catalog_h.md#h08) · Оборудование, компоненты и дефекты | 9 | 13 | [J215:3](01_catalog_i.md#j215) → [J206](01_catalog_h.md#j206) | [J215:308](01_catalog_i.md#j215) → [J206](01_catalog_h.md#j206) `EquipmentUnitBrief` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 82 | 106 | [J251:7](01_catalog_i.md#j251) → [J215](01_catalog_i.md#j215) | [J215:98](01_catalog_i.md#j215) → [J216](01_catalog_i.md#j216) `_$NotificationConfigFromJson` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 4 | 4 | [J337:12](01_catalog_i.md#j337) → [J441](01_catalog_i.md#j441) | [J337:69](01_catalog_i.md#j337) → [J441](01_catalog_i.md#j441) `UnreadCountsNotifier` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 1 | 1 | [J731:10](01_catalog_i.md#j731) → [J460](01_catalog_i.md#j460) | [J731:30](01_catalog_i.md#j731) → [J460](01_catalog_i.md#j460) `IncidentAiVerificationFrame` |
| [I04](01_catalog_i.md#i04) · Печать и отчёты по инцидентам | 2 | 2 | [J337:39](01_catalog_i.md#j337) → [J750](01_catalog_i.md#j750) | [J337:1039](01_catalog_i.md#j337) → [J750](01_catalog_i.md#j750) `canPrintIncidents` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 44 | 44 | [J251:17](01_catalog_i.md#j251) → [J581](01_catalog_k.md#j581) | [J251:1565](01_catalog_i.md#j251) → [J581](01_catalog_k.md#j581) `showGlobalSnack` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 12 | 13 | [J215:2](01_catalog_i.md#j215) → [J555](01_catalog_k.md#j555) | [J215:277](01_catalog_i.md#j215) → [J555](01_catalog_k.md#j555) `asDoubleOrNull` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 2 | 2 | [J255:4](01_catalog_i.md#j255) → [J006](01_catalog_k.md#j006) | [J255:76](01_catalog_i.md#j255) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 21 | 21 | [J251:14](01_catalog_i.md#j251) → [J265](01_catalog_k.md#j265) | [J251:1360](01_catalog_i.md#j251) → [J265](01_catalog_k.md#j265) `writeAccessProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 5 | 5 | [J255:10](01_catalog_i.md#j255) → [J519](01_catalog_k.md#j519) | [J255:619](01_catalog_i.md#j255) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K07](01_catalog_k.md#k07) · Уведомления и платформенные push-сервисы | 1 | 1 | [J465:2](01_catalog_i.md#j465) → [J485](01_catalog_k.md#j485) | [J465:11](01_catalog_i.md#j465) → [J485](01_catalog_k.md#j485) `MobilePushSession` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 7 | 7 | [J468:13](01_catalog_i.md#j468) → [J498](01_catalog_k.md#j498) | [J468:432](01_catalog_i.md#j468) → [J498](01_catalog_k.md#j498) `cacheUploadedMedia` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 4 | 4 | [J250:7](01_catalog_i.md#j250) → [J557](01_catalog_k.md#j557) | [J250:153](01_catalog_i.md#j250) → [J557](01_catalog_k.md#j557) `logDebug` |

<a id="i02"></a>
### I02 · Чат по инциденту и прочтение сообщений

[Файлы](01_catalog_i.md#i02) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [H01](#h01), [I01](#i01), [I04](#i04), [I05](#i05), [K01](#k01), [K05](#k05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 13 | 14 | [J246:12](01_catalog_i.md#j246) → [J227](01_catalog_a.md#j227) | [J246:298](01_catalog_i.md#j246) → [J545](01_catalog_a.md#j545) `currentUserProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 5 | 5 | [J336:17](01_catalog_i.md#j336) → [J543](01_catalog_a.md#j543) | [J336:2178](01_catalog_i.md#j336) → [J543](01_catalog_a.md#j543) `TenantService` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 9 | 10 | [J246:11](01_catalog_i.md#j246) → [J215](01_catalog_i.md#j215) | [J246:43](01_catalog_i.md#j246) → [J215](01_catalog_i.md#j215) `IncidentComment` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 26 | 29 | [J246:16](01_catalog_i.md#j246) → [J442](01_catalog_i.md#j442) | [J246:38](01_catalog_i.md#j246) → [J247](01_catalog_i.md#j247) `_$IncidentChat` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 2 | 2 | [J336:25](01_catalog_i.md#j336) → [J726](01_catalog_i.md#j726) | [J336:678](01_catalog_i.md#j336) → [J726](01_catalog_i.md#j726) `IncidentAiReplyButton` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 6 | 6 | [J336:15](01_catalog_i.md#j336) → [J470](01_catalog_i.md#j470) | [J336:361](01_catalog_i.md#j336) → [J747](01_catalog_i.md#j747) `IncidentWhatsappButton` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 12 | 12 | [J330:4](01_catalog_i.md#j330) → [J558](01_catalog_k.md#j558) | [J330:36](01_catalog_i.md#j330) → [J753](01_catalog_k.md#j753) `IosAdaptiveBody` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 11 | 11 | [J246:19](01_catalog_i.md#j246) → [J538](01_catalog_k.md#j538) | [J246:60](01_catalog_i.md#j246) → [J538](01_catalog_k.md#j538) `ConnectionStatus` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 5 | 5 | [J246:9](01_catalog_i.md#j246) → [J006](01_catalog_k.md#j006) | [J246:32](01_catalog_i.md#j246) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 11 | 11 | [J246:14](01_catalog_i.md#j246) → [J276](01_catalog_k.md#j276) | [J246:34](01_catalog_i.md#j246) → [J278](01_catalog_k.md#j278) `SyncRepository.getChatSyncedAt` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 3 | 3 | [J246:18](01_catalog_i.md#j246) → [J521](01_catalog_k.md#j521) | [J246:50](01_catalog_i.md#j246) → [J521](01_catalog_k.md#j521) `realtimeServiceProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 8 | 9 | [J669:8](01_catalog_i.md#j669) → [J615](01_catalog_k.md#j615) | [J246:348](01_catalog_i.md#j246) → [J492](01_catalog_k.md#j492) `OfflineBlobStore.put` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 3 | 3 | [J565:12](01_catalog_i.md#j565) → [J602](01_catalog_k.md#j602) | [J565:42](01_catalog_i.md#j565) → [J602](01_catalog_k.md#j602) `AppPlatform` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 1 | 1 | [J735:9](01_catalog_i.md#j735) → [J510](01_catalog_p.md#j510) | [J735:432](01_catalog_i.md#j735) → [J510](01_catalog_p.md#j510) `PulseMicrophone` |

<a id="i03"></a>
### I03 · ИИ-ответы на обращения и диктовка

[Файлы](01_catalog_i.md#i03) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [D01](#d01), [F00](#f00), [H02](#h02), [I01](#i01), [I02](#i02), [I05](#i05), [P01](#p01), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 5 | 5 | [J335:7](01_catalog_i.md#j335) → [J506](01_catalog_a.md#j506) | [J335:69](01_catalog_i.md#j335) → [J506](01_catalog_a.md#j506) `PermissionSnapshot` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 3 | 4 | [J460:21](01_catalog_i.md#j460) → [J543](01_catalog_a.md#j543) | [J460:403](01_catalog_i.md#j460) → [J543](01_catalog_a.md#j543) `TenantService.isSuperadmin` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 1 | [J460:14](01_catalog_i.md#j460) → [J219](01_catalog_h.md#j219) | [J460:576](01_catalog_i.md#j460) → [J219](01_catalog_h.md#j219) `HouseBuildingKind` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 2 | 2 | [J460:15](01_catalog_i.md#j460) → [J559](01_catalog_i.md#j559) | [J460:730](01_catalog_i.md#j460) → [J559](01_catalog_i.md#j559) `GeneratedAppealBrief` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 18 | 17 | [J335:4](01_catalog_i.md#j335) → [J214](01_catalog_i.md#j214) | [J335:25](01_catalog_i.md#j335) → [J214](01_catalog_i.md#j214) `IncidentAiEngine` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 7 | 7 | [J335:8](01_catalog_i.md#j335) → [J558](01_catalog_k.md#j558) | [J335:160](01_catalog_i.md#j335) → [J753](01_catalog_k.md#j753) `showIosConfirmDialog` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 4 | 4 | [J460:17](01_catalog_i.md#j460) → [J437](01_catalog_k.md#j437) | [J460:24](01_catalog_i.md#j460) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 2 | 2 | [J723:5](01_catalog_i.md#j723) → [J006](01_catalog_k.md#j006) | [J723:169](01_catalog_i.md#j723) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J460:18](01_catalog_i.md#j460) → [J493](01_catalog_k.md#j493) | [J460:73](01_catalog_i.md#j460) → [J493](01_catalog_k.md#j493) `offlineBypassExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 1 | [J460:19](01_catalog_i.md#j460) → [J522](01_catalog_k.md#j522) | [J460:506](01_catalog_i.md#j460) → [J522](01_catalog_k.md#j522) `httpOnlyExtraKey` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 2 | [J461:7](01_catalog_i.md#j461) → [J602](01_catalog_k.md#j602) | [J461:81](01_catalog_i.md#j461) → [J602](01_catalog_k.md#j602) `AppPlatform.isMobile` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 4 | 4 | [J214:3](01_catalog_i.md#j214) → [J608](01_catalog_p.md#j608) | [J214:7](01_catalog_i.md#j214) → [J608](01_catalog_p.md#j608) `pulseAiName` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 2 | 2 | [J460:11](01_catalog_i.md#j460) → [J195](01_catalog_p.md#j195) | [J460:399](01_catalog_i.md#j460) → [J195](01_catalog_p.md#j195) `AiAnalyticsCatalog` |

<a id="i04"></a>
### I04 · Печать и отчёты по инцидентам

[Файлы](01_catalog_i.md#i04) · Импортируют или экспортируют эту область [D04](#d04), [H01](#h01), [I01](#i01), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 7 | 8 | [J340:10](01_catalog_i.md#j340) → [J199](01_catalog_a.md#j199) | [J340:109](01_catalog_i.md#j340) → [J199](01_catalog_a.md#j199) `APIUserResponse` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 2 | 4 | [J340:21](01_catalog_i.md#j340) → [J543](01_catalog_a.md#j543) | [J340:33](01_catalog_i.md#j340) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 1 | 1 | [J464:11](01_catalog_i.md#j464) → [J576](01_catalog_d.md#j576) | [J464:142](01_catalog_i.md#j464) → [J576](01_catalog_d.md#j576) `gisAppealTime` |
| [H07](01_catalog_h.md#h07) · Тепловые сети и редактор схем | 4 | 4 | [J340:11](01_catalog_i.md#j340) → [J211](01_catalog_h.md#j211) | [J340:31](01_catalog_i.md#j340) → [J211](01_catalog_h.md#j211) `EmergencySegmentAnalyticsModel` |
| [H08](01_catalog_h.md#h08) · Оборудование, компоненты и дефекты | 1 | 1 | [J464:8](01_catalog_i.md#j464) → [J206](01_catalog_h.md#j206) | [J464:365](01_catalog_i.md#j464) → [J206](01_catalog_h.md#j206) `EquipmentCatalogs.boilerOperatingModeLabels` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 5 | 5 | [J340:14](01_catalog_i.md#j340) → [J257](01_catalog_i.md#j257) | [J340:486](01_catalog_i.md#j340) → [J743](01_catalog_i.md#j743) `IncidentDarkActions.wrapTheme` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 1 | 1 | [J750:10](01_catalog_i.md#j750) → [J442](01_catalog_i.md#j442) | [J750:139](01_catalog_i.md#j750) → [J442](01_catalog_i.md#j442) `CommentService.getComments` |
| [I04](01_catalog_i.md#i04) · Печать и отчёты по инцидентам | 2 | 2 | [J340:18](01_catalog_i.md#j340) → [J466](01_catalog_i.md#j466) | [J340:92](01_catalog_i.md#j340) → [J466](01_catalog_i.md#j466) `ShiftInfo` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 5 | 5 | [J340:23](01_catalog_i.md#j340) → [J558](01_catalog_k.md#j558) | [J340:170](01_catalog_i.md#j340) → [J558](01_catalog_k.md#j558) `AppTheme.red` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 3 | 3 | [J340:13](01_catalog_i.md#j340) → [J248](01_catalog_k.md#j248) | [J340:117](01_catalog_i.md#j340) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 2 | [J340:8](01_catalog_i.md#j340) → [J006](01_catalog_k.md#j006) | [J340:32](01_catalog_i.md#j340) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J340:15](01_catalog_i.md#j340) → [J600](01_catalog_k.md#j600) | [J340:1819](01_catalog_i.md#j340) → [J600](01_catalog_k.md#j600) `WriteOutcome` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 1 | [J340:20](01_catalog_i.md#j340) → [J519](01_catalog_k.md#j519) | [J340:34](01_catalog_i.md#j340) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 4 | 4 | [J340:16](01_catalog_i.md#j340) → [J447](01_catalog_k.md#j447) | [J340:202](01_catalog_i.md#j340) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 2 | 2 | [J340:9](01_catalog_i.md#j340) → [J196](01_catalog_p.md#j196) | [J340:439](01_catalog_i.md#j340) → [J643](01_catalog_p.md#j643) `showAiReport` |

<a id="i05"></a>
### I05 · WhatsApp, рассылки, доставки и черновики

[Файлы](01_catalog_i.md#i05) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [B02](#b02), [B09](#b09), [I02](#i02), [I06](#i06), [K01](#k01), [K05](#k05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 15 | 15 | [J420:10](01_catalog_i.md#j420) → [J227](01_catalog_a.md#j227) | [J420:41](01_catalog_i.md#j420) → [J506](01_catalog_a.md#j506) `PermissionSnapshot` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 8 | 8 | [J420:20](01_catalog_i.md#j420) → [J543](01_catalog_a.md#j543) | [J420:175](01_catalog_i.md#j420) → [J543](01_catalog_a.md#j543) `TenantService` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 1 | 1 | [J420:27](01_catalog_i.md#j420) → [J632](01_catalog_b.md#j632) | [J420:1476](01_catalog_i.md#j420) → [J632](01_catalog_b.md#j632) `showAccountPhoneDialog` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 1 | 1 | [J421:20](01_catalog_i.md#j421) → [J404](01_catalog_b.md#j404) | [J421:740](01_catalog_i.md#j421) → [J404](01_catalog_b.md#j404) `ResidentDossierScreen` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 4 | 5 | [J420:34](01_catalog_i.md#j420) → [J570](01_catalog_h.md#j570) | [J420:791](01_catalog_i.md#j420) → [J717](01_catalog_h.md#j717) `firstHouseMenuPage` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 1 | 1 | [J470:7](01_catalog_i.md#j470) → [J215](01_catalog_i.md#j215) | [J470:205](01_catalog_i.md#j470) → [J215](01_catalog_i.md#j215) `IncidentComment` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 5 | 4 | [J421:18](01_catalog_i.md#j421) → [J672](01_catalog_i.md#j672) | [J421:78](01_catalog_i.md#j421) → [J672](01_catalog_i.md#j672) `ChatScrollController` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 1 | 1 | [J421:16](01_catalog_i.md#j421) → [J726](01_catalog_i.md#j726) | [J421:142](01_catalog_i.md#j421) → [J726](01_catalog_i.md#j726) `WhatsappReplySource` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 30 | 30 | [J420:14](01_catalog_i.md#j420) → [J547](01_catalog_i.md#j547) | [J420:106](01_catalog_i.md#j420) → [J236](01_catalog_i.md#j236) `WhatsappSessionStatus` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 7 | 7 | [J420:22](01_catalog_i.md#j420) → [J558](01_catalog_k.md#j558) | [J420:556](01_catalog_i.md#j420) → [J558](01_catalog_k.md#j558) `AppTheme.orange` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 20 | 20 | [J420:12](01_catalog_i.md#j420) → [J248](01_catalog_k.md#j248) | [J420:54](01_catalog_i.md#j420) → [J598](01_catalog_k.md#j598) `isNetworkError` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J547:3](01_catalog_i.md#j547) → [J006](01_catalog_k.md#j006) | [J547:11](01_catalog_i.md#j547) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 5 | 5 | [J469:9](01_catalog_i.md#j469) → [J493](01_catalog_k.md#j493) | [J469:87](01_catalog_i.md#j469) → [J493](01_catalog_k.md#j493) `offlineNoStoreExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 8 | 9 | [J420:19](01_catalog_i.md#j420) → [J522](01_catalog_k.md#j522) | [J420:102](01_catalog_i.md#j420) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 4 | 5 | [J420:23](01_catalog_i.md#j420) → [J597](01_catalog_k.md#j597) | [J420:1503](01_catalog_i.md#j420) → [J614](01_catalog_k.md#j614) `formatRuPhoneDisplay` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 3 | 3 | [J236:4](01_catalog_i.md#j236) → [J608](01_catalog_p.md#j608) | [J236:1154](01_catalog_i.md#j236) → [J608](01_catalog_p.md#j608) `pulseAiStatus` |
| [P02](01_catalog_p.md#p02) · Очередь проверки и пакетная обработка Pulse | 3 | 3 | [J420:11](01_catalog_i.md#j420) → [J229](01_catalog_p.md#j229) | [J420:177](01_catalog_i.md#j420) → [J229](01_catalog_p.md#j229) `PulseReviewSummary` |

<a id="i06"></a>
### I06 · Объявления

[Файлы](01_catalog_i.md#i06) · Импортируют или экспортируют эту область [A03](#a03), [B01](#b01), [B02](#b02), [B06](#b06), [B09](#b09), [H02](#h02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 2 | 2 | [J295:5](01_catalog_i.md#j295) → [J227](01_catalog_a.md#j227) | [J295:227](01_catalog_i.md#j295) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 4 | 4 | [J294:8](01_catalog_i.md#j294) → [J566](01_catalog_h.md#j566) | [J294:279](01_catalog_i.md#j294) → [J219](01_catalog_h.md#j219) `HouseBuildingKind` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 2 | 2 | [J294:13](01_catalog_i.md#j294) → [J420](01_catalog_i.md#j420) | [J294:838](01_catalog_i.md#j294) → [J420](01_catalog_i.md#j420) `WhatsappBroadcastScreen` |
| [I06](01_catalog_i.md#i06) · Объявления | 6 | 6 | [J294:4](01_catalog_i.md#j294) → [J198](01_catalog_i.md#j198) | [J294:20](01_catalog_i.md#j294) → [J198](01_catalog_i.md#j198) `StaffAnnouncementItem` |
| [K01](01_catalog_k.md#k01) · Запуск, оболочка и вкладки | 2 | 0 | [J294:13](01_catalog_i.md#j294) → [J419](01_catalog_k.md#j419) | — |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 5 | 5 | [J294:9](01_catalog_i.md#j294) → [J558](01_catalog_k.md#j558) | [J294:62](01_catalog_i.md#j294) → [J760](01_catalog_k.md#j760) `LiveConflictController` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 4 | 4 | [J294:6](01_catalog_i.md#j294) → [J437](01_catalog_k.md#j437) | [J294:103](01_catalog_i.md#j294) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 2 | 3 | [J294:7](01_catalog_i.md#j294) → [J519](01_catalog_k.md#j519) | [J294:204](01_catalog_i.md#j294) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |

<a id="k01"></a>
### K01 · Запуск, оболочка и вкладки

[Файлы](01_catalog_k.md#k01) · Импортируют или экспортируют эту область [A03](#a03), [B09](#b09), [D02](#d02), [H01](#h01), [H05](#h05), [I06](#i06).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 8 | 10 | [J161:20](01_catalog_k.md#j161) → [J344](01_catalog_a.md#j344) | [J161:102](01_catalog_k.md#j161) → [J536](01_catalog_a.md#j536) `SecureStorageService.readRaw` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 2 | [J161:68](01_catalog_k.md#j161) → [J543](01_catalog_a.md#j543) | [J161:87](01_catalog_k.md#j161) → [J543](01_catalog_a.md#j543) `TenantService.restore` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 1 | 1 | [J345:13](01_catalog_k.md#j345) → [J414](01_catalog_a.md#j414) | [J345:28](01_catalog_k.md#j345) → [J414](01_catalog_a.md#j414) `SettingsScreen` |
| [A05](01_catalog_a.md#a05) · Рабочая геолокация и расписание | 2 | 2 | [J161:46](01_catalog_k.md#j161) → [J551](01_catalog_a.md#j551) | [J161:250](01_catalog_k.md#j161) → [J551](01_catalog_a.md#j551) `WorkLocationService.status` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 2 | 2 | [J161:22](01_catalog_k.md#j161) → [J405](01_catalog_b.md#j405) | [J161:719](01_catalog_k.md#j161) → [J405](01_catalog_b.md#j405) `ResidentsManagementScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J161:31](01_catalog_k.md#j161) → [J360](01_catalog_b.md#j360) | [J161:661](01_catalog_k.md#j161) → [J360](01_catalog_b.md#j360) `PaymentDocumentsScreen` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 3 | 3 | [J161:26](01_catalog_k.md#j161) → [J369](01_catalog_b.md#j369) | [J161:626](01_catalog_k.md#j161) → [J505](01_catalog_b.md#j505) `paymentPushType` |
| [D03](01_catalog_d.md#d03) · Сравнение и сопоставление адресов | 1 | 1 | [J419:6](01_catalog_k.md#j419) → [J292](01_catalog_d.md#j292) | [J419:36](01_catalog_k.md#j419) → [J292](01_catalog_d.md#j292) `loadLibrary` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 1 | 1 | [J419:7](01_catalog_k.md#j419) → [J403](01_catalog_d.md#j403) | [J419:18](01_catalog_k.md#j419) → [J403](01_catalog_d.md#j403) `loadLibrary` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 2 | 2 | [J161:8](01_catalog_k.md#j161) → [J073](01_catalog_f.md#j073) | [J161:623](01_catalog_k.md#j161) → [J073](01_catalog_f.md#j073) `financeRoute` |
| [F02](01_catalog_f.md#f02) · Приём платежей, кассовые смены и год кассы | 1 | 1 | [J161:30](01_catalog_k.md#j161) → [J133](01_catalog_f.md#j133) | [J161:663](01_catalog_k.md#j161) → [J133](01_catalog_f.md#j133) `CashReceiptScreen` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 2 | 2 | [J161:11](01_catalog_k.md#j161) → [J018](01_catalog_f.md#j018) | [J161:599](01_catalog_k.md#j161) → [J046](01_catalog_f.md#j046) `advancePushType` |
| [F07](01_catalog_f.md#f07) · Финансовые задачи, обязательства и напоминания | 1 | 1 | [J161:10](01_catalog_k.md#j161) → [J151](01_catalog_f.md#j151) | [J161:596](01_catalog_k.md#j161) → [J151](01_catalog_f.md#j151) `financeReminderType` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 5 | 6 | [J161:18](01_catalog_k.md#j161) → [J349](01_catalog_h.md#j349) | [J161:91](01_catalog_k.md#j161) → [J245](01_catalog_h.md#j245) `CachedTileProviderManager` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 1 | [J161:51](01_catalog_k.md#j161) → [J482](01_catalog_h.md#j482) | [J161:271](01_catalog_k.md#j161) → [J482](01_catalog_h.md#j482) `LocationService.refreshMapLocations` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 3 | 3 | [J161:21](01_catalog_k.md#j161) → [J301](01_catalog_h.md#j301) | [J161:264](01_catalog_k.md#j161) → [J438](01_catalog_h.md#j438) `BoilerHouseService.getAllBoilerHouses` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 6 | 7 | [J161:25](01_catalog_k.md#j161) → [J337](01_catalog_i.md#j337) | [J161:278](01_catalog_k.md#j161) → [J468](01_catalog_i.md#j468) `IncidentService.getAllIncidents` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 4 | 4 | [J161:24](01_catalog_k.md#j161) → [J336](01_catalog_i.md#j336) | [J161:285](01_catalog_k.md#j161) → [J441](01_catalog_i.md#j441) `UnreadCountsNotifier.fetchAll` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 1 | 1 | [J419:8](01_catalog_k.md#j419) → [J420](01_catalog_i.md#j420) | [J419:61](01_catalog_k.md#j419) → [J420](01_catalog_i.md#j420) `loadLibrary` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 7 | 7 | [J161:7](01_catalog_k.md#j161) → [J558](01_catalog_k.md#j558) | [J161:881](01_catalog_k.md#j161) → [J581](01_catalog_k.md#j581) `scaffoldMessengerKey` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 6 | 6 | [J161:17](01_catalog_k.md#j161) → [J567](01_catalog_k.md#j567) | [J161:101](01_catalog_k.md#j161) → [J537](01_catalog_k.md#j537) `ServerManagerNotifier` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J161:57](01_catalog_k.md#j161) → [J006](01_catalog_k.md#j006) | [J161:158](01_catalog_k.md#j161) → [J006](01_catalog_k.md#j006) `OfflineIdentity` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 10 | 10 | [J161:37](01_catalog_k.md#j161) → [J541](01_catalog_k.md#j541) | [J161:170](01_catalog_k.md#j161) → [J541](01_catalog_k.md#j541) `SyncWorker` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 2 | [J161:41](01_catalog_k.md#j161) → [J521](01_catalog_k.md#j521) | [J161:254](01_catalog_k.md#j161) → [J521](01_catalog_k.md#j521) `realtimeServiceProvider` |
| [K07](01_catalog_k.md#k07) · Уведомления и платформенные push-сервисы | 3 | 3 | [J161:44](01_catalog_k.md#j161) → [J548](01_catalog_k.md#j548) | [J161:155](01_catalog_k.md#j161) → [J548](01_catalog_k.md#j548) `WindowsNotificationService` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 2 | 2 | [J161:13](01_catalog_k.md#j161) → [J586](01_catalog_k.md#j586) | [J161:89](01_catalog_k.md#j161) → [J586](01_catalog_k.md#j586) `configureImageCache` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 2 | 2 | [J161:14](01_catalog_k.md#j161) → [J602](01_catalog_k.md#j602) | [J161:81](01_catalog_k.md#j161) → [J602](01_catalog_k.md#j602) `AppPlatform.initGlobalHttpOverrides` |
| [K10](01_catalog_k.md#k10) · Обновления и установщики | 2 | 2 | [J161:16](01_catalog_k.md#j161) → [J241](01_catalog_k.md#j241) | [J161:372](01_catalog_k.md#j161) → [J241](01_catalog_k.md#j241) `appUpdateVersionProvider` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 1 | 1 | [J161:19](01_catalog_k.md#j161) → [J781](01_catalog_p.md#j781) | [J161:1109](01_catalog_k.md#j161) → [J781](01_catalog_p.md#j781) `OperatorShortcuts` |

<a id="k02"></a>
### K02 · Тема и общие UI-компоненты

[Файлы](01_catalog_k.md#k02) · Импортируют или экспортируют эту область [A01](#a01), [A02](#a02), [A03](#a03), [A04](#a04), [A05](#a05), [A06](#a06), [B01](#b01), [B02](#b02), [B03](#b03), [B04](#b04), [B05](#b05), [B06](#b06), [B07](#b07), [B09](#b09), [B10](#b10), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F00](#f00), [F02](#f02), [F03](#f03), [F04](#f04), [F06](#f06), [F07](#f07), [F08](#f08), [F09](#f09), [F10](#f10), [H01](#h01), [H02](#h02), [H03](#h03), [H04](#h04), [H05](#h05), [H06](#h06), [H07](#h07), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [I06](#i06), [K01](#k01), [K03](#k03), [K05](#k05), [K06](#k06), [K08](#k08), [P01](#p01), [P02](#p02), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J269:4](01_catalog_k.md#j269) → [J536](01_catalog_a.md#j536) | [J269:28](01_catalog_k.md#j269) → [J536](01_catalog_a.md#j536) `SecureStorageService.readRaw` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 1 | 1 | [J756:2](01_catalog_k.md#j756) → [J553](01_catalog_a.md#j553) | [J756:8](01_catalog_k.md#j756) → [J553](01_catalog_a.md#j553) `JournalField` |
| [D01](01_catalog_d.md#d01) · ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 1 | 1 | [J814:27](01_catalog_k.md#j814) → [J579](01_catalog_d.md#j579) | [J814:757](01_catalog_k.md#j814) → [J579](01_catalog_d.md#j579) `parseGisDate` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 1 | 1 | [J687:6](01_catalog_k.md#j687) → [J215](01_catalog_i.md#j215) | [J687:10](01_catalog_k.md#j687) → [J215](01_catalog_i.md#j215) `PhotoInfo` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 11 | 13 | [J646:2](01_catalog_k.md#j646) → [J558](01_catalog_k.md#j558) | [J269:19](01_catalog_k.md#j269) → [J270](01_catalog_k.md#j270) `_$ThemeController` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 1 | 1 | [J760:5](01_catalog_k.md#j760) → [J437](01_catalog_k.md#j437) | [J760:128](01_catalog_k.md#j760) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 2 | 2 | [J812:3](01_catalog_k.md#j812) → [J276](01_catalog_k.md#j276) | [J812:107](01_catalog_k.md#j812) → [J276](01_catalog_k.md#j276) `OutboxSummary` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 1 | [J760:6](01_catalog_k.md#j760) → [J519](01_catalog_k.md#j519) | [J760:53](01_catalog_k.md#j760) → [J519](01_catalog_k.md#j519) `RealtimeDomainEvent` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 2 | 2 | [J687:1](01_catalog_k.md#j687) → [J780](01_catalog_k.md#j780) | [J687:117](01_catalog_k.md#j687) → [J787](01_catalog_k.md#j787) `PendingPhotoImage` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J558:2](01_catalog_k.md#j558) → [J602](01_catalog_k.md#j602) | [J558:10](01_catalog_k.md#j558) → [J602](01_catalog_k.md#j602) `AppPlatform` |

<a id="k03"></a>
### K03 · HTTP, доступность сети и адрес сервера

[Файлы](01_catalog_k.md#k03) · Импортируют или экспортируют эту область [A01](#a01), [A02](#a02), [A03](#a03), [A04](#a04), [A05](#a05), [A06](#a06), [B01](#b01), [B02](#b02), [B03](#b03), [B04](#b04), [B05](#b05), [B06](#b06), [B07](#b07), [B08](#b08), [B09](#b09), [B10](#b10), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F00](#f00), [F02](#f02), [F05](#f05), [F06](#f06), [F07](#f07), [H01](#h01), [H02](#h02), [H03](#h03), [H04](#h04), [H05](#h05), [H06](#h06), [H07](#h07), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [I06](#i06), [K01](#k01), [K02](#k02), [K04](#k04), [K05](#k05), [K06](#k06), [K07](#k07), [K08](#k08), [K09](#k09), [P01](#p01), [P02](#p02), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 4 | 4 | [J437:6](01_catalog_k.md#j437) → [J536](01_catalog_a.md#j536) | [J437:46](01_catalog_k.md#j437) → [J536](01_catalog_a.md#j536) `secureStorageServiceProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 2 | 2 | [J437:17](01_catalog_k.md#j437) → [J543](01_catalog_a.md#j543) | [J437:65](01_catalog_k.md#j437) → [J543](01_catalog_a.md#j543) `TenantService` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 1 | 1 | [J408:6](01_catalog_k.md#j408) → [J667](01_catalog_b.md#j667) | [J408:167](01_catalog_k.md#j408) → [J667](01_catalog_b.md#j667) `CashierFinancialGuard` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 1 | [J539:5](01_catalog_k.md#j539) → [J219](01_catalog_h.md#j219) | [J539:122](01_catalog_k.md#j539) → [J219](01_catalog_h.md#j219) `HouseBuildingKind` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 4 | 4 | [J290:4](01_catalog_k.md#j290) → [J558](01_catalog_k.md#j558) | [J290:105](01_catalog_k.md#j290) → [J558](01_catalog_k.md#j558) `AppTheme.accent` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 25 | 24 | [J248:3](01_catalog_k.md#j248) → [J538](01_catalog_k.md#j538) | [J248:32](01_catalog_k.md#j248) → [J538](01_catalog_k.md#j538) `ServerReachability` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 2 | 2 | [J437:19](01_catalog_k.md#j437) → [J006](01_catalog_k.md#j006) | [J437:63](01_catalog_k.md#j437) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 16 | 16 | [J437:12](01_catalog_k.md#j437) → [J493](01_catalog_k.md#j493) | [J437:54](01_catalog_k.md#j437) → [J493](01_catalog_k.md#j493) `OfflineCacheInterceptor` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 3 | 3 | [J437:7](01_catalog_k.md#j437) → [J519](01_catalog_k.md#j519) | [J437:47](01_catalog_k.md#j437) → [J519](01_catalog_k.md#j519) `realtimeEventBusProvider` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 5 | 5 | [J437:8](01_catalog_k.md#j437) → [J445](01_catalog_k.md#j445) | [J437:48](01_catalog_k.md#j437) → [J445](01_catalog_k.md#j445) `deviceIdServiceProvider` |

<a id="k04"></a>
### K04 · Локальная БД и идентичность

[Файлы](01_catalog_k.md#k04) · Импортируют или экспортируют эту область [A01](#a01), [A02](#a02), [A04](#a04), [A05](#a05), [A06](#a06), [B05](#b05), [B06](#b06), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F00](#f00), [F04](#f04), [F05](#f05), [F06](#f06), [H01](#h01), [H02](#h02), [H04](#h04), [H05](#h05), [H06](#h06), [H07](#h07), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [K01](#k01), [K03](#k03), [K05](#k05), [K07](#k07), [K08](#k08), [P01](#p01), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 2 | 2 | [J004:3](01_catalog_k.md#j004) → [J543](01_catalog_a.md#j543) | [J004:997](01_catalog_k.md#j004) → [J543](01_catalog_a.md#j543) `TenantService` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 1 | 1 | [J006:10](01_catalog_k.md#j006) → [J567](01_catalog_k.md#j567) | [J006:60](01_catalog_k.md#j006) → [J567](01_catalog_k.md#j567) `AppConstants` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 5 | 7 | [J001:2](01_catalog_k.md#j001) → [J002](01_catalog_k.md#j002) | [J001:5](01_catalog_k.md#j001) → [J002](01_catalog_k.md#j002) `openAppDatabaseConnection` |

<a id="k05"></a>
### K05 · Синхронизация, очередь, кэш и офлайн

[Файлы](01_catalog_k.md#k05) · Импортируют или экспортируют эту область [A01](#a01), [A02](#a02), [A03](#a03), [A04](#a04), [A05](#a05), [A06](#a06), [B01](#b01), [B02](#b02), [B03](#b03), [B04](#b04), [B05](#b05), [B06](#b06), [B07](#b07), [B08](#b08), [B09](#b09), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F00](#f00), [F02](#f02), [F07](#f07), [H01](#h01), [H02](#h02), [H04](#h04), [H05](#h05), [H06](#h06), [H07](#h07), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [K01](#k01), [K02](#k02), [K03](#k03), [K06](#k06), [K07](#k07), [K08](#k08), [P01](#p01), [P02](#p02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 18 | 19 | [J265:2](01_catalog_k.md#j265) → [J199](01_catalog_a.md#j199) | [J265:9](01_catalog_k.md#j265) → [J545](01_catalog_a.md#j545) `currentUserProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 5 | 7 | [J276:11](01_catalog_k.md#j276) → [J543](01_catalog_a.md#j543) | [J276:82](01_catalog_k.md#j276) → [J543](01_catalog_a.md#j543) `currentOrganizationProvider` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 1 | 1 | [J500:4](01_catalog_k.md#j500) → [J191](01_catalog_a.md#j191) | [J500:116](01_catalog_k.md#j500) → [J191](01_catalog_a.md#j191) `ActionLogEntry.automaticAuthor` |
| [B03](01_catalog_b.md#b03) · Начисления, тарифы, перерасчёты и закрытие месяца | 3 | 3 | [J494:15](01_catalog_k.md#j494) → [J490](01_catalog_b.md#j490) | [J494:414](01_catalog_k.md#j494) → [J490](01_catalog_b.md#j490) `OfflineBilling` |
| [B06](01_catalog_b.md#b06) · Карточка кассира и операции по ЛС | 1 | 1 | [J500:6](01_catalog_k.md#j500) → [J205](01_catalog_b.md#j205) | [J500:1305](01_catalog_k.md#j500) → [J205](01_catalog_b.md#j205) `CashierDocumentDetails` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 1 | 1 | [J500:7](01_catalog_k.md#j500) → [J582](01_catalog_b.md#j582) | [J500:1370](01_catalog_k.md#j500) → [J582](01_catalog_b.md#j582) `GostQrBuilder` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 2 | 2 | [J493:6](01_catalog_k.md#j493) → [J481](01_catalog_d.md#j481) | [J493:292](01_catalog_k.md#j493) → [J479](01_catalog_d.md#j479) `localReportExport` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 1 | 1 | [J500:5](01_catalog_k.md#j500) → [J207](01_catalog_f.md#j207) | [J500:185](01_catalog_k.md#j500) → [J207](01_catalog_f.md#j207) `cashActions` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 1 | 1 | [J416:11](01_catalog_k.md#j416) → [J501](01_catalog_h.md#j501) | [J416:624](01_catalog_k.md#j416) → [J501](01_catalog_h.md#j501) `offlineTileWarmerProvider` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 13 | 15 | [J278:12](01_catalog_k.md#j278) → [J219](01_catalog_h.md#j219) | [J278:2081](01_catalog_k.md#j278) → [J219](01_catalog_h.md#j219) `SavedLocationResponse` |
| [H04](01_catalog_h.md#h04) · Справочник управляющих компаний | 2 | 2 | [J541:14](01_catalog_k.md#j541) → [J221](01_catalog_h.md#j221) | [J541:39](01_catalog_k.md#j541) → [J483](01_catalog_h.md#j483) `managementCompanyServiceProvider` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 7 | 8 | [J278:11](01_catalog_k.md#j278) → [J203](01_catalog_h.md#j203) | [J278:1943](01_catalog_k.md#j278) → [J203](01_catalog_h.md#j203) `BoilerHouseResponse` |
| [H07](01_catalog_h.md#h07) · Тепловые сети и редактор схем | 7 | 7 | [J278:14](01_catalog_k.md#j278) → [J211](01_catalog_h.md#j211) | [J278:1661](01_catalog_k.md#j278) → [J583](01_catalog_h.md#j583) `kBoilerBuildingPolygonKey` |
| [H08](01_catalog_h.md#h08) · Оборудование, компоненты и дефекты | 5 | 5 | [J278:15](01_catalog_k.md#j278) → [J206](01_catalog_h.md#j206) | [J278:639](01_catalog_k.md#j278) → [J206](01_catalog_h.md#j206) `BoilerEquipmentUnitModel.fromJson` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 9 | 9 | [J278:10](01_catalog_k.md#j278) → [J215](01_catalog_i.md#j215) | [J278:234](01_catalog_k.md#j278) → [J215](01_catalog_i.md#j215) `IncidentResponse` |
| [I02](01_catalog_i.md#i02) · Чат по инциденту и прочтение сообщений | 3 | 3 | [J444:16](01_catalog_k.md#j444) → [J442](01_catalog_i.md#j442) | [J444:1266](01_catalog_k.md#j444) → [J442](01_catalog_i.md#j442) `CommentService.getComments` |
| [I05](01_catalog_i.md#i05) · WhatsApp, рассылки, доставки и черновики | 1 | 1 | [J493:7](01_catalog_k.md#j493) → [J502](01_catalog_i.md#j502) | [J493:467](01_catalog_k.md#j493) → [J502](01_catalog_i.md#j502) `OfflineWhatsapp.supports` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 9 | 9 | [J416:15](01_catalog_k.md#j416) → [J558](01_catalog_k.md#j558) | [J416:221](01_catalog_k.md#j416) → [J558](01_catalog_k.md#j558) `AppTheme.orange` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 31 | 31 | [J265:5](01_catalog_k.md#j265) → [J248](01_catalog_k.md#j248) | [J265:41](01_catalog_k.md#j265) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 11 | 18 | [J273:3](01_catalog_k.md#j273) → [J004](01_catalog_k.md#j004) | [J273:12](01_catalog_k.md#j273) → [J004](01_catalog_k.md#j004) `AppDatabase` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 64 | 69 | [J267:2](01_catalog_k.md#j267) → [J278](01_catalog_k.md#j278) | [J267:43](01_catalog_k.md#j267) → [J278](01_catalog_k.md#j278) `syncRepositoryProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 6 | 7 | [J444:20](01_catalog_k.md#j444) → [J520](01_catalog_k.md#j520) | [J444:43](01_catalog_k.md#j444) → [J521](01_catalog_k.md#j521) `realtimeServiceProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 8 | 13 | [J276:8](01_catalog_k.md#j276) → [J492](01_catalog_k.md#j492) | [J276:146](01_catalog_k.md#j276) → [J492](01_catalog_k.md#j492) `OfflineBlobStore` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 13 | 13 | [J278:20](01_catalog_k.md#j278) → [J557](01_catalog_k.md#j557) | [J278:2006](01_catalog_k.md#j278) → [J557](01_catalog_k.md#j557) `logDebug` |

<a id="k06"></a>
### K06 · События в реальном времени

[Файлы](01_catalog_k.md#k06) · Импортируют или экспортируют эту область [A01](#a01), [A02](#a02), [A03](#a03), [A04](#a04), [A05](#a05), [A06](#a06), [B01](#b01), [B02](#b02), [B03](#b03), [B04](#b04), [B05](#b05), [B06](#b06), [B07](#b07), [B08](#b08), [B09](#b09), [B10](#b10), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F00](#f00), [H02](#h02), [H03](#h03), [H04](#h04), [H05](#h05), [H06](#h06), [H07](#h07), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I04](#i04), [I05](#i05), [I06](#i06), [K01](#k01), [K02](#k02), [K03](#k03), [K05](#k05), [K07](#k07), [P02](#p02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 4 | 5 | [J521:12](01_catalog_k.md#j521) → [J536](01_catalog_a.md#j536) | [J521:24](01_catalog_k.md#j521) → [J536](01_catalog_a.md#j536) `secureStorageServiceProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 2 | 2 | [J521:14](01_catalog_k.md#j521) → [J543](01_catalog_a.md#j543) | [J521:683](01_catalog_k.md#j521) → [J543](01_catalog_a.md#j543) `TenantService` |
| [A05](01_catalog_a.md#a05) · Рабочая геолокация и расписание | 1 | 1 | [J521:19](01_catalog_k.md#j521) → [J550](01_catalog_a.md#j550) | [J521:605](01_catalog_k.md#j521) → [J550](01_catalog_a.md#j550) `handleWorkLocationRequest` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 2 | 2 | [J821:18](01_catalog_k.md#j821) → [J558](01_catalog_k.md#j558) | [J821:354](01_catalog_k.md#j821) → [J558](01_catalog_k.md#j558) `AppTheme.glassBorder` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 8 | 8 | [J521:7](01_catalog_k.md#j521) → [J567](01_catalog_k.md#j567) | [J521:26](01_catalog_k.md#j521) → [J437](01_catalog_k.md#j437) `tokenRefreshCoordinatorProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J521:10](01_catalog_k.md#j521) → [J435](01_catalog_k.md#j435) | [J521:27](01_catalog_k.md#j521) → [J435](01_catalog_k.md#j435) `backgroundProcessGateProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 11 | 9 | [J521:9](01_catalog_k.md#j521) → [J629](01_catalog_k.md#j629) | [J521:31](01_catalog_k.md#j521) → [J522](01_catalog_k.md#j522) `realtimeTransportProvider` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 4 | 4 | [J521:8](01_catalog_k.md#j521) → [J602](01_catalog_k.md#j602) | [J521:25](01_catalog_k.md#j521) → [J445](01_catalog_k.md#j445) `deviceIdServiceProvider` |

<a id="k07"></a>
### K07 · Уведомления и платформенные push-сервисы

[Файлы](01_catalog_k.md#k07) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [I01](#i01), [K01](#k01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J548:16](01_catalog_k.md#j548) → [J506](01_catalog_a.md#j506) | [J548:87](01_catalog_k.md#j548) → [J506](01_catalog_a.md#j506) `PermissionSnapshot` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 1 | 1 | [J549:8](01_catalog_k.md#j549) → [J543](01_catalog_a.md#j543) | [J549:40](01_catalog_k.md#j549) → [J543](01_catalog_a.md#j543) `TenantService.belongsToCurrentOrg` |
| [A05](01_catalog_a.md#a05) · Рабочая геолокация и расписание | 1 | 1 | [J485:18](01_catalog_k.md#j485) → [J550](01_catalog_a.md#j550) | [J485:193](01_catalog_k.md#j485) → [J550](01_catalog_a.md#j550) `handleWorkLocationRequest` |
| [B08](01_catalog_b.md#b08) · QR-платежи, счета и подключение Сбера | 2 | 2 | [J485:17](01_catalog_k.md#j485) → [J505](01_catalog_b.md#j505) | [J485:138](01_catalog_k.md#j485) → [J505](01_catalog_b.md#j505) `paymentPushType` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 2 | 2 | [J485:12](01_catalog_k.md#j485) → [J046](01_catalog_f.md#j046) | [J485:130](01_catalog_k.md#j485) → [J046](01_catalog_f.md#j046) `advancePushType` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 1 | 1 | [J548:13](01_catalog_k.md#j548) → [J465](01_catalog_i.md#j465) | [J548:181](01_catalog_k.md#j548) → [J465](01_catalog_i.md#j465) `pushTarget` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 3 | 3 | [J341:4](01_catalog_k.md#j341) → [J248](01_catalog_k.md#j248) | [J341:68](01_catalog_k.md#j341) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J485:11](01_catalog_k.md#j485) → [J006](01_catalog_k.md#j006) | [J485:23](01_catalog_k.md#j485) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J548:12](01_catalog_k.md#j548) → [J435](01_catalog_k.md#j435) | [J548:34](01_catalog_k.md#j548) → [J435](01_catalog_k.md#j435) `backgroundProcessGateProvider` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 3 | 3 | [J485:19](01_catalog_k.md#j485) → [J522](01_catalog_k.md#j522) | [J485:378](01_catalog_k.md#j485) → [J522](01_catalog_k.md#j522) `httpOnlyExtraKey` |
| [K07](01_catalog_k.md#k07) · Уведомления и платформенные push-сервисы | 5 | 6 | [J341:5](01_catalog_k.md#j341) → [J485](01_catalog_k.md#j485) | [J341:17](01_catalog_k.md#j341) → [J485](01_catalog_k.md#j485) `MobilePushService` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 7 | 7 | [J485:13](01_catalog_k.md#j485) → [J557](01_catalog_k.md#j557) | [J485:34](01_catalog_k.md#j485) → [J602](01_catalog_k.md#j602) `AppPlatform.isAndroid` |

<a id="k08"></a>
### K08 · Файлы, медиа, печать и экспорт

[Файлы](01_catalog_k.md#k08) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [A04](#a04), [A06](#a06), [B01](#b01), [B02](#b02), [B03](#b03), [B05](#b05), [B06](#b06), [B07](#b07), [B09](#b09), [D01](#d01), [D02](#d02), [D03](#d03), [D04](#d04), [F02](#f02), [F05](#f05), [F06](#f06), [F08](#f08), [F09](#f09), [F10](#f10), [F11](#f11), [H02](#h02), [H05](#h05), [H06](#h06), [H07](#h07), [I01](#i01), [I02](#i02), [I04](#i04), [K01](#k01), [K02](#k02), [K05](#k05), [P01](#p01), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J496:4](01_catalog_k.md#j496) → [J227](01_catalog_a.md#j227) | [J496:78](01_catalog_k.md#j496) → [J227](01_catalog_a.md#j227) `PermissionKey.residentDossierRead` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 5 | 5 | [J595:4](01_catalog_k.md#j595) → [J558](01_catalog_k.md#j558) | [J595:29](01_catalog_k.md#j595) → [J558](01_catalog_k.md#j558) `AppTheme.orange` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 3 | 3 | [J595:5](01_catalog_k.md#j595) → [J572](01_catalog_k.md#j572) | [J595:44](01_catalog_k.md#j595) → [J572](01_catalog_k.md#j572) `ErrorMessageMapper` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 3 | 3 | [J492:4](01_catalog_k.md#j492) → [J004](01_catalog_k.md#j004) | [J492:7](01_catalog_k.md#j492) → [J004](01_catalog_k.md#j004) `databaseProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 4 | 4 | [J496:5](01_catalog_k.md#j496) → [J276](01_catalog_k.md#j276) | [J496:40](01_catalog_k.md#j496) → [J495](01_catalog_k.md#j495) `OfflineCollections.legalCase` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 26 | 25 | [J447:10](01_catalog_k.md#j447) → [J615](01_catalog_k.md#j615) | [J447:32](01_catalog_k.md#j447) → [J615](01_catalog_k.md#j615) `safeFileName` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 4 | 4 | [J447:9](01_catalog_k.md#j447) → [J602](01_catalog_k.md#j602) | [J447:18](01_catalog_k.md#j447) → [J602](01_catalog_k.md#j602) `AppPlatform.isDesktop` |

<a id="k09"></a>
### K09 · Платформа, диагностика и форматирование

[Файлы](01_catalog_k.md#k09) · Импортируют или экспортируют эту область [A01](#a01), [A02](#a02), [A03](#a03), [A04](#a04), [A05](#a05), [B01](#b01), [B02](#b02), [B03](#b03), [B04](#b04), [B06](#b06), [B07](#b07), [B08](#b08), [B09](#b09), [B10](#b10), [D01](#d01), [D04](#d04), [F02](#f02), [F06](#f06), [H01](#h01), [H02](#h02), [H06](#h06), [H07](#h07), [H08](#h08), [I01](#i01), [I02](#i02), [I03](#i03), [I05](#i05), [K01](#k01), [K02](#k02), [K03](#k03), [K05](#k05), [K06](#k06), [K07](#k07), [K08](#k08), [K10](#k10), [P02](#p02).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 1 | 1 | [J445:7](01_catalog_k.md#j445) → [J536](01_catalog_a.md#j536) | [J445:10](01_catalog_k.md#j445) → [J536](01_catalog_a.md#j536) `secureStorageServiceProvider` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 1 | 1 | [J603:7](01_catalog_k.md#j603) → [J616](01_catalog_k.md#j616) | [J603:234](01_catalog_k.md#j603) → [J616](01_catalog_k.md#j616) `SecureHttpOverrides` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 3 | 2 | [J445:6](01_catalog_k.md#j445) → [J602](01_catalog_k.md#j602) | [J445:113](01_catalog_k.md#j445) → [J602](01_catalog_k.md#j602) `AppPlatform.isAndroid` |

<a id="k10"></a>
### K10 · Обновления и установщики

[Файлы](01_catalog_k.md#k10) · Импортируют или экспортируют эту область [A01](#a01), [A03](#a03), [H01](#h01), [K01](#k01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 3 | 3 | [J241:8](01_catalog_k.md#j241) → [J556](01_catalog_a.md#j556) | [J241:45](01_catalog_k.md#j241) → [J556](01_catalog_a.md#j556) `AppLegalConfig` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 3 | 3 | [J241:9](01_catalog_k.md#j241) → [J602](01_catalog_k.md#j602) | [J241:46](01_catalog_k.md#j241) → [J602](01_catalog_k.md#j602) `AppPlatform.isWeb` |
| [K10](01_catalog_k.md#k10) · Обновления и установщики | 18 | 15 | [J241:3](01_catalog_k.md#j241) → [J471](01_catalog_k.md#j471) | [J241:16](01_catalog_k.md#j241) → [J488](01_catalog_k.md#j488) `canInstall` |

<a id="p01"></a>
### P01 · Поиск, команды и голосовой помощник Pulse

[Файлы](01_catalog_p.md#p01) · Импортируют или экспортируют эту область [B05](#b05), [B06](#b06), [D04](#d04), [H01](#h01), [H02](#h02), [I02](#i02), [I03](#i03), [I05](#i05), [K01](#k01), [P03](#p03).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 10 | 14 | [J230:2](01_catalog_p.md#j230) → [J227](01_catalog_a.md#j227) | [J230:22](01_catalog_p.md#j230) → [J227](01_catalog_a.md#j227) `PermissionKey.pulseSearchManage` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 6 | 8 | [J316:17](01_catalog_p.md#j316) → [J543](01_catalog_a.md#j543) | [J316:63](01_catalog_p.md#j316) → [J543](01_catalog_a.md#j543) `TenantService` |
| [A03](01_catalog_a.md#a03) · Настройки, справка и юридические сведения | 3 | 3 | [J316:23](01_catalog_p.md#j316) → [J284](01_catalog_a.md#j284) | [J316:83](01_catalog_p.md#j316) → [J414](01_catalog_a.md#j414) `SettingsScreen` |
| [A04](01_catalog_a.md#a04) · Действия сотрудников, активность и присутствие | 1 | 1 | [J316:24](01_catalog_p.md#j316) → [J288](01_catalog_a.md#j288) | [J316:195](01_catalog_p.md#j316) → [J288](01_catalog_a.md#j288) `ActionLogListScreen` |
| [B01](01_catalog_b.md#b01) · Лицевые счета и массовые изменения | 2 | 2 | [J316:21](01_catalog_p.md#j316) → [J280](01_catalog_b.md#j280) | [J316:335](01_catalog_p.md#j316) → [J280](01_catalog_b.md#j280) `AccountDetailsScreen` |
| [B02](01_catalog_b.md#b02) · Досье, жильцы и регистрация | 1 | 1 | [J316:22](01_catalog_p.md#j316) → [J281](01_catalog_b.md#j281) | [J316:345](01_catalog_p.md#j316) → [J281](01_catalog_b.md#j281) `AccountDossier360Screen` |
| [B05](01_catalog_b.md#b05) · Приборы учёта и показания | 2 | 2 | [J316:28](01_catalog_p.md#j316) → [J351](01_catalog_b.md#j351) | [J316:415](01_catalog_p.md#j316) → [J351](01_catalog_b.md#j351) `MeterDetailScreen` |
| [B07](01_catalog_b.md#b07) · Платёжные документы, квитанции и сверка | 1 | 1 | [J316:29](01_catalog_p.md#j316) → [J360](01_catalog_b.md#j360) | [J316:328](01_catalog_p.md#j316) → [J360](01_catalog_b.md#j360) `PaymentDocumentsScreen` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 2 | 2 | [J316:9](01_catalog_p.md#j316) → [J018](01_catalog_f.md#j018) | [J316:86](01_catalog_p.md#j316) → [J020](01_catalog_f.md#j020) `advanceMenu` |
| [H01](01_catalog_h.md#h01) · Карта, метки и тайлы | 1 | 2 | [J316:14](01_catalog_p.md#j316) → [J259](01_catalog_h.md#j259) | [J316:268](01_catalog_p.md#j316) → [J259](01_catalog_h.md#j259) `MapDataState` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 5 | 6 | [J316:12](01_catalog_p.md#j316) → [J219](01_catalog_h.md#j219) | [J316:59](01_catalog_p.md#j316) → [J219](01_catalog_h.md#j219) `SavedLocationResponse` |
| [H05](01_catalog_h.md#h05) · Реестр УК, мониторинг и размещение ГИС | 1 | 1 | [J805:1](01_catalog_p.md#j805) → [J168](01_catalog_h.md#j168) | [J803:565](01_catalog_p.md#j803) → [J168](01_catalog_h.md#j168) `HouseManagement` |
| [H06](01_catalog_h.md#h06) · Котельные, телеметрия и цифровой двойник | 2 | 2 | [J316:11](01_catalog_p.md#j316) → [J203](01_catalog_h.md#j203) | [J316:60](01_catalog_p.md#j316) → [J203](01_catalog_h.md#j203) `BoilerHouseResponse` |
| [I01](01_catalog_i.md#i01) · Инциденты, обращения и их карточки | 4 | 5 | [J316:19](01_catalog_p.md#j316) → [J589](01_catalog_i.md#j589) | [J316:204](01_catalog_p.md#j316) → [J339](01_catalog_i.md#j339) `IncidentListScreen` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 4 | 4 | [J793:10](01_catalog_p.md#j793) → [J460](01_catalog_i.md#j460) | [J793:146](01_catalog_p.md#j793) → [J460](01_catalog_i.md#j460) `IncidentAiReplyService` |
| [I04](01_catalog_i.md#i04) · Печать и отчёты по инцидентам | 1 | 1 | [J316:27](01_catalog_p.md#j316) → [J340](01_catalog_i.md#j340) | [J316:223](01_catalog_p.md#j316) → [J340](01_catalog_i.md#j340) `IncidentReportsScreen` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 3 | 3 | [J793:15](01_catalog_p.md#j793) → [J753](01_catalog_k.md#j753) | [J793:674](01_catalog_p.md#j793) → [J753](01_catalog_k.md#j753) `IosSectionHeader` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 5 | 5 | [J316:15](01_catalog_p.md#j316) → [J437](01_catalog_k.md#j437) | [J316:477](01_catalog_p.md#j316) → [J437](01_catalog_k.md#j437) `dioProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 1 | 1 | [J316:8](01_catalog_p.md#j316) → [J006](01_catalog_k.md#j006) | [J316:64](01_catalog_p.md#j316) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 3 | 3 | [J316:20](01_catalog_p.md#j316) → [J779](01_catalog_k.md#j779) | [J316:221](01_catalog_p.md#j316) → [J779](01_catalog_k.md#j779) `OfflineGuard` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 2 | 2 | [J806:10](01_catalog_p.md#j806) → [J447](01_catalog_k.md#j447) | [J806:26](01_catalog_p.md#j806) → [J447](01_catalog_k.md#j447) `FileExportHelper` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 35 | 50 | [J230:3](01_catalog_p.md#j230) → [J228](01_catalog_p.md#j228) | [J230:154](01_catalog_p.md#j230) → [J231](01_catalog_p.md#j231) `PulseSuggestion.parse` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 11 | 13 | [J230:1](01_catalog_p.md#j230) → [J196](01_catalog_p.md#j196) | [J230:157](01_catalog_p.md#j230) → [J196](01_catalog_p.md#j196) `AiReportPreview.fromSearch` |

<a id="p02"></a>
### P02 · Очередь проверки и пакетная обработка Pulse

[Файлы](01_catalog_p.md#p02) · Импортируют или экспортируют эту область [I05](#i05).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 2 | 2 | [J364:8](01_catalog_p.md#j364) → [J227](01_catalog_a.md#j227) | [J364:73](01_catalog_p.md#j364) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 3 | 3 | [J364:14](01_catalog_p.md#j364) → [J543](01_catalog_a.md#j543) | [J364:44](01_catalog_p.md#j364) → [J543](01_catalog_a.md#j543) `TenantService.sessionGeneration` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 2 | 2 | [J364:15](01_catalog_p.md#j364) → [J558](01_catalog_k.md#j558) | [J364:511](01_catalog_p.md#j364) → [J753](01_catalog_k.md#j753) `IosCircleIconButton` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 3 | 3 | [J364:10](01_catalog_p.md#j364) → [J248](01_catalog_k.md#j248) | [J364:70](01_catalog_p.md#j364) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K05](01_catalog_k.md#k05) · Синхронизация, очередь, кэш и офлайн | 1 | 1 | [J513:6](01_catalog_p.md#j513) → [J493](01_catalog_k.md#j493) | [J513:107](01_catalog_p.md#j513) → [J493](01_catalog_k.md#j493) `offlineNoStoreExtraKey` |
| [K06](01_catalog_k.md#k06) · События в реальном времени | 1 | 2 | [J364:16](01_catalog_p.md#j364) → [J610](01_catalog_k.md#j610) | [J364:39](01_catalog_p.md#j364) → [J610](01_catalog_k.md#j610) `RealtimeScreenMixin` |
| [K09](01_catalog_k.md#k09) · Платформа, диагностика и форматирование | 1 | 1 | [J800:6](01_catalog_p.md#j800) → [J597](01_catalog_k.md#j597) | [J800:176](01_catalog_p.md#j800) → [J597](01_catalog_k.md#j597) `pluralRu` |
| [P02](01_catalog_p.md#p02) · Очередь проверки и пакетная обработка Pulse | 9 | 9 | [J364:9](01_catalog_p.md#j364) → [J229](01_catalog_p.md#j229) | [J364:49](01_catalog_p.md#j364) → [J229](01_catalog_p.md#j229) `PulseReviewTask` |

<a id="p03"></a>
### P03 · ИИ-аналитика и отчёты

[Файлы](01_catalog_p.md#p03) · Импортируют или экспортируют эту область [A03](#a03), [D03](#d03), [D04](#d04), [F00](#f00), [I03](#i03), [I04](#i04), [P01](#p01).

| Цель | I | R | Директива | Разрешённая ссылка |
| --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) · Сессия, пользователи, профиль и права | 6 | 6 | [J240:7](01_catalog_p.md#j240) → [J506](01_catalog_a.md#j506) | [J240:16](01_catalog_p.md#j240) → [J506](01_catalog_a.md#j506) `permissionStateProvider` |
| [A02](01_catalog_a.md#a02) · Организации, реквизиты и выбор контекста | 4 | 5 | [J195:2](01_catalog_p.md#j195) → [J224](01_catalog_a.md#j224) | [J195:23](01_catalog_p.md#j195) → [J224](01_catalog_a.md#j224) `OrganizationFunction.fromApi` |
| [D04](01_catalog_d.md#d04) · Общие отчёты, секции и реестры продаж | 2 | 2 | [J293:26](01_catalog_p.md#j293) → [J382](01_catalog_d.md#j382) | [J293:534](01_catalog_p.md#j293) → [J382](01_catalog_d.md#j382) `ReportScope` |
| [F00](01_catalog_f.md#f00) · Финансы, навигация, API, политика, календарь и синхронизация | 1 | 1 | [J293:8](01_catalog_p.md#j293) → [J075](01_catalog_f.md#j075) | [J293:191](01_catalog_p.md#j293) → [J075](01_catalog_f.md#j075) `FinanceAnalysisMenu` |
| [F06](01_catalog_f.md#f06) · Подотчёт, ТМЦ, акты и документы | 1 | 1 | [J293:7](01_catalog_p.md#j293) → [J020](01_catalog_f.md#j020) | [J293:192](01_catalog_p.md#j293) → [J020](01_catalog_f.md#j020) `advanceMenu` |
| [H02](01_catalog_h.md#h02) · Адресная книга, дома, подъезды и карточка объекта | 1 | 1 | [J293:27](01_catalog_p.md#j293) → [J570](01_catalog_h.md#j570) | [J293:1025](01_catalog_p.md#j293) → [J554](01_catalog_h.md#j554) `AddressSearchQuery` |
| [I03](01_catalog_i.md#i03) · ИИ-ответы на обращения и диктовка | 3 | 3 | [J240:6](01_catalog_p.md#j240) → [J460](01_catalog_i.md#j460) | [J240:19](01_catalog_p.md#j240) → [J460](01_catalog_i.md#j460) `IncidentAiReplyService.analyticsCatalog` |
| [K02](01_catalog_k.md#k02) · Тема и общие UI-компоненты | 5 | 5 | [J293:19](01_catalog_p.md#j293) → [J558](01_catalog_k.md#j558) | [J293:135](01_catalog_p.md#j293) → [J753](01_catalog_k.md#j753) `IosEmptyState` |
| [K03](01_catalog_k.md#k03) · HTTP, доступность сети и адрес сервера | 4 | 4 | [J240:9](01_catalog_p.md#j240) → [J248](01_catalog_k.md#j248) | [J240:33](01_catalog_p.md#j240) → [J248](01_catalog_k.md#j248) `isOfflineProvider` |
| [K04](01_catalog_k.md#k04) · Локальная БД и идентичность | 3 | 3 | [J240:4](01_catalog_p.md#j240) → [J006](01_catalog_k.md#j006) | [J240:15](01_catalog_p.md#j240) → [J006](01_catalog_k.md#j006) `offlineIdentityProvider` |
| [K08](01_catalog_k.md#k08) · Файлы, медиа, печать и экспорт | 3 | 3 | [J196:2](01_catalog_p.md#j196) → [J615](01_catalog_k.md#j615) | [J196:318](01_catalog_p.md#j196) → [J615](01_catalog_k.md#j615) `safeFileName` |
| [P01](01_catalog_p.md#p01) · Поиск, команды и голосовой помощник Pulse | 16 | 16 | [J195:1](01_catalog_p.md#j195) → [J608](01_catalog_p.md#j608) | [J195:17](01_catalog_p.md#j195) → [J228](01_catalog_p.md#j228) `QueryMode.parse` |
| [P03](01_catalog_p.md#p03) · ИИ-аналитика и отчёты | 15 | 15 | [J196:3](01_catalog_p.md#j196) → [J197](01_catalog_p.md#j197) | [J196:208](01_catalog_p.md#j196) → [J197](01_catalog_p.md#j197) `restoreReportLabels` |

## Границы, для которых ссылка видна через тип

Ниже есть R, но отсутствует I между соответствующими областями. Выражение обращается к члену типа, чей файл отдельно не импортируется этой областью. Для каждой пары показаны конкретные файлы.

| Связь | Использование | Символ | Его файл |
| --- | --- | --- | --- |
| F02 → K04 | [`lib/finance/receipts/shifts.dart:62`](../../lib/finance/receipts/shifts.dart#L62) | `OfflineOutboxDb.userId` | [`lib/database/database.g.dart`](../../lib/database/database.g.dart) |
| F07 → K04 | [`lib/finance/tasks/screens.dart:365`](../../lib/finance/tasks/screens.dart#L365) | `OfflineOutboxDb.userId` | [`lib/database/database.g.dart`](../../lib/database/database.g.dart) |
| H05 → I01 | [`lib/management_registry/merged_house.dart:109`](../../lib/management_registry/merged_house.dart#L109) | `PhotoInfo.toJson` | [`lib/models/incident_models.dart`](../../lib/models/incident_models.dart) |
| B07 → K04 | [`lib/screens/payment_documents_screen.dart:3858`](../../lib/screens/payment_documents_screen.dart#L3858) | `OfflineOutboxDb.docId` | [`lib/database/database.g.dart`](../../lib/database/database.g.dart) |
| B03 → K04 | [`lib/services/offline_billing.dart:215`](../../lib/services/offline_billing.dart#L215) | `OfflineOutboxDb.operationType` | [`lib/database/database.g.dart`](../../lib/database/database.g.dart) |
| B03 → K04 | [`lib/services/offline_billing_history.dart:167`](../../lib/services/offline_billing_history.dart#L167) | `OfflineOutboxDb.docId` | [`lib/database/database.g.dart`](../../lib/database/database.g.dart) |

## Достижимость, изоляция и циклы

У всех 59 областей есть вход и выход. В агрегированном графе они образуют одну сильно связную компоненту. Этот результат зависит от группировки. Он не означает, что каждая библиотека достижима из каждой другой. Входы и выходы на разных уровнях одной области могут принадлежать разным библиотекам.

На уровне 698 самостоятельных библиотек в графе без учёта направления есть две компоненты, 697 библиотек и одна библиотека payment_document_models.dart со своей частью. Отдельно показаны все библиотеки, для которых нет направленного пути от main. Проверка альтернативных точек входа — [отдельное приложение](01_entrypoints.md).

| Библиотека вне обхода от main | Части | Входящие из lib | Исходящие в lib |
| --- | --- | --- | --- |
| [`lib/models/auth_user.dart`](../../lib/models/auth_user.dart) | [J202](01_catalog_a.md#j202) | — | 1 |
| [`lib/models/payment_document_models.dart`](../../lib/models/payment_document_models.dart) | [J226](01_catalog_b.md#j226) | — | 0 |
| [`lib/providers/management_company_providers.dart`](../../lib/providers/management_company_providers.dart) | — | [J346](01_catalog_h.md#j346), [J348](01_catalog_h.md#j348) | 5 |
| [`lib/screens/main_tabs_screen.dart`](../../lib/screens/main_tabs_screen.dart) | — | — | 11 |
| [`lib/screens/management_company_detail_screen.dart`](../../lib/screens/management_company_detail_screen.dart) | — | [J348](01_catalog_h.md#j348) | 7 |
| [`lib/screens/management_company_form_screen.dart`](../../lib/screens/management_company_form_screen.dart) | — | [J346](01_catalog_h.md#j346), [J348](01_catalog_h.md#j348) | 10 |
| [`lib/screens/management_company_list_screen.dart`](../../lib/screens/management_company_list_screen.dart) | — | — | 9 |
| [`lib/widgets/account_update_options_card.dart`](../../lib/widgets/account_update_options_card.dart) | — | — | 1 |
| [`lib/widgets/map_markers.dart`](../../lib/widgets/map_markers.dart) | — | — | 1 |
| [`lib/widgets/permission_gate.dart`](../../lib/widgets/permission_gate.dart) | — | — | 1 |

### Компоненты взаимной достижимости

В списке все компоненты из двух и более библиотек. Для любой пары внутри компоненты существуют пути в обе стороны. Соседство в списке не обозначает прямое ребро. Условные альтернативы учтены совместно.

#### 1 · Библиотек 54

- [`lib/management_registry/gis_report_screen.dart`](../../lib/management_registry/gis_report_screen.dart) → [J170](01_catalog_h.md#j170), [J171](01_catalog_h.md#j171)
- [`lib/management_registry/house_management.dart`](../../lib/management_registry/house_management.dart) → [J170](01_catalog_h.md#j170), [J171](01_catalog_h.md#j171)
- [`lib/management_registry/management_registry_screen.dart`](../../lib/management_registry/management_registry_screen.dart) → [J166](01_catalog_h.md#j166), [J171](01_catalog_h.md#j171), [J292](01_catalog_d.md#j292), [J419](01_catalog_k.md#j419)
- [`lib/management_registry/map_link_dialog.dart`](../../lib/management_registry/map_link_dialog.dart) → [J170](01_catalog_h.md#j170)
- [`lib/screens/account_details_screen.dart`](../../lib/screens/account_details_screen.dart) → [J281](01_catalog_b.md#j281), [J284](01_catalog_a.md#j284), [J294](01_catalog_i.md#j294), [J404](01_catalog_b.md#j404), [J407](01_catalog_b.md#j407)
- [`lib/screens/account_dossier_360_screen.dart`](../../lib/screens/account_dossier_360_screen.dart) → [J337](01_catalog_i.md#j337), [J404](01_catalog_b.md#j404)
- [`lib/screens/account_form_screen.dart`](../../lib/screens/account_form_screen.dart) → [J280](01_catalog_b.md#j280), [J281](01_catalog_b.md#j281), [J283](01_catalog_d.md#j283), [J284](01_catalog_a.md#j284), [J294](01_catalog_i.md#j294), [J313](01_catalog_b.md#j313), [J404](01_catalog_b.md#j404), [J407](01_catalog_b.md#j407)
- [`lib/screens/account_gis_screen.dart`](../../lib/screens/account_gis_screen.dart) → [J280](01_catalog_b.md#j280)
- [`lib/screens/accountant_help_screen.dart`](../../lib/screens/accountant_help_screen.dart) → [J300](01_catalog_b.md#j300), [J328](01_catalog_d.md#j328), [J350](01_catalog_b.md#j350), [J371](01_catalog_b.md#j371), [J407](01_catalog_b.md#j407)
- [`lib/screens/accounts_list_screen.dart`](../../lib/screens/accounts_list_screen.dart) → [J281](01_catalog_b.md#j281), [J282](01_catalog_b.md#j282), [J283](01_catalog_d.md#j283), [J294](01_catalog_i.md#j294), [J322](01_catalog_b.md#j322), [J354](01_catalog_b.md#j354), [J360](01_catalog_b.md#j360)
- [`lib/screens/address_book_screen.dart`](../../lib/screens/address_book_screen.dart) → [J354](01_catalog_b.md#j354), [J714](01_catalog_h.md#j714)
- [`lib/screens/address_compare_screen.dart`](../../lib/screens/address_compare_screen.dart) → [J170](01_catalog_h.md#j170)
- [`lib/screens/ai_analytics_screen.dart`](../../lib/screens/ai_analytics_screen.dart) → [J805](01_catalog_p.md#j805)
- [`lib/screens/announcement_editor_screen.dart`](../../lib/screens/announcement_editor_screen.dart) → [J419](01_catalog_k.md#j419), [J420](01_catalog_i.md#j420)
- [`lib/screens/billing_screen.dart`](../../lib/screens/billing_screen.dart) → [J284](01_catalog_a.md#j284), [J315](01_catalog_b.md#j315), [J353](01_catalog_b.md#j353)
- [`lib/screens/boiler_digital_twin_screen.dart`](../../lib/screens/boiler_digital_twin_screen.dart) → [J302](01_catalog_h.md#j302), [J337](01_catalog_i.md#j337)
- [`lib/screens/boiler_houses_comparison_screen.dart`](../../lib/screens/boiler_houses_comparison_screen.dart) → [J301](01_catalog_h.md#j301)
- [`lib/screens/cashier_detail/cashier_detail_screen.dart`](../../lib/screens/cashier_detail/cashier_detail_screen.dart) → [J281](01_catalog_b.md#j281), [J284](01_catalog_a.md#j284), [J294](01_catalog_i.md#j294), [J315](01_catalog_b.md#j315), [J404](01_catalog_b.md#j404)
- [`lib/screens/cashier_detail_screen.dart`](../../lib/screens/cashier_detail_screen.dart) → [J303](01_catalog_b.md#j303)
- [`lib/screens/charge_preview_screen.dart`](../../lib/screens/charge_preview_screen.dart) → [J280](01_catalog_b.md#j280), [J284](01_catalog_a.md#j284), [J350](01_catalog_b.md#j350)
- [`lib/screens/dossier_review_queue_screen.dart`](../../lib/screens/dossier_review_queue_screen.dart) → [J404](01_catalog_b.md#j404)
- [`lib/screens/gis_screen.dart`](../../lib/screens/gis_screen.dart) → [J284](01_catalog_a.md#j284), [J286](01_catalog_b.md#j286), [J291](01_catalog_h.md#j291), [J329](01_catalog_d.md#j329), [J332](01_catalog_d.md#j332), [J339](01_catalog_i.md#j339), [J352](01_catalog_b.md#j352), [J360](01_catalog_b.md#j360), [J375](01_catalog_d.md#j375), [J690](01_catalog_d.md#j690), [J694](01_catalog_d.md#j694)
- [`lib/screens/gis_transfer_screen.dart`](../../lib/screens/gis_transfer_screen.dart) → [J332](01_catalog_d.md#j332)
- [`lib/screens/house_structure_screen.dart`](../../lib/screens/house_structure_screen.dart) → [J294](01_catalog_i.md#j294)
- [`lib/screens/import_center/import_center_screen.dart`](../../lib/screens/import_center/import_center_screen.dart) → [J292](01_catalog_d.md#j292), [J370](01_catalog_b.md#j370), [J372](01_catalog_b.md#j372), [J419](01_catalog_k.md#j419)
- [`lib/screens/incident_detail_screen.dart`](../../lib/screens/incident_detail_screen.dart) → [J301](01_catalog_h.md#j301), [J338](01_catalog_i.md#j338), [J653](01_catalog_h.md#j653), [J733](01_catalog_i.md#j733), [J737](01_catalog_d.md#j737)
- [`lib/screens/incident_form_screen.dart`](../../lib/screens/incident_form_screen.dart) → [J653](01_catalog_h.md#j653)
- [`lib/screens/incident_list_screen.dart`](../../lib/screens/incident_list_screen.dart) → [J301](01_catalog_h.md#j301), [J337](01_catalog_i.md#j337), [J338](01_catalog_i.md#j338), [J690](01_catalog_d.md#j690)
- [`lib/screens/meters/meter_bulk_readings_screen.dart`](../../lib/screens/meters/meter_bulk_readings_screen.dart) → [J315](01_catalog_b.md#j315)
- [`lib/screens/meters/meters_screen.dart`](../../lib/screens/meters/meters_screen.dart) → [J350](01_catalog_b.md#j350)
- [`lib/screens/month_readiness_screen.dart`](../../lib/screens/month_readiness_screen.dart) → [J280](01_catalog_b.md#j280), [J283](01_catalog_d.md#j283), [J313](01_catalog_b.md#j313), [J407](01_catalog_b.md#j407)
- [`lib/screens/off_balance_screen.dart`](../../lib/screens/off_balance_screen.dart) → [J280](01_catalog_b.md#j280), [J313](01_catalog_b.md#j313)
- [`lib/screens/payment_documents_screen.dart`](../../lib/screens/payment_documents_screen.dart) → [J284](01_catalog_a.md#j284), [J313](01_catalog_b.md#j313), [J354](01_catalog_b.md#j354), [J370](01_catalog_b.md#j370), [J372](01_catalog_b.md#j372), [J690](01_catalog_d.md#j690), [J692](01_catalog_d.md#j692)
- [`lib/screens/receipt_diagnostics_screen.dart`](../../lib/screens/receipt_diagnostics_screen.dart) → [J313](01_catalog_b.md#j313), [J372](01_catalog_b.md#j372)
- [`lib/screens/receipt_generation_screen.dart`](../../lib/screens/receipt_generation_screen.dart) → [J284](01_catalog_a.md#j284)
- [`lib/screens/receipt_reconcile_screen.dart`](../../lib/screens/receipt_reconcile_screen.dart) → [J370](01_catalog_b.md#j370)
- [`lib/screens/reports/payments_register_screen.dart`](../../lib/screens/reports/payments_register_screen.dart) → [J303](01_catalog_b.md#j303)
- [`lib/screens/reports_screen.dart`](../../lib/screens/reports_screen.dart) → [J293](01_catalog_p.md#j293), [J303](01_catalog_b.md#j303), [J375](01_catalog_d.md#j375)
- [`lib/screens/resident_dossier_screen.dart`](../../lib/screens/resident_dossier_screen.dart) → [J281](01_catalog_b.md#j281), [J294](01_catalog_i.md#j294)
- [`lib/screens/resource_rule_form.dart`](../../lib/screens/resource_rule_form.dart) → [J284](01_catalog_a.md#j284)
- [`lib/screens/resource_rules_screen.dart`](../../lib/screens/resource_rules_screen.dart) → [J284](01_catalog_a.md#j284), [J406](01_catalog_b.md#j406)
- [`lib/screens/web_modules.dart`](../../lib/screens/web_modules.dart) → [J292](01_catalog_d.md#j292), [J403](01_catalog_d.md#j403), [J420](01_catalog_i.md#j420)
- [`lib/screens/whatsapp_broadcast_screen.dart`](../../lib/screens/whatsapp_broadcast_screen.dart) → [J421](01_catalog_i.md#j421)
- [`lib/screens/whatsapp_dialog_chat_sheet.dart`](../../lib/screens/whatsapp_dialog_chat_sheet.dart) → [J404](01_catalog_b.md#j404)
- [`lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart`](../../lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart) → [J301](01_catalog_h.md#j301)
- [`lib/widgets/gis_appeals_actions.dart`](../../lib/widgets/gis_appeals_actions.dart) → [J328](01_catalog_d.md#j328), [J332](01_catalog_d.md#j332)
- [`lib/widgets/gis_payment_docs_actions.dart`](../../lib/widgets/gis_payment_docs_actions.dart) → [J332](01_catalog_d.md#j332), [J690](01_catalog_d.md#j690), [J693](01_catalog_d.md#j693), [J694](01_catalog_d.md#j694)
- [`lib/widgets/gis_pd_components.dart`](../../lib/widgets/gis_pd_components.dart) → [J690](01_catalog_d.md#j690)
- [`lib/widgets/gis_preflight_card.dart`](../../lib/widgets/gis_preflight_card.dart) → [J690](01_catalog_d.md#j690), [J693](01_catalog_d.md#j693)
- [`lib/widgets/house_form_dialog.dart`](../../lib/widgets/house_form_dialog.dart) → [J168](01_catalog_h.md#j168), [J331](01_catalog_h.md#j331)
- [`lib/widgets/incident_detail/boiler_house_info_card.dart`](../../lib/widgets/incident_detail/boiler_house_info_card.dart) → [J653](01_catalog_h.md#j653)
- [`lib/widgets/incident_detail/gis_appeal_card.dart`](../../lib/widgets/incident_detail/gis_appeal_card.dart) → [J739](01_catalog_d.md#j739)
- [`lib/widgets/incident_detail/gis_pretrial_panel.dart`](../../lib/widgets/incident_detail/gis_pretrial_panel.dart) → [J360](01_catalog_b.md#j360)
- [`lib/widgets/pulse_search/workspace.dart`](../../lib/widgets/pulse_search/workspace.dart) → [J168](01_catalog_h.md#j168), [J280](01_catalog_b.md#j280), [J301](01_catalog_h.md#j301), [J337](01_catalog_i.md#j337)

#### 2 · Библиотек 22

- [`lib/models/cashier_detail_models.dart`](../../lib/models/cashier_detail_models.dart) → [J276](01_catalog_k.md#j276)
- [`lib/providers/connectivity_provider.dart`](../../lib/providers/connectivity_provider.dart) → [J538](01_catalog_k.md#j538)
- [`lib/providers/offline_edit_permission.dart`](../../lib/providers/offline_edit_permission.dart) → [J248](01_catalog_k.md#j248), [J271](01_catalog_a.md#j271), [J545](01_catalog_a.md#j545)
- [`lib/providers/user_presence_provider.dart`](../../lib/providers/user_presence_provider.dart) → [J521](01_catalog_k.md#j521), [J545](01_catalog_a.md#j545)
- [`lib/repositories/offline_outbox_repository.dart`](../../lib/repositories/offline_outbox_repository.dart) → [J545](01_catalog_a.md#j545)
- [`lib/repositories/sync_repository.dart`](../../lib/repositories/sync_repository.dart) → [J276](01_catalog_k.md#j276)
- [`lib/services/auth_service.dart`](../../lib/services/auth_service.dart) → [J437](01_catalog_k.md#j437)
- [`lib/services/base_api_service.dart`](../../lib/services/base_api_service.dart) → [J248](01_catalog_k.md#j248), [J489](01_catalog_a.md#j489), [J493](01_catalog_k.md#j493), [J499](01_catalog_k.md#j499), [J506](01_catalog_a.md#j506), [J538](01_catalog_k.md#j538), [J552](01_catalog_k.md#j552)
- [`lib/services/local_report_exports.dart`](../../lib/services/local_report_exports.dart) → [J205](01_catalog_b.md#j205), [J493](01_catalog_k.md#j493), [J500](01_catalog_k.md#j500), [J523](01_catalog_b.md#j523)
- [`lib/services/offline_auth_vault_service.dart`](../../lib/services/offline_auth_vault_service.dart) → [J506](01_catalog_a.md#j506)
- [`lib/services/offline_cache_interceptor.dart`](../../lib/services/offline_cache_interceptor.dart) → [J479](01_catalog_d.md#j479), [J500](01_catalog_k.md#j500)
- [`lib/services/offline_document_files.dart`](../../lib/services/offline_document_files.dart) → [J276](01_catalog_k.md#j276), [J493](01_catalog_k.md#j493), [J498](01_catalog_k.md#j498)
- [`lib/services/offline_media_cache.dart`](../../lib/services/offline_media_cache.dart) → [J493](01_catalog_k.md#j493)
- [`lib/services/offline_mutation_router.dart`](../../lib/services/offline_mutation_router.dart) → [J248](01_catalog_k.md#j248), [J265](01_catalog_k.md#j265), [J276](01_catalog_k.md#j276), [J278](01_catalog_k.md#j278), [J493](01_catalog_k.md#j493), [J496](01_catalog_k.md#j496), [J506](01_catalog_a.md#j506)
- [`lib/services/offline_resolver_domains.dart`](../../lib/services/offline_resolver_domains.dart) → [J205](01_catalog_b.md#j205), [J493](01_catalog_k.md#j493)
- [`lib/services/permission_service.dart`](../../lib/services/permission_service.dart) → [J437](01_catalog_k.md#j437), [J489](01_catalog_a.md#j489)
- [`lib/services/realtime_service.dart`](../../lib/services/realtime_service.dart) → [J437](01_catalog_k.md#j437), [J538](01_catalog_k.md#j538)
- [`lib/services/receipt_pdf_generator.dart`](../../lib/services/receipt_pdf_generator.dart) → [J205](01_catalog_b.md#j205)
- [`lib/services/server_reachability_service.dart`](../../lib/services/server_reachability_service.dart) → [J521](01_catalog_k.md#j521)
- [`lib/services/user_service.dart`](../../lib/services/user_service.dart) → [J271](01_catalog_a.md#j271), [J433](01_catalog_a.md#j433), [J437](01_catalog_k.md#j437), [J489](01_catalog_a.md#j489), [J538](01_catalog_k.md#j538), [J551](01_catalog_a.md#j551)
- [`lib/services/work_location_service.dart`](../../lib/services/work_location_service.dart) → [J437](01_catalog_k.md#j437), [J493](01_catalog_k.md#j493), [J506](01_catalog_a.md#j506)
- [`lib/services/write_receipt.dart`](../../lib/services/write_receipt.dart) → [J248](01_catalog_k.md#j248), [J265](01_catalog_k.md#j265), [J276](01_catalog_k.md#j276), [J493](01_catalog_k.md#j493), [J499](01_catalog_k.md#j499)

#### 3 · Библиотек 3

- [`lib/finance/finance_api.dart`](../../lib/finance/finance_api.dart) → [J080](01_catalog_f.md#j080), [J082](01_catalog_f.md#j082)
- [`lib/finance/finance_queue.dart`](../../lib/finance/finance_queue.dart) → [J070](01_catalog_f.md#j070), [J082](01_catalog_f.md#j082)
- [`lib/finance/finance_sync.dart`](../../lib/finance/finance_sync.dart) → [J070](01_catalog_f.md#j070)

#### 4 · Библиотек 2

- [`lib/database/database.dart`](../../lib/database/database.dart) → [J006](01_catalog_k.md#j006)
- [`lib/database/offline_identity.dart`](../../lib/database/offline_identity.dart) → [J004](01_catalog_k.md#j004)

#### 5 · Библиотек 2

- [`lib/finance/journal/forms.dart`](../../lib/finance/journal/forms.dart) → [J094](01_catalog_f.md#j094)
- [`lib/finance/journal/screens.dart`](../../lib/finance/journal/screens.dart) → [J090](01_catalog_f.md#j090)

#### 6 · Библиотек 2

- [`lib/screens/reports/custom_report_screen.dart`](../../lib/screens/reports/custom_report_screen.dart) → [J401](01_catalog_d.md#j401)
- [`lib/screens/reports/reports.dart`](../../lib/screens/reports/reports.dart) → [J374](01_catalog_d.md#j374)

#### 7 · Библиотек 2

- [`lib/services/data_sync_service.dart`](../../lib/services/data_sync_service.dart) → [J540](01_catalog_k.md#j540)
- [`lib/services/sync_service.dart`](../../lib/services/sync_service.dart) → [J444](01_catalog_k.md#j444)

#### 8 · Библиотек 2

- [`lib/services/incident_dictation.dart`](../../lib/services/incident_dictation.dart) → [J463](01_catalog_i.md#j463)
- [`lib/services/incident_dictation_web.dart`](../../lib/services/incident_dictation_web.dart) → [J461](01_catalog_i.md#j461)

#### 9 · Библиотек 2

- [`lib/services/location_service.dart`](../../lib/services/location_service.dart) → [J494](01_catalog_k.md#j494)
- [`lib/services/offline_cache_service.dart`](../../lib/services/offline_cache_service.dart) → [J482](01_catalog_h.md#j482)

#### 10 · Библиотек 2

- [`lib/utils/building_cad.dart`](../../lib/utils/building_cad.dart) → [J583](01_catalog_h.md#j583)
- [`lib/utils/heating_network_geometry.dart`](../../lib/utils/heating_network_geometry.dart) → [J563](01_catalog_h.md#j563)

#### 11 · Библиотек 2

- [`lib/widgets/receipt_file_drop_zone.dart`](../../lib/widgets/receipt_file_drop_zone.dart) → [J809](01_catalog_b.md#j809)
- [`lib/widgets/receipt_reconcile_sheet.dart`](../../lib/widgets/receipt_reconcile_sheet.dart) → [J808](01_catalog_b.md#j808)
