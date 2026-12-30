# 01 · Pulse ЖКХ. Инвентаризация и карта связей

[Обзор аудита](README.md) · [Далее · Разрывы связности](02_cohesion_gaps.md) · [Указатель по ID](04_traceability.md)

**Проверено 831 из 831 файлов в заданной границе этапа, 100%.** В Flutter-проекте версии `5.1.155+5001155` это все 830 файлов в `lib/` и [`pubspec.yaml`](../../pubspec.yaml). Ветка `develop`, исходный снимок `784e49c2734164c09f3b37bc73c765685fdbd0a3`. Пакет `teploservice_flutter`.

Вход приложения — [`lib/main.dart:77`](../../lib/main.dart#L77). После восстановления организации и запуска `ProviderScope` виджет `MyApp` выбирает по состоянию авторизации начальную загрузку, карту или вход. Для авторизованной сессии подключается `financeRoute` в [`lib/main.dart:1119`](../../lib/main.dart#L1119). Главный экран в этой точке — `MapScreen` из [`lib/main.dart:1135`](../../lib/main.dart#L1135). Вызовы остальных страниц разложены по именованным и прямым переходам в приложении о навигации.

## Как пользоваться описью

| Что найти | Где смотреть |
| --- | --- |
| Каждый файл, длина, контрольная сумма, область и платформа | [Реестр 831 файла](01_files.md) |
| Все каталоги, 50 рабочих зависимостей, 11 инструментальных, ресурсы и платформенные альтернативы | [Дерево и pubspec](01_structure.md) |
| 48 регистраций в трёх настольных клиентах, каналы платформ, 12 ресурсов и 7 обращений к параметрам сборки | [Нативные регистрации и ресурсы](01_native_assets.md) |
| Модуль и его состав, классы, функции, провайдеры, состояния виджетов и директивы каждого файла | [59 областей ниже](#areas), затем идентификатор J в каталоге |
| Экраны, маршруты, переходы, модальные окна, вкладки и внешние входы | [Навигация](01_navigation.md) и [точки запуска](01_entrypoints.md) |
| 60 мест создания меню в 51 файле, условия показа и обработчики | [Меню и адаптивные входы](01_navigation_menus.md) |
| API, репозитории, создание сервисов, фоновые и платформенные зависимости | [Сервисы](01_services.md) |
| Менеджеры состояния, чтения и подписки, БД, очереди, настройки и кэши | [Состояние и хранилища](01_state.md) |
| Кто от кого зависит, включая связи через типы, циклы и изоляцию | [Матрица](01_matrix.md) и [импорты между областями](01_boundary_imports.md) |

## Сверка тематических реестров

| Результат | Привязка к источнику |
| --- | --- |
| 132 класса виджетов с окончанием Screen, 12 Page, 5 View и 6 Tab. Секции, обёртки и вложенные компоненты учтены отдельно. | Иерархии сверены по именам классов и исходным файлам с [каталогом экранов](01_navigation_screens.md). В том числе отдельно существуют одноимённые классы [отложенной загрузки](../../lib/screens/web_modules.dart#L11). |
| 92 вызова pushNamed, в том числе два с явным аргументом типа. 35 базовых имён в финансовом маршрутизаторе. | [Реестр переходов](01_navigation_transitions.md), [маршруты и динамические имена](01_navigation.md), [financeRoute](../../lib/finance/finance_home.dart#L35) и [типизированный вызов](../../lib/finance/journal/accounts.dart#L561). |
| 247 объявлений Riverpod, из которых 231 ручное и 16 сгенерированных. В реестре имён DI учтён также один заранее связанный экземпляр семейства. | Разность множеств проверена по именам. [Состояние](01_state_riverpod.md) и [регистрация](01_services_di.md) различают объявление семейства и [переменную _subscriptions](../../lib/management_registry/registry_monitor.dart#L9), читаемую [на строке 19](../../lib/management_registry/registry_monitor.dart#L19). |
| Вне генерации 32 класса имеют в иерархии AnyNotifier, ещё 11 имеют ChangeNotifier. Сюда входят и производные контроллеры UI. | [Все локальные классы по областям](#areas), [карта состояния](01_state.md), в том числе [FinanceSync](../../lib/finance/finance_sync.dart#L6) и [его конкретная реализация](../../lib/finance/finance_offline.dart#L23). |
| 27 объявлений таблиц Drift и отдельное хранилище offline_blobs. | [Drift, коллекции и методы](01_state_drift.md), [очереди](01_state_offline.md), [локальные хранилища](01_state_storage.md), [OfflineBlobStore](../../lib/services/offline_blob_store.dart). |
| Все 129 файлов services и 6 repositories находятся в каталоге. Реализации за их пределами выделены отдельно. | [135 основных файлов](01_services_catalog.md), [другие каталоги](01_services_modules.md), [создание клиентов](01_services_clients.md) и [плагины](01_services_plugins.md). Повторный обход первых аргументов Riverpod дал 1 594 пары «файл — имя», из них 1 592 для объявленных провайдеров и две для заранее полученного экземпляра семейства. Включено [чтение прав в QR-платежах](../../lib/services/qr_payments_service.dart#L24). Дополнительно сверены имена всех 70 классов с окончаниями Api, Client, Service, Repository и Adapter. |
| Один main, один runApp и один обработчик vm:entry-point. | [Запуск](../../lib/main.dart#L77), [регистрация](../../lib/services/mobile_push_service.dart#L225) и [фоновая функция](../../lib/services/work_location_device.dart#L122). Все 10 библиотек вне направленного обхода присутствуют в [отдельной проверке](01_entrypoints.md). |

## Проверка охвата

| Слой измерения | Результат | Как проверено |
| --- | --- | --- |
| Дерево | 38 вложенных каталогов и сам lib, 830 файлов Dart | Пути Git, рекурсивный обход с диска и набор разобранных единиц равны. Кроме Dart в lib файлов нет. |
| Объём | 601 518 строк Dart и 124 строки YAML | Исходные байты, включая пустые строки и комментарии. 19 файлов .g.dart и .freezed.dart дают 57 460 строк и включены в итоги. |
| Синтаксис | 830 деревьев, 0 ошибок разбора | Dart 3.11.0, analyzer 9.0.0, parseString для каждого файла. Все локальные URI найдены. У каждой из 132 частей есть парная директива в своей библиотеке. |
| Объявления | 5 454 верхнего уровня, из них 2 752 класса | AST даёт 1 404 функции, 850 переменных, 247 псевдонимов типов, 161 перечисление, 19 расширений, 13 геттеров и 8 миксинов помимо классов. Шесть файлов только с экспортами учтены. |
| Типы | 1 097 классов с базовым типом Widget, 522 с типом State | Получены иерархии всех 2 752 классов. Виджеты включают страницы и мелкие компоненты. Перечень экранов выделен отдельно. |
| Связи | 830 результатов разрешения типов, 5 501 направленная пара файлов по ссылкам | getResolvedUnit с конфигурацией пакетов рабочего дерева develop. Проверено совпадение исходных байтов. В 830 результатах нет диагностик уровня error. |
| Директивы | 6 560 import, 40 export, 132 part | Для 27 import и 1 export есть условный URI. При учёте альтернатив получается 6 587 целей import и 41 цель export, в том числе 2 058 импортов SDK и пакетов. |
| Внутри lib | 4 529 целей import, 41 цель export, 4 556 уникальных пар библиотек | Парные part и part of присоединены к одной библиотеке. Один и тот же путь между файлами в нескольких директивах учитывается один раз. |

## Карта связей

В графе отдельных файлов есть 698 библиотек и 132 части. От main при объединении платформ достижимы 688 библиотек в 818 файлах. По 801 файлу доступны в каждой из двух моделей выбора URI, из них 784 общие. Для 10 библиотек и 2 их частей пути от main нет. Четыре из этих библиотек охватывают импорты из тестов. Обработчик `handleBackgroundLocationMessage` не расширяет множество. [Проверка точек входа](01_entrypoints.md) отделяет эти наблюдения от выводов о фактическом исполнении.

У каждой из 59 областей есть входящая и исходящая связь. Полностью изолированных функциональных областей в принятой разметке нет. На уровне библиотек без учёта направления одна компонента состоит только из [`lib/models/payment_document_models.dart`](../../lib/models/payment_document_models.dart) и её сгенерированной части. Остальные 697 библиотек принадлежат одной компоненте. В графе с направлением есть 11 групп взаимной достижимости размером от 2 до 54 библиотек. [Состав каждой группы](01_matrix.md) приведён с исходящими рёбрами внутри неё.

Между разными областями найдено 717 направлений зависимостей по директивам и 3 366 уникальных пар библиотек. 1 190 пар связывают файлы внутри одной области. Следующая таблица сворачивает файлы в восемь групп. Каждая ячейка показывает число пар файлов, строка зависит от столбца. Точка означает ноль.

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

`K` Общие механизмы · `A` Доступ и администрирование · `H` Дома, карты и инфраструктура · `I` Инциденты и коммуникации · `B` Абоненты и расчёты · `D` Интеграции и документы · `P` Поиск, анализ и проверка · `F` Финансовый контур

### Прямые обращения к файлам других областей

Из всех связей между областями отдельно выделены 1 413 уникальных прямых импортов, где обе стороны вне группы общих механизмов K. Среди них 191 пара с целью в screens, ещё 191 с целью в widgets и 401 с целью в services. В [полном перечне](01_boundary_imports.md) видны также модели, провайдеры, финансы и остальные каталоги. Наличие прямой ссылки устанавливает путь между файлами. Допустимость такого доступа зависит от конкретного контракта, формальной границы внутренних пакетов в pubspec нет.

| Направление | Директива | Целевой файл | Разрешённая ссылка |
| --- | --- | --- | --- |
| [H01](01_catalog_h.md#h01) → [H02](01_catalog_h.md#h02) | [`lib/screens/map_screen.dart:87`](../../lib/screens/map_screen.dart#L87) | [`lib/widgets/house_detail/house_detail_sheet.dart`](../../lib/widgets/house_detail/house_detail_sheet.dart) | `showHouseDetailSheet` в [`lib/screens/map_screen.dart:8133`](../../lib/screens/map_screen.dart#L8133) |
| [H02](01_catalog_h.md#h02) → [B01](01_catalog_b.md#b01) | [`lib/widgets/house_detail/house_detail_sheet.dart:13`](../../lib/widgets/house_detail/house_detail_sheet.dart#L13) | [`lib/screens/accounts_list_screen.dart`](../../lib/screens/accounts_list_screen.dart) | `AccountsListScreen` в [`lib/widgets/house_detail/house_detail_sheet.dart:894`](../../lib/widgets/house_detail/house_detail_sheet.dart#L894) |
| [I01](01_catalog_i.md#i01) → [F05](01_catalog_f.md#f05) | [`lib/screens/incident_detail_screen.dart:6`](../../lib/screens/incident_detail_screen.dart#L6) | [`lib/finance/purchases/incident_block.dart`](../../lib/finance/purchases/incident_block.dart) | `reviewIncidentPurchases` в [`lib/screens/incident_detail_screen.dart:294`](../../lib/screens/incident_detail_screen.dart#L294) |
| [F00](01_catalog_f.md#f00) → [I01](01_catalog_i.md#i01) | [`lib/finance/finance_home.dart:5`](../../lib/finance/finance_home.dart#L5) | [`lib/screens/incident_detail_screen.dart`](../../lib/screens/incident_detail_screen.dart) | `IncidentDetailScreen` в [`lib/finance/finance_home.dart:112`](../../lib/finance/finance_home.dart#L112) |
| [F02](01_catalog_f.md#f02) → [B08](01_catalog_b.md#b08) | [`lib/finance/receipts/screens.dart:15`](../../lib/finance/receipts/screens.dart#L15) | [`lib/screens/qr_payments/review_screen.dart`](../../lib/screens/qr_payments/review_screen.dart) | `QrReviewScreen` в [`lib/finance/receipts/payments.dart:196`](../../lib/finance/receipts/payments.dart#L196) |
| [B06](01_catalog_b.md#b06) → [F02](01_catalog_f.md#f02) | [`lib/screens/cashier_detail/cashier_operation_panel.dart:9`](../../lib/screens/cashier_detail/cashier_operation_panel.dart#L9) | [`lib/finance/receipts/payment_sources.dart`](../../lib/finance/receipts/payment_sources.dart) | `PaymentAllocation` в [`lib/screens/cashier_detail/cashier_operation_panel.dart:106`](../../lib/screens/cashier_detail/cashier_operation_panel.dart#L106) |
| [F06](01_catalog_f.md#f06) → [A02](01_catalog_a.md#a02) | [`lib/finance/advances/forms.dart:4`](../../lib/finance/advances/forms.dart#L4) | [`lib/screens/org_requisites_screen.dart`](../../lib/screens/org_requisites_screen.dart) | `OrgRequisitesScreen` в [`lib/finance/advances/forms.dart:229`](../../lib/finance/advances/forms.dart#L229) |
| [D01](01_catalog_d.md#d01) → [D02](01_catalog_d.md#d02) | [`lib/widgets/gis_appeals_actions.dart:12`](../../lib/widgets/gis_appeals_actions.dart#L12) | [`lib/screens/import_center/import_center_screen.dart`](../../lib/screens/import_center/import_center_screen.dart) | `ImportCenterScreen` в [`lib/widgets/gis_appeals_actions.dart:407`](../../lib/widgets/gis_appeals_actions.dart#L407) |
| [I02](01_catalog_i.md#i02) → [I02](01_catalog_i.md#i02) | [`lib/screens/incident_chat_screen.dart:10`](../../lib/screens/incident_chat_screen.dart#L10) | [`lib/providers/chat_providers.dart`](../../lib/providers/chat_providers.dart) | `incidentChatProvider` в [`lib/screens/incident_chat_screen.dart:93`](../../lib/screens/incident_chat_screen.dart#L93) |
| [K03](01_catalog_k.md#k03) → [K03](01_catalog_k.md#k03) | [`lib/services/base_api_service.dart:22`](../../lib/services/base_api_service.dart#L22) | [`lib/providers/connectivity_provider.dart`](../../lib/providers/connectivity_provider.dart) | `isOfflineProvider` в [`lib/services/base_api_service.dart:56`](../../lib/services/base_api_service.dart#L56) |

### Библиотеки с наибольшим количеством входящих связей

Количество источников означает число разных библиотек lib, напрямую импортирующих или экспортирующих выбранную цель.

| Цель | Источников | Область | Пример директивы |
| --- | --- | --- | --- |
| [`lib/utils/app_theme.dart`](../../lib/utils/app_theme.dart) | 257 | [K02](01_catalog_k.md#k02) | [`lib/finance/activity/screens.dart:11`](../../lib/finance/activity/screens.dart#L11) |
| [`lib/widgets/ios_ui.dart`](../../lib/widgets/ios_ui.dart) | 213 | [K02](01_catalog_k.md#k02) | [`lib/finance/advances/tasks.dart:9`](../../lib/finance/advances/tasks.dart#L9) |
| [`lib/services/permission_service.dart`](../../lib/services/permission_service.dart) | 163 | [A01](01_catalog_a.md#a01) | [`lib/finance/activity/screens.dart:9`](../../lib/finance/activity/screens.dart#L9) |
| [`lib/services/tenant_service.dart`](../../lib/services/tenant_service.dart) | 142 | [A02](01_catalog_a.md#a02) | [`lib/database/database.dart:3`](../../lib/database/database.dart#L3) |
| [`lib/models/permission_key.dart`](../../lib/models/permission_key.dart) | 125 | [A01](01_catalog_a.md#a01) | [`lib/finance/advances/assist_links.dart:5`](../../lib/finance/advances/assist_links.dart#L5) |
| [`lib/services/base_api_service.dart`](../../lib/services/base_api_service.dart) | 114 | [K03](01_catalog_k.md#k03) | [`lib/finance/advances/activity.dart:8`](../../lib/finance/advances/activity.dart#L8) |
| [`lib/providers/connectivity_provider.dart`](../../lib/providers/connectivity_provider.dart) | 109 | [K03](01_catalog_k.md#k03) | [`lib/finance/finance_api.dart:8`](../../lib/finance/finance_api.dart#L8) |
| [`lib/services/realtime_event_bus.dart`](../../lib/services/realtime_event_bus.dart) | 85 | [K06](01_catalog_k.md#k06) | [`lib/management_registry/gis_report_screen.dart:13`](../../lib/management_registry/gis_report_screen.dart#L13) |
| [`lib/utils/realtime_screen_mixin.dart`](../../lib/utils/realtime_screen_mixin.dart) | 78 | [K06](01_catalog_k.md#k06) | [`lib/screens/account_details_screen.dart:15`](../../lib/screens/account_details_screen.dart#L15) |
| [`lib/database/offline_identity.dart`](../../lib/database/offline_identity.dart) | 64 | [K04](01_catalog_k.md#k04) | [`lib/database/database.dart:5`](../../lib/database/database.dart#L5) |
| [`lib/models/location_models.dart`](../../lib/models/location_models.dart) | 64 | [H02](01_catalog_h.md#h02) | [`lib/management_registry/house_management.dart:4`](../../lib/management_registry/house_management.dart#L4) |
| [`lib/models/incident_models.dart`](../../lib/models/incident_models.dart) | 62 | [I01](01_catalog_i.md#i01) | [`lib/finance/purchases/screens.dart:11`](../../lib/finance/purchases/screens.dart#L11) |

<a id="areas"></a>
## Полная опись областей

Разметка аналитическая. Файлу назначена одна область по основной ответственности. Части и сгенерированные реализации следуют за своей библиотекой. Например, [`lib/services/local_benefit_summary.dart`](../../lib/services/local_benefit_summary.dart) входит в D04 через part of local_reports_engine.dart, а экран льгот — в B04. Общий DTO [`lib/models/location_models.dart`](../../lib/models/location_models.dart) отнесён к H02, хотя им пользуются и лицевые счета. Такие связи видны по разрешённым символам. Папки и их точный состав независимо отражены в [дереве](01_structure.md).

Код области ведёт ко всем её файлам, последняя ссылка — к конкретным зависимостям. Вход и выход здесь считают разные области, исключая саму область. Столбец «Из main» учитывает части и обе платформы.
### K · Общие механизмы

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [K01](01_catalog_k.md#k01) | Запуск, оболочка и вкладки | 3 | 2 | 6 | 29 | [матрица](01_matrix.md#k01) |
| [K02](01_catalog_k.md#k02) | Тема и общие UI-компоненты | 22 | 22 | 50 | 9 | [матрица](01_matrix.md#k02) |
| [K03](01_catalog_k.md#k03) | HTTP, доступность сети и адрес сервера | 19 | 19 | 50 | 9 | [матрица](01_matrix.md#k03) |
| [K04](01_catalog_k.md#k04) | Локальная БД и идентичность | 6 | 6 | 34 | 2 | [матрица](01_matrix.md#k04) |
| [K05](01_catalog_k.md#k05) | Синхронизация, очередь, кэш и офлайн | 24 | 24 | 42 | 23 | [матрица](01_matrix.md#k05) |
| [K06](01_catalog_k.md#k06) | События в реальном времени | 12 | 12 | 40 | 7 | [матрица](01_matrix.md#k06) |
| [K07](01_catalog_k.md#k07) | Уведомления и платформенные push-сервисы | 6 | 6 | 4 | 11 | [матрица](01_matrix.md#k07) |
| [K08](01_catalog_k.md#k08) | Файлы, медиа, печать и экспорт | 26 | 26 | 34 | 6 | [матрица](01_matrix.md#k08) |
| [K09](01_catalog_k.md#k09) | Платформа, диагностика и форматирование | 10 | 10 | 36 | 2 | [матрица](01_matrix.md#k09) |
| [K10](01_catalog_k.md#k10) | Обновления и установщики | 10 | 10 | 4 | 2 | [матрица](01_matrix.md#k10) |

### A · Доступ и администрирование

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [A01](01_catalog_a.md#a01) | Сессия, пользователи, профиль и права | 27 | 24 | 51 | 15 | [матрица](01_matrix.md#a01) |
| [A02](01_catalog_a.md#a02) | Организации, реквизиты и выбор контекста | 8 | 8 | 45 | 10 | [матрица](01_matrix.md#a02) |
| [A03](01_catalog_a.md#a03) | Настройки, справка и юридические сведения | 15 | 15 | 11 | 38 | [матрица](01_matrix.md#a03) |
| [A04](01_catalog_a.md#a04) | Действия сотрудников, активность и присутствие | 11 | 11 | 9 | 15 | [матрица](01_matrix.md#a04) |
| [A05](01_catalog_a.md#a05) | Рабочая геолокация и расписание | 5 | 5 | 6 | 9 | [матрица](01_matrix.md#a05) |
| [A06](01_catalog_a.md#a06) | Резервные копии, выгрузки и фоновые задания | 6 | 6 | 4 | 7 | [матрица](01_matrix.md#a06) |

### H · Дома, карты и инфраструктура

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [H01](01_catalog_h.md#h01) | Карта, метки и тайлы | 14 | 13 | 9 | 24 | [матрица](01_matrix.md#h01) |
| [H02](01_catalog_h.md#h02) | Адресная книга, дома, подъезды и карточка объекта | 34 | 34 | 26 | 23 | [матрица](01_matrix.md#h02) |
| [H03](01_catalog_h.md#h03) | Работы, планы и фиксация по дому | 4 | 4 | 1 | 3 | [матрица](01_matrix.md#h03) |
| [H04](01_catalog_h.md#h04) | Справочник управляющих компаний | 8 | 4 | 2 | 8 | [матрица](01_matrix.md#h04) |
| [H05](01_catalog_h.md#h05) | Реестр УК, мониторинг и размещение ГИС | 30 | 30 | 7 | 11 | [матрица](01_matrix.md#h05) |
| [H06](01_catalog_h.md#h06) | Котельные, телеметрия и цифровой двойник | 30 | 30 | 10 | 15 | [матрица](01_matrix.md#h06) |
| [H07](01_catalog_h.md#h07) | Тепловые сети и редактор схем | 14 | 14 | 6 | 10 | [матрица](01_matrix.md#h07) |
| [H08](01_catalog_h.md#h08) | Оборудование, компоненты и дефекты | 6 | 6 | 6 | 9 | [матрица](01_matrix.md#h08) |

### I · Инциденты и коммуникации

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [I01](01_catalog_i.md#i01) | Инциденты, обращения и их карточки | 39 | 39 | 18 | 21 | [матрица](01_matrix.md#i01) |
| [I02](01_catalog_i.md#i02) | Чат по инциденту и прочтение сообщений | 16 | 16 | 8 | 13 | [матрица](01_matrix.md#i02) |
| [I03](01_catalog_i.md#i03) | ИИ-ответы на обращения и диктовка | 11 | 11 | 10 | 12 | [матрица](01_matrix.md#i03) |
| [I04](01_catalog_i.md#i04) | Печать и отчёты по инцидентам | 5 | 5 | 4 | 14 | [матрица](01_matrix.md#i04) |
| [I05](01_catalog_i.md#i05) | WhatsApp, рассылки, доставки и черновики | 17 | 17 | 8 | 16 | [матрица](01_matrix.md#i05) |
| [I06](01_catalog_i.md#i06) | Объявления | 4 | 4 | 6 | 7 | [матрица](01_matrix.md#i06) |

### B · Абоненты и расчёты

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [B01](01_catalog_b.md#b01) | Лицевые счета и массовые изменения | 14 | 13 | 10 | 20 | [матрица](01_matrix.md#b01) |
| [B02](01_catalog_b.md#b02) | Досье, жильцы и регистрация | 11 | 11 | 8 | 15 | [матрица](01_matrix.md#b02) |
| [B03](01_catalog_b.md#b03) | Начисления, тарифы, перерасчёты и закрытие месяца | 18 | 18 | 9 | 16 | [матрица](01_matrix.md#b03) |
| [B04](01_catalog_b.md#b04) | Льготы и субсидии | 2 | 2 | 2 | 7 | [матрица](01_matrix.md#b04) |
| [B05](01_catalog_b.md#b05) | Приборы учёта и показания | 14 | 14 | 8 | 12 | [матрица](01_matrix.md#b05) |
| [B06](01_catalog_b.md#b06) | Карточка кассира и операции по ЛС | 14 | 14 | 8 | 22 | [матрица](01_matrix.md#b06) |
| [B07](01_catalog_b.md#b07) | Платёжные документы, квитанции и сверка | 14 | 12 | 13 | 17 | [матрица](01_matrix.md#b07) |
| [B08](01_catalog_b.md#b08) | QR-платежи, счета и подключение Сбера | 13 | 13 | 8 | 8 | [матрица](01_matrix.md#b08) |
| [B09](01_catalog_b.md#b09) | Задолженность и юридические дела | 7 | 7 | 9 | 16 | [матрица](01_matrix.md#b09) |
| [B10](01_catalog_b.md#b10) | Финансовый аудит начислений | 5 | 5 | 3 | 9 | [матрица](01_matrix.md#b10) |

### D · Интеграции и документы

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [D01](01_catalog_d.md#d01) | ГИС ЖКХ, выгрузки, исполнители и досудебная работа | 28 | 28 | 12 | 19 | [матрица](01_matrix.md#d01) |
| [D02](01_catalog_d.md#d02) | Центр импорта и файлы XLS | 11 | 11 | 3 | 18 | [матрица](01_matrix.md#d02) |
| [D03](01_catalog_d.md#d03) | Сравнение и сопоставление адресов | 10 | 10 | 5 | 11 | [матрица](01_matrix.md#d03) |
| [D04](01_catalog_d.md#d04) | Общие отчёты, секции и реестры продаж | 36 | 36 | 7 | 17 | [матрица](01_matrix.md#d04) |

### P · Поиск, анализ и проверка

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [P01](01_catalog_p.md#p01) | Поиск, команды и голосовой помощник Pulse | 26 | 26 | 10 | 22 | [матрица](01_matrix.md#p01) |
| [P02](01_catalog_p.md#p02) | Очередь проверки и пакетная обработка Pulse | 5 | 5 | 1 | 7 | [матрица](01_matrix.md#p02) |
| [P03](01_catalog_p.md#p03) | ИИ-аналитика и отчёты | 10 | 10 | 7 | 12 | [матрица](01_matrix.md#p03) |

### F · Финансовый контур

| Код | Область | Файлов | Из main | Вход | Выход | Связи |
| --- | --- | --- | --- | --- | --- | --- |
| [F00](01_catalog_f.md#f00) | Финансы, навигация, API, политика, календарь и синхронизация | 19 | 19 | 20 | 23 | [матрица](01_matrix.md#f00) |
| [F01](01_catalog_f.md#f01) | Денежный журнал и счета | 9 | 9 | 1 | 3 | [матрица](01_matrix.md#f01) |
| [F02](01_catalog_f.md#f02) | Приём платежей, кассовые смены и год кассы | 10 | 10 | 5 | 12 | [матрица](01_matrix.md#f02) |
| [F03](01_catalog_f.md#f03) | Банк, выписки и сверка | 9 | 9 | 1 | 3 | [матрица](01_matrix.md#f03) |
| [F04](01_catalog_f.md#f04) | Сотрудники, начисления и зарплата | 15 | 15 | 2 | 5 | [матрица](01_matrix.md#f04) |
| [F05](01_catalog_f.md#f05) | Закупки, согласование и бюджет | 15 | 15 | 3 | 7 | [матрица](01_matrix.md#f05) |
| [F06](01_catalog_f.md#f06) | Подотчёт, ТМЦ, акты и документы | 35 | 35 | 9 | 11 | [матрица](01_matrix.md#f06) |
| [F07](01_catalog_f.md#f07) | Финансовые задачи, обязательства и напоминания | 7 | 7 | 2 | 8 | [матрица](01_matrix.md#f07) |
| [F08](01_catalog_f.md#f08) | Финансовые отчёты и аналитика РСО | 13 | 13 | 1 | 4 | [матрица](01_matrix.md#f08) |
| [F09](01_catalog_f.md#f09) | Годовая финансово-хозяйственная деятельность | 6 | 6 | 1 | 5 | [матрица](01_matrix.md#f09) |
| [F10](01_catalog_f.md#f10) | Годовая отчётность и комплекты | 9 | 9 | 1 | 5 | [матрица](01_matrix.md#f10) |
| [F11](01_catalog_f.md#f11) | Годовой отчёт УК по дому | 3 | 3 | 1 | 3 | [матрица](01_matrix.md#f11) |

## Как перепроверить результат

1. На снимке `784e49c273` сопоставить список `git ls-tree -r --name-only HEAD -- lib pubspec.yaml` и [реестр](01_files.md). Сверить содержимое по SHA-256. Каждый J-идентификатор указывает на единственную запись каталога.
2. В деревьях Dart раскрыть относительные URI относительно исходного пути, а `package:teploservice_flutter/` относительно `lib/`. У каждой части сверить обратное соответствие владельцу. Для графа считать направление от импортёра к цели. Включить условные и отложенные ветви. Для N и W поочерёдно заменить базовую цель единственной подходящей альтернативой.
3. Свернуть пары файлов по кодам областей из реестра. Дедупликация выполняется по путям файлов до агрегирования. Для взаимной достижимости пересечь прямой и обратный обходы из одной вершины, затем повторять на оставшихся вершинах.
4. Отдельно получить разрешённые SimpleIdentifier и NamedType внутри кода, включая аннотации, за исключением директив импорта и экспорта, комментариев, параметров и локальных переменных. Для внешнего по отношению к файлу символа используется исходный файл первого фрагмента базового элемента. Матрица R считается по файлам объявления и обращения. Одна ссылка может вести к типу без прямого импорта его файла.

Граница проверки — статические связи клиента. Включение кода в конкретную сборку, авторизация на сервере, поведение устройств и исполнение каждой ветви здесь не проверялись. Тестовые ссылки вынесены отдельно и не меняют знаменатель в 831 файл. Репозитории сервера, нативные проекты, ресурсы и файлы тестов не включены в эти 100%.
