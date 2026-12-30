# Этап 1. Точки запуска Flutter и границы графа

Срез `784e49c2734164c09f3b37bc73c765685fdbd0a3`. В `lib/` найден один `main()`, один `runApp()` и один обработчик с `@pragma('vm:entry-point')`. Добавление фонового обработчика к корню приложения не меняет множество достижимых библиотек.

## Что посчитано

| Область | Библиотеки | Файлы `part of` | Всего файлов |
|---|---:|---:|---:|
| Все отслеживаемые Git файлы в `lib/` | 698 | 132 | 830 |
| Есть направленный путь от `lib/main.dart`, включая сам корень | 688 | 130 | 818 |
| Нет пути от корня | 10 | 2 | 12 |
| Дополнительно покрывает импорт из тестов | 4 | 0 | 4 |

Строка про тесты — подмножество предыдущей. Статический обход идёт от исходного файла по локальным `import`, `export` и `part`. Относительные пути разрешаются от каталога файла, `package:teploservice_flutter/` соответствует `lib/` по `pubspec.yaml:1`. Обратная директива `part of` определяет принадлежность части. Учтены все платформенные ветви, например `lib/database/connection.dart:2–5`, и все три отложенных импорта `lib/screens/web_modules.dart:6–8` с `loadLibrary` на строках 18, 36, 61. Внешние пакеты, SDK и нативные файлы в числитель и знаменатель не входят.

Результат сверён с привязками символов в телах всех 830 файлов. Из 818 файлов нет привязки к оставшимся 12. Путь означает наличие зависимости на уровне исходных файлов. По нему нельзя установить, выполняется ли конкретная функция на устройстве, входит ли класс в конкретную сборку или видит ли пользователь экран.

## Запуск приложения

В `lib/main.dart:77–120` функция `main` поднимает Flutter binding, восстанавливает организацию, настраивает кэши, окно и сервер. Строки 121–131 передают в `runApp` дерево `ProviderScope → MyApp`. В `_MyAppState.build` выбор сессии запускает `_initializeSyncPipeline` (1067–1086), затем строится `MaterialApp` (1090). В `_getHome` (1120–1139) указаны ожидание, `MapScreen` и `LoginScreen`.

| Платформа | Регистрация в исходниках приложения |
|---|---|
| Android | `android/app/src/main/AndroidManifest.xml:26,43–44` задаёт `.MainActivity` для MAIN/LAUNCHER. `android/app/src/main/kotlin/com/example/teploservice_flutter/MainActivity.kt:13–18` наследует `FlutterActivity` и вызывает `super.configureFlutterEngine`. |
| iOS | `ios/Runner/AppDelegate.swift:97–123` содержит `@main` и `didInitializeImplicitFlutterEngine`. `ios/Runner/SceneDelegate.swift:15–31` принимает события подключения сцены и продолжения пользовательской активности. |
| macOS | `macos/Runner/AppDelegate.swift:4` содержит `@main`. `macos/Runner/MainFlutterWindow.swift:6–11` создаёт `FlutterViewController` и регистрирует плагины. |
| Windows | `windows/runner/main.cpp:37,13–18` содержит `wWinMain`, создание `DartProject` и передачу аргументов. `windows/runner/flutter_window.cpp:23–31` создаёт контроллер и регистрирует плагины. |
| Linux | `linux/runner/main.cc:3` запускает приложение. `linux/runner/my_application.cc:57–61,76` задаёт проект, аргументы, представление и регистрацию плагинов. |
| Web | `web/index.html:204` подключает `web/flutter_bootstrap.js:5` с `_flutter.loader.load`. Отдельно `web/index.html:198–202` регистрирует `web/offline_sw.js:29,64,70,76` для событий install, message, activate, fetch. |

В проверенных оболочках не найдено переопределение имени запускаемой Dart-функции. Передача аргументов в Windows и Linux сохраняет выбор точки входа.

## Входящие события и фоновая обработка

**Android FCM.** В `lib/main.dart:45,776–783` приложение подключает `mobilePushServiceProvider` и вызывает `start`. В `lib/services/mobile_push_service.dart:18,34–45,326,348` провайдер выбирает `_AndroidPush.tokens` на Android. При наличии параметров Firebase запускается `_initialize` (246–255, 222–230), где `FirebaseMessaging.onBackgroundMessage` получает `handleBackgroundLocationMessage`. Зависимости Firebase указаны в `pubspec.yaml:62–63`.

В `lib/services/work_location_device.dart:122–129` обработчик с `vm:entry-point` передаёт `ping_location` в `handleWorkLocationRequest(background: true)`. Из этой библиотеки по локальным импортам (11–12) достижимы вместе с ней восемь библиотек. Под `lib/services/` это `work_location_device.dart` и `secure_storage_service.dart`, под `lib/utils/` это `app_logger.dart`, `constants.dart`, `platform_info.dart`, `platform_info_io.dart`, `platform_info_web.dart`, `secure_http.dart`. Обе платформенные ветви учтены по `lib/utils/platform_info.dart:2–3`.

| Источник события | Связь с работающим приложением |
|---|---|
| FCM при открытии и на переднем плане | `lib/services/mobile_push_service.dart:183–195,226–230,272` связывает `onMessageOpenedApp` и `getInitialMessage` с `_open`, `onMessage` с `_show`, обновление токена с `onTokenRefresh`. Запрос геопозиции также приходит через `lib/services/realtime_service.dart:605`. |
| iOS APNs | `ios/Runner/AppDelegate.swift:129–135,216,271–274,295–306` и `ios/Runner/SceneDelegate.swift:24–26` → `pulse/apns`, `pulse/notification_opens` → `apnsTokens`, `_iosOpens` в `lib/services/mobile_push_service.dart:41–43,94–103,119–123`. Обе мобильные платформы передают открытия в `_openPush` через `lib/main.dart:778–780,587`. |
| iOS, фоновый запрос геопозиции | `ios/Runner/AppDelegate.swift:261–268` вызывает нативный `WorkLocation.receive` в `ios/Runner/WorkLocation.swift:277`. Из Dart в этот же механизм ведёт `pulse/work_location` в `lib/services/work_location_device.dart:14,136–138` и `ios/Runner/WorkLocation.swift:201`. |
| iOS Spotlight | `ios/Runner/SceneDelegate.swift:21–31,45–69` передаёт `open` через `pulse/advance_search`. `lib/screens/map_screen.dart:15,4520` подключает `AdvanceSpotlight`. В `lib/finance/advances/assist_spotlight.dart:20–30,48,61–71,79–94,99–103` зарегистрирован обработчик, читается сохранённый ключ через `take`, при закрытии обработчик снимается. |
| Windows, события уведомлений | `windows/runner/desktop_notifications.cpp:129,215–223,251–257` → `com.teploservice/desktop_notifications` → `lib/services/windows_notification_service.dart:53–55,99–111,378`. Событие `failed` обновляет состояние, `activated` передаёт данные в `onOpen`. В `lib/main.dart:790–811` это вызов `_openPush`. |

Итого в собственном Dart-коде два входящих `EventChannel` и два `MethodChannel` с зарегистрированным `setMethodCallHandler`. Отдельно проверены каналы вызовов из Dart без собственного входящего обработчика в `lib/services/mobile_push_service.dart:70,106`, `lib/services/work_location_device.dart:14`, `lib/services/ios_updates.dart:9`, `lib/services/native_installer_io.dart:11`, `lib/services/wns_push_service.dart:22` и `lib/widgets/auto_dismiss_scaffold_messenger.dart:172`.

Регистрации внутри уже запущенной сессии включают Flutter lifecycle (`lib/main.dart:369,449`), изменения сети (`lib/providers/connectivity_provider.dart:13`, `lib/services/server_reachability_service.dart:210`), диктовку (`lib/services/incident_dictation.dart:92–95,105–115`), аудио (`lib/widgets/whatsapp_audio.dart:147,202–217`), приём файлов (`lib/widgets/receipt_file_drop_zone.dart:211,261`, `lib/screens/receipt_reconcile_screen.dart:265,751`) и печать (`lib/services/print_service.dart:389,404,631,660`, `lib/widgets/private_document_viewer.dart:203`). Эти подписки не добавляют корень к обходу. Внутренние реализации плагинов вне репозитория не исследовались.

## Исполнители задач

| Место вызова | Функция или регистрация |
|---|---|
| `lib/main.dart:382–397` | Подписки `ref.listenManual` вызывают `start` и `stop` экземпляров `SyncWorker` и `OutboxSyncService`. |
| `lib/database/connection.dart:2–5` | В `lib/database/connection_native.dart:25` передан `setup` для `NativeDatabase.createInBackground`. В `lib/database/connection_web.dart:10–13` для `WasmDatabase.open` задан `web/drift_worker.js`. |
| `lib/services/full_dump_platform_native.dart:59,62` и `lib/utils/platform_info_io.dart:201,126` | Два вызова `Isolate.run` делегируют работу `_verifySnapshot` и `_revealFileWin32Sync`. |
| `lib/finance/finance_vault_native.dart:124,144` | `compute` с `_open` и `_seal` на строках 57 и 43. |
| `lib/screens/local_address_compare_screen.dart:82,120–126,140` | `compute` с `readAddressTable`, замыканием над `compareLocalAddresses` и `exportLocalMatches` из `lib/services/local_address_compare.dart:135,560,620`. |
| `lib/services/local_report_exports.dart:107,164` | При числе строк свыше 1000 `compute` получает `_register`. |
| `lib/management_registry/gis_report_screen.dart:895,428` | `compute` получает `registryGisCsv`. |

Все семь вызовов `compute` и оба `Isolate.run` используют статически связанные функции. В `lib/` не найдены прямые `Isolate.spawn`, `spawnUri` или регистрация callback по дескриптору через `PluginUtilities`.

## Проверка десяти библиотек без пути от корня

В таблице пути даны относительно `lib/`. Проверены входящие директивы, привязки публичных символов и регистрации выше.

| Библиотека и объявления | Откуда ведёт путь в пределах `lib/` |
|---|---|
| `models/auth_user.dart:7` — `AuthUser` | Нет импорта. Строки 4, 51–52 связывают модель с её собственной частью `models/auth_user.g.dart:3,9,27`. |
| `models/payment_document_models.dart:6,175,196` — `PaymentDocument`, `ImportResult`, `ImportStatistics` | Нет импорта. Часть подключена на строке 3, обратная директива в `models/payment_document_models.g.dart:3`. У `ImportResult` в `services/data_import_service.dart:79,131,177,193` своё объявление. |
| `screens/main_tabs_screen.dart:15,164` — `MainTabsScreen`, `PlaceholderScreen` | Нет входящей ссылки. Выбор стартового экрана находится в `main.dart:1124–1139`. |
| `screens/management_company_list_screen.dart:13` — `ManagementCompanyListScreen` | Нет входящей ссылки из `lib/`. Сам импортирует провайдеры, карточку и форму на строках 5, 10–11. |
| `screens/management_company_detail_screen.dart:14` — `ManagementCompanyDetailScreen` | Список вызывает конструктор в `screens/management_company_list_screen.dart:83`. |
| `screens/management_company_form_screen.dart:14` — `ManagementCompanyFormScreen` | Вызовы в `screens/management_company_list_screen.dart:92,284` и `screens/management_company_detail_screen.dart:111`. |
| `providers/management_company_providers.dart:49,55` — `managementCompaniesProvider`, `managementCompanyDetailProvider` | Импорты в `screens/management_company_list_screen.dart:5` и `screens/management_company_detail_screen.dart:7`. Первый провайдер читается в списке на строке 156, карточка инвалидирует его на строках 115, 134. Для второго внешнее обращение найдено в тесте. |
| `widgets/account_update_options_card.dart:14` — `AccountUpdateOptionsCard` | Нет входящей ссылки. |
| `widgets/map_markers.dart:4,78` — `BoilerHouseMarkerWidget`, `LocationMarkerWidget` | Нет входящей ссылки. |
| `widgets/permission_gate.dart:19,77–83` — `PermissionGate`, `PermissionGateExtension.requiresPermission` | Расширение создаёт виджет в той же библиотеке. Вызов на строке 75 находится в документации. Внешних вызовов не найдено. |

**Вне продуктового графа.** Дополнительно проверены директивы в 445 Dart-файлах `test/`, одном `integration_test/` и трёх `tool/`. Четыре прямых импорта из трёх тестовых файлов добавляют две библиотеки и через них ещё две.

- `test/offline/all_menu_items_offline_smoke_test.dart:46,159` импортирует и создаёт `ManagementCompanyListScreen`.
- `test/realtime/company_live_read_test.dart:6,56,98` импортирует и использует оба провайдера.
- `test/realtime/loopback_e2e.dart:18,20,299,391,497` использует список и `managementCompaniesProvider`.

В `test/` найдено 436 объявлений `main`. Дополнительные запуски определены в `integration_test/address_matcher_test.dart:58`, `tool/house_billing_e2e_test.dart:453`, `tool/eval_pulse_intent.dart:30`, `tool/eval_pulse_report.dart:70`. Тесты и сборки не запускались. Карта фиксирует границы зависимостей без оценки пригодности к удалению.
