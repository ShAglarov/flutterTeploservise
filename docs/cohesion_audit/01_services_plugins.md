# Этап 1. Внешние зависимости и платформенные адаптеры

[Карта сервисов](01_services.md) · [Модули](01_services_modules.md)

В `pubspec.yaml:10` объявлено 50 зависимостей приложения. Прямые директивы в `lib/` ссылаются на 47 имён пакетов. Единица подсчёта — уникальный Dart-файл, несколько импортов подбиблиотек одного пакета в нём учитываются один раз. В последнем столбце дано до трёх примеров из разных файлов. Ноль означает отсутствие прямой директивы Dart в этой области. Подключение нативной библиотеки при сборке таким подсчётом не определяется.

| Зависимость | Манифест | Назначение | Файлов | Директивы в приложении |
|---|---|---|---:|---|
| `flutter` `Flutter SDK` | `pubspec.yaml:11` | Базовые API приложения, виджеты и каналы платформы | 477 | `lib/database/connection_web.dart:3`, `lib/main.dart:3`, `lib/providers/cached_tile_provider.dart:5` |
| `flutter_localizations` `Flutter SDK` | `pubspec.yaml:13` | Локализация приложения | 1 | `lib/main.dart:5` |
| `cupertino_icons` `^1.0.8` | `pubspec.yaml:16` | Набор значков | 0 | — |
| `dio` `^5.9.1` | `pubspec.yaml:17` | Сетевые клиенты, параметры и перехватчики запросов | 209 | `lib/providers/ai_analytics_provider.dart:1`, `lib/providers/auth_providers.dart:4`, `lib/providers/cached_tile_provider.dart:2` |
| `web_socket_channel` `^3.0.3` | `pubspec.yaml:18` | Соединение и потоки WebSocket | 4 | `lib/services/realtime_service.dart:6`, `lib/utils/ws_connector.dart:1`, `lib/utils/ws_connector_io.dart:1` |
| `flutter_riverpod` `^3.2.1` | `pubspec.yaml:19` | Провайдеры, подписки и область приложения | 361 | `lib/database/database.dart:1`, `lib/database/offline_identity.dart:6`, `lib/main.dart:6` |
| `riverpod_annotation` `^4.0.2` | `pubspec.yaml:20` | Аннотации генерации провайдеров | 8 | `lib/providers/activity_providers.dart:1`, `lib/providers/auth_providers.dart:5`, `lib/providers/chat_providers.dart:7` |
| `json_annotation` `^4.11.0` | `pubspec.yaml:21` | Аннотации сериализации | 10 | `lib/models/activity_models.dart:1`, `lib/models/api_models.dart:1`, `lib/models/auth_user.dart:1` |
| `flutter_secure_storage` `^10.0.0` | `pubspec.yaml:22` | Хранилище appSecureStorage | 1 | `lib/services/secure_storage_service.dart:3` |
| `flutter_map` `^7.0.2` | `pubspec.yaml:23` | Карта и слои | 8 | `lib/providers/cached_tile_provider.dart:8`, `lib/utils/heating_network_styles.dart:10`, `lib/screens/map_screen.dart:11` |
| `flutter_map_cache` `^2.1.2` | `pubspec.yaml:24` | Кэшированный провайдер тайлов | 1 | `lib/providers/cached_tile_provider.dart:7` |
| `dio_cache_interceptor` `^4.1.0` | `pubspec.yaml:25` | Интерфейс кэша тайлов | 1 | `lib/providers/cached_tile_provider.dart:3` |
| `http_cache_hive_store` `^5.1.1` | `pubspec.yaml:26` | Хранилище тайлов | 1 | `lib/providers/cached_tile_provider.dart:4` |
| `latlong2` `^0.9.1` | `pubspec.yaml:27` | Географические координаты | 18 | `lib/providers/network_editor_controller.dart:16`, `lib/repositories/sync_repository.dart:17`, `lib/services/boiler_house_service.dart:4` |
| `geolocator` `^14.0.2` | `pubspec.yaml:28` | Разрешения и получение позиции | 5 | `lib/services/work_location_device.dart:8`, `lib/utils/media_permission_helper.dart:3`, `lib/screens/map_screen.dart:12` |
| `uuid` `^4.5.1` | `pubspec.yaml:29` | Генерация идентификаторов | 46 | `lib/providers/chat_providers.dart:8`, `lib/providers/incident_form_controller.dart:5`, `lib/providers/network_editor_controller.dart:17` |
| `crypto` `^3.0.6` | `pubspec.yaml:30` | Хеширование данных | 16 | `lib/database/offline_identity.dart:3`, `lib/services/full_dump_platform_native.dart:7`, `lib/services/full_dump_platform_stub.dart:5` |
| `freezed_annotation` `^3.1.0` | `pubspec.yaml:31` | Аннотации моделей | 2 | `lib/providers/incident_form_state.dart:1`, `lib/screens/incident_form_screen.dart:2` |
| `drift` `^2.31.0` | `pubspec.yaml:32` | База, запросы и потоки таблиц | 16 | `lib/database/connection.dart:1`, `lib/database/connection_native.dart:2`, `lib/database/connection_web.dart:1` |
| `sqlite3_flutter_libs` `^0.5.0` | `pubspec.yaml:33` | Нативные библиотеки SQLite | 0 | — |
| `path_provider` `^2.1.5` | `pubspec.yaml:34` | Системные каталоги данных, документов и временных файлов | 21 | `lib/database/connection_native.dart:5`, `lib/providers/cached_tile_provider.dart:9`, `lib/services/accounts_bulk_service.dart:7` |
| `path` `^1.9.1` | `pubspec.yaml:35` | Составление путей | 14 | `lib/database/connection_native.dart:4`, `lib/services/accounts_bulk_service.dart:6`, `lib/services/address_matcher_service.dart:6` |
| `connectivity_plus` `^6.1.0` | `pubspec.yaml:36` | Интерфейсы подключения и события смены сети | 4 | `lib/providers/auth_providers.dart:3`, `lib/providers/connectivity_provider.dart:1`, `lib/services/offline_tile_warmer.dart:5` |
| `intl` `^0.20.2` | `pubspec.yaml:37` | Локальное форматирование | 30 | `lib/services/incident_print_pdf.dart:4`, `lib/utils/action_log_format.dart:1`, `lib/utils/finance_audit.dart:1` |
| `flutter_slidable` `^4.0.3` | `pubspec.yaml:38` | Действия со строками списка | 3 | `lib/screens/incident_list_screen.dart:3`, `lib/screens/map_screen.dart:88`, `lib/screens/server_list_screen.dart:3` |
| `image_picker` `^1.1.2` | `pubspec.yaml:39` | Выбор и съёмка изображений | 11 | `lib/utils/upload_file.dart:6`, `lib/finance/purchases/documents.dart:10`, `lib/screens/profile_screen.dart:6` |
| `window_manager` `^0.5.1` | `pubspec.yaml:40` | Управление окном приложения | 1 | `lib/utils/platform_info_io.dart:6` |
| `windows_notification` `^1.1.2` | `pubspec.yaml:41` | Пакет уведомлений Windows | 0 | — |
| `url_launcher` `^6.3.1` | `pubspec.yaml:42` | Открытие ссылок и приложений | 19 | `lib/services/ios_updates.dart:4`, `lib/screens/debt_notices_screen.dart:14`, `lib/screens/legal_info_screen.dart:5` |
| `cached_network_image` `^3.4.1` | `pubspec.yaml:43` | Загрузка и кэширование изображений | 4 | `lib/screens/profile_screen.dart:7`, `lib/screens/settings_screen.dart:9`, `lib/widgets/user_avatar_widget.dart:2` |
| `flutter_cache_manager` `^3.4.1` | `pubspec.yaml:47` | Управление кэшем аватаров | 1 | `lib/services/avatar_cache_service.dart:1` |
| `shared_preferences` `^2.3.0` | `pubspec.yaml:48` | Настройки, курсор и локальные значения | 15 | `lib/database/offline_identity.dart:7`, `lib/providers/incident_card_settings.dart:5`, `lib/services/chat_hidden_users_service.dart:3` |
| `device_info_plus` `^11.3.3` | `pubspec.yaml:49` | Характеристики устройства | 1 | `lib/services/device_id_service.dart:1` |
| `file_picker` `^11.0.3` | `pubspec.yaml:50` | Выбор и сохранение файлов | 48 | `lib/services/ai_record_export.dart:4`, `lib/services/file_export_helper.dart:5`, `lib/services/pulse_microphone.dart:4` |
| `share_plus` `^12.0.2` | `pubspec.yaml:51` | Системная отправка файлов | 6 | `lib/services/file_export_helper.dart:7`, `lib/services/house_incidents_pdf_service.dart:9`, `lib/screens/activity_monitor_screen.dart:10` |
| `archive` `^4.0.9` | `pubspec.yaml:54` | Архивы, упаковка документов и данных | 6 | `lib/services/ai_report_export.dart:4`, `lib/services/full_dump_platform_native.dart:6`, `lib/services/full_dump_platform_stub.dart:4` |
| `xml` `^6.6.1` | `pubspec.yaml:55` | Чтение таблиц при сопоставлении адресов | 1 | `lib/services/local_address_compare.dart:5` |
| `pdf` `^3.12.0` | `pubspec.yaml:56` | Построение PDF | 16 | `lib/services/ai_record_export.dart:7`, `lib/services/ai_report_pdf.dart:4`, `lib/services/house_incidents_pdf_service.dart:7` |
| `printing` `^5.14.2` | `pubspec.yaml:57` | Печать, предпросмотр и растеризация | 7 | `lib/services/print_service.dart:7`, `lib/finance/journal/forms.dart:9`, `lib/finance/payroll/screens.dart:9` |
| `qr_flutter` `^4.1.0` | `pubspec.yaml:58` | Отображение QR | 6 | `lib/utils/pdf_qr.dart:4`, `lib/screens/cashier_detail/cashier_receipt_dialog.dart:4`, `lib/screens/receipt_generation_screen.dart:9` |
| `web` `^1.1.1` | `pubspec.yaml:59` | Взаимодействие с браузером | 8 | `lib/services/incident_dictation_web.dart:8`, `lib/services/realtime_cursor_web.dart:1`, `lib/services/sber_connection_http_web.dart:4` |
| `desktop_drop` `^0.8.4` | `pubspec.yaml:60` | Приём перетащенных файлов | 2 | `lib/screens/receipt_reconcile_screen.dart:2`, `lib/widgets/receipt_file_drop_zone.dart:3` |
| `universal_io` `^2.3.1` | `pubspec.yaml:61` | Файловые и системные API | 40 | `lib/database/connection_native.dart:1`, `lib/main.dart:2`, `lib/providers/cached_tile_provider.dart:1` |
| `firebase_core` `^3.15.2` | `pubspec.yaml:62` | Инициализация Firebase | 1 | `lib/services/mobile_push_service.dart:5` |
| `firebase_messaging` `^15.2.10` | `pubspec.yaml:63` | Токены и события FCM | 2 | `lib/services/mobile_push_service.dart:6`, `lib/services/work_location_device.dart:5` |
| `speech_to_text` `^7.4.0` | `pubspec.yaml:64` | Диктовка текста | 2 | `lib/services/incident_dictation.dart:5`, `lib/services/incident_dictation_web.dart:5` |
| `record` `^6.2.0` | `pubspec.yaml:65` | Запись аудио | 1 | `lib/services/pulse_microphone.dart:6` |
| `video_player` `^2.10.1` | `pubspec.yaml:66` | Воспроизведение видео | 3 | `lib/widgets/chat_media_io.dart:6`, `lib/widgets/chat_media_web.dart:5`, `lib/widgets/incident_detail/chat_player.dart:4` |
| `audioplayers` `^6.7.1` | `pubspec.yaml:67` | Воспроизведение звука | 3 | `lib/widgets/chat_media_io.dart:3`, `lib/widgets/chat_media_web.dart:4`, `lib/widgets/whatsapp_audio.dart:3` |
| `fl_chart` `^1.3.2` | `pubspec.yaml:68` | Графики результатов Pulse | 1 | `lib/widgets/pulse_query/result_chart.dart:3` |

## Каналы Flutter

[Нативные регистрации и потребители ресурсов](01_native_assets.md) показывают связи, которые отсутствуют в прямых импортах Dart, в том числе для sqlite3_flutter_libs и windows_notification.

Имена каналов и места создания на стороне Dart.

| Канал | Тип | Файл |
|---|---|---|
| `pulse/advance_search` | `MethodChannel` | `lib/finance/advances/assist_spotlight.dart:20` |
| `pulse/ios_updates` | `MethodChannel` | `lib/services/ios_updates.dart:9` |
| `pulse/apns_settings` | `MethodChannel` | `lib/services/mobile_push_service.dart:70` |
| `pulse/apns` | `EventChannel` | `lib/services/mobile_push_service.dart:95` |
| `pulse/notifications` | `MethodChannel` | `lib/services/mobile_push_service.dart:106` |
| `pulse/notification_opens` | `EventChannel` | `lib/services/mobile_push_service.dart:120` |
| `pulse/installer` | `MethodChannel` | `lib/services/native_installer_io.dart:11` |
| `com.teploservice/desktop_notifications` | `MethodChannel` | `lib/services/windows_notification_service.dart:53` |
| `com.teploservice/wns` | `MethodChannel` | `lib/services/wns_push_service.dart:22` |
| `pulse/work_location` | `MethodChannel` | `lib/services/work_location_device.dart:14` |
| `pulse/accessibility` | `MethodChannel` | `lib/widgets/auto_dismiss_scaffold_messenger.dart:172` |

## Условные импорты и экспорты

Базовый и альтернативный URI разрешены относительно файла с директивой. Сюда входят платформенные подстановки экранов, если они меняют связанную библиотеку.

| Директива | По умолчанию | Условие | Ветвь |
|---|---|---|---|
| `lib/database/connection.dart:2` | `lib/database/connection_native.dart` | `dart.library.js_interop` | `lib/database/connection_web.dart` |
| `lib/finance/finance_vault.dart:5` | `lib/finance/finance_vault_memory.dart` | `dart.library.io` | `lib/finance/finance_vault_native.dart` |
| `lib/management_registry/management_registry_screen.dart:13` | `lib/screens/address_compare_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/providers/app_update_provider.dart:5` | `lib/services/native_installer_stub.dart` | `dart.library.io` | `lib/services/native_installer_io.dart` |
| `lib/screens/announcement_editor_screen.dart:13` | `lib/screens/whatsapp_broadcast_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/announcements_management_screen.dart:12` | `lib/screens/whatsapp_broadcast_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/debt_notices_screen.dart:31` | `lib/screens/whatsapp_broadcast_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/debt_recovery_guide_screen.dart:11` | `lib/screens/reports_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/import_center/import_center_screen.dart:46` | `lib/screens/address_compare_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/map_screen.dart:29` | `lib/screens/reports_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/map_screen.dart:35` | `lib/utils/reload_map_stub.dart` | `dart.library.js_interop` | `lib/utils/reload_map_web.dart` |
| `lib/screens/settings_screen.dart:84` | `lib/screens/whatsapp_broadcast_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/settings_screen.dart:89` | `lib/screens/reports_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/screens/settings_screen.dart:102` | `lib/screens/address_compare_screen.dart` | `dart.library.js_interop` | `lib/screens/web_modules.dart` |
| `lib/services/full_dump_service.dart:13` | `lib/services/full_dump_platform_stub.dart` | `dart.library.io` | `lib/services/full_dump_platform_native.dart` |
| `lib/services/incident_dictation.dart:8` | `lib/services/incident_dictation_stub.dart` | `dart.library.js_interop` | `lib/services/incident_dictation_web.dart` |
| `lib/services/installer_downloads.dart:8` | `lib/services/installer_http_web.dart` | `dart.library.io` | `lib/services/installer_http_io.dart` |
| `lib/services/realtime_transport.dart:13` | `lib/services/realtime_cursor.dart` | `dart.library.js_interop` | `lib/services/realtime_cursor_web.dart` |
| `lib/services/sber_connection_service.dart:11` | `lib/services/sber_connection_http_io.dart` | `dart.library.js_interop` | `lib/services/sber_connection_http_web.dart` |
| `lib/utils/io_error_checks.dart:1` | `lib/utils/io_error_checks_io.dart` | `dart.library.js_interop` | `lib/utils/io_error_checks_web.dart` |
| `lib/utils/platform_info.dart:2` | `lib/utils/platform_info_io.dart` | `dart.library.js_interop` | `lib/utils/platform_info_web.dart` |
| `lib/utils/private_doc_web_viewer.dart:1` | `lib/utils/private_doc_web_viewer_stub.dart` | `dart.library.js_interop` | `lib/utils/private_doc_web_viewer_web.dart` |
| `lib/utils/web_download.dart:2` | `lib/utils/web_download_io.dart` | `dart.library.js_interop` | `lib/utils/web_download_web.dart` |
| `lib/utils/web_print.dart:3` | `lib/utils/web_print_io.dart` | `dart.library.js_interop` | `lib/utils/web_print_web.dart` |
| `lib/utils/ws_connector.dart:2` | `lib/utils/ws_connector_io.dart` | `dart.library.js_interop` | `lib/utils/ws_connector_web.dart` |
| `lib/widgets/incident_detail/chat_player.dart:6` | `lib/widgets/chat_media_io.dart` | `dart.library.js_interop` | `lib/widgets/chat_media_web.dart` |
| `lib/widgets/native_update_panel.dart:9` | `lib/services/native_installer_stub.dart` | `dart.library.io` | `lib/services/native_installer_io.dart` |
| `lib/widgets/whatsapp_audio.dart:13` | `lib/widgets/chat_media_io.dart` | `dart.library.js_interop` | `lib/widgets/chat_media_web.dart` |

## Конфигурация сборки

Раздел `pubspec.yaml:70` задаёт зависимости разработки. Генераторы Riverpod, JSON, Freezed и Drift объявлены в `pubspec.yaml:78`, `pubspec.yaml:79`, `pubspec.yaml:81` и `pubspec.yaml:82`. Настройки значков начинаются в `pubspec.yaml:86`, Flutter в `pubspec.yaml:101`, MSIX в `pubspec.yaml:114`.
