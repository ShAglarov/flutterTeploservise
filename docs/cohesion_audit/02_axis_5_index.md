# 02.5 · Проверка состояний и уведомлений по файлам

[К выводам оси](02_axis_5.md) · [К полной описи](01_inventory_and_map.md)

Каждый индекс J ведёт к декларациям файла. Выписаны номера строк внутри файла. Столбец перехватов включает пустые тела и одиночные возвраты. Несколько совпадений на одной строке сохранены. Прочерк означает отсутствие указанной конструкции в AST. Виджет может быть в общем компоненте, обработчик — уровнем выше.

| Столбец | Коды с общим числом мест |
| --- | --- |
| Ошибки | `1` `catchError` × 22 · `2` `ErrorMessageMapper.map` × 125 · `3` `financeError` × 75 |
| Уведомления | `4` `showSnackBar` × 613 · `5` `showGlobalSnack` × 2 · `6` `SnackBarAction` × 23 |
| Состояния | `7` `CircularProgressIndicator` × 382 · `8` `LinearProgressIndicator` × 196 · `9` `CupertinoActivityIndicator` × 0 · `10` `IosEmptyState` × 161 · `11` `OfflineEmptyStateCard` × 3 · `12` `OfflineFreshnessBadge` × 5 · `13` `FutureBuilder` × 34 · `14` `StreamBuilder` × 1 |
| Модальные | `15` `showDialog` × 258 · `16` `showModalBottomSheet` × 136 · `17` `showCupertinoDialog` × 0 · `18` `showAdaptiveDialog` × 0 |

Далее формат «код → строки». Учтены явные вызовы по синтаксическому имени и создание экземпляров. Одинаковое имя у разных классов может совпасть. Вызовы обёрток учитываются в их определении, повторное отображение не умножает числа. Вложенные блоки catch посчитаны раздельно.
## [A01](01_catalog_a.md#a01) · 27 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J199](01_catalog_a.md#j199) | [`lib/models/api_models.dart`](../../lib/models/api_models.dart) | — | — | — | — | — | — | — |
| [J200](01_catalog_a.md#j200) | [`lib/models/api_models.g.dart`](../../lib/models/api_models.g.dart) | — | — | — | — | — | — | — |
| [J201](01_catalog_a.md#j201) | [`lib/models/auth_user.dart`](../../lib/models/auth_user.dart) | — | — | — | — | — | — | — |
| [J202](01_catalog_a.md#j202) | [`lib/models/auth_user.g.dart`](../../lib/models/auth_user.g.dart) | — | — | — | — | — | — | — |
| [J227](01_catalog_a.md#j227) | [`lib/models/permission_key.dart`](../../lib/models/permission_key.dart) | — | — | — | — | — | — | — |
| [J235](01_catalog_a.md#j235) | [`lib/models/user_role.dart`](../../lib/models/user_role.dart) | — | — | — | — | — | — | — |
| [J242](01_catalog_a.md#j242) | [`lib/providers/auth_providers.dart`](../../lib/providers/auth_providers.dart) | 204, 221, 256, 497, 530, 548 | 256, 530, 548 | 221 | 1 → 88, 159<br>2 → 507 | — | — | — |
| [J243](01_catalog_a.md#j243) | [`lib/providers/auth_providers.g.dart`](../../lib/providers/auth_providers.g.dart) | — | — | — | — | — | — | — |
| [J271](01_catalog_a.md#j271) | [`lib/providers/user_presence_provider.dart`](../../lib/providers/user_presence_provider.dart) | 81, 144, 176, 194, 305, 349, 434, 447, 493 | 81, 176, 305, 349, 434 | — | 2 → 149, 202 | — | — | — |
| [J279](01_catalog_a.md#j279) | [`lib/screens/account_deletion_screen.dart`](../../lib/screens/account_deletion_screen.dart) | 114, 119 | 114 | — | — | — | 7 → 351 | — |
| [J344](01_catalog_a.md#j344) | [`lib/screens/login_screen.dart`](../../lib/screens/login_screen.dart) | 554 | — | — | — | 4 → 91, 545, 556, 867, 895 | 7 → 955 | 16 → 106 |
| [J362](01_catalog_a.md#j362) | [`lib/screens/permission_editor_screen.dart`](../../lib/screens/permission_editor_screen.dart) | 217, 306, 425, 1162 | — | — | — | 4 → 210, 299, 309, 337, 353, 427, 522 | 7 → 478, 752, 772, 1200<br>10 → 603, 780<br>13 → 466 | 15 → 246, 366<br>16 → 441, 458 |
| [J363](01_catalog_a.md#j363) | [`lib/screens/profile_screen.dart`](../../lib/screens/profile_screen.dart) | 57, 170, 182, 301, 729, 838 | — | 57 | — | 4 → 163, 294, 723, 731 | 7 → 191, 237, 415<br>10 → 422 | 15 → 73 |
| [J433](01_catalog_a.md#j433) | [`lib/services/auth_service.dart`](../../lib/services/auth_service.dart) | 66, 73, 90, 129 | 90 | — | — | — | — | — |
| [J434](01_catalog_a.md#j434) | [`lib/services/avatar_cache_service.dart`](../../lib/services/avatar_cache_service.dart) | — | — | — | — | — | — | — |
| [J489](01_catalog_a.md#j489) | [`lib/services/offline_auth_vault_service.dart`](../../lib/services/offline_auth_vault_service.dart) | 235, 245, 398 | — | — | 1 → 254 | — | — | — |
| [J506](01_catalog_a.md#j506) | [`lib/services/permission_service.dart`](../../lib/services/permission_service.dart) | 132, 186, 302, 306, 327, 354, 364 | 132, 364 | — | — | — | — | — |
| [J532](01_catalog_a.md#j532) | [`lib/services/saved_credentials_service.dart`](../../lib/services/saved_credentials_service.dart) | 47 | — | 47 | — | — | — | — |
| [J536](01_catalog_a.md#j536) | [`lib/services/secure_storage_service.dart`](../../lib/services/secure_storage_service.dart) | 87, 98, 111, 129, 131, 133, 153, 156, 159, 172, 174, 176, 217 | 217 | — | — | — | — | — |
| [J544](01_catalog_a.md#j544) | [`lib/services/user_cache_service.dart`](../../lib/services/user_cache_service.dart) | 44, 57, 69, 81 | 81 | 69 | — | — | — | — |
| [J545](01_catalog_a.md#j545) | [`lib/services/user_service.dart`](../../lib/services/user_service.dart) | 328 | — | — | — | — | — | — |
| [J676](01_catalog_a.md#j676) | [`lib/widgets/create_user_sheet.dart`](../../lib/widgets/create_user_sheet.dart) | 853, 1273, 1584 | — | — | — | 4 → 812, 1565 | 7 → 196, 2090 | 16 → 612, 734, 1032, 1506 |
| [J695](01_catalog_a.md#j695) | [`lib/widgets/google_verification_pane.dart`](../../lib/widgets/google_verification_pane.dart) | — | — | — | — | — | 7 → 126 | — |
| [J761](01_catalog_a.md#j761) | [`lib/widgets/logout_confirm.dart`](../../lib/widgets/logout_confirm.dart) | — | — | — | — | — | — | 15 → 14 |
| [J788](01_catalog_a.md#j788) | [`lib/widgets/permission_gate.dart`](../../lib/widgets/permission_gate.dart) | — | — | — | — | — | — | — |
| [J818](01_catalog_a.md#j818) | [`lib/widgets/user_avatar_widget.dart`](../../lib/widgets/user_avatar_widget.dart) | — | — | — | — | — | — | — |
| [J819](01_catalog_a.md#j819) | [`lib/widgets/user_profile_sheet.dart`](../../lib/widgets/user_profile_sheet.dart) | — | — | — | — | — | 7 → 155 | — |

## [A02](01_catalog_a.md#a02) · 8 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J224](01_catalog_a.md#j224) | [`lib/models/organization_models.dart`](../../lib/models/organization_models.dart) | — | — | — | — | — | — | — |
| [J266](01_catalog_a.md#j266) | [`lib/providers/organization_providers.dart`](../../lib/providers/organization_providers.dart) | — | — | — | — | — | — | — |
| [J357](01_catalog_a.md#j357) | [`lib/screens/org_requisites_screen.dart`](../../lib/screens/org_requisites_screen.dart) | 79, 132, 159, 181, 1169 | — | — | 2 → 2072 | 4 → 98 | 7 → 295, 1378<br>10 → 303, 325 | 15 → 108 |
| [J358](01_catalog_a.md#j358) | [`lib/screens/organization_form_screen.dart`](../../lib/screens/organization_form_screen.dart) | 371 | — | — | — | 4 → 228, 270, 367, 376 | 7 → 459, 1264 | — |
| [J359](01_catalog_a.md#j359) | [`lib/screens/organizations_screen.dart`](../../lib/screens/organizations_screen.dart) | — | — | — | 2 → 154 | — | 7 → 146<br>10 → 148, 165, 276 | — |
| [J503](01_catalog_a.md#j503) | [`lib/services/organization_service.dart`](../../lib/services/organization_service.dart) | — | — | — | — | — | — | — |
| [J543](01_catalog_a.md#j543) | [`lib/services/tenant_service.dart`](../../lib/services/tenant_service.dart) | 72, 110, 122 | — | — | — | — | — | — |
| [J782](01_catalog_a.md#j782) | [`lib/widgets/organization_function_selector.dart`](../../lib/widgets/organization_function_selector.dart) | — | — | — | — | — | 7 → 156 | — |

## [A03](01_catalog_a.md#a03) · 15 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J156](01_catalog_a.md#j156) | [`lib/help/accountant_account.dart`](../../lib/help/accountant_account.dart) | — | — | — | — | — | — | — |
| [J157](01_catalog_a.md#j157) | [`lib/help/accountant_guide.dart`](../../lib/help/accountant_guide.dart) | — | — | — | — | — | — | — |
| [J158](01_catalog_a.md#j158) | [`lib/help/accountant_output.dart`](../../lib/help/accountant_output.dart) | — | — | — | — | — | — | — |
| [J159](01_catalog_a.md#j159) | [`lib/help/accountant_setup.dart`](../../lib/help/accountant_setup.dart) | — | — | — | — | — | — | — |
| [J160](01_catalog_a.md#j160) | [`lib/help/accountant_workflow.dart`](../../lib/help/accountant_workflow.dart) | — | — | — | — | — | — | — |
| [J284](01_catalog_a.md#j284) | [`lib/screens/accountant_help_screen.dart`](../../lib/screens/accountant_help_screen.dart) | — | — | — | — | 4 → 116 | 8 → 574 | 16 → 144 |
| [J314](01_catalog_a.md#j314) | [`lib/screens/cashier_help_screen.dart`](../../lib/screens/cashier_help_screen.dart) | — | — | — | — | — | — | — |
| [J342](01_catalog_a.md#j342) | [`lib/screens/legal_info_screen.dart`](../../lib/screens/legal_info_screen.dart) | 41 | — | — | — | 4 → 37, 43, 467, 507 | — | 15 → 490 |
| [J409](01_catalog_a.md#j409) | [`lib/screens/settings/finance_search.dart`](../../lib/screens/settings/finance_search.dart) | — | — | — | — | — | — | — |
| [J411](01_catalog_a.md#j411) | [`lib/screens/settings/settings_catalog.dart`](../../lib/screens/settings/settings_catalog.dart) | — | — | — | — | — | — | — |
| [J412](01_catalog_a.md#j412) | [`lib/screens/settings/settings_category_screen.dart`](../../lib/screens/settings/settings_category_screen.dart) | — | — | — | — | — | — | — |
| [J413](01_catalog_a.md#j413) | [`lib/screens/settings/settings_ios_widgets.dart`](../../lib/screens/settings/settings_ios_widgets.dart) | — | — | — | — | — | — | — |
| [J414](01_catalog_a.md#j414) | [`lib/screens/settings_screen.dart`](../../lib/screens/settings_screen.dart) | 188, 433, 465, 609, 691, 743, 2256, 4122, 4157, 5099, 5112, 5200, 5626, 5704 | 188, 2256 | 4122 | — | 4 → 202, 384, 427, 435, 468, 483, 601, 612, 680, 694, 734, 746, 2260, 3931, 3960, 4073, 4151, 4958, 4987, 5011, 5092, 5105, 5115, 5132, 5135, 5695, 5706<br>6 → 4079 | 7 → 455, 588, 656, 712, 3674, 4186, 5123, 5214<br>10 → 3678, 3770, 5217, 5225 | 15 → 218, 452, 491, 585, 649, 705, 5020, 5633<br>16 → 4725 |
| [J418](01_catalog_a.md#j418) | [`lib/screens/vpn_help_screen.dart`](../../lib/screens/vpn_help_screen.dart) | 64, 80, 95 | 80 | — | — | — | 7 → 375 | — |
| [J556](01_catalog_a.md#j556) | [`lib/utils/app_legal_config.dart`](../../lib/utils/app_legal_config.dart) | — | — | — | — | — | — | — |

## [A04](01_catalog_a.md#a04) · 11 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J191](01_catalog_a.md#j191) | [`lib/models/action_log_models.dart`](../../lib/models/action_log_models.dart) | — | — | — | — | — | — | — |
| [J192](01_catalog_a.md#j192) | [`lib/models/activity_models.dart`](../../lib/models/activity_models.dart) | — | — | — | — | — | — | — |
| [J193](01_catalog_a.md#j193) | [`lib/models/activity_models.g.dart`](../../lib/models/activity_models.g.dart) | — | — | — | — | — | — | — |
| [J237](01_catalog_a.md#j237) | [`lib/providers/action_log_providers.dart`](../../lib/providers/action_log_providers.dart) | — | — | — | — | — | — | — |
| [J238](01_catalog_a.md#j238) | [`lib/providers/activity_providers.dart`](../../lib/providers/activity_providers.dart) | 109 | — | — | — | — | — | — |
| [J239](01_catalog_a.md#j239) | [`lib/providers/activity_providers.g.dart`](../../lib/providers/activity_providers.g.dart) | — | — | — | — | — | — | — |
| [J288](01_catalog_a.md#j288) | [`lib/screens/action_log_list_screen.dart`](../../lib/screens/action_log_list_screen.dart) | 295, 367, 455 | 295 | — | — | — | 7 → 520, 569, 897<br>10 → 863 | 16 → 992 |
| [J289](01_catalog_a.md#j289) | [`lib/screens/activity_monitor_screen.dart`](../../lib/screens/activity_monitor_screen.dart) | 347, 432, 437, 450, 468, 1565, 1576, 1606 | 437, 1565 | — | 2 → 354, 1579, 1609 | 4 → 403, 444, 462, 470, 1568, 1578, 1600, 1608 | 7 → 587<br>8 → 924<br>10 → 590, 777 | 16 → 996, 1390 |
| [J426](01_catalog_a.md#j426) | [`lib/services/action_log_service.dart`](../../lib/services/action_log_service.dart) | — | — | — | — | — | — | — |
| [J427](01_catalog_a.md#j427) | [`lib/services/activity_service.dart`](../../lib/services/activity_service.dart) | 30 | — | — | — | — | — | — |
| [J553](01_catalog_a.md#j553) | [`lib/utils/action_log_format.dart`](../../lib/utils/action_log_format.dart) | — | — | — | — | — | — | — |

## [A05](01_catalog_a.md#a05) · 5 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J272](01_catalog_a.md#j272) | [`lib/providers/work_location_requests.dart`](../../lib/providers/work_location_requests.dart) | 155, 168, 170 | 155 | — | — | — | — | — |
| [J423](01_catalog_a.md#j423) | [`lib/screens/work_location_settings.dart`](../../lib/screens/work_location_settings.dart) | 87, 107, 602, 651 | 87 | — | — | — | 8 → 182, 859 | — |
| [J550](01_catalog_a.md#j550) | [`lib/services/work_location_device.dart`](../../lib/services/work_location_device.dart) | 88, 218 | 218 | 88 | — | — | — | — |
| [J551](01_catalog_a.md#j551) | [`lib/services/work_location_service.dart`](../../lib/services/work_location_service.dart) | 198, 225, 342, 397 | 225, 342 | 397 | — | — | — | — |
| [J830](01_catalog_a.md#j830) | [`lib/widgets/work_location_result.dart`](../../lib/widgets/work_location_result.dart) | — | — | — | — | — | 8 → 188 | 16 → 15 |

## [A06](01_catalog_a.md#a06) · 6 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J298](01_catalog_a.md#j298) | [`lib/screens/backups_screen.dart`](../../lib/screens/backups_screen.dart) | 91, 113, 149, 533, 556, 580 | — | — | — | 4 → 519, 599<br>6 → 526 | 7 → 708, 760, 779, 1016, 1051<br>8 → 993 | 15 → 342 |
| [J356](01_catalog_a.md#j356) | [`lib/screens/operation_jobs_screen.dart`](../../lib/screens/operation_jobs_screen.dart) | 100 | — | — | 2 → 103 | — | 7 → 307<br>8 → 140<br>10 → 269 | — |
| [J436](01_catalog_a.md#j436) | [`lib/services/backup_service.dart`](../../lib/services/backup_service.dart) | — | — | — | — | — | — | — |
| [J448](01_catalog_a.md#j448) | [`lib/services/full_dump_platform_native.dart`](../../lib/services/full_dump_platform_native.dart) | 236, 335 | — | 335 | — | — | — | — |
| [J449](01_catalog_a.md#j449) | [`lib/services/full_dump_platform_stub.dart`](../../lib/services/full_dump_platform_stub.dart) | — | — | — | — | — | — | — |
| [J450](01_catalog_a.md#j450) | [`lib/services/full_dump_service.dart`](../../lib/services/full_dump_service.dart) | — | — | — | — | — | — | — |

## [B01](01_catalog_b.md#b01) · 14 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J274](01_catalog_b.md#j274) | [`lib/repositories/offline_accounts.dart`](../../lib/repositories/offline_accounts.dart) | — | — | — | — | — | — | — |
| [J275](01_catalog_b.md#j275) | [`lib/repositories/offline_bulk_accounts.dart`](../../lib/repositories/offline_bulk_accounts.dart) | 73 | — | — | — | — | — | — |
| [J280](01_catalog_b.md#j280) | [`lib/screens/account_details_screen.dart`](../../lib/screens/account_details_screen.dart) | 183, 243, 976, 987, 1197, 1208 | — | — | 1 → 171 | 4 → 259 | 7 → 402<br>10 → 406 | — |
| [J282](01_catalog_b.md#j282) | [`lib/screens/account_form_screen.dart`](../../lib/screens/account_form_screen.dart) | 258, 405, 1158, 1195, 1242, 2118, 2143 | 258 | — | — | 4 → 391, 400, 410, 1244, 2145 | 7 → 547, 586, 1428, 2173<br>8 → 1300<br>10 → 1430, 1442, 2176, 2183<br>13 → 1414 | 16 → 1133, 1408, 1836 |
| [J285](01_catalog_b.md#j285) | [`lib/screens/accounts_bulk_screen.dart`](../../lib/screens/accounts_bulk_screen.dart) | 146, 327, 884 | — | — | — | 4 → 115, 325 | 8 → 614 | 15 → 227 |
| [J286](01_catalog_b.md#j286) | [`lib/screens/accounts_list_screen.dart`](../../lib/screens/accounts_list_screen.dart) | 255, 402, 728, 1926, 2025, 2065 | 255 | — | 2 → 406, 408 | 4 → 2047, 2067 | 7 → 1166, 1201, 1278<br>10 → 1203, 1215<br>12 → 995 | — |
| [J287](01_catalog_b.md#j287) | [`lib/screens/accounts_mass_screen.dart`](../../lib/screens/accounts_mass_screen.dart) | 236, 362, 399, 439, 487, 517, 611, 761, 1666 | — | — | — | 4 → 496, 756 | 7 → 816<br>8 → 2081<br>10 → 828, 1213 | 15 → 535, 671<br>16 → 1636, 1671 |
| [J354](01_catalog_b.md#j354) | [`lib/screens/off_balance_screen.dart`](../../lib/screens/off_balance_screen.dart) | 151, 223, 285, 319, 370, 470, 501 | — | — | 2 → 156, 227, 230, 290, 293, 321, 372, 472, 503 | 4 → 575 | 7 → 692, 1103, 1197, 1233<br>10 → 816, 922, 1094, 1110, 1188, 1200 | 15 → 334, 402 |
| [J425](01_catalog_b.md#j425) | [`lib/services/accounts_bulk_service.dart`](../../lib/services/accounts_bulk_service.dart) | — | — | — | — | — | — | — |
| [J632](01_catalog_b.md#j632) | [`lib/widgets/account_phone_dialog.dart`](../../lib/widgets/account_phone_dialog.dart) | 145, 154, 690, 728, 766, 775 | — | — | — | — | 7 → 321, 941<br>8 → 1095 | 15 → 42, 609 |
| [J633](01_catalog_b.md#j633) | [`lib/widgets/account_update_options_card.dart`](../../lib/widgets/account_update_options_card.dart) | — | — | — | — | — | — | — |
| [J666](01_catalog_b.md#j666) | [`lib/widgets/bulk_fields_sheet.dart`](../../lib/widgets/bulk_fields_sheet.dart) | 136, 166 | — | — | — | — | — | 15 → 354<br>16 → 99 |
| [J684](01_catalog_b.md#j684) | [`lib/widgets/field_update_policy_card.dart`](../../lib/widgets/field_update_policy_card.dart) | — | — | — | — | — | — | 15 → 64 |
| [J775](01_catalog_b.md#j775) | [`lib/widgets/missing_house_policy_card.dart`](../../lib/widgets/missing_house_policy_card.dart) | — | — | — | — | — | — | — |

## [B02](01_catalog_b.md#b02) · 11 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J190](01_catalog_b.md#j190) | [`lib/models/account_dossier_360_models.dart`](../../lib/models/account_dossier_360_models.dart) | — | — | — | — | — | — | — |
| [J233](01_catalog_b.md#j233) | [`lib/models/resident_dossier_models.dart`](../../lib/models/resident_dossier_models.dart) | — | — | — | — | — | — | — |
| [J268](01_catalog_b.md#j268) | [`lib/providers/resident_registration_providers.dart`](../../lib/providers/resident_registration_providers.dart) | 30 | — | 30 | — | — | — | — |
| [J281](01_catalog_b.md#j281) | [`lib/screens/account_dossier_360_screen.dart`](../../lib/screens/account_dossier_360_screen.dart) | 117, 140, 169 | — | — | — | 4 → 203 | 7 → 360, 375<br>10 → 379, 1200, 1624 | — |
| [J322](01_catalog_b.md#j322) | [`lib/screens/dossier_review_queue_screen.dart`](../../lib/screens/dossier_review_queue_screen.dart) | 74 | — | — | — | — | 7 → 202<br>10 → 205, 222 | — |
| [J404](01_catalog_b.md#j404) | [`lib/screens/resident_dossier_screen.dart`](../../lib/screens/resident_dossier_screen.dart) | 269, 357, 426, 458, 493, 578, 604, 637 | 269 | — | 2 → 360, 431, 459, 494, 579, 605, 638 | 4 → 306 | 7 → 797, 811, 822, 1099<br>8 → 937<br>10 → 830 | 15 → 466, 504, 610, 648 |
| [J405](01_catalog_b.md#j405) | [`lib/screens/residents_management_screen.dart`](../../lib/screens/residents_management_screen.dart) | 108, 1136, 1181, 1240, 1398, 1481, 1513 | — | — | — | 4 → 1103, 1125, 1138, 1154, 1172, 1183, 1206, 1228, 1242, 1390, 1400, 1473, 1483, 1508, 1515 | 7 → 386, 425, 809<br>10 → 314, 327 | 15 → 1272, 1415<br>16 → 1025 |
| [J424](01_catalog_b.md#j424) | [`lib/services/account_dossier_360_service.dart`](../../lib/services/account_dossier_360_service.dart) | — | — | — | — | — | — | — |
| [J528](01_catalog_b.md#j528) | [`lib/services/resident_dossier_service.dart`](../../lib/services/resident_dossier_service.dart) | 146 | — | 146 | — | — | — | — |
| [J571](01_catalog_b.md#j571) | [`lib/utils/dossier_validators.dart`](../../lib/utils/dossier_validators.dart) | — | — | — | — | — | — | — |
| [J811](01_catalog_b.md#j811) | [`lib/widgets/resident_form_sheet.dart`](../../lib/widgets/resident_form_sheet.dart) | 238, 299, 475 | 238, 299 | — | — | 4 → 365 | 7 → 1200, 1280 | 16 → 23, 1502 |

## [B03](01_catalog_b.md#b03) · 18 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J296](01_catalog_b.md#j296) | [`lib/screens/archives_screen.dart`](../../lib/screens/archives_screen.dart) | 59, 398, 654 | — | — | 2 → 61, 403, 406 | 4 → 67, 651, 656 | 7 → 99, 451, 487, 541<br>10 → 103, 125, 490, 501 | 16 → 317 |
| [J300](01_catalog_b.md#j300) | [`lib/screens/billing_screen.dart`](../../lib/screens/billing_screen.dart) | 122, 265, 273, 334, 437, 510, 547, 648, 778, 974, 1119, 2752 | 122, 273 | — | 2 → 350, 438, 511, 548, 649, 779, 975, 1120 | 4 → 310, 925, 2754 | 7 → 1367, 1399, 1430, 1460, 1513, 2409, 2449 | 15 → 355, 444, 557, 665, 698, 818, 1013, 1043 |
| [J315](01_catalog_b.md#j315) | [`lib/screens/charge_preview_screen.dart`](../../lib/screens/charge_preview_screen.dart) | 95, 111 | — | — | 2 → 96, 114 | — | 7 → 366<br>10 → 374 | — |
| [J324](01_catalog_b.md#j324) | [`lib/screens/extra_services_screen.dart`](../../lib/screens/extra_services_screen.dart) | 91, 102, 558, 593, 657, 717, 751, 810, 833 | — | — | 2 → 106, 561, 594, 660, 718, 752, 811, 834 | 4 → 114, 668 | 7 → 150, 888<br>10 → 154, 179, 891, 900 | 15 → 688<br>16 → 601 |
| [J353](01_catalog_b.md#j353) | [`lib/screens/month_readiness_screen.dart`](../../lib/screens/month_readiness_screen.dart) | 99, 143 | — | — | 2 → 100, 147 | 4 → 147 | 7 → 492<br>8 → 515 | — |
| [J355](01_catalog_b.md#j355) | [`lib/screens/offline_billing_dialog.dart`](../../lib/screens/offline_billing_dialog.dart) | 142 | — | — | 2 → 147 | 4 → 136, 144 | — | 15 → 60 |
| [J406](01_catalog_b.md#j406) | [`lib/screens/resource_rule_form.dart`](../../lib/screens/resource_rule_form.dart) | 472 | — | — | 2 → 475 | — | — | — |
| [J407](01_catalog_b.md#j407) | [`lib/screens/resource_rules_screen.dart`](../../lib/screens/resource_rules_screen.dart) | 78 | — | — | 2 → 85 | 4 → 105 | 7 → 255 | — |
| [J417](01_catalog_b.md#j417) | [`lib/screens/tariffs_screen.dart`](../../lib/screens/tariffs_screen.dart) | 163, 166, 718, 1356, 1384, 1416 | 163 | — | 2 → 169, 723, 1388, 1420 | 4 → 709, 721, 1358, 1374, 1386, 1413, 1418 | 7 → 327<br>10 → 330, 344 | — |
| [J486](01_catalog_b.md#j486) | [`lib/services/month_readiness.dart`](../../lib/services/month_readiness.dart) | — | — | — | — | — | — | — |
| [J490](01_catalog_b.md#j490) | [`lib/services/offline_billing.dart`](../../lib/services/offline_billing.dart) | — | — | — | — | — | — | — |
| [J491](01_catalog_b.md#j491) | [`lib/services/offline_billing_history.dart`](../../lib/services/offline_billing_history.dart) | — | — | — | — | — | — | — |
| [J529](01_catalog_b.md#j529) | [`lib/services/resource_billing_service.dart`](../../lib/services/resource_billing_service.dart) | — | — | — | — | — | — | — |
| [J560](01_catalog_b.md#j560) | [`lib/utils/billing_input.dart`](../../lib/utils/billing_input.dart) | — | — | — | — | — | — | — |
| [J618](01_catalog_b.md#j618) | [`lib/utils/tariff_rates.dart`](../../lib/utils/tariff_rates.dart) | — | — | — | — | — | — | — |
| [J668](01_catalog_b.md#j668) | [`lib/widgets/charge_breakdown.dart`](../../lib/widgets/charge_breakdown.dart) | — | — | — | 2 → 289 | — | 8 → 303<br>13 → 282 | 15 → 166 |
| [J759](01_catalog_b.md#j759) | [`lib/widgets/live_billing_form.dart`](../../lib/widgets/live_billing_form.dart) | — | — | — | — | — | — | — |
| [J815](01_catalog_b.md#j815) | [`lib/widgets/skipped_charges_report.dart`](../../lib/widgets/skipped_charges_report.dart) | — | — | — | — | — | — | 15 → 11 |

## [B04](01_catalog_b.md#b04) · 2 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J299](01_catalog_b.md#j299) | [`lib/screens/benefits_screen.dart`](../../lib/screens/benefits_screen.dart) | 96, 145, 530, 661, 893, 1073 | 96 | — | 2 → 148, 150, 898 | 4 → 486, 521, 533, 664, 1070, 1075 | 7 → 262, 338, 676, 944<br>10 → 266, 284 | — |
| [J415](01_catalog_b.md#j415) | [`lib/screens/subsidies_screen.dart`](../../lib/screens/subsidies_screen.dart) | 113, 148, 215, 645, 923, 1063, 1347, 1485 | 113, 148 | — | — | 4 → 647, 914, 927, 1057, 1065, 1349, 1477, 1493 | 7 → 362, 464, 940<br>10 → 370, 392, 401 | 15 → 864<br>16 → 986, 1295 |

## [B05](01_catalog_b.md#b05) · 14 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J223](01_catalog_b.md#j223) | [`lib/models/meter_models.dart`](../../lib/models/meter_models.dart) | — | — | — | — | — | — | — |
| [J263](01_catalog_b.md#j263) | [`lib/providers/meter_providers.dart`](../../lib/providers/meter_providers.dart) | — | — | — | — | — | — | — |
| [J350](01_catalog_b.md#j350) | [`lib/screens/meters/meter_bulk_readings_screen.dart`](../../lib/screens/meters/meter_bulk_readings_screen.dart) | 318, 388, 569, 653, 783, 801 | 783 | 569 | — | 4 → 353, 655, 719, 789, 805, 834<br>6 → 356 | 7 → 897, 961<br>8 → 950<br>10 → 963, 975 | 15 → 843 |
| [J351](01_catalog_b.md#j351) | [`lib/screens/meters/meter_detail_screen.dart`](../../lib/screens/meters/meter_detail_screen.dart) | 127, 147, 634, 646, 670, 695 | — | — | — | 4 → 157 | 7 → 739<br>10 → 834 | 15 → 286 |
| [J352](01_catalog_b.md#j352) | [`lib/screens/meters/meters_screen.dart`](../../lib/screens/meters/meters_screen.dart) | 188, 245 | 188 | — | — | 4 → 275, 289 | 7 → 485<br>10 → 487, 499 | 15 → 715 |
| [J484](01_catalog_b.md#j484) | [`lib/services/meter_service.dart`](../../lib/services/meter_service.dart) | 82, 145 | 82 | — | — | — | — | — |
| [J596](01_catalog_b.md#j596) | [`lib/utils/meter_number.dart`](../../lib/utils/meter_number.dart) | 57 | — | 57 | — | — | — | — |
| [J768](01_catalog_b.md#j768) | [`lib/widgets/meters/meter_form_sheet.dart`](../../lib/widgets/meters/meter_form_sheet.dart) | 499, 592, 618, 962 | 592, 618 | — | — | — | 7 → 1638, 2449<br>8 → 1361 | 15 → 682<br>16 → 64 |
| [J769](01_catalog_b.md#j769) | [`lib/widgets/meters/meter_gis_exchange_sheet.dart`](../../lib/widgets/meters/meter_gis_exchange_sheet.dart) | 242, 267, 322, 390, 419, 438 | 242 | — | — | 4 → 213 | 7 → 955, 1105, 1308, 1769<br>10 → 1772 | 16 → 37 |
| [J770](01_catalog_b.md#j770) | [`lib/widgets/meters/meter_help_sheet.dart`](../../lib/widgets/meters/meter_help_sheet.dart) | — | — | — | — | 4 → 777 | 10 → 1084 | 15 → 184<br>16 → 203 |
| [J771](01_catalog_b.md#j771) | [`lib/widgets/meters/meter_lifecycle_dialogs.dart`](../../lib/widgets/meters/meter_lifecycle_dialogs.dart) | 161, 566, 701, 1324 | — | — | — | — | 7 → 451<br>8 → 578 | 15 → 482, 1141<br>16 → 27 |
| [J772](01_catalog_b.md#j772) | [`lib/widgets/meters/meter_reading_sheet.dart`](../../lib/widgets/meters/meter_reading_sheet.dart) | 177, 247, 347, 391 | — | 247 | — | — | 7 → 659, 1285<br>8 → 1254 | 16 → 35 |
| [J773](01_catalog_b.md#j773) | [`lib/widgets/meters/meter_settings_dialog.dart`](../../lib/widgets/meters/meter_settings_dialog.dart) | 126, 198 | — | — | — | — | 7 → 512 | 15 → 16 |
| [J774](01_catalog_b.md#j774) | [`lib/widgets/meters/meter_verification_badge.dart`](../../lib/widgets/meters/meter_verification_badge.dart) | — | — | — | — | — | — | — |

## [B06](01_catalog_b.md#b06) · 14 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J205](01_catalog_b.md#j205) | [`lib/models/cashier_detail_models.dart`](../../lib/models/cashier_detail_models.dart) | 718 | 718 | — | — | — | — | — |
| [J303](01_catalog_b.md#j303) | [`lib/screens/cashier_detail/cashier_detail_screen.dart`](../../lib/screens/cashier_detail/cashier_detail_screen.dart) | 344, 373, 397, 423, 453, 509, 660 | 373 | — | 2 → 356, 401, 457, 513, 664 | 4 → 124, 447, 455, 469, 502, 511, 569, 608, 654, 662, 1647, 2204 | 7 → 952, 1071, 1156<br>10 → 956<br>11 → 955<br>12 → 1468 | 15 → 717, 2170<br>16 → 744 |
| [J304](01_catalog_b.md#j304) | [`lib/screens/cashier_detail/cashier_header_kpi.dart`](../../lib/screens/cashier_detail/cashier_header_kpi.dart) | — | — | — | — | — | — | — |
| [J305](01_catalog_b.md#j305) | [`lib/screens/cashier_detail/cashier_meters_card.dart`](../../lib/screens/cashier_detail/cashier_meters_card.dart) | 145 | — | — | — | 4 → 176, 198, 211, 227 | 7 → 404 | — |
| [J306](01_catalog_b.md#j306) | [`lib/screens/cashier_detail/cashier_month_card.dart`](../../lib/screens/cashier_detail/cashier_month_card.dart) | — | — | — | — | — | — | — |
| [J307](01_catalog_b.md#j307) | [`lib/screens/cashier_detail/cashier_operation_panel.dart`](../../lib/screens/cashier_detail/cashier_operation_panel.dart) | 503, 968, 972, 991, 1079 | — | — | 2 → 509, 989, 993<br>3 → 983 | 4 → 952<br>6 → 957 | 7 → 1357, 1908, 1923<br>8 → 1171 | — |
| [J308](01_catalog_b.md#j308) | [`lib/screens/cashier_detail/cashier_payment_period.dart`](../../lib/screens/cashier_detail/cashier_payment_period.dart) | — | — | — | — | — | — | — |
| [J309](01_catalog_b.md#j309) | [`lib/screens/cashier_detail/cashier_preview_diff_box.dart`](../../lib/screens/cashier_detail/cashier_preview_diff_box.dart) | — | — | — | — | — | 7 → 47, 143 | — |
| [J310](01_catalog_b.md#j310) | [`lib/screens/cashier_detail/cashier_receipt_dialog.dart`](../../lib/screens/cashier_detail/cashier_receipt_dialog.dart) | 270, 322, 399, 454 | 270 | — | 2 → 337, 404, 458 | 4 → 236, 393, 401, 448, 456 | 7 → 574, 640, 657, 811, 973, 996 | — |
| [J311](01_catalog_b.md#j311) | [`lib/screens/cashier_detail/cashier_services_table.dart`](../../lib/screens/cashier_detail/cashier_services_table.dart) | — | — | — | — | — | — | — |
| [J312](01_catalog_b.md#j312) | [`lib/screens/cashier_detail/cashier_unified_history.dart`](../../lib/screens/cashier_detail/cashier_unified_history.dart) | — | — | — | — | — | 7 → 1084 | — |
| [J313](01_catalog_b.md#j313) | [`lib/screens/cashier_detail_screen.dart`](../../lib/screens/cashier_detail_screen.dart) | — | — | — | — | — | — | — |
| [J439](01_catalog_b.md#j439) | [`lib/services/cashier_service.dart`](../../lib/services/cashier_service.dart) | — | — | — | — | — | — | — |
| [J667](01_catalog_b.md#j667) | [`lib/widgets/cashier_financial_guard.dart`](../../lib/widgets/cashier_financial_guard.dart) | 74, 135 | — | 74, 135 | — | — | — | 15 → 81, 142 |

## [B07](01_catalog_b.md#b07) · 14 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J225](01_catalog_b.md#j225) | [`lib/models/payment_document_models.dart`](../../lib/models/payment_document_models.dart) | — | — | — | — | — | — | — |
| [J226](01_catalog_b.md#j226) | [`lib/models/payment_document_models.g.dart`](../../lib/models/payment_document_models.g.dart) | — | — | — | — | — | — | — |
| [J232](01_catalog_b.md#j232) | [`lib/models/receipt_reconcile_models.dart`](../../lib/models/receipt_reconcile_models.dart) | — | — | — | — | — | — | — |
| [J360](01_catalog_b.md#j360) | [`lib/screens/payment_documents_screen.dart`](../../lib/screens/payment_documents_screen.dart) | 162, 993, 1004, 1020, 1127, 1207, 1443, 1447, 1463, 1487, 1578, 1611, 1778, 2082, 4239, 4289, 4491 | 162, 1447, 1487, 2082 | 4239 | 2 → 1130, 1211, 1784, 4496 | 4 → 1234, 1241, 1255, 1468, 1513, 1530, 4427, 4473, 4494<br>6 → 1473, 1522, 1534 | 7 → 3257, 3349, 4504<br>8 → 4366<br>10 → 3265, 3278<br>11 → 3261<br>12 → 3139 | 15 → 1554, 1670, 1683, 1707, 1780, 2212, 4177, 4295<br>16 → 4095 |
| [J361](01_catalog_b.md#j361) | [`lib/screens/pd_extra_screen.dart`](../../lib/screens/pd_extra_screen.dart) | 213, 223, 1034, 1069, 1143 | 223 | — | 2 → 1149 | 4 → 262 | 7 → 349<br>10 → 409 | 15 → 618, 835, 1040 |
| [J370](01_catalog_b.md#j370) | [`lib/screens/receipt_diagnostics_screen.dart`](../../lib/screens/receipt_diagnostics_screen.dart) | 276, 1150, 1203 | — | — | — | — | 7 → 493, 1505, 1533<br>10 → 483, 496, 862 | 15 → 353 |
| [J371](01_catalog_b.md#j371) | [`lib/screens/receipt_generation_screen.dart`](../../lib/screens/receipt_generation_screen.dart) | 254, 268, 290, 309, 323, 352, 442, 562, 601 | 254, 290, 309, 323 | — | 2 → 445, 565, 602 | 4 → 629 | 7 → 1281, 1299, 1387<br>8 → 774<br>10 → 1361, 1392, 1820 | 16 → 647, 665 |
| [J372](01_catalog_b.md#j372) | [`lib/screens/receipt_reconcile_screen.dart`](../../lib/screens/receipt_reconcile_screen.dart) | 139, 215, 299, 390, 459, 574 | — | — | — | 4 → 448, 548, 568, 578 | 7 → 1030, 1224, 1420<br>8 → 828<br>10 → 686, 1128, 1226, 1239 | — |
| [J523](01_catalog_b.md#j523) | [`lib/services/receipt_pdf_generator.dart`](../../lib/services/receipt_pdf_generator.dart) | 53, 3261 | 3261 | 53 | — | — | — | — |
| [J524](01_catalog_b.md#j524) | [`lib/services/receipt_reconcile_service.dart`](../../lib/services/receipt_reconcile_service.dart) | 323 | — | 323 | — | — | — | — |
| [J679](01_catalog_b.md#j679) | [`lib/widgets/document_house_options.dart`](../../lib/widgets/document_house_options.dart) | 71, 180 | 71 | — | — | — | 8 → 191 | 16 → 218 |
| [J785](01_catalog_b.md#j785) | [`lib/widgets/payment_document_actions.dart`](../../lib/widgets/payment_document_actions.dart) | — | — | — | — | — | — | 16 → 166 |
| [J808](01_catalog_b.md#j808) | [`lib/widgets/receipt_file_drop_zone.dart`](../../lib/widgets/receipt_file_drop_zone.dart) | 113, 148, 155 | 155 | — | — | — | 7 → 328 | — |
| [J809](01_catalog_b.md#j809) | [`lib/widgets/receipt_reconcile_sheet.dart`](../../lib/widgets/receipt_reconcile_sheet.dart) | 593, 794, 840, 883, 942 | — | — | — | 4 → 875, 934 | 7 → 1075, 2298, 3106, 3227<br>8 → 1656<br>10 → 1067 | 15 → 25<br>16 → 315, 1004 |

## [B08](01_catalog_b.md#b08) · 13 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J365](01_catalog_b.md#j365) | [`lib/screens/qr_payments/decision_screen.dart`](../../lib/screens/qr_payments/decision_screen.dart) | 105, 139 | — | — | — | 4 → 96 | 8 → 222 | — |
| [J366](01_catalog_b.md#j366) | [`lib/screens/qr_payments/invoice_status.dart`](../../lib/screens/qr_payments/invoice_status.dart) | 94 | — | — | — | — | — | — |
| [J367](01_catalog_b.md#j367) | [`lib/screens/qr_payments/qr_guidance.dart`](../../lib/screens/qr_payments/qr_guidance.dart) | — | — | — | — | — | — | — |
| [J368](01_catalog_b.md#j368) | [`lib/screens/qr_payments/review_screen.dart`](../../lib/screens/qr_payments/review_screen.dart) | 69, 316, 345 | — | — | — | 4 → 108 | 8 → 163, 448 | — |
| [J369](01_catalog_b.md#j369) | [`lib/screens/qr_payments/sber_connection_screen.dart`](../../lib/screens/qr_payments/sber_connection_screen.dart) | 30, 196, 587 | — | 30 | — | — | 8 → 250 | 15 → 208 |
| [J505](01_catalog_b.md#j505) | [`lib/services/payment_push.dart`](../../lib/services/payment_push.dart) | 41 | — | 41 | — | — | — | — |
| [J516](01_catalog_b.md#j516) | [`lib/services/qr_payments_service.dart`](../../lib/services/qr_payments_service.dart) | — | — | — | — | — | — | — |
| [J533](01_catalog_b.md#j533) | [`lib/services/sber_connection_http_io.dart`](../../lib/services/sber_connection_http_io.dart) | — | — | — | — | — | — | — |
| [J534](01_catalog_b.md#j534) | [`lib/services/sber_connection_http_web.dart`](../../lib/services/sber_connection_http_web.dart) | — | — | — | — | — | — | — |
| [J535](01_catalog_b.md#j535) | [`lib/services/sber_connection_service.dart`](../../lib/services/sber_connection_service.dart) | 327, 329 | — | — | — | — | — | — |
| [J582](01_catalog_b.md#j582) | [`lib/utils/gost_qr_builder.dart`](../../lib/utils/gost_qr_builder.dart) | 12 | 12 | — | — | — | — | — |
| [J601](01_catalog_b.md#j601) | [`lib/utils/pdf_qr.dart`](../../lib/utils/pdf_qr.dart) | 47, 84 | — | 47, 84 | — | — | — | — |
| [J645](01_catalog_b.md#j645) | [`lib/widgets/bank_qr_image.dart`](../../lib/widgets/bank_qr_image.dart) | — | — | — | — | — | — | — |

## [B09](01_catalog_b.md#b09) · 7 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J217](01_catalog_b.md#j217) | [`lib/models/legal_case_models.dart`](../../lib/models/legal_case_models.dart) | — | — | — | — | — | — | — |
| [J319](01_catalog_b.md#j319) | [`lib/screens/debt_notices_screen.dart`](../../lib/screens/debt_notices_screen.dart) | 452, 505, 1845, 1871, 1897, 1955, 1985, 2012, 2315, 2426, 2440, 2478, 2564, 2613, 2691, 2854 | 452, 2691 | — | — | 4 → 2138, 2296, 2484, 2800, 2857<br>6 → 2145, 2303 | 7 → 1023, 1115, 2630, 3149<br>8 → 2660<br>10 → 1027, 1047, 1060 | 15 → 2058, 2096, 2176, 2330, 2449<br>16 → 1541 |
| [J320](01_catalog_b.md#j320) | [`lib/screens/debt_recovery_guide_screen.dart`](../../lib/screens/debt_recovery_guide_screen.dart) | — | — | — | — | — | — | — |
| [J475](01_catalog_b.md#j475) | [`lib/services/legal_case_service.dart`](../../lib/services/legal_case_service.dart) | 237 | — | 237 | — | — | — | — |
| [J677](01_catalog_b.md#j677) | [`lib/widgets/debt_backfill_dialog.dart`](../../lib/widgets/debt_backfill_dialog.dart) | 231, 260 | — | — | 2 → 233, 262 | — | 7 → 372, 897 | 15 → 55 |
| [J757](01_catalog_b.md#j757) | [`lib/widgets/legal_case_badge.dart`](../../lib/widgets/legal_case_badge.dart) | — | — | — | — | — | — | — |
| [J758](01_catalog_b.md#j758) | [`lib/widgets/legal_case_sheet.dart`](../../lib/widgets/legal_case_sheet.dart) | 436, 544, 712, 776, 834, 882, 926 | — | — | — | 4 → 464 | 7 → 985<br>8 → 1687<br>10 → 978, 987 | 15 → 672, 888<br>16 → 37 |

## [B10](01_catalog_b.md#b10) · 5 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J297](01_catalog_b.md#j297) | [`lib/screens/audit_finance_screen.dart`](../../lib/screens/audit_finance_screen.dart) | 187, 247, 283 | 187 | — | 2 → 251 | — | 7 → 310, 361, 600<br>10 → 365, 574 | — |
| [J573](01_catalog_b.md#j573) | [`lib/utils/finance_audit.dart`](../../lib/utils/finance_audit.dart) | — | — | — | — | — | — | — |
| [J574](01_catalog_b.md#j574) | [`lib/utils/finance_audit_address.dart`](../../lib/utils/finance_audit_address.dart) | — | — | — | — | — | — | — |
| [J575](01_catalog_b.md#j575) | [`lib/utils/finance_audit_labels.dart`](../../lib/utils/finance_audit_labels.dart) | — | — | — | — | — | — | — |
| [J686](01_catalog_b.md#j686) | [`lib/widgets/finance_audit_card.dart`](../../lib/widgets/finance_audit_card.dart) | — | — | — | — | — | — | 16 → 176 |

## [D01](01_catalog_d.md#d01) · 28 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J208](01_catalog_d.md#j208) | [`lib/models/gis_details_models.dart`](../../lib/models/gis_details_models.dart) | — | — | — | — | — | — | — |
| [J209](01_catalog_d.md#j209) | [`lib/models/gis_pretrial_models.dart`](../../lib/models/gis_pretrial_models.dart) | — | — | — | — | — | — | — |
| [J210](01_catalog_d.md#j210) | [`lib/models/gis_pretrial_models.g.dart`](../../lib/models/gis_pretrial_models.g.dart) | — | — | — | — | — | — | — |
| [J283](01_catalog_d.md#j283) | [`lib/screens/account_gis_screen.dart`](../../lib/screens/account_gis_screen.dart) | 342, 554 | 342 | — | — | 4 → 541, 559 | 7 → 687, 731 | — |
| [J325](01_catalog_d.md#j325) | [`lib/screens/gis_contact_transfer_screen.dart`](../../lib/screens/gis_contact_transfer_screen.dart) | 219 | — | — | 2 → 228 | — | 8 → 301<br>10 → 307 | — |
| [J326](01_catalog_d.md#j326) | [`lib/screens/gis_executors_screen.dart`](../../lib/screens/gis_executors_screen.dart) | 332, 421 | — | — | 2 → 56, 336, 428 | 4 → 335 | 7 → 46<br>10 → 52 | 15 → 272, 344 |
| [J327](01_catalog_d.md#j327) | [`lib/screens/gis_params_screen.dart`](../../lib/screens/gis_params_screen.dart) | 170, 211 | — | — | 2 → 172, 215, 449 | 4 → 229, 236, 274 | 7 → 380, 448, 458<br>8 → 672<br>10 → 506, 567 | 15 → 283 |
| [J328](01_catalog_d.md#j328) | [`lib/screens/gis_screen.dart`](../../lib/screens/gis_screen.dart) | 94, 378, 587, 607, 1872, 2060, 2083, 2104, 2216, 2236, 2533, 2556, 2657, 2677, 2851, 2871, 3259, 4328 | — | — | 2 → 4332 | 4 → 1256 | 7 → 1480, 1573, 1729, 1759, 1922, 1946, 2284, 2362, 2386, 2724, 2919, 3019, 3086, 4218, 4230, 4241, 4348<br>10 → 1488, 1575, 1586<br>13 → 1561, 2279, 2719, 2914 | 15 → 405, 721, 1022, 2141, 2592, 2788, 3178<br>16 → 1551 |
| [J329](01_catalog_d.md#j329) | [`lib/screens/gis_transfer_screen.dart`](../../lib/screens/gis_transfer_screen.dart) | — | — | — | — | — | — | — |
| [J451](01_catalog_d.md#j451) | [`lib/services/gis_contact_transfer_service.dart`](../../lib/services/gis_contact_transfer_service.dart) | 148, 163 | 163 | — | — | — | — | — |
| [J452](01_catalog_d.md#j452) | [`lib/services/gis_details_service.dart`](../../lib/services/gis_details_service.dart) | — | — | — | — | — | — | — |
| [J453](01_catalog_d.md#j453) | [`lib/services/gis_executor_service.dart`](../../lib/services/gis_executor_service.dart) | — | — | — | — | — | — | — |
| [J454](01_catalog_d.md#j454) | [`lib/services/gis_pd_components.dart`](../../lib/services/gis_pd_components.dart) | — | — | — | — | — | — | — |
| [J455](01_catalog_d.md#j455) | [`lib/services/gis_service.dart`](../../lib/services/gis_service.dart) | 332, 372 | 332, 372 | — | — | — | — | — |
| [J576](01_catalog_d.md#j576) | [`lib/utils/gis_appeal_time.dart`](../../lib/utils/gis_appeal_time.dart) | — | — | — | — | — | — | — |
| [J577](01_catalog_d.md#j577) | [`lib/utils/gis_dictionaries.dart`](../../lib/utils/gis_dictionaries.dart) | — | — | — | — | — | — | — |
| [J578](01_catalog_d.md#j578) | [`lib/utils/gis_registry.dart`](../../lib/utils/gis_registry.dart) | — | — | — | — | — | — | — |
| [J579](01_catalog_d.md#j579) | [`lib/utils/gis_validators.dart`](../../lib/utils/gis_validators.dart) | — | — | — | — | — | — | — |
| [J688](01_catalog_d.md#j688) | [`lib/widgets/gis_appeal_deadline.dart`](../../lib/widgets/gis_appeal_deadline.dart) | — | — | — | — | — | — | — |
| [J689](01_catalog_d.md#j689) | [`lib/widgets/gis_appeal_sync.dart`](../../lib/widgets/gis_appeal_sync.dart) | 65 | 65 | — | — | — | — | — |
| [J690](01_catalog_d.md#j690) | [`lib/widgets/gis_appeals_actions.dart`](../../lib/widgets/gis_appeals_actions.dart) | 47, 53, 421, 631 | 53 | — | — | 4 → 423, 476, 487, 633 | 7 → 816 | 16 → 106, 496 |
| [J691](01_catalog_d.md#j691) | [`lib/widgets/gis_kvit_checklist_card.dart`](../../lib/widgets/gis_kvit_checklist_card.dart) | — | — | — | — | — | — | — |
| [J692](01_catalog_d.md#j692) | [`lib/widgets/gis_payment_docs_actions.dart`](../../lib/widgets/gis_payment_docs_actions.dart) | 82, 654, 692 | — | — | — | 4 → 84, 470, 656, 694 | — | 15 → 389<br>16 → 119, 481 |
| [J693](01_catalog_d.md#j693) | [`lib/widgets/gis_pd_components.dart`](../../lib/widgets/gis_pd_components.dart) | 129 | — | — | — | — | 8 → 226 | 15 → 30 |
| [J694](01_catalog_d.md#j694) | [`lib/widgets/gis_preflight_card.dart`](../../lib/widgets/gis_preflight_card.dart) | — | — | — | — | — | 8 → 165 | — |
| [J737](01_catalog_d.md#j737) | [`lib/widgets/incident_detail/gis_appeal_card.dart`](../../lib/widgets/incident_detail/gis_appeal_card.dart) | 358, 396, 584, 606 | — | — | — | 4 → 620 | 7 → 1500<br>8 → 1637 | 15 → 417 |
| [J738](01_catalog_d.md#j738) | [`lib/widgets/incident_detail/gis_pretrial_confirmation.dart`](../../lib/widgets/incident_detail/gis_pretrial_confirmation.dart) | — | — | — | — | — | — | 15 → 22 |
| [J739](01_catalog_d.md#j739) | [`lib/widgets/incident_detail/gis_pretrial_panel.dart`](../../lib/widgets/incident_detail/gis_pretrial_panel.dart) | 777 | — | — | — | — | 8 → 418, 802 | 15 → 257 |

## [D02](01_catalog_d.md#d02) · 11 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J212](01_catalog_d.md#j212) | [`lib/models/import_policy_models.dart`](../../lib/models/import_policy_models.dart) | — | — | — | — | — | — | — |
| [J318](01_catalog_d.md#j318) | [`lib/screens/data_import_screen.dart`](../../lib/screens/data_import_screen.dart) | — | — | — | — | — | — | — |
| [J332](01_catalog_d.md#j332) | [`lib/screens/import_center/import_center_screen.dart`](../../lib/screens/import_center/import_center_screen.dart) | 514, 608, 619, 647, 800, 821, 837, 861, 1130, 1153, 1237, 1243, 1288, 3253 | 608, 619, 647, 1237 | — | 2 → 1917, 1946 | 4 → 991, 4093 | 7 → 1795, 3358, 3502, 3535, 3570<br>8 → 564, 2247, 3059<br>10 → 1797, 1807<br>13 → 1782 | 15 → 672, 1309, 1409, 1505, 1568, 1750<br>16 → 1770 |
| [J333](01_catalog_d.md#j333) | [`lib/screens/import_center/offline_import_checks.dart`](../../lib/screens/import_center/offline_import_checks.dart) | — | — | — | — | 4 → 65 | — | 15 → 100 |
| [J334](01_catalog_d.md#j334) | [`lib/screens/import_xls_screen.dart`](../../lib/screens/import_xls_screen.dart) | — | — | — | — | — | — | — |
| [J443](01_catalog_d.md#j443) | [`lib/services/data_import_service.dart`](../../lib/services/data_import_service.dart) | — | — | — | — | — | — | — |
| [J458](01_catalog_d.md#j458) | [`lib/services/import_center_service.dart`](../../lib/services/import_center_service.dart) | 61, 93, 194 | 61, 194 | 93 | — | — | — | — |
| [J459](01_catalog_d.md#j459) | [`lib/services/import_xls_service.dart`](../../lib/services/import_xls_service.dart) | 80 | 80 | — | — | — | — | — |
| [J587](01_catalog_d.md#j587) | [`lib/utils/import_registry_name.dart`](../../lib/utils/import_registry_name.dart) | — | — | — | — | — | — | — |
| [J722](01_catalog_d.md#j722) | [`lib/widgets/import_preview_manager.dart`](../../lib/widgets/import_preview_manager.dart) | — | — | — | — | — | 7 → 580, 2665 | 16 → 430 |
| [J810](01_catalog_d.md#j810) | [`lib/widgets/registry_name_field.dart`](../../lib/widgets/registry_name_field.dart) | — | — | — | — | — | — | — |

## [D03](01_catalog_d.md#d03) · 10 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J194](01_catalog_d.md#j194) | [`lib/models/address_matcher_models.dart`](../../lib/models/address_matcher_models.dart) | — | — | — | — | — | — | — |
| [J292](01_catalog_d.md#j292) | [`lib/screens/address_compare_screen.dart`](../../lib/screens/address_compare_screen.dart) | 372, 457, 462, 518, 573, 609, 693, 763, 831, 931, 1090, 1106, 1117, 1139, 1213, 1258, 1396, 1540, 1612, 1918, 2005, 2052, 2119, 2159, 2187, 2410, 2449, 2635, 2643, 2795, 3000, 3021, 3041, 3054, 3064, 3127, 3159, 3391, 4266 | 457, 518, 693, 1106, 1139 | — | 1 → 387, 388, 389 | 4 → 3506<br>6 → 3517 | 7 → 1467, 2881, 3666, 4198, 4672, 4697, 4790, 5516, 5704, 5830, 5898, 6285<br>8 → 3932, 4385, 4638, 6253<br>10 → 3657 | 15 → 475, 1276, 1946, 1964, 2593, 2663, 2777, 3241<br>16 → 1673, 2479 |
| [J343](01_catalog_d.md#j343) | [`lib/screens/local_address_compare_screen.dart`](../../lib/screens/local_address_compare_screen.dart) | 59 | — | — | — | — | 8 → 296 | — |
| [J428](01_catalog_d.md#j428) | [`lib/services/address_matcher_service.dart`](../../lib/services/address_matcher_service.dart) | 651 | 651 | — | — | — | — | — |
| [J476](01_catalog_d.md#j476) | [`lib/services/local_address_compare.dart`](../../lib/services/local_address_compare.dart) | 152 | — | — | — | — | — | — |
| [J636](01_catalog_d.md#j636) | [`lib/widgets/address_matcher_export_widgets.dart`](../../lib/widgets/address_matcher_export_widgets.dart) | — | — | — | — | — | 7 → 180, 448, 793 | — |
| [J637](01_catalog_d.md#j637) | [`lib/widgets/address_matcher_pulse.dart`](../../lib/widgets/address_matcher_pulse.dart) | 168 | — | — | — | — | 8 → 735 | 15 → 935 |
| [J638](01_catalog_d.md#j638) | [`lib/widgets/address_matcher_review_widgets.dart`](../../lib/widgets/address_matcher_review_widgets.dart) | — | — | — | — | — | — | — |
| [J639](01_catalog_d.md#j639) | [`lib/widgets/address_matcher_setup_widgets.dart`](../../lib/widgets/address_matcher_setup_widgets.dart) | — | — | — | — | — | 7 → 527, 1910, 2389, 2870<br>8 → 552 | — |
| [J640](01_catalog_d.md#j640) | [`lib/widgets/address_matcher_widgets.dart`](../../lib/widgets/address_matcher_widgets.dart) | — | — | — | — | — | 7 → 944 | — |

## [D04](01_catalog_d.md#d04) · 36 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J317](01_catalog_d.md#j317) | [`lib/screens/custom_report_screen.dart`](../../lib/screens/custom_report_screen.dart) | — | — | — | — | — | — | — |
| [J374](01_catalog_d.md#j374) | [`lib/screens/reports/custom_report_screen.dart`](../../lib/screens/reports/custom_report_screen.dart) | 196, 241, 272, 1093, 1204, 1502, 1553 | 241 | — | — | 4 → 198, 1092, 1094, 1160, 1445, 1498, 1504, 1556<br>6 → 1162 | 7 → 353, 518<br>8 → 1246, 1289<br>10 → 1269 | 15 → 931, 1422<br>16 → 998, 1101, 1680 |
| [J375](01_catalog_d.md#j375) | [`lib/screens/reports/payments_register_screen.dart`](../../lib/screens/reports/payments_register_screen.dart) | 341, 592, 727 | — | — | — | 4 → 344, 584, 594, 617, 720, 729, 857 | 7 → 1145, 1216<br>10 → 1154, 1169 | 16 → 455, 758 |
| [J376](01_catalog_d.md#j376) | [`lib/screens/reports/report_export.dart`](../../lib/screens/reports/report_export.dart) | — | — | — | — | — | — | — |
| [J377](01_catalog_d.md#j377) | [`lib/screens/reports/report_fetchers.dart`](../../lib/screens/reports/report_fetchers.dart) | 69, 442 | — | — | — | — | — | — |
| [J378](01_catalog_d.md#j378) | [`lib/screens/reports/report_models.dart`](../../lib/screens/reports/report_models.dart) | — | — | — | — | — | — | — |
| [J379](01_catalog_d.md#j379) | [`lib/screens/reports/report_pages.dart`](../../lib/screens/reports/report_pages.dart) | — | — | — | — | — | — | — |
| [J380](01_catalog_d.md#j380) | [`lib/screens/reports/report_pdf_tables.dart`](../../lib/screens/reports/report_pdf_tables.dart) | — | — | — | — | — | — | — |
| [J381](01_catalog_d.md#j381) | [`lib/screens/reports/report_presets.dart`](../../lib/screens/reports/report_presets.dart) | 64 | — | — | — | 4 → 68 | 7 → 201 | 15 → 88, 158 |
| [J382](01_catalog_d.md#j382) | [`lib/screens/reports/report_scope.dart`](../../lib/screens/reports/report_scope.dart) | 110 | — | — | — | 4 → 112 | — | 16 → 96 |
| [J383](01_catalog_d.md#j383) | [`lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart`](../../lib/screens/reports/report_sections/aging_bucket_payments_sheet.dart) | 232, 314 | — | — | — | — | 7 → 527, 1411 | 16 → 33 |
| [J384](01_catalog_d.md#j384) | [`lib/screens/reports/report_sections/best_payers_section.dart`](../../lib/screens/reports/report_sections/best_payers_section.dart) | — | — | — | — | — | — | — |
| [J385](01_catalog_d.md#j385) | [`lib/screens/reports/report_sections/cashier_sections.dart`](../../lib/screens/reports/report_sections/cashier_sections.dart) | — | — | — | — | — | 8 → 441, 821, 911 | — |
| [J386](01_catalog_d.md#j386) | [`lib/screens/reports/report_sections/comparison_section.dart`](../../lib/screens/reports/report_sections/comparison_section.dart) | — | — | — | — | — | — | — |
| [J387](01_catalog_d.md#j387) | [`lib/screens/reports/report_sections/debt_aging_section.dart`](../../lib/screens/reports/report_sections/debt_aging_section.dart) | — | — | — | — | — | 8 → 382 | — |
| [J388](01_catalog_d.md#j388) | [`lib/screens/reports/report_sections/dynamics_section.dart`](../../lib/screens/reports/report_sections/dynamics_section.dart) | — | — | — | — | — | 8 → 259 | — |
| [J389](01_catalog_d.md#j389) | [`lib/screens/reports/report_sections/executive_summary_section.dart`](../../lib/screens/reports/report_sections/executive_summary_section.dart) | — | — | — | — | — | — | 16 → 344 |
| [J390](01_catalog_d.md#j390) | [`lib/screens/reports/report_sections/overpayments_section.dart`](../../lib/screens/reports/report_sections/overpayments_section.dart) | — | — | — | — | — | — | — |
| [J391](01_catalog_d.md#j391) | [`lib/screens/reports/report_sections/payments_section.dart`](../../lib/screens/reports/report_sections/payments_section.dart) | — | — | — | — | — | — | — |
| [J392](01_catalog_d.md#j392) | [`lib/screens/reports/report_sections/recalc_section.dart`](../../lib/screens/reports/report_sections/recalc_section.dart) | — | — | — | — | — | — | — |
| [J393](01_catalog_d.md#j393) | [`lib/screens/reports/report_sections/report_sections.dart`](../../lib/screens/reports/report_sections/report_sections.dart) | — | — | — | — | — | — | — |
| [J394](01_catalog_d.md#j394) | [`lib/screens/reports/report_sections/section_card.dart`](../../lib/screens/reports/report_sections/section_card.dart) | — | — | — | — | — | — | — |
| [J395](01_catalog_d.md#j395) | [`lib/screens/reports/report_sections/services_section.dart`](../../lib/screens/reports/report_sections/services_section.dart) | — | — | — | — | — | 8 → 82 | — |
| [J396](01_catalog_d.md#j396) | [`lib/screens/reports/report_sections/summary_section.dart`](../../lib/screens/reports/report_sections/summary_section.dart) | — | — | — | — | — | — | — |
| [J397](01_catalog_d.md#j397) | [`lib/screens/reports/report_sections/top_debtors_section.dart`](../../lib/screens/reports/report_sections/top_debtors_section.dart) | — | — | — | — | — | — | — |
| [J398](01_catalog_d.md#j398) | [`lib/screens/reports/report_sections/top_houses_section.dart`](../../lib/screens/reports/report_sections/top_houses_section.dart) | — | — | — | — | — | 8 → 97 | — |
| [J399](01_catalog_d.md#j399) | [`lib/screens/reports/report_sections/trend_section.dart`](../../lib/screens/reports/report_sections/trend_section.dart) | — | — | — | — | — | — | — |
| [J400](01_catalog_d.md#j400) | [`lib/screens/reports/report_utils.dart`](../../lib/screens/reports/report_utils.dart) | — | — | — | — | — | — | — |
| [J401](01_catalog_d.md#j401) | [`lib/screens/reports/reports.dart`](../../lib/screens/reports/reports.dart) | — | — | — | — | — | — | — |
| [J402](01_catalog_d.md#j402) | [`lib/screens/reports/sales_registry_screen.dart`](../../lib/screens/reports/sales_registry_screen.dart) | 183, 262, 319 | — | — | — | — | 7 → 463<br>8 → 670, 690 | — |
| [J403](01_catalog_d.md#j403) | [`lib/screens/reports_screen.dart`](../../lib/screens/reports_screen.dart) | 259, 285, 1114, 4195, 4806, 5007 | 259 | — | 2 → 1123, 5012 | 4 → 996, 1015, 1117, 4165, 4190, 4197, 4800, 4808<br>6 → 1002 | 7 → 410, 443, 742, 5042<br>8 → 372, 2889, 2907, 3118, 4048, 5070, 5210<br>10 → 419, 3992, 5049 | 15 → 4829 |
| [J477](01_catalog_d.md#j477) | [`lib/services/local_benefit_summary.dart`](../../lib/services/local_benefit_summary.dart) | — | — | — | — | — | — | — |
| [J479](01_catalog_d.md#j479) | [`lib/services/local_report_exports.dart`](../../lib/services/local_report_exports.dart) | — | — | — | — | — | — | — |
| [J480](01_catalog_d.md#j480) | [`lib/services/local_report_queries.dart`](../../lib/services/local_report_queries.dart) | — | — | — | — | — | — | — |
| [J481](01_catalog_d.md#j481) | [`lib/services/local_reports_engine.dart`](../../lib/services/local_reports_engine.dart) | — | — | — | — | — | — | — |
| [J531](01_catalog_d.md#j531) | [`lib/services/sales_registry_service.dart`](../../lib/services/sales_registry_service.dart) | — | — | — | — | — | — | — |

## [F00](01_catalog_f.md#f00) · 19 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J069](01_catalog_f.md#j069) | [`lib/finance/destinations.dart`](../../lib/finance/destinations.dart) | — | — | — | — | — | — | — |
| [J070](01_catalog_f.md#j070) | [`lib/finance/finance_api.dart`](../../lib/finance/finance_api.dart) | 239, 259 | — | — | 1 → 256 | — | — | — |
| [J071](01_catalog_f.md#j071) | [`lib/finance/finance_calendar.dart`](../../lib/finance/finance_calendar.dart) | 75 | — | — | 3 → 77 | — | 8 → 128 | — |
| [J072](01_catalog_f.md#j072) | [`lib/finance/finance_guide.dart`](../../lib/finance/finance_guide.dart) | — | — | — | — | — | — | 16 → 188 |
| [J073](01_catalog_f.md#j073) | [`lib/finance/finance_home.dart`](../../lib/finance/finance_home.dart) | — | — | — | — | 4 → 302 | 7 → 208 | — |
| [J074](01_catalog_f.md#j074) | [`lib/finance/finance_insights.dart`](../../lib/finance/finance_insights.dart) | 240 | — | — | — | — | 8 → 526 | 15 → 355 |
| [J075](01_catalog_f.md#j075) | [`lib/finance/finance_links.dart`](../../lib/finance/finance_links.dart) | — | — | — | — | — | — | — |
| [J076](01_catalog_f.md#j076) | [`lib/finance/finance_live.dart`](../../lib/finance/finance_live.dart) | 118 | — | — | — | — | — | — |
| [J077](01_catalog_f.md#j077) | [`lib/finance/finance_offline.dart`](../../lib/finance/finance_offline.dart) | 181, 277, 326, 348, 384, 388, 393, 400, 412 | 181, 388, 400 | 412 | 1 → 166, 168, 170 | — | — | — |
| [J078](01_catalog_f.md#j078) | [`lib/finance/finance_pending.dart`](../../lib/finance/finance_pending.dart) | 19, 106, 108, 211 | 19 | — | — | — | — | — |
| [J079](01_catalog_f.md#j079) | [`lib/finance/finance_policy.dart`](../../lib/finance/finance_policy.dart) | — | — | — | — | — | 8 → 289 | 15 → 148 |
| [J080](01_catalog_f.md#j080) | [`lib/finance/finance_queue.dart`](../../lib/finance/finance_queue.dart) | 201 | — | — | — | — | 7 → 240<br>13 → 236 | 15 → 124 |
| [J081](01_catalog_f.md#j081) | [`lib/finance/finance_setup.dart`](../../lib/finance/finance_setup.dart) | 79, 84, 137, 228, 233 | — | — | 3 → 85, 234 | 4 → 219 | 8 → 848 | 15 → 104, 163, 482<br>16 → 373 |
| [J082](01_catalog_f.md#j082) | [`lib/finance/finance_sync.dart`](../../lib/finance/finance_sync.dart) | 61 | 61 | — | — | — | — | — |
| [J083](01_catalog_f.md#j083) | [`lib/finance/finance_vault.dart`](../../lib/finance/finance_vault.dart) | 28 | — | — | — | — | — | — |
| [J084](01_catalog_f.md#j084) | [`lib/finance/finance_vault_memory.dart`](../../lib/finance/finance_vault_memory.dart) | — | — | — | — | — | — | — |
| [J085](01_catalog_f.md#j085) | [`lib/finance/finance_vault_native.dart`](../../lib/finance/finance_vault_native.dart) | 125 | — | — | — | — | — | — |
| [J155](01_catalog_f.md#j155) | [`lib/finance/year_reports.dart`](../../lib/finance/year_reports.dart) | — | — | — | — | — | — | — |
| [J207](01_catalog_f.md#j207) | [`lib/models/finance_action.dart`](../../lib/models/finance_action.dart) | — | — | — | — | — | — | — |

## [F01](01_catalog_f.md#f01) · 9 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J086](01_catalog_f.md#j086) | [`lib/finance/journal/accounts.dart`](../../lib/finance/journal/accounts.dart) | 107, 1302, 1663 | — | — | 3 → 1307 | — | 7 → 312, 1801<br>8 → 1495 | — |
| [J087](01_catalog_f.md#j087) | [`lib/finance/journal/bank_requisites.dart`](../../lib/finance/journal/bank_requisites.dart) | — | — | — | 3 → 54 | — | 8 → 48 | — |
| [J088](01_catalog_f.md#j088) | [`lib/finance/journal/entry.dart`](../../lib/finance/journal/entry.dart) | — | — | — | — | — | 8 → 136 | — |
| [J089](01_catalog_f.md#j089) | [`lib/finance/journal/filters.dart`](../../lib/finance/journal/filters.dart) | — | — | — | — | — | — | — |
| [J090](01_catalog_f.md#j090) | [`lib/finance/journal/forms.dart`](../../lib/finance/journal/forms.dart) | 138, 154, 372, 415 | — | — | 3 → 49, 158, 443 | — | 7 → 536<br>8 → 653<br>13 → 531 | — |
| [J091](01_catalog_f.md#j091) | [`lib/finance/journal/journal_ui.dart`](../../lib/finance/journal/journal_ui.dart) | — | — | — | — | — | — | 16 → 153 |
| [J092](01_catalog_f.md#j092) | [`lib/finance/journal/operations.dart`](../../lib/finance/journal/operations.dart) | 127 | — | — | — | — | 8 → 285 | — |
| [J093](01_catalog_f.md#j093) | [`lib/finance/journal/overview.dart`](../../lib/finance/journal/overview.dart) | — | — | — | — | — | 8 → 287 | — |
| [J094](01_catalog_f.md#j094) | [`lib/finance/journal/screens.dart`](../../lib/finance/journal/screens.dart) | 217, 530 | — | — | 3 → 225, 536 | — | 7 → 320<br>8 → 576 | 15 → 262 |

## [F02](01_catalog_f.md#f02) · 10 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J125](01_catalog_f.md#j125) | [`lib/finance/receipts/bank_proof.dart`](../../lib/finance/receipts/bank_proof.dart) | 176 | — | — | — | — | — | — |
| [J126](01_catalog_f.md#j126) | [`lib/finance/receipts/cash_year.dart`](../../lib/finance/receipts/cash_year.dart) | — | — | — | — | — | — | — |
| [J127](01_catalog_f.md#j127) | [`lib/finance/receipts/payment_draft.dart`](../../lib/finance/receipts/payment_draft.dart) | 52, 127 | — | — | 3 → 53 | 4 → 129 | — | — |
| [J128](01_catalog_f.md#j128) | [`lib/finance/receipts/payment_reversal.dart`](../../lib/finance/receipts/payment_reversal.dart) | 31, 157 | — | — | 3 → 158 | 4 → 23, 51 | — | 15 → 60 |
| [J129](01_catalog_f.md#j129) | [`lib/finance/receipts/payment_sources.dart`](../../lib/finance/receipts/payment_sources.dart) | — | — | — | 3 → 416 | — | 8 → 414 | — |
| [J130](01_catalog_f.md#j130) | [`lib/finance/receipts/payments.dart`](../../lib/finance/receipts/payments.dart) | — | — | — | — | 4 → 217 | — | 15 → 504 |
| [J131](01_catalog_f.md#j131) | [`lib/finance/receipts/presentation.dart`](../../lib/finance/receipts/presentation.dart) | — | — | — | — | — | — | — |
| [J132](01_catalog_f.md#j132) | [`lib/finance/receipts/receipt_ui.dart`](../../lib/finance/receipts/receipt_ui.dart) | — | — | — | — | — | — | — |
| [J133](01_catalog_f.md#j133) | [`lib/finance/receipts/screens.dart`](../../lib/finance/receipts/screens.dart) | 244, 469 | — | — | 3 → 303, 470 | — | 7 → 307 | 15 → 143 |
| [J134](01_catalog_f.md#j134) | [`lib/finance/receipts/shifts.dart`](../../lib/finance/receipts/shifts.dart) | 72, 826, 876, 963 | — | 72 | 3 → 827 | 4 → 1294 | 8 → 1030 | — |

## [F03](01_catalog_f.md#f03) · 9 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J057](01_catalog_f.md#j057) | [`lib/finance/bank/confirmation.dart`](../../lib/finance/bank/confirmation.dart) | — | — | — | — | — | — | — |
| [J058](01_catalog_f.md#j058) | [`lib/finance/bank/coverage.dart`](../../lib/finance/bank/coverage.dart) | — | — | — | — | — | — | — |
| [J059](01_catalog_f.md#j059) | [`lib/finance/bank/detail.dart`](../../lib/finance/bank/detail.dart) | 466, 468 | — | — | — | — | — | — |
| [J060](01_catalog_f.md#j060) | [`lib/finance/bank/holds.dart`](../../lib/finance/bank/holds.dart) | — | — | — | — | — | — | — |
| [J061](01_catalog_f.md#j061) | [`lib/finance/bank/live.dart`](../../lib/finance/bank/live.dart) | 45, 52 | 45, 52 | — | — | — | — | — |
| [J062](01_catalog_f.md#j062) | [`lib/finance/bank/screens.dart`](../../lib/finance/bank/screens.dart) | 233 | — | — | 3 → 234 | — | — | — |
| [J063](01_catalog_f.md#j063) | [`lib/finance/bank/split.dart`](../../lib/finance/bank/split.dart) | — | — | — | — | — | — | — |
| [J064](01_catalog_f.md#j064) | [`lib/finance/bank/statement.dart`](../../lib/finance/bank/statement.dart) | 114 | — | — | — | — | — | — |
| [J065](01_catalog_f.md#j065) | [`lib/finance/bank/widgets.dart`](../../lib/finance/bank/widgets.dart) | 555, 559, 609, 621 | — | — | 3 → 478, 625 | 4 → 325 | 7 → 473<br>8 → 721<br>13 → 468 | — |

## [F04](01_catalog_f.md#f04) · 15 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J095](01_catalog_f.md#j095) | [`lib/finance/payroll/accrual.dart`](../../lib/finance/payroll/accrual.dart) | 73 | — | — | 3 → 74 | — | — | — |
| [J096](01_catalog_f.md#j096) | [`lib/finance/payroll/contract.dart`](../../lib/finance/payroll/contract.dart) | — | — | — | — | — | — | — |
| [J097](01_catalog_f.md#j097) | [`lib/finance/payroll/directory.dart`](../../lib/finance/payroll/directory.dart) | 103 | — | — | 3 → 104 | — | — | — |
| [J098](01_catalog_f.md#j098) | [`lib/finance/payroll/employee.dart`](../../lib/finance/payroll/employee.dart) | — | — | — | — | — | — | — |
| [J099](01_catalog_f.md#j099) | [`lib/finance/payroll/forms.dart`](../../lib/finance/payroll/forms.dart) | 206, 390 | — | — | 3 → 213, 395 | — | — | 15 → 105 |
| [J100](01_catalog_f.md#j100) | [`lib/finance/payroll/obligations.dart`](../../lib/finance/payroll/obligations.dart) | — | — | — | — | — | — | — |
| [J101](01_catalog_f.md#j101) | [`lib/finance/payroll/payment_action.dart`](../../lib/finance/payroll/payment_action.dart) | — | — | — | — | — | — | — |
| [J102](01_catalog_f.md#j102) | [`lib/finance/payroll/payment_draft.dart`](../../lib/finance/payroll/payment_draft.dart) | 213 | — | — | 3 → 219 | — | 8 → 489 | — |
| [J103](01_catalog_f.md#j103) | [`lib/finance/payroll/payment_recovery.dart`](../../lib/finance/payroll/payment_recovery.dart) | 88 | 88 | — | — | — | — | — |
| [J104](01_catalog_f.md#j104) | [`lib/finance/payroll/payment_review.dart`](../../lib/finance/payroll/payment_review.dart) | 87 | — | — | 3 → 90 | — | 7 → 155 | — |
| [J105](01_catalog_f.md#j105) | [`lib/finance/payroll/payments.dart`](../../lib/finance/payroll/payments.dart) | 210, 301, 393, 681, 780 | — | — | 3 → 412, 417, 718 | — | 7 → 426, 723 | — |
| [J106](01_catalog_f.md#j106) | [`lib/finance/payroll/report.dart`](../../lib/finance/payroll/report.dart) | 72 | — | — | 3 → 73 | — | 7 → 157 | — |
| [J107](01_catalog_f.md#j107) | [`lib/finance/payroll/screens.dart`](../../lib/finance/payroll/screens.dart) | 215 | — | — | 3 → 333 | 4 → 348 | 7 → 232 | — |
| [J108](01_catalog_f.md#j108) | [`lib/finance/payroll/settlement.dart`](../../lib/finance/payroll/settlement.dart) | — | — | — | — | — | — | — |
| [J109](01_catalog_f.md#j109) | [`lib/finance/payroll/ui.dart`](../../lib/finance/payroll/ui.dart) | — | — | — | — | — | — | — |

## [F05](01_catalog_f.md#f05) · 15 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J110](01_catalog_f.md#j110) | [`lib/finance/purchases/act_template.dart`](../../lib/finance/purchases/act_template.dart) | 27, 41 | — | — | 3 → 42 | — | 13 → 71 | — |
| [J111](01_catalog_f.md#j111) | [`lib/finance/purchases/actions.dart`](../../lib/finance/purchases/actions.dart) | 185, 219, 292, 388 | — | — | 3 → 223, 294 | — | 13 → 884, 1153 | — |
| [J112](01_catalog_f.md#j112) | [`lib/finance/purchases/budget.dart`](../../lib/finance/purchases/budget.dart) | 38, 330 | — | — | 3 → 105, 334 | — | 8 → 189 | — |
| [J113](01_catalog_f.md#j113) | [`lib/finance/purchases/budget_approval.dart`](../../lib/finance/purchases/budget_approval.dart) | 213 | — | — | 3 → 217 | — | — | — |
| [J114](01_catalog_f.md#j114) | [`lib/finance/purchases/control_recipient.dart`](../../lib/finance/purchases/control_recipient.dart) | 50 | — | — | 3 → 51 | — | 8 → 120 | — |
| [J115](01_catalog_f.md#j115) | [`lib/finance/purchases/detail.dart`](../../lib/finance/purchases/detail.dart) | 110 | — | — | 3 → 217 | — | 8 → 212 | — |
| [J116](01_catalog_f.md#j116) | [`lib/finance/purchases/document_drafts.dart`](../../lib/finance/purchases/document_drafts.dart) | — | — | — | 3 → 25 | — | — | — |
| [J117](01_catalog_f.md#j117) | [`lib/finance/purchases/documents.dart`](../../lib/finance/purchases/documents.dart) | 140, 571, 629, 698, 708, 742, 843 | — | — | — | — | 8 → 265, 370, 1107 | 15 → 165, 665 |
| [J118](01_catalog_f.md#j118) | [`lib/finance/purchases/drafts.dart`](../../lib/finance/purchases/drafts.dart) | 69, 123, 179, 210, 226 | 69 | — | — | — | — | 15 → 136, 246 |
| [J119](01_catalog_f.md#j119) | [`lib/finance/purchases/editor.dart`](../../lib/finance/purchases/editor.dart) | 234, 272, 316, 1204 | — | — | 3 → 275, 1207 | — | 13 → 515, 1111 | — |
| [J120](01_catalog_f.md#j120) | [`lib/finance/purchases/incident_block.dart`](../../lib/finance/purchases/incident_block.dart) | 235, 404, 481, 587, 602 | — | 404 | 3 → 302, 486, 570 | 4 → 411, 486 | 8 → 804 | 15 → 422, 498 |
| [J121](01_catalog_f.md#j121) | [`lib/finance/purchases/presentation.dart`](../../lib/finance/purchases/presentation.dart) | — | — | — | — | — | — | — |
| [J122](01_catalog_f.md#j122) | [`lib/finance/purchases/queue.dart`](../../lib/finance/purchases/queue.dart) | 45, 122, 662, 684 | 45 | — | 3 → 299, 685 | — | 13 → 722 | — |
| [J123](01_catalog_f.md#j123) | [`lib/finance/purchases/screens.dart`](../../lib/finance/purchases/screens.dart) | 186 | — | — | — | — | 13 → 209 | — |
| [J124](01_catalog_f.md#j124) | [`lib/finance/purchases/widgets.dart`](../../lib/finance/purchases/widgets.dart) | 294 | — | — | 3 → 18, 310 | — | 7 → 12, 349 | — |

## [F06](01_catalog_f.md#f06) · 35 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J013](01_catalog_f.md#j013) | [`lib/finance/advances/access.dart`](../../lib/finance/advances/access.dart) | 82, 115, 326 | — | — | — | 4 → 86, 111, 120 | 8 → 214<br>13 → 210 | — |
| [J014](01_catalog_f.md#j014) | [`lib/finance/advances/activity.dart`](../../lib/finance/advances/activity.dart) | 273 | — | — | — | — | — | — |
| [J015](01_catalog_f.md#j015) | [`lib/finance/advances/activity_editor.dart`](../../lib/finance/advances/activity_editor.dart) | 103, 241, 243, 300 | — | — | — | — | 8 → 471 | — |
| [J016](01_catalog_f.md#j016) | [`lib/finance/advances/activity_summary.dart`](../../lib/finance/advances/activity_summary.dart) | 63, 73 | — | — | — | — | 8 → 236 | — |
| [J017](01_catalog_f.md#j017) | [`lib/finance/advances/annual.dart`](../../lib/finance/advances/annual.dart) | 175, 223, 459 | — | — | — | — | 8 → 319 | — |
| [J018](01_catalog_f.md#j018) | [`lib/finance/advances/api.dart`](../../lib/finance/advances/api.dart) | 177, 179, 229, 231, 263, 286, 288, 306, 394, 434, 447 | 447 | — | 3 → 182 | — | — | — |
| [J019](01_catalog_f.md#j019) | [`lib/finance/advances/assist.dart`](../../lib/finance/advances/assist.dart) | 143, 170, 270, 292 | — | — | — | — | 8 → 406 | — |
| [J020](01_catalog_f.md#j020) | [`lib/finance/advances/assist_links.dart`](../../lib/finance/advances/assist_links.dart) | 52 | — | 52 | — | — | — | — |
| [J021](01_catalog_f.md#j021) | [`lib/finance/advances/assist_navigation.dart`](../../lib/finance/advances/assist_navigation.dart) | 70 | — | 70 | — | — | 7 → 224<br>13 → 220 | — |
| [J022](01_catalog_f.md#j022) | [`lib/finance/advances/assist_spotlight.dart`](../../lib/finance/advances/assist_spotlight.dart) | 54, 56, 72, 74 | 54, 56 | 72, 74 | — | — | — | — |
| [J023](01_catalog_f.md#j023) | [`lib/finance/advances/bank.dart`](../../lib/finance/advances/bank.dart) | 223, 433 | — | — | — | 4 → 227, 437 | 8 → 395<br>13 → 391 | — |
| [J024](01_catalog_f.md#j024) | [`lib/finance/advances/bank_editor.dart`](../../lib/finance/advances/bank_editor.dart) | 103, 241 | — | — | — | 4 → 37 | 8 → 516, 604<br>13 → 600 | 16 → 23, 111 |
| [J025](01_catalog_f.md#j025) | [`lib/finance/advances/case_screen.dart`](../../lib/finance/advances/case_screen.dart) | 592 | — | — | — | 4 → 596 | 8 → 612<br>13 → 608 | 15 → 554 |
| [J026](01_catalog_f.md#j026) | [`lib/finance/advances/cash.dart`](../../lib/finance/advances/cash.dart) | 237 | — | — | — | 4 → 241 | — | — |
| [J027](01_catalog_f.md#j027) | [`lib/finance/advances/cash_actions.dart`](../../lib/finance/advances/cash_actions.dart) | 102, 231, 254 | — | — | — | 4 → 217 | 8 → 460 | — |
| [J028](01_catalog_f.md#j028) | [`lib/finance/advances/cash_desk.dart`](../../lib/finance/advances/cash_desk.dart) | 73, 140, 153 | — | — | — | — | 8 → 173 | 15 → 116 |
| [J029](01_catalog_f.md#j029) | [`lib/finance/advances/expense.dart`](../../lib/finance/advances/expense.dart) | 350, 405, 553 | — | — | — | 4 → 90 | 8 → 299<br>13 → 295 | — |
| [J030](01_catalog_f.md#j030) | [`lib/finance/advances/expense_form.dart`](../../lib/finance/advances/expense_form.dart) | 182, 200, 235, 361 | — | — | — | — | 8 → 383 | — |
| [J031](01_catalog_f.md#j031) | [`lib/finance/advances/expense_rows.dart`](../../lib/finance/advances/expense_rows.dart) | 37, 395 | — | 37, 395 | — | — | — | 15 → 210 |
| [J032](01_catalog_f.md#j032) | [`lib/finance/advances/export.dart`](../../lib/finance/advances/export.dart) | 181, 208, 280 | — | — | — | — | 8 → 420, 556 | — |
| [J033](01_catalog_f.md#j033) | [`lib/finance/advances/forms.dart`](../../lib/finance/advances/forms.dart) | 133, 146 | — | — | — | 4 → 150 | 8 → 380, 419 | 15 → 198 |
| [J034](01_catalog_f.md#j034) | [`lib/finance/advances/hub.dart`](../../lib/finance/advances/hub.dart) | 385, 422 | — | — | — | — | 8 → 639 | 16 → 454 |
| [J035](01_catalog_f.md#j035) | [`lib/finance/advances/legacy.dart`](../../lib/finance/advances/legacy.dart) | 146, 190 | — | — | — | — | 8 → 468 | — |
| [J036](01_catalog_f.md#j036) | [`lib/finance/advances/purchases.dart`](../../lib/finance/advances/purchases.dart) | 213, 306 | — | — | — | 4 → 310 | — | — |
| [J037](01_catalog_f.md#j037) | [`lib/finance/advances/purchases_decision.dart`](../../lib/finance/advances/purchases_decision.dart) | 69, 87 | — | — | — | — | 8 → 439 | — |
| [J038](01_catalog_f.md#j038) | [`lib/finance/advances/purchases_editor.dart`](../../lib/finance/advances/purchases_editor.dart) | 297, 372, 393, 421 | — | — | — | 4 → 395 | — | — |
| [J039](01_catalog_f.md#j039) | [`lib/finance/advances/records.dart`](../../lib/finance/advances/records.dart) | 184 | — | — | — | — | 8 → 290 | 16 → 216 |
| [J040](01_catalog_f.md#j040) | [`lib/finance/advances/records_detail.dart`](../../lib/finance/advances/records_detail.dart) | 36, 408 | — | — | — | — | 8 → 252 | 15 → 48 |
| [J041](01_catalog_f.md#j041) | [`lib/finance/advances/records_editor.dart`](../../lib/finance/advances/records_editor.dart) | 142, 151, 168, 204, 280, 296, 340, 397, 402 | 142, 397 | — | — | 4 → 165, 407 | 8 → 538, 808 | — |
| [J042](01_catalog_f.md#j042) | [`lib/finance/advances/reports.dart`](../../lib/finance/advances/reports.dart) | 189, 209, 481 | — | — | — | — | 8 → 584 | — |
| [J043](01_catalog_f.md#j043) | [`lib/finance/advances/staff.dart`](../../lib/finance/advances/staff.dart) | 234, 530 | — | — | — | 4 → 534 | 8 → 326, 492<br>13 → 488 | — |
| [J044](01_catalog_f.md#j044) | [`lib/finance/advances/staff_editor.dart`](../../lib/finance/advances/staff_editor.dart) | 146, 164 | — | — | — | — | — | — |
| [J045](01_catalog_f.md#j045) | [`lib/finance/advances/tasks.dart`](../../lib/finance/advances/tasks.dart) | 158 | — | — | — | 4 → 144 | 8 → 216 | — |
| [J046](01_catalog_f.md#j046) | [`lib/finance/advances/tasks_push.dart`](../../lib/finance/advances/tasks_push.dart) | 42 | — | 42 | — | — | — | — |
| [J047](01_catalog_f.md#j047) | [`lib/finance/advances/tasks_settings.dart`](../../lib/finance/advances/tasks_settings.dart) | 52, 65, 91, 157 | — | — | — | 4 → 67, 155 | — | — |

## [F07](01_catalog_f.md#f07) · 7 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J148](01_catalog_f.md#j148) | [`lib/finance/tasks/forms.dart`](../../lib/finance/tasks/forms.dart) | — | — | — | — | — | 7 → 142 | — |
| [J149](01_catalog_f.md#j149) | [`lib/finance/tasks/obligation_form.dart`](../../lib/finance/tasks/obligation_form.dart) | 94, 134, 257 | — | — | 3 → 135, 264 | — | 8 → 456, 497 | — |
| [J150](01_catalog_f.md#j150) | [`lib/finance/tasks/obligations.dart`](../../lib/finance/tasks/obligations.dart) | 177, 187, 248 | — | — | 3 → 191, 249 | — | 8 → 291 | — |
| [J151](01_catalog_f.md#j151) | [`lib/finance/tasks/reminder.dart`](../../lib/finance/tasks/reminder.dart) | — | — | — | — | — | — | — |
| [J152](01_catalog_f.md#j152) | [`lib/finance/tasks/schedule.dart`](../../lib/finance/tasks/schedule.dart) | 65 | — | — | 3 → 73, 76 | — | — | — |
| [J153](01_catalog_f.md#j153) | [`lib/finance/tasks/screens.dart`](../../lib/finance/tasks/screens.dart) | 207, 249, 479 | — | — | 3 → 269, 492 | — | 7 → 564<br>8 → 595 | 15 → 396 |
| [J154](01_catalog_f.md#j154) | [`lib/finance/tasks/summary.dart`](../../lib/finance/tasks/summary.dart) | — | — | — | — | — | — | — |

## [F08](01_catalog_f.md#f08) · 13 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J135](01_catalog_f.md#j135) | [`lib/finance/reports/analytics.dart`](../../lib/finance/reports/analytics.dart) | — | — | — | — | — | 8 → 89 | — |
| [J136](01_catalog_f.md#j136) | [`lib/finance/reports/data.dart`](../../lib/finance/reports/data.dart) | — | — | — | — | — | — | — |
| [J137](01_catalog_f.md#j137) | [`lib/finance/reports/filters.dart`](../../lib/finance/reports/filters.dart) | — | — | — | — | — | — | — |
| [J138](01_catalog_f.md#j138) | [`lib/finance/reports/operations.dart`](../../lib/finance/reports/operations.dart) | — | — | — | — | — | — | — |
| [J139](01_catalog_f.md#j139) | [`lib/finance/reports/preferences.dart`](../../lib/finance/reports/preferences.dart) | — | — | — | — | — | — | — |
| [J140](01_catalog_f.md#j140) | [`lib/finance/reports/presentation.dart`](../../lib/finance/reports/presentation.dart) | — | — | — | — | — | — | — |
| [J141](01_catalog_f.md#j141) | [`lib/finance/reports/purchases.dart`](../../lib/finance/reports/purchases.dart) | 137, 161, 251 | — | — | 3 → 259 | — | 8 → 384 | — |
| [J142](01_catalog_f.md#j142) | [`lib/finance/reports/reconciliation.dart`](../../lib/finance/reports/reconciliation.dart) | — | — | — | — | — | — | — |
| [J143](01_catalog_f.md#j143) | [`lib/finance/reports/rso.dart`](../../lib/finance/reports/rso.dart) | — | — | — | — | — | — | — |
| [J144](01_catalog_f.md#j144) | [`lib/finance/reports/rso_editor.dart`](../../lib/finance/reports/rso_editor.dart) | 109, 143, 170, 344, 357 | — | — | 3 → 110, 145, 171, 360 | 4 → 137, 346 | 8 → 700 | — |
| [J145](01_catalog_f.md#j145) | [`lib/finance/reports/rso_page.dart`](../../lib/finance/reports/rso_page.dart) | 104, 202 | — | — | 3 → 110, 206 | 4 → 206 | 8 → 249 | — |
| [J146](01_catalog_f.md#j146) | [`lib/finance/reports/screens.dart`](../../lib/finance/reports/screens.dart) | 329, 395, 403, 478 | — | — | 3 → 248 | 4 → 440, 472 | 8 → 685 | 16 → 187 |
| [J147](01_catalog_f.md#j147) | [`lib/finance/reports/trend.dart`](../../lib/finance/reports/trend.dart) | — | — | — | — | — | — | — |

## [F09](01_catalog_f.md#f09) · 6 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J007](01_catalog_f.md#j007) | [`lib/finance/activity/archive.dart`](../../lib/finance/activity/archive.dart) | 102 | — | — | 3 → 112 | — | 8 → 254 | — |
| [J008](01_catalog_f.md#j008) | [`lib/finance/activity/data.dart`](../../lib/finance/activity/data.dart) | — | — | — | — | — | — | — |
| [J009](01_catalog_f.md#j009) | [`lib/finance/activity/evidence.dart`](../../lib/finance/activity/evidence.dart) | — | — | — | — | — | — | — |
| [J010](01_catalog_f.md#j010) | [`lib/finance/activity/preparation.dart`](../../lib/finance/activity/preparation.dart) | — | — | — | — | — | — | — |
| [J011](01_catalog_f.md#j011) | [`lib/finance/activity/preview.dart`](../../lib/finance/activity/preview.dart) | — | — | — | — | — | — | — |
| [J012](01_catalog_f.md#j012) | [`lib/finance/activity/screens.dart`](../../lib/finance/activity/screens.dart) | 173, 251 | — | — | 3 → 188, 261 | 4 → 239 | 8 → 289 | — |

## [F10](01_catalog_f.md#f10) · 9 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J048](01_catalog_f.md#j048) | [`lib/finance/annual/bundle_views.dart`](../../lib/finance/annual/bundle_views.dart) | — | — | — | — | — | — | — |
| [J049](01_catalog_f.md#j049) | [`lib/finance/annual/bundles.dart`](../../lib/finance/annual/bundles.dart) | 158, 199, 259, 285, 358 | — | — | 3 → 140 | 4 → 569 | 8 → 621 | 15 → 308, 455 |
| [J050](01_catalog_f.md#j050) | [`lib/finance/annual/conflicts.dart`](../../lib/finance/annual/conflicts.dart) | — | — | — | — | — | — | — |
| [J051](01_catalog_f.md#j051) | [`lib/finance/annual/data.dart`](../../lib/finance/annual/data.dart) | — | — | — | — | — | — | — |
| [J052](01_catalog_f.md#j052) | [`lib/finance/annual/drafts.dart`](../../lib/finance/annual/drafts.dart) | — | — | — | — | — | — | — |
| [J053](01_catalog_f.md#j053) | [`lib/finance/annual/editor.dart`](../../lib/finance/annual/editor.dart) | 453 | — | — | — | — | — | — |
| [J054](01_catalog_f.md#j054) | [`lib/finance/annual/pages.dart`](../../lib/finance/annual/pages.dart) | — | — | — | — | — | — | — |
| [J055](01_catalog_f.md#j055) | [`lib/finance/annual/presentation.dart`](../../lib/finance/annual/presentation.dart) | — | — | — | — | — | — | — |
| [J056](01_catalog_f.md#j056) | [`lib/finance/annual/screens.dart`](../../lib/finance/annual/screens.dart) | 232, 254, 286, 427, 518, 637, 727, 829 | — | — | 3 → 546 | 4 → 817, 876 | 8 → 1056 | 15 → 343, 552 |

## [F11](01_catalog_f.md#f11) · 3 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J066](01_catalog_f.md#j066) | [`lib/finance/building_year/drafts.dart`](../../lib/finance/building_year/drafts.dart) | — | — | — | — | — | — | — |
| [J067](01_catalog_f.md#j067) | [`lib/finance/building_year/guidance.dart`](../../lib/finance/building_year/guidance.dart) | — | — | — | — | — | — | — |
| [J068](01_catalog_f.md#j068) | [`lib/finance/building_year/screens.dart`](../../lib/finance/building_year/screens.dart) | 235, 316, 353, 398, 421, 569, 645 | — | — | 3 → 236, 330, 571, 647 | 4 → 493 | 8 → 1439 | 15 → 450, 850 |

## [H01](01_catalog_h.md#h01) · 14 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J245](01_catalog_h.md#j245) | [`lib/providers/cached_tile_provider.dart`](../../lib/providers/cached_tile_provider.dart) | 21, 97, 99, 174, 197, 229 | — | — | — | — | — | — |
| [J259](01_catalog_h.md#j259) | [`lib/providers/map_providers.dart`](../../lib/providers/map_providers.dart) | 302, 395, 416 | — | 302 | — | — | — | — |
| [J260](01_catalog_h.md#j260) | [`lib/providers/map_providers.g.dart`](../../lib/providers/map_providers.g.dart) | — | — | — | — | — | — | — |
| [J261](01_catalog_h.md#j261) | [`lib/providers/map_tile_provider.dart`](../../lib/providers/map_tile_provider.dart) | 166, 175, 217, 224 | 166, 175, 217, 224 | — | — | — | — | — |
| [J262](01_catalog_h.md#j262) | [`lib/providers/map_tile_provider.g.dart`](../../lib/providers/map_tile_provider.g.dart) | — | — | — | — | — | — | — |
| [J349](01_catalog_h.md#j349) | [`lib/screens/map_screen.dart`](../../lib/screens/map_screen.dart) | 478, 569, 939, 959, 984, 993, 1002, 1113, 1154, 1377, 1682, 1917, 2101, 2197, 2320, 3055, 3098, 3124, 4263, 4271, 5884, 8124, 8181, 8333, 8360, 8371 | 939, 1113, 1682, 2197, 2320, 3055, 3124, 4263, 4271 | 1377 | — | 4 → 469, 480, 498, 553, 562, 571, 828, 849, 877, 900, 918, 965, 986, 995, 1004, 1122, 1697, 1906, 1919, 1934, 1984, 2090, 2103, 2118, 2145, 2160, 2199, 2218, 2237, 2249, 2277, 2282, 2869, 2908, 3100, 3232, 3245, 3254, 3272, 5880, 5886, 8126, 8152, 8179, 8183, 8191, 8207, 8316, 8331, 8356, 8362, 8369, 8373, 8399<br>6 → 881, 904, 922, 1699 | 7 → 4715, 5232<br>10 → 6599 | 15 → 487, 1970, 2134, 3238, 3260, 8198, 8233, 8389<br>16 → 314, 2713, 2972, 3080 |
| [J501](01_catalog_h.md#j501) | [`lib/services/offline_tile_warmer.dart`](../../lib/services/offline_tile_warmer.dart) | — | — | — | — | — | — | — |
| [J611](01_catalog_h.md#j611) | [`lib/utils/reload_map_stub.dart`](../../lib/utils/reload_map_stub.dart) | — | — | — | — | — | — | — |
| [J612](01_catalog_h.md#j612) | [`lib/utils/reload_map_web.dart`](../../lib/utils/reload_map_web.dart) | — | — | — | — | — | — | — |
| [J763](01_catalog_h.md#j763) | [`lib/widgets/map_floating_menu.dart`](../../lib/widgets/map_floating_menu.dart) | — | — | — | — | — | — | — |
| [J764](01_catalog_h.md#j764) | [`lib/widgets/map_house_rows.dart`](../../lib/widgets/map_house_rows.dart) | — | — | — | — | — | — | — |
| [J765](01_catalog_h.md#j765) | [`lib/widgets/map_markers.dart`](../../lib/widgets/map_markers.dart) | — | — | — | — | — | — | — |
| [J766](01_catalog_h.md#j766) | [`lib/widgets/map_trackpad_zoom_wrapper.dart`](../../lib/widgets/map_trackpad_zoom_wrapper.dart) | 55 | — | 55 | — | — | — | — |
| [J767](01_catalog_h.md#j767) | [`lib/widgets/merged_map_house.dart`](../../lib/widgets/merged_map_house.dart) | — | — | — | — | — | 8 → 49 | — |

## [H02](01_catalog_h.md#h02) · 34 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J218](01_catalog_h.md#j218) | [`lib/models/location_directory.dart`](../../lib/models/location_directory.dart) | — | — | — | — | — | — | — |
| [J219](01_catalog_h.md#j219) | [`lib/models/location_models.dart`](../../lib/models/location_models.dart) | — | — | — | — | — | — | — |
| [J220](01_catalog_h.md#j220) | [`lib/models/location_models.g.dart`](../../lib/models/location_models.g.dart) | — | — | — | — | — | — | — |
| [J249](01_catalog_h.md#j249) | [`lib/providers/house_directory_providers.dart`](../../lib/providers/house_directory_providers.dart) | 51 | — | 51 | — | — | — | — |
| [J291](01_catalog_h.md#j291) | [`lib/screens/address_book_screen.dart`](../../lib/screens/address_book_screen.dart) | 40, 233, 332, 338, 366, 395, 448, 584, 1213 | — | 40 | — | 4 → 328, 362, 397, 410, 440, 451, 634, 659, 704, 1208, 1215, 1244<br>6 → 661 | 7 → 1060<br>8 → 1033<br>10 → 1122, 1134 | 15 → 465, 648, 668, 1151 |
| [J323](01_catalog_h.md#j323) | [`lib/screens/entrance_assignment_screen.dart`](../../lib/screens/entrance_assignment_screen.dart) | 183, 366 | 183 | — | — | — | — | 15 → 328 |
| [J331](01_catalog_h.md#j331) | [`lib/screens/house_structure_screen.dart`](../../lib/screens/house_structure_screen.dart) | 97, 1036 | — | — | — | 4 → 128 | 7 → 260<br>10 → 267, 351, 472 | 15 → 906, 936, 971, 1001, 1104 |
| [J410](01_catalog_h.md#j410) | [`lib/screens/settings/house_export_screen.dart`](../../lib/screens/settings/house_export_screen.dart) | 135, 145 | — | — | — | — | 8 → 248 | — |
| [J457](01_catalog_h.md#j457) | [`lib/services/house_incidents_pdf_service.dart`](../../lib/services/house_incidents_pdf_service.dart) | — | — | — | — | — | — | — |
| [J482](01_catalog_h.md#j482) | [`lib/services/location_service.dart`](../../lib/services/location_service.dart) | 139, 193, 263, 277, 622, 697, 808 | — | — | 1 → 416 | — | — | — |
| [J554](01_catalog_h.md#j554) | [`lib/utils/address_search_helper.dart`](../../lib/utils/address_search_helper.dart) | — | — | — | — | — | — | — |
| [J563](01_catalog_h.md#j563) | [`lib/utils/building_cad.dart`](../../lib/utils/building_cad.dart) | — | — | — | — | — | — | — |
| [J564](01_catalog_h.md#j564) | [`lib/utils/building_form_data.dart`](../../lib/utils/building_form_data.dart) | — | — | — | — | — | — | — |
| [J566](01_catalog_h.md#j566) | [`lib/utils/compact_house_address.dart`](../../lib/utils/compact_house_address.dart) | — | — | — | — | — | — | — |
| [J570](01_catalog_h.md#j570) | [`lib/utils/directory_search.dart`](../../lib/utils/directory_search.dart) | — | — | — | — | — | — | — |
| [J585](01_catalog_h.md#j585) | [`lib/utils/house_row_search.dart`](../../lib/utils/house_row_search.dart) | — | — | — | — | — | — | — |
| [J613](01_catalog_h.md#j613) | [`lib/utils/roof_geometry.dart`](../../lib/utils/roof_geometry.dart) | — | — | — | — | — | — | — |
| [J634](01_catalog_h.md#j634) | [`lib/widgets/address_directory_controls.dart`](../../lib/widgets/address_directory_controls.dart) | — | — | — | — | — | — | — |
| [J635](01_catalog_h.md#j635) | [`lib/widgets/address_directory_row.dart`](../../lib/widgets/address_directory_row.dart) | 507 | — | — | — | 4 → 511 | — | 16 → 687 |
| [J641](01_catalog_h.md#j641) | [`lib/widgets/address_reference_lookup.dart`](../../lib/widgets/address_reference_lookup.dart) | 83 | — | — | — | — | 8 → 336 | 15 → 178 |
| [J705](01_catalog_h.md#j705) | [`lib/widgets/house_detail/house_boiler_card.dart`](../../lib/widgets/house_detail/house_boiler_card.dart) | — | — | — | — | 4 → 37 | — | — |
| [J706](01_catalog_h.md#j706) | [`lib/widgets/house_detail/house_detail_sheet.dart`](../../lib/widgets/house_detail/house_detail_sheet.dart) | 303, 389 | — | — | 2 → 309 | 4 → 138, 150, 281, 307, 344, 352, 391<br>6 → 290 | 7 → 1017 | 15 → 164, 339<br>16 → 49, 372 |
| [J707](01_catalog_h.md#j707) | [`lib/widgets/house_detail/house_incidents_card.dart`](../../lib/widgets/house_detail/house_incidents_card.dart) | — | — | — | — | — | — | — |
| [J708](01_catalog_h.md#j708) | [`lib/widgets/house_detail/house_incidents_pdf_sheet.dart`](../../lib/widgets/house_detail/house_incidents_pdf_sheet.dart) | 128, 141, 221, 254, 256, 259 | 128, 141 | — | — | 4 → 280, 293, 307<br>6 → 297 | 7 → 600, 617 | 16 → 31 |
| [J709](01_catalog_h.md#j709) | [`lib/widgets/house_detail/house_info_card.dart`](../../lib/widgets/house_detail/house_info_card.dart) | — | — | — | — | 4 → 31 | — | — |
| [J710](01_catalog_h.md#j710) | [`lib/widgets/house_detail/house_media_docs.dart`](../../lib/widgets/house_detail/house_media_docs.dart) | 147, 184, 665, 738, 823, 869 | — | — | — | 4 → 140, 176, 186, 671, 729, 740, 785, 811, 825, 861, 871<br>6 → 815 | 7 → 297, 495, 518, 1012, 1068, 1250, 1281<br>10 → 1073 | 15 → 1358<br>16 → 64, 585 |
| [J711](01_catalog_h.md#j711) | [`lib/widgets/house_document_upload_dialog.dart`](../../lib/widgets/house_document_upload_dialog.dart) | 32 | 32 | — | — | — | — | 15 → 57 |
| [J712](01_catalog_h.md#j712) | [`lib/widgets/house_field_label.dart`](../../lib/widgets/house_field_label.dart) | — | — | — | — | — | — | — |
| [J713](01_catalog_h.md#j713) | [`lib/widgets/house_footprint_dialog.dart`](../../lib/widgets/house_footprint_dialog.dart) | 123 | — | — | — | — | 8 → 483 | — |
| [J714](01_catalog_h.md#j714) | [`lib/widgets/house_form_dialog.dart`](../../lib/widgets/house_form_dialog.dart) | 753, 916, 976, 1021, 1088, 1419 | 753, 916 | — | 1 → 281, 3456<br>2 → 1099, 1431 | 4 → 899, 922, 967, 978, 1014, 1023, 1125, 1147, 1163, 1248, 1317, 1559, 1570 | 7 → 2382, 2630<br>13 → 2729 | 15 → 575, 1426, 1473, 1490<br>16 → 2945 |
| [J716](01_catalog_h.md#j716) | [`lib/widgets/house_kind_filter.dart`](../../lib/widgets/house_kind_filter.dart) | — | — | — | — | — | — | — |
| [J717](01_catalog_h.md#j717) | [`lib/widgets/house_selection_dialog.dart`](../../lib/widgets/house_selection_dialog.dart) | 562, 611 | — | — | — | 4 → 577, 618 | 7 → 925, 976<br>10 → 927, 939 | 15 → 64, 87, 436 |
| [J718](01_catalog_h.md#j718) | [`lib/widgets/house_type_illustration.dart`](../../lib/widgets/house_type_illustration.dart) | — | — | — | — | — | — | — |
| [J783](01_catalog_h.md#j783) | [`lib/widgets/paged_house_list.dart`](../../lib/widgets/paged_house_list.dart) | 139 | — | — | — | — | 7 → 216 | — |

## [H03](01_catalog_h.md#h03) · 4 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J580](01_catalog_h.md#j580) | [`lib/utils/gis_work_values.dart`](../../lib/utils/gis_work_values.dart) | — | — | — | — | — | — | — |
| [J719](01_catalog_h.md#j719) | [`lib/widgets/house_work_plans_screen.dart`](../../lib/widgets/house_work_plans_screen.dart) | 230, 318, 368 | — | — | — | 4 → 422 | 7 → 497, 534, 593<br>10 → 838, 1813 | 15 → 349, 387, 1148<br>16 → 902 |
| [J720](01_catalog_h.md#j720) | [`lib/widgets/house_work_reports_screen.dart`](../../lib/widgets/house_work_reports_screen.dart) | 276, 384, 426 | — | — | — | 4 → 1291 | 7 → 534, 645, 797<br>10 → 803 | 15 → 411, 776<br>16 → 1267 |
| [J721](01_catalog_h.md#j721) | [`lib/widgets/house_works_screen.dart`](../../lib/widgets/house_works_screen.dart) | 222, 318, 374 | — | — | — | 4 → 385 | 7 → 484, 543, 602<br>10 → 746 | 15 → 351<br>16 → 808 |

## [H04](01_catalog_h.md#h04) · 8 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J221](01_catalog_h.md#j221) | [`lib/models/management_company_models.dart`](../../lib/models/management_company_models.dart) | — | — | — | — | — | — | — |
| [J222](01_catalog_h.md#j222) | [`lib/models/management_company_models.g.dart`](../../lib/models/management_company_models.g.dart) | — | — | — | — | — | — | — |
| [J258](01_catalog_h.md#j258) | [`lib/providers/management_company_providers.dart`](../../lib/providers/management_company_providers.dart) | 24 | — | — | — | — | — | — |
| [J346](01_catalog_h.md#j346) | [`lib/screens/management_company_detail_screen.dart`](../../lib/screens/management_company_detail_screen.dart) | 82, 95, 144 | — | — | — | 4 → 35, 88, 97, 137, 146, 159 | — | — |
| [J347](01_catalog_h.md#j347) | [`lib/screens/management_company_form_screen.dart`](../../lib/screens/management_company_form_screen.dart) | 171, 209 | — | — | — | 4 → 115, 164, 201, 214 | 7 → 274 | — |
| [J348](01_catalog_h.md#j348) | [`lib/screens/management_company_list_screen.dart`](../../lib/screens/management_company_list_screen.dart) | 66 | — | — | — | 4 → 35, 59, 68 | 7 → 157<br>10 → 159, 336 | — |
| [J483](01_catalog_h.md#j483) | [`lib/services/management_company_service.dart`](../../lib/services/management_company_service.dart) | — | — | — | — | — | — | — |
| [J762](01_catalog_h.md#j762) | [`lib/widgets/management_company_selection_dialog.dart`](../../lib/widgets/management_company_selection_dialog.dart) | 64 | — | — | — | — | 7 → 137<br>10 → 139, 151 | — |

## [H05](01_catalog_h.md#h05) · 30 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J162](01_catalog_h.md#j162) | [`lib/management_registry/gis_manual_dialog.dart`](../../lib/management_registry/gis_manual_dialog.dart) | 116, 167, 990 | — | — | — | — | 8 → 910, 1182 | 15 → 28 |
| [J163](01_catalog_h.md#j163) | [`lib/management_registry/gis_placement.dart`](../../lib/management_registry/gis_placement.dart) | — | — | — | — | — | — | — |
| [J164](01_catalog_h.md#j164) | [`lib/management_registry/gis_placement_card.dart`](../../lib/management_registry/gis_placement_card.dart) | — | — | — | — | 4 → 34 | — | — |
| [J165](01_catalog_h.md#j165) | [`lib/management_registry/gis_placement_dialog.dart`](../../lib/management_registry/gis_placement_dialog.dart) | 106, 127 | — | — | — | — | 8 → 324 | 15 → 33 |
| [J166](01_catalog_h.md#j166) | [`lib/management_registry/gis_report_screen.dart`](../../lib/management_registry/gis_report_screen.dart) | 914, 941, 2040 | 941 | — | — | 4 → 916, 2019, 2065 | 10 → 688, 953 | — |
| [J167](01_catalog_h.md#j167) | [`lib/management_registry/house_duplicates_screen.dart`](../../lib/management_registry/house_duplicates_screen.dart) | 172, 423 | — | — | — | — | — | 15 → 184 |
| [J168](01_catalog_h.md#j168) | [`lib/management_registry/house_management.dart`](../../lib/management_registry/house_management.dart) | — | — | — | — | 4 → 237 | — | — |
| [J169](01_catalog_h.md#j169) | [`lib/management_registry/house_merge_dialog.dart`](../../lib/management_registry/house_merge_dialog.dart) | 289, 377 | — | — | — | — | 8 → 1039 | 15 → 29, 330 |
| [J170](01_catalog_h.md#j170) | [`lib/management_registry/management_registry_screen.dart`](../../lib/management_registry/management_registry_screen.dart) | 84, 339, 377 | — | 84 | — | — | 7 → 1171 | 15 → 481 |
| [J171](01_catalog_h.md#j171) | [`lib/management_registry/map_link_dialog.dart`](../../lib/management_registry/map_link_dialog.dart) | 429 | — | — | — | — | 8 → 507, 943, 1035 | 15 → 117, 350 |
| [J172](01_catalog_h.md#j172) | [`lib/management_registry/map_navigation.dart`](../../lib/management_registry/map_navigation.dart) | 44 | — | — | — | 4 → 36, 46 | — | — |
| [J173](01_catalog_h.md#j173) | [`lib/management_registry/map_registry.dart`](../../lib/management_registry/map_registry.dart) | 334, 360, 423, 427, 434, 440 | 423, 434 | — | — | — | — | — |
| [J174](01_catalog_h.md#j174) | [`lib/management_registry/merged_house.dart`](../../lib/management_registry/merged_house.dart) | — | — | — | — | — | — | — |
| [J175](01_catalog_h.md#j175) | [`lib/management_registry/registry_address_check.dart`](../../lib/management_registry/registry_address_check.dart) | — | — | — | — | — | — | — |
| [J176](01_catalog_h.md#j176) | [`lib/management_registry/registry_cards.dart`](../../lib/management_registry/registry_cards.dart) | — | — | — | — | 4 → 557, 1310 | — | — |
| [J177](01_catalog_h.md#j177) | [`lib/management_registry/registry_city.dart`](../../lib/management_registry/registry_city.dart) | — | — | — | — | — | — | — |
| [J178](01_catalog_h.md#j178) | [`lib/management_registry/registry_common.dart`](../../lib/management_registry/registry_common.dart) | — | — | — | — | 4 → 204 | 8 → 722<br>10 → 171 | 15 → 667 |
| [J179](01_catalog_h.md#j179) | [`lib/management_registry/registry_company_card.dart`](../../lib/management_registry/registry_company_card.dart) | — | — | — | — | — | — | — |
| [J180](01_catalog_h.md#j180) | [`lib/management_registry/registry_company_history.dart`](../../lib/management_registry/registry_company_history.dart) | — | — | — | — | — | — | — |
| [J181](01_catalog_h.md#j181) | [`lib/management_registry/registry_curation.dart`](../../lib/management_registry/registry_curation.dart) | 338 | — | — | — | — | — | — |
| [J182](01_catalog_h.md#j182) | [`lib/management_registry/registry_edits.dart`](../../lib/management_registry/registry_edits.dart) | 698, 704, 1784 | — | — | — | — | 8 → 1028, 1906, 2127, 2693 | — |
| [J183](01_catalog_h.md#j183) | [`lib/management_registry/registry_history.dart`](../../lib/management_registry/registry_history.dart) | 68 | — | — | — | — | — | — |
| [J184](01_catalog_h.md#j184) | [`lib/management_registry/registry_imports.dart`](../../lib/management_registry/registry_imports.dart) | 88, 117, 174, 1076, 1140, 1254, 1277, 1313 | — | — | — | — | 7 → 401<br>8 → 246, 1661, 1663, 1720 | — |
| [J185](01_catalog_h.md#j185) | [`lib/management_registry/registry_map_filter.dart`](../../lib/management_registry/registry_map_filter.dart) | — | — | — | — | — | — | 15 → 70 |
| [J186](01_catalog_h.md#j186) | [`lib/management_registry/registry_monitor.dart`](../../lib/management_registry/registry_monitor.dart) | 470, 863, 1177 | — | — | — | — | — | — |
| [J187](01_catalog_h.md#j187) | [`lib/management_registry/registry_review.dart`](../../lib/management_registry/registry_review.dart) | — | — | — | — | — | — | — |
| [J188](01_catalog_h.md#j188) | [`lib/management_registry/registry_service.dart`](../../lib/management_registry/registry_service.dart) | 180 | — | — | — | — | — | — |
| [J189](01_catalog_h.md#j189) | [`lib/management_registry/registry_workspace.dart`](../../lib/management_registry/registry_workspace.dart) | — | — | — | — | — | — | — |
| [J373](01_catalog_h.md#j373) | [`lib/screens/registry_access_screen.dart`](../../lib/screens/registry_access_screen.dart) | 103, 202 | — | — | — | 4 → 113 | 8 → 264 | 15 → 171 |
| [J526](01_catalog_h.md#j526) | [`lib/services/registry_access_service.dart`](../../lib/services/registry_access_service.dart) | — | — | — | — | — | — | — |

## [H06](01_catalog_h.md#h06) · 30 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J203](01_catalog_h.md#j203) | [`lib/models/boiler_house_models.dart`](../../lib/models/boiler_house_models.dart) | — | — | — | — | — | — | — |
| [J204](01_catalog_h.md#j204) | [`lib/models/boiler_house_models.g.dart`](../../lib/models/boiler_house_models.g.dart) | — | — | — | — | — | — | — |
| [J234](01_catalog_h.md#j234) | [`lib/models/telemetry_models.dart`](../../lib/models/telemetry_models.dart) | — | — | — | — | — | — | — |
| [J244](01_catalog_h.md#j244) | [`lib/providers/boiler_digital_twin_provider.dart`](../../lib/providers/boiler_digital_twin_provider.dart) | 128, 168, 205, 253, 385, 420, 461, 496, 541, 570, 633, 659, 684, 701, 713, 729 | 128, 205, 253, 420, 496 | — | 2 → 469 | — | — | — |
| [J301](01_catalog_h.md#j301) | [`lib/screens/boiler_digital_twin_screen.dart`](../../lib/screens/boiler_digital_twin_screen.dart) | — | — | — | — | 4 → 1193 | 7 → 509, 602<br>8 → 1704 | 15 → 1165<br>16 → 1207 |
| [J302](01_catalog_h.md#j302) | [`lib/screens/boiler_houses_comparison_screen.dart`](../../lib/screens/boiler_houses_comparison_screen.dart) | 243 | — | — | 2 → 248 | — | 7 → 534<br>10 → 711 | — |
| [J321](01_catalog_h.md#j321) | [`lib/screens/digital_twin_pilot_kpi_screen.dart`](../../lib/screens/digital_twin_pilot_kpi_screen.dart) | 101, 126, 152 | — | — | 2 → 104 | 4 → 128, 154 | 10 → 312 | — |
| [J438](01_catalog_h.md#j438) | [`lib/services/boiler_house_service.dart`](../../lib/services/boiler_house_service.dart) | 165, 261, 335, 384 | 335, 384 | — | — | — | — | — |
| [J542](01_catalog_h.md#j542) | [`lib/services/telemetry_service.dart`](../../lib/services/telemetry_service.dart) | 105, 162, 386 | 105, 162, 386 | — | — | — | — | — |
| [J561](01_catalog_h.md#j561) | [`lib/utils/boiler_hover_scope.dart`](../../lib/utils/boiler_hover_scope.dart) | — | — | — | — | — | — | — |
| [J562](01_catalog_h.md#j562) | [`lib/utils/boiler_thermal_math.dart`](../../lib/utils/boiler_thermal_math.dart) | — | — | — | — | — | — | — |
| [J647](01_catalog_h.md#j647) | [`lib/widgets/boiler_house/boiler_3d_map_layer.dart`](../../lib/widgets/boiler_house/boiler_3d_map_layer.dart) | — | — | — | — | — | — | — |
| [J648](01_catalog_h.md#j648) | [`lib/widgets/boiler_house/boiler_house_detail_sheet.dart`](../../lib/widgets/boiler_house/boiler_house_detail_sheet.dart) | 171, 213 | 213 | — | — | 4 → 167, 173, 204 | 7 → 1438, 1450<br>8 → 1576 | 16 → 73 |
| [J649](01_catalog_h.md#j649) | [`lib/widgets/boiler_house/boiler_house_mini_card.dart`](../../lib/widgets/boiler_house/boiler_house_mini_card.dart) | — | — | — | — | — | — | — |
| [J650](01_catalog_h.md#j650) | [`lib/widgets/boiler_house/boiler_map_telemetry.dart`](../../lib/widgets/boiler_house/boiler_map_telemetry.dart) | — | — | — | — | — | — | — |
| [J651](01_catalog_h.md#j651) | [`lib/widgets/boiler_house/digital_twin/boiler_3d_scene_layouts.dart`](../../lib/widgets/boiler_house/digital_twin/boiler_3d_scene_layouts.dart) | — | — | — | — | — | — | — |
| [J652](01_catalog_h.md#j652) | [`lib/widgets/boiler_house/digital_twin/boiler_digital_twin_canvas.dart`](../../lib/widgets/boiler_house/digital_twin/boiler_digital_twin_canvas.dart) | — | — | — | — | — | — | — |
| [J653](01_catalog_h.md#j653) | [`lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart`](../../lib/widgets/boiler_house/digital_twin/boiler_live_telemetry_banner.dart) | — | — | — | — | — | — | — |
| [J654](01_catalog_h.md#j654) | [`lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart`](../../lib/widgets/boiler_house/digital_twin/ios_telemetry_trend_sheet.dart) | 172 | — | — | 2 → 176 | — | 7 → 1121 | 16 → 40 |
| [J655](01_catalog_h.md#j655) | [`lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart`](../../lib/widgets/boiler_house/digital_twin/telemetry_settings_sheet.dart) | 308, 407, 1946, 1971, 1991, 2008 | — | — | — | 4 → 331, 365, 383, 410, 1767, 1967, 1974, 2004, 2010, 3025 | 7 → 1790, 2775<br>8 → 2407<br>10 → 2973 | 16 → 29 |
| [J656](01_catalog_h.md#j656) | [`lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_appeals_tab.dart) | 117, 142, 168, 1312, 1333, 1354, 1381, 1411 | 1312 | — | 2 → 120 | 4 → 137, 144, 163, 170, 1159, 1357, 1384, 1406, 1414, 1733 | 7 → 1140<br>8 → 1498<br>10 → 482 | — |
| [J657](01_catalog_h.md#j657) | [`lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_efficiency_tab.dart) | 153, 183, 265, 301 | — | — | 2 → 156, 186 | 4 → 267, 292, 303 | 7 → 1829<br>10 → 392, 1101 | 15 → 277 |
| [J658](01_catalog_h.md#j658) | [`lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_equipment_tab.dart) | — | — | — | — | — | 8 → 728<br>10 → 304 | — |
| [J659](01_catalog_h.md#j659) | [`lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_events_journal_tab.dart) | 203, 316, 345, 388 | — | — | 2 → 208 | 4 → 308, 318, 337, 347, 390 | 7 → 523, 752<br>10 → 759 | — |
| [J660](01_catalog_h.md#j660) | [`lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart`](../../lib/widgets/boiler_house/digital_twin/twin_maintenance_tab.dart) | 120, 157, 209 | — | — | 2 → 123 | 4 → 152, 159, 204, 211 | 7 → 1425<br>8 → 1305, 1456<br>10 → 331, 523 | 15 → 132, 177 |
| [J661](01_catalog_h.md#j661) | [`lib/widgets/boiler_house/digital_twin/twin_node_popover.dart`](../../lib/widgets/boiler_house/digital_twin/twin_node_popover.dart) | — | — | — | — | — | — | — |
| [J662](01_catalog_h.md#j662) | [`lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart`](../../lib/widgets/boiler_house/digital_twin/twin_object_detail_dialog.dart) | 110 | 110 | — | — | — | — | — |
| [J663](01_catalog_h.md#j663) | [`lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart`](../../lib/widgets/boiler_house/digital_twin/twin_shell_sections.dart) | — | — | — | — | — | 8 → 997 | — |
| [J664](01_catalog_h.md#j664) | [`lib/widgets/boiler_house/digital_twin/twin_training_network.dart`](../../lib/widgets/boiler_house/digital_twin/twin_training_network.dart) | — | — | — | — | — | — | — |
| [J665](01_catalog_h.md#j665) | [`lib/widgets/boiler_house_form_dialog.dart`](../../lib/widgets/boiler_house_form_dialog.dart) | 212, 258, 319, 349, 498, 558 | — | — | — | 4 → 221, 251, 315, 352, 424, 443, 549, 563 | 7 → 723, 964, 982, 1034 | 16 → 268 |

## [H07](01_catalog_h.md#h07) · 14 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J211](01_catalog_h.md#j211) | [`lib/models/heating_network_models.dart`](../../lib/models/heating_network_models.dart) | — | — | — | — | — | — | — |
| [J264](01_catalog_h.md#j264) | [`lib/providers/network_editor_controller.dart`](../../lib/providers/network_editor_controller.dart) | 426, 579, 1446, 1618, 1714, 1753, 1903, 1944, 2006, 2019, 2029 | 2029 | 426, 1714, 2019 | — | — | — | — |
| [J456](01_catalog_h.md#j456) | [`lib/services/heating_network_service.dart`](../../lib/services/heating_network_service.dart) | 51 | — | 51 | — | — | — | — |
| [J583](01_catalog_h.md#j583) | [`lib/utils/heating_network_geometry.dart`](../../lib/utils/heating_network_geometry.dart) | — | — | — | — | — | — | — |
| [J584](01_catalog_h.md#j584) | [`lib/utils/heating_network_styles.dart`](../../lib/utils/heating_network_styles.dart) | — | — | — | — | — | — | — |
| [J696](01_catalog_h.md#j696) | [`lib/widgets/heating_network/network_editor_overlay.dart`](../../lib/widgets/heating_network/network_editor_overlay.dart) | — | — | — | — | — | — | 16 → 2350 |
| [J697](01_catalog_h.md#j697) | [`lib/widgets/heating_network/network_legend_pill.dart`](../../lib/widgets/heating_network/network_legend_pill.dart) | — | — | — | — | — | — | — |
| [J698](01_catalog_h.md#j698) | [`lib/widgets/heating_network/network_map_layers.dart`](../../lib/widgets/heating_network/network_map_layers.dart) | — | — | — | — | — | — | — |
| [J699](01_catalog_h.md#j699) | [`lib/widgets/heating_network/network_node_sheet.dart`](../../lib/widgets/heating_network/network_node_sheet.dart) | 273, 330, 347 | — | — | — | 4 → 290, 325, 332, 349, 480 | 7 → 1342, 1424, 1434 | 15 → 367, 546 |
| [J700](01_catalog_h.md#j700) | [`lib/widgets/heating_network/pipe_segment_mini_card.dart`](../../lib/widgets/heating_network/pipe_segment_mini_card.dart) | — | — | — | — | — | — | — |
| [J701](01_catalog_h.md#j701) | [`lib/widgets/heating_network/pipe_segment_sheet.dart`](../../lib/widgets/heating_network/pipe_segment_sheet.dart) | 384, 400, 432, 469, 594, 609, 620, 646, 668, 688 | 384, 609 | — | — | 4 → 465, 471, 616, 622, 648, 724 | 7 → 1399, 2558, 2576, 2646, 2656<br>8 → 1431 | 15 → 485, 577, 847 |
| [J702](01_catalog_h.md#j702) | [`lib/widgets/heating_network/schematic_line_mini_card.dart`](../../lib/widgets/heating_network/schematic_line_mini_card.dart) | — | — | — | — | — | — | — |
| [J703](01_catalog_h.md#j703) | [`lib/widgets/heating_network/segment_end_node_picker.dart`](../../lib/widgets/heating_network/segment_end_node_picker.dart) | — | — | — | — | — | — | 16 → 84 |
| [J704](01_catalog_h.md#j704) | [`lib/widgets/heating_network/temporary_repair_mini_card.dart`](../../lib/widgets/heating_network/temporary_repair_mini_card.dart) | — | — | — | — | — | 7 → 218 | — |

## [H08](01_catalog_h.md#h08) · 6 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J206](01_catalog_h.md#j206) | [`lib/models/equipment_models.dart`](../../lib/models/equipment_models.dart) | 274 | 274 | — | — | — | — | — |
| [J446](01_catalog_h.md#j446) | [`lib/services/equipment_service.dart`](../../lib/services/equipment_service.dart) | 95, 173, 220, 250, 284, 304, 337, 371, 392 | — | 95 | — | — | — | — |
| [J680](01_catalog_h.md#j680) | [`lib/widgets/equipment/component_replace_dialog.dart`](../../lib/widgets/equipment/component_replace_dialog.dart) | 224, 273 | — | — | — | — | 7 → 503<br>8 → 589 | 15 → 23 |
| [J681](01_catalog_h.md#j681) | [`lib/widgets/equipment/equipment_unit_detail_sheet.dart`](../../lib/widgets/equipment/equipment_unit_detail_sheet.dart) | 170, 283, 372, 2241, 2658, 2963 | — | — | — | 4 → 279, 285, 316, 375, 391, 2244, 2661, 2966 | 7 → 759, 1054 | 15 → 55, 207, 295, 330, 341, 1069<br>16 → 35, 1484 |
| [J682](01_catalog_h.md#j682) | [`lib/widgets/equipment/incident_equipment_defect_picker.dart`](../../lib/widgets/equipment/incident_equipment_defect_picker.dart) | 167 | — | — | — | — | 8 → 1394 | 15 → 273 |
| [J683](01_catalog_h.md#j683) | [`lib/widgets/equipment/incident_equipment_defects_card.dart`](../../lib/widgets/equipment/incident_equipment_defects_card.dart) | 67, 190 | 67 | — | — | 4 → 86, 186, 192 | 7 → 786 | 15 → 99 |

## [I01](01_catalog_i.md#i01) · 39 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J215](01_catalog_i.md#j215) | [`lib/models/incident_models.dart`](../../lib/models/incident_models.dart) | — | — | — | — | — | — | — |
| [J216](01_catalog_i.md#j216) | [`lib/models/incident_models.g.dart`](../../lib/models/incident_models.g.dart) | — | — | — | — | — | — | — |
| [J250](01_catalog_i.md#j250) | [`lib/providers/incident_card_settings.dart`](../../lib/providers/incident_card_settings.dart) | 150, 161 | — | — | — | — | — | — |
| [J251](01_catalog_i.md#j251) | [`lib/providers/incident_form_controller.dart`](../../lib/providers/incident_form_controller.dart) | 1053, 1121, 1563, 1580, 1583, 1594, 1600, 1603, 1613 | 1580, 1583, 1594 | — | — | 5 → 1565, 1572 | — | — |
| [J252](01_catalog_i.md#j252) | [`lib/providers/incident_form_controller.g.dart`](../../lib/providers/incident_form_controller.g.dart) | — | — | — | — | — | — | — |
| [J253](01_catalog_i.md#j253) | [`lib/providers/incident_form_state.dart`](../../lib/providers/incident_form_state.dart) | — | — | — | — | — | — | — |
| [J254](01_catalog_i.md#j254) | [`lib/providers/incident_form_state.freezed.dart`](../../lib/providers/incident_form_state.freezed.dart) | — | — | — | — | — | — | — |
| [J255](01_catalog_i.md#j255) | [`lib/providers/incident_providers.dart`](../../lib/providers/incident_providers.dart) | 612, 636 | 612, 636 | — | — | — | — | — |
| [J256](01_catalog_i.md#j256) | [`lib/providers/incident_providers.g.dart`](../../lib/providers/incident_providers.g.dart) | — | — | — | — | — | — | — |
| [J257](01_catalog_i.md#j257) | [`lib/providers/incident_writes.dart`](../../lib/providers/incident_writes.dart) | — | — | — | — | — | — | — |
| [J337](01_catalog_i.md#j337) | [`lib/screens/incident_detail_screen.dart`](../../lib/screens/incident_detail_screen.dart) | 176, 179, 183, 211, 239, 311, 899 | 176, 179, 183, 211, 239 | — | — | 4 → 125, 219, 258, 270, 282, 302, 313, 398, 895, 901 | 7 → 507, 988, 1580<br>10 → 382, 1288, 1591 | 16 → 342 |
| [J338](01_catalog_i.md#j338) | [`lib/screens/incident_form_screen.dart`](../../lib/screens/incident_form_screen.dart) | — | — | — | — | 4 → 2241 | 7 → 508, 1036, 1619 | 16 → 2208, 2268, 2440, 2518 |
| [J339](01_catalog_i.md#j339) | [`lib/screens/incident_list_screen.dart`](../../lib/screens/incident_list_screen.dart) | 108, 111, 115, 138, 1638, 1687, 1758 | 108, 111, 115, 138 | — | — | 4 → 1600, 1612, 1633, 1640, 1651, 1663, 1680, 1689, 1699, 1711, 1751, 1760, 1820 | 7 → 495, 624<br>10 → 496, 1158 | 16 → 323, 345 |
| [J465](01_catalog_i.md#j465) | [`lib/services/incident_push_navigation.dart`](../../lib/services/incident_push_navigation.dart) | — | — | — | — | — | — | — |
| [J467](01_catalog_i.md#j467) | [`lib/services/incident_schedule_manager.dart`](../../lib/services/incident_schedule_manager.dart) | 228 | — | — | — | — | — | — |
| [J468](01_catalog_i.md#j468) | [`lib/services/incident_service.dart`](../../lib/services/incident_service.dart) | 78, 238, 253, 351, 444, 449, 463 | 253 | — | — | — | — | — |
| [J559](01_catalog_i.md#j559) | [`lib/utils/appeal_brief.dart`](../../lib/utils/appeal_brief.dart) | — | — | — | — | — | — | — |
| [J588](01_catalog_i.md#j588) | [`lib/utils/incident_alarm_groups.dart`](../../lib/utils/incident_alarm_groups.dart) | — | — | — | — | — | — | — |
| [J589](01_catalog_i.md#j589) | [`lib/utils/incident_search.dart`](../../lib/utils/incident_search.dart) | — | — | — | — | — | — | — |
| [J590](01_catalog_i.md#j590) | [`lib/utils/incident_service_impact.dart`](../../lib/utils/incident_service_impact.dart) | — | — | — | — | — | — | — |
| [J591](01_catalog_i.md#j591) | [`lib/utils/incident_types.dart`](../../lib/utils/incident_types.dart) | — | — | — | — | — | — | — |
| [J715](01_catalog_i.md#j715) | [`lib/widgets/house_incident_form_dialog.dart`](../../lib/widgets/house_incident_form_dialog.dart) | 1741, 1801 | — | — | — | 4 → 536, 2078 | 7 → 820, 892<br>10 → 1134, 1385, 2165 | 16 → 1085, 1303, 1485, 1750, 2049, 2097 |
| [J727](01_catalog_i.md#j727) | [`lib/widgets/incident_alarm_summary.dart`](../../lib/widgets/incident_alarm_summary.dart) | — | — | — | — | — | — | — |
| [J728](01_catalog_i.md#j728) | [`lib/widgets/incident_card.dart`](../../lib/widgets/incident_card.dart) | — | — | — | — | — | — | — |
| [J729](01_catalog_i.md#j729) | [`lib/widgets/incident_card_settings_sheet.dart`](../../lib/widgets/incident_card_settings_sheet.dart) | — | — | — | — | — | — | — |
| [J730](01_catalog_i.md#j730) | [`lib/widgets/incident_detail/affected_houses_card.dart`](../../lib/widgets/incident_detail/affected_houses_card.dart) | — | — | — | — | 4 → 50 | — | — |
| [J731](01_catalog_i.md#j731) | [`lib/widgets/incident_detail/appeal_brief_button.dart`](../../lib/widgets/incident_detail/appeal_brief_button.dart) | 153 | — | — | — | — | 7 → 263 | 15 → 89 |
| [J732](01_catalog_i.md#j732) | [`lib/widgets/incident_detail/appeal_topic.dart`](../../lib/widgets/incident_detail/appeal_topic.dart) | — | — | — | — | — | — | — |
| [J733](01_catalog_i.md#j733) | [`lib/widgets/incident_detail/boiler_house_info_card.dart`](../../lib/widgets/incident_detail/boiler_house_info_card.dart) | — | — | — | — | 4 → 38 | — | — |
| [J740](01_catalog_i.md#j740) | [`lib/widgets/incident_detail/incident_activity_card.dart`](../../lib/widgets/incident_detail/incident_activity_card.dart) | 1066 | — | 1066 | — | — | 7 → 102 | — |
| [J741](01_catalog_i.md#j741) | [`lib/widgets/incident_detail/incident_attachments_card.dart`](../../lib/widgets/incident_detail/incident_attachments_card.dart) | 141, 199, 265, 275, 318, 328, 355, 399, 421 | — | — | — | 4 → 428 | 7 → 465, 735, 1015 | 15 → 218 |
| [J743](01_catalog_i.md#j743) | [`lib/widgets/incident_detail/incident_dark_action_theme.dart`](../../lib/widgets/incident_detail/incident_dark_action_theme.dart) | — | — | — | — | — | — | — |
| [J744](01_catalog_i.md#j744) | [`lib/widgets/incident_detail/incident_description_card.dart`](../../lib/widgets/incident_detail/incident_description_card.dart) | — | — | — | — | 4 → 32 | — | — |
| [J745](01_catalog_i.md#j745) | [`lib/widgets/incident_detail/incident_header_card.dart`](../../lib/widgets/incident_detail/incident_header_card.dart) | — | — | — | — | — | 7 → 611 | 16 → 93 |
| [J746](01_catalog_i.md#j746) | [`lib/widgets/incident_detail/incident_photos_card.dart`](../../lib/widgets/incident_detail/incident_photos_card.dart) | 171, 220, 255 | — | — | — | 4 → 120, 157, 188, 222, 229, 246, 257 | 7 → 325, 724, 800 | 16 → 61 |
| [J749](01_catalog_i.md#j749) | [`lib/widgets/incident_filter_sheet.dart`](../../lib/widgets/incident_filter_sheet.dart) | — | — | — | — | — | — | — |
| [J751](01_catalog_i.md#j751) | [`lib/widgets/incident_text_editor.dart`](../../lib/widgets/incident_text_editor.dart) | 64 | — | — | — | 4 → 70 | — | — |
| [J752](01_catalog_i.md#j752) | [`lib/widgets/incident_type_picker.dart`](../../lib/widgets/incident_type_picker.dart) | — | — | — | — | — | — | 15 → 552<br>16 → 40 |
| [J784](01_catalog_i.md#j784) | [`lib/widgets/paged_incident_houses.dart`](../../lib/widgets/paged_incident_houses.dart) | 140 | — | — | — | 4 → 142 | — | — |

## [I02](01_catalog_i.md#i02) · 16 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J246](01_catalog_i.md#j246) | [`lib/providers/chat_providers.dart`](../../lib/providers/chat_providers.dart) | 116, 229, 268, 422, 425, 439 | 422, 439 | — | — | — | — | — |
| [J247](01_catalog_i.md#j247) | [`lib/providers/chat_providers.g.dart`](../../lib/providers/chat_providers.g.dart) | — | — | — | — | — | — | — |
| [J330](01_catalog_i.md#j330) | [`lib/screens/hidden_users_screen.dart`](../../lib/screens/hidden_users_screen.dart) | — | — | — | — | 4 → 110 | 10 → 46 | — |
| [J336](01_catalog_i.md#j336) | [`lib/screens/incident_chat_screen.dart`](../../lib/screens/incident_chat_screen.dart) | 884, 960, 1962, 2133, 2166, 2194, 2229, 2269 | — | 960, 2269 | 2 → 550, 2137, 2170, 2198, 2240 | 4 → 1966, 2100, 2127, 2135, 2168, 2196, 2235<br>6 → 2103 | 7 → 529, 793<br>10 → 276<br>11 → 549<br>12 → 126 | 16 → 2008, 2257 |
| [J440](01_catalog_i.md#j440) | [`lib/services/chat_hidden_users_service.dart`](../../lib/services/chat_hidden_users_service.dart) | 61, 72 | 61, 72 | — | — | — | — | — |
| [J441](01_catalog_i.md#j441) | [`lib/services/chat_read_service.dart`](../../lib/services/chat_read_service.dart) | 201, 226, 295, 315, 328 | — | — | — | — | — | — |
| [J442](01_catalog_i.md#j442) | [`lib/services/comment_service.dart`](../../lib/services/comment_service.dart) | — | — | — | — | — | — | — |
| [J565](01_catalog_i.md#j565) | [`lib/utils/chat_resilience.dart`](../../lib/utils/chat_resilience.dart) | 106, 125, 139 | 125, 139 | 106 | — | — | — | — |
| [J669](01_catalog_i.md#j669) | [`lib/widgets/chat_media_io.dart`](../../lib/widgets/chat_media_io.dart) | 26, 40 | — | — | — | — | — | — |
| [J670](01_catalog_i.md#j670) | [`lib/widgets/chat_media_web.dart`](../../lib/widgets/chat_media_web.dart) | — | — | — | — | — | — | — |
| [J671](01_catalog_i.md#j671) | [`lib/widgets/chat_report_dialog.dart`](../../lib/widgets/chat_report_dialog.dart) | — | — | — | — | — | — | 15 → 10 |
| [J672](01_catalog_i.md#j672) | [`lib/widgets/chat_scroll_physics.dart`](../../lib/widgets/chat_scroll_physics.dart) | — | — | — | — | — | — | — |
| [J734](01_catalog_i.md#j734) | [`lib/widgets/incident_detail/chat_attachment.dart`](../../lib/widgets/incident_detail/chat_attachment.dart) | 122, 163 | — | — | 2 → 168 | 4 → 165 | 7 → 365 | — |
| [J735](01_catalog_i.md#j735) | [`lib/widgets/incident_detail/chat_attachment_picker.dart`](../../lib/widgets/incident_detail/chat_attachment_picker.dart) | 110, 462 | — | — | — | 4 → 115 | — | 15 → 48<br>16 → 36 |
| [J736](01_catalog_i.md#j736) | [`lib/widgets/incident_detail/chat_player.dart`](../../lib/widgets/incident_detail/chat_player.dart) | 105 | 105 | — | — | — | 7 → 35<br>13 → 30 | 15 → 23 |
| [J742](01_catalog_i.md#j742) | [`lib/widgets/incident_detail/incident_chat_card.dart`](../../lib/widgets/incident_detail/incident_chat_card.dart) | 1381, 1544, 1748, 1783, 1825, 1856, 1873, 1882 | — | 1856, 1873, 1882 | 2 → 1548, 1752, 1794, 1829 | 4 → 1385, 1511, 1538, 1546, 1750, 1789, 1827<br>6 → 1514 | 7 → 263, 1674<br>12 → 235 | 16 → 1427, 1841 |

## [I03](01_catalog_i.md#i03) · 11 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J213](01_catalog_i.md#j213) | [`lib/models/incident_ai_letter_diff.dart`](../../lib/models/incident_ai_letter_diff.dart) | — | — | — | — | — | — | — |
| [J214](01_catalog_i.md#j214) | [`lib/models/incident_ai_reply.dart`](../../lib/models/incident_ai_reply.dart) | — | — | — | — | — | — | — |
| [J335](01_catalog_i.md#j335) | [`lib/screens/incident_ai_settings_screen.dart`](../../lib/screens/incident_ai_settings_screen.dart) | — | — | — | — | 4 → 153 | 8 → 418 | — |
| [J460](01_catalog_i.md#j460) | [`lib/services/incident_ai_reply_service.dart`](../../lib/services/incident_ai_reply_service.dart) | 99, 127, 163, 319, 352, 821, 1040, 1056 | 352 | 127 | — | — | — | — |
| [J461](01_catalog_i.md#j461) | [`lib/services/incident_dictation.dart`](../../lib/services/incident_dictation.dart) | 125, 214, 240 | 240 | — | — | — | — | — |
| [J462](01_catalog_i.md#j462) | [`lib/services/incident_dictation_stub.dart`](../../lib/services/incident_dictation_stub.dart) | — | — | — | — | — | — | — |
| [J463](01_catalog_i.md#j463) | [`lib/services/incident_dictation_web.dart`](../../lib/services/incident_dictation_web.dart) | 99, 114, 134 | 134 | — | — | — | — | — |
| [J723](01_catalog_i.md#j723) | [`lib/widgets/incident_ai_controls.dart`](../../lib/widgets/incident_ai_controls.dart) | 236 | — | — | — | — | 7 → 293 | — |
| [J724](01_catalog_i.md#j724) | [`lib/widgets/incident_ai_dictation.dart`](../../lib/widgets/incident_ai_dictation.dart) | 196, 246 | — | — | — | — | — | — |
| [J725](01_catalog_i.md#j725) | [`lib/widgets/incident_ai_letter.dart`](../../lib/widgets/incident_ai_letter.dart) | — | — | — | — | — | — | — |
| [J726](01_catalog_i.md#j726) | [`lib/widgets/incident_ai_reply.dart`](../../lib/widgets/incident_ai_reply.dart) | 413, 444, 469, 487, 699 | 413, 444, 469, 487 | — | — | 4 → 114, 196, 208, 219, 230, 241 | 7 → 1060<br>8 → 1009, 1014, 1018, 1341, 1531 | 15 → 167<br>16 → 148 |

## [I04](01_catalog_i.md#i04) · 5 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J340](01_catalog_i.md#j340) | [`lib/screens/incident_reports_screen.dart`](../../lib/screens/incident_reports_screen.dart) | 169, 190, 238, 1401, 1823 | — | — | — | 4 → 454, 1818, 1825 | 7 → 538, 710, 780, 1255, 1306, 1430, 1442, 1454, 1465, 1659, 1942<br>10 → 522, 546 | 16 → 246 |
| [J464](01_catalog_i.md#j464) | [`lib/services/incident_print_pdf.dart`](../../lib/services/incident_print_pdf.dart) | — | — | — | — | — | — | — |
| [J466](01_catalog_i.md#j466) | [`lib/services/incident_report_service.dart`](../../lib/services/incident_report_service.dart) | 269 | 269 | — | — | — | — | — |
| [J478](01_catalog_i.md#j478) | [`lib/services/local_incident_reports.dart`](../../lib/services/local_incident_reports.dart) | — | — | — | — | — | — | — |
| [J750](01_catalog_i.md#j750) | [`lib/widgets/incident_print_sheet.dart`](../../lib/widgets/incident_print_sheet.dart) | 198 | — | — | — | 4 → 69 | 8 → 400 | 16 → 53 |

## [I05](01_catalog_i.md#i05) · 17 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J236](01_catalog_i.md#j236) | [`lib/models/whatsapp_broadcast_models.dart`](../../lib/models/whatsapp_broadcast_models.dart) | — | — | — | — | — | — | — |
| [J420](01_catalog_i.md#j420) | [`lib/screens/whatsapp_broadcast_screen.dart`](../../lib/screens/whatsapp_broadcast_screen.dart) | 359, 486, 518, 559, 641, 723, 754, 798, 816, 871, 943, 954, 982, 1379, 1418, 1462, 2259, 2490, 2501, 2508, 2519, 2530, 2537, 5481, 5509, 5584, 8110, 8133, 8805, 8963, 8986, 9085, 9096, 11442, 11453, 12426, 12445, 12480, 12489, 12520, 12530 | 486, 798, 8133, 8805 | — | 1 → 9082 | 4 → 549, 562, 746, 756, 2557, 5501, 5512, 5587, 8982, 11455 | 7 → 3403, 4739, 5783, 5840, 6386, 6959, 7345, 8434, 11171, 11357, 11864, 12019, 12846, 13389, 13426<br>8 → 5270, 8326<br>10 → 3409, 4744, 4761, 4849, 6389, 6403, 6962, 7348, 7358 | 15 → 587, 667, 851, 1089, 1423, 1560, 1992<br>16 → 412, 769, 1057, 1073, 2297, 2371, 2543, 5600, 5620, 7776 |
| [J421](01_catalog_i.md#j421) | [`lib/screens/whatsapp_dialog_chat_sheet.dart`](../../lib/screens/whatsapp_dialog_chat_sheet.dart) | 198, 231, 258, 281, 329, 362, 396, 439, 481, 1304 | — | — | 1 → 318 | 4 → 365, 399, 433, 442, 475, 484, 1298, 1306 | 7 → 1088, 1269 | — |
| [J422](01_catalog_i.md#j422) | [`lib/screens/whatsapp_draft_editor.dart`](../../lib/screens/whatsapp_draft_editor.dart) | 58 | — | — | — | 4 → 49 | — | 15 → 72 |
| [J469](01_catalog_i.md#j469) | [`lib/services/incident_whatsapp.dart`](../../lib/services/incident_whatsapp.dart) | — | — | — | — | — | — | — |
| [J470](01_catalog_i.md#j470) | [`lib/services/incident_whatsapp_delivery.dart`](../../lib/services/incident_whatsapp_delivery.dart) | 158, 171 | — | — | — | — | — | — |
| [J502](01_catalog_i.md#j502) | [`lib/services/offline_whatsapp.dart`](../../lib/services/offline_whatsapp.dart) | — | — | — | — | — | — | — |
| [J546](01_catalog_i.md#j546) | [`lib/services/whatsapp_broadcast_service.dart`](../../lib/services/whatsapp_broadcast_service.dart) | — | — | — | — | — | — | — |
| [J547](01_catalog_i.md#j547) | [`lib/services/whatsapp_drafts.dart`](../../lib/services/whatsapp_drafts.dart) | — | — | — | — | — | — | — |
| [J747](01_catalog_i.md#j747) | [`lib/widgets/incident_detail/incident_whatsapp.dart`](../../lib/widgets/incident_detail/incident_whatsapp.dart) | 150, 964 | — | — | 2 → 151, 470, 890, 965 | — | 8 → 225, 1059, 1243 | 15 → 163<br>16 → 89 |
| [J748](01_catalog_i.md#j748) | [`lib/widgets/incident_detail/whatsapp_delivery_badge.dart`](../../lib/widgets/incident_detail/whatsapp_delivery_badge.dart) | — | — | — | — | — | — | 15 → 121 |
| [J822](01_catalog_i.md#j822) | [`lib/widgets/whatsapp_audio.dart`](../../lib/widgets/whatsapp_audio.dart) | 108, 113, 227, 239 | 108, 113 | — | — | — | 7 → 289 | — |
| [J823](01_catalog_i.md#j823) | [`lib/widgets/whatsapp_chat_scroll.dart`](../../lib/widgets/whatsapp_chat_scroll.dart) | — | — | — | — | — | — | — |
| [J824](01_catalog_i.md#j824) | [`lib/widgets/whatsapp_director_settings.dart`](../../lib/widgets/whatsapp_director_settings.dart) | 127, 173 | — | — | — | 4 → 80 | 8 → 451, 587 | 15 → 42 |
| [J825](01_catalog_i.md#j825) | [`lib/widgets/whatsapp_groups_widgets.dart`](../../lib/widgets/whatsapp_groups_widgets.dart) | 674, 1345, 1395 | — | — | — | — | 7 → 1232, 1572, 1782 | 15 → 30 |
| [J826](01_catalog_i.md#j826) | [`lib/widgets/whatsapp_payment_preview.dart`](../../lib/widgets/whatsapp_payment_preview.dart) | — | — | — | — | — | 8 → 59 | 15 → 191 |
| [J827](01_catalog_i.md#j827) | [`lib/widgets/whatsapp_subscription_link.dart`](../../lib/widgets/whatsapp_subscription_link.dart) | 171 | — | — | — | 4 → 77, 167, 173 | — | 15 → 84 |

## [I06](01_catalog_i.md#i06) · 4 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J198](01_catalog_i.md#j198) | [`lib/models/announcement_models.dart`](../../lib/models/announcement_models.dart) | — | — | — | — | — | — | — |
| [J294](01_catalog_i.md#j294) | [`lib/screens/announcement_editor_screen.dart`](../../lib/screens/announcement_editor_screen.dart) | 463, 495, 804 | — | — | 2 → 466, 811 | 4 → 465, 748, 755, 762, 797, 810 | 7 → 627, 889, 926, 1512 | 15 → 282, 479 |
| [J295](01_catalog_i.md#j295) | [`lib/screens/announcements_management_screen.dart`](../../lib/screens/announcements_management_screen.dart) | 62, 100, 150, 189, 628 | — | — | — | 4 → 94, 102, 144, 152, 183, 191 | 7 → 383, 642<br>10 → 385, 397, 660 | 15 → 161<br>16 → 111, 200 |
| [J432](01_catalog_i.md#j432) | [`lib/services/announcement_service.dart`](../../lib/services/announcement_service.dart) | — | — | — | — | — | — | — |

## [K01](01_catalog_k.md#k01) · 3 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J161](01_catalog_k.md#j161) | [`lib/main.dart`](../../lib/main.dart) | 193, 265, 272, 279, 288, 326, 361, 463, 502, 556, 562, 574, 745, 1017, 1036 | 463, 574 | — | — | 4 → 881 | 7 → 1129 | — |
| [J345](01_catalog_k.md#j345) | [`lib/screens/main_tabs_screen.dart`](../../lib/screens/main_tabs_screen.dart) | — | — | — | — | — | 10 → 172 | — |
| [J419](01_catalog_k.md#j419) | [`lib/screens/web_modules.dart`](../../lib/screens/web_modules.dart) | — | — | — | — | — | — | — |

## [K02](01_catalog_k.md#k02) · 22 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J269](01_catalog_k.md#j269) | [`lib/providers/theme_provider.dart`](../../lib/providers/theme_provider.dart) | 35, 44 | 35, 44 | — | — | — | — | — |
| [J270](01_catalog_k.md#j270) | [`lib/providers/theme_provider.g.dart`](../../lib/providers/theme_provider.g.dart) | — | — | — | — | — | — | — |
| [J558](01_catalog_k.md#j558) | [`lib/utils/app_theme.dart`](../../lib/utils/app_theme.dart) | — | — | — | — | — | — | — |
| [J581](01_catalog_k.md#j581) | [`lib/utils/global_snack.dart`](../../lib/utils/global_snack.dart) | — | — | — | — | 4 → 7 | — | — |
| [J620](01_catalog_k.md#j620) | [`lib/utils/ui_update_coalescer.dart`](../../lib/utils/ui_update_coalescer.dart) | — | — | — | — | — | — | — |
| [J644](01_catalog_k.md#j644) | [`lib/widgets/auto_dismiss_scaffold_messenger.dart`](../../lib/widgets/auto_dismiss_scaffold_messenger.dart) | 180, 182 | — | 180, 182 | — | 4 → 123 | — | — |
| [J646](01_catalog_k.md#j646) | [`lib/widgets/base_card.dart`](../../lib/widgets/base_card.dart) | — | — | — | — | — | — | — |
| [J674](01_catalog_k.md#j674) | [`lib/widgets/controlled_dialog.dart`](../../lib/widgets/controlled_dialog.dart) | — | — | — | — | — | — | 15 → 11 |
| [J675](01_catalog_k.md#j675) | [`lib/widgets/copyable_reasons.dart`](../../lib/widgets/copyable_reasons.dart) | — | — | — | — | 4 → 56 | — | — |
| [J678](01_catalog_k.md#j678) | [`lib/widgets/deferred_page.dart`](../../lib/widgets/deferred_page.dart) | — | — | — | — | — | 7 → 60<br>13 → 24 | — |
| [J685](01_catalog_k.md#j685) | [`lib/widgets/filter_strip.dart`](../../lib/widgets/filter_strip.dart) | — | — | — | — | — | — | — |
| [J687](01_catalog_k.md#j687) | [`lib/widgets/fullscreen_image_viewer.dart`](../../lib/widgets/fullscreen_image_viewer.dart) | — | — | — | — | — | 7 → 126 | — |
| [J753](01_catalog_k.md#j753) | [`lib/widgets/ios_ui.dart`](../../lib/widgets/ios_ui.dart) | — | — | — | — | — | 7 → 1041 | 15 → 1109 |
| [J755](01_catalog_k.md#j755) | [`lib/widgets/isolated_scroll_area.dart`](../../lib/widgets/isolated_scroll_area.dart) | — | — | — | — | — | — | — |
| [J756](01_catalog_k.md#j756) | [`lib/widgets/journal_field_row.dart`](../../lib/widgets/journal_field_row.dart) | — | — | — | — | — | — | — |
| [J760](01_catalog_k.md#j760) | [`lib/widgets/live_conflict_guard.dart`](../../lib/widgets/live_conflict_guard.dart) | 138 | — | — | — | — | — | — |
| [J776](01_catalog_k.md#j776) | [`lib/widgets/money_label.dart`](../../lib/widgets/money_label.dart) | — | — | — | — | — | — | — |
| [J777](01_catalog_k.md#j777) | [`lib/widgets/month_year_picker_dialog.dart`](../../lib/widgets/month_year_picker_dialog.dart) | — | — | — | — | — | — | 15 → 54 |
| [J792](01_catalog_k.md#j792) | [`lib/widgets/property_note.dart`](../../lib/widgets/property_note.dart) | — | — | — | — | — | — | — |
| [J812](01_catalog_k.md#j812) | [`lib/widgets/resilient_ui.dart`](../../lib/widgets/resilient_ui.dart) | — | — | — | — | — | 10 → 85 | — |
| [J813](01_catalog_k.md#j813) | [`lib/widgets/review_common_widgets.dart`](../../lib/widgets/review_common_widgets.dart) | — | — | — | — | — | — | — |
| [J814](01_catalog_k.md#j814) | [`lib/widgets/select_with_custom_input.dart`](../../lib/widgets/select_with_custom_input.dart) | — | — | — | — | — | — | 15 → 789<br>16 → 412 |

## [K03](01_catalog_k.md#k03) · 19 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J248](01_catalog_k.md#j248) | [`lib/providers/connectivity_provider.dart`](../../lib/providers/connectivity_provider.dart) | 9, 14 | 9, 14 | — | — | — | — | — |
| [J290](01_catalog_k.md#j290) | [`lib/screens/add_server_screen.dart`](../../lib/screens/add_server_screen.dart) | — | — | — | — | — | 7 → 369 | — |
| [J408](01_catalog_k.md#j408) | [`lib/screens/server_list_screen.dart`](../../lib/screens/server_list_screen.dart) | — | — | — | — | — | 10 → 147 | 15 → 226 |
| [J437](01_catalog_k.md#j437) | [`lib/services/base_api_service.dart`](../../lib/services/base_api_service.dart) | 327, 403, 418, 676, 728 | — | 327 | — | — | — | — |
| [J527](01_catalog_k.md#j527) | [`lib/services/request_trace.dart`](../../lib/services/request_trace.dart) | — | — | — | — | — | — | — |
| [J530](01_catalog_k.md#j530) | [`lib/services/retry_interceptor.dart`](../../lib/services/retry_interceptor.dart) | 200, 205 | — | 205 | — | — | — | — |
| [J537](01_catalog_k.md#j537) | [`lib/services/server_manager.dart`](../../lib/services/server_manager.dart) | 195, 316, 330 | — | 330 | — | — | — | — |
| [J538](01_catalog_k.md#j538) | [`lib/services/server_reachability_service.dart`](../../lib/services/server_reachability_service.dart) | 37, 186, 205, 470, 479, 485 | 186, 205 | 37 | — | — | — | — |
| [J539](01_catalog_k.md#j539) | [`lib/services/snapshot_pagination.dart`](../../lib/services/snapshot_pagination.dart) | — | — | — | — | — | — | — |
| [J552](01_catalog_k.md#j552) | [`lib/services/write_receipt.dart`](../../lib/services/write_receipt.dart) | 120, 150 | 150 | — | — | — | — | — |
| [J555](01_catalog_k.md#j555) | [`lib/utils/api_json.dart`](../../lib/utils/api_json.dart) | — | — | — | — | — | — | — |
| [J567](01_catalog_k.md#j567) | [`lib/utils/constants.dart`](../../lib/utils/constants.dart) | — | — | — | — | — | — | — |
| [J572](01_catalog_k.md#j572) | [`lib/utils/error_message_mapper.dart`](../../lib/utils/error_message_mapper.dart) | — | — | — | — | — | — | — |
| [J592](01_catalog_k.md#j592) | [`lib/utils/io_error_checks.dart`](../../lib/utils/io_error_checks.dart) | — | — | — | — | — | — | — |
| [J593](01_catalog_k.md#j593) | [`lib/utils/io_error_checks_io.dart`](../../lib/utils/io_error_checks_io.dart) | — | — | — | — | — | — | — |
| [J594](01_catalog_k.md#j594) | [`lib/utils/io_error_checks_web.dart`](../../lib/utils/io_error_checks_web.dart) | — | — | — | — | — | — | — |
| [J598](01_catalog_k.md#j598) | [`lib/utils/network_errors.dart`](../../lib/utils/network_errors.dart) | — | — | — | — | — | — | — |
| [J616](01_catalog_k.md#j616) | [`lib/utils/secure_http.dart`](../../lib/utils/secure_http.dart) | 38 | — | — | — | — | — | — |
| [J673](01_catalog_k.md#j673) | [`lib/widgets/connectivity_banner.dart`](../../lib/widgets/connectivity_banner.dart) | — | — | — | — | — | — | — |

## [K04](01_catalog_k.md#k04) · 6 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J001](01_catalog_k.md#j001) | [`lib/database/connection.dart`](../../lib/database/connection.dart) | — | — | — | — | — | — | — |
| [J002](01_catalog_k.md#j002) | [`lib/database/connection_native.dart`](../../lib/database/connection_native.dart) | — | — | — | — | — | — | — |
| [J003](01_catalog_k.md#j003) | [`lib/database/connection_web.dart`](../../lib/database/connection_web.dart) | — | — | — | — | — | — | — |
| [J004](01_catalog_k.md#j004) | [`lib/database/database.dart`](../../lib/database/database.dart) | — | — | — | — | — | — | — |
| [J005](01_catalog_k.md#j005) | [`lib/database/database.g.dart`](../../lib/database/database.g.dart) | — | — | — | — | — | — | — |
| [J006](01_catalog_k.md#j006) | [`lib/database/offline_identity.dart`](../../lib/database/offline_identity.dart) | 46 | — | 46 | — | — | — | — |

## [K05](01_catalog_k.md#k05) · 24 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J265](01_catalog_k.md#j265) | [`lib/providers/offline_edit_permission.dart`](../../lib/providers/offline_edit_permission.dart) | — | — | — | — | — | — | — |
| [J267](01_catalog_k.md#j267) | [`lib/providers/pending_count_provider.dart`](../../lib/providers/pending_count_provider.dart) | — | — | — | — | — | — | — |
| [J273](01_catalog_k.md#j273) | [`lib/repositories/building_photo_projection.dart`](../../lib/repositories/building_photo_projection.dart) | — | — | — | — | — | — | — |
| [J276](01_catalog_k.md#j276) | [`lib/repositories/offline_outbox_repository.dart`](../../lib/repositories/offline_outbox_repository.dart) | 609, 636 | 609 | 636 | — | — | — | — |
| [J277](01_catalog_k.md#j277) | [`lib/repositories/outbox_projection.dart`](../../lib/repositories/outbox_projection.dart) | — | — | — | — | — | — | — |
| [J278](01_catalog_k.md#j278) | [`lib/repositories/sync_repository.dart`](../../lib/repositories/sync_repository.dart) | 121, 1565, 1665, 1871, 2475, 2640, 3202, 3345, 3356, 3372, 3415, 3498, 4768, 4776, 4787, 4825, 4836, 5073, 5710, 5754, 5823 | 1565, 1871, 2640, 3202, 3345, 3356, 3372, 3415, 3498, 4768, 4776, 4787, 4825, 4836, 5073, 5710, 5754, 5823 | 1665, 2475 | — | — | — | — |
| [J416](01_catalog_k.md#j416) | [`lib/screens/sync_queue_screen.dart`](../../lib/screens/sync_queue_screen.dart) | 65, 71, 73, 98, 100 | 65 | — | — | 4 → 77, 104, 214 | 7 → 336, 516, 742<br>8 → 684 | 15 → 403, 962 |
| [J435](01_catalog_k.md#j435) | [`lib/services/background_process_gate.dart`](../../lib/services/background_process_gate.dart) | 99 | — | — | — | — | — | — |
| [J444](01_catalog_k.md#j444) | [`lib/services/data_sync_service.dart`](../../lib/services/data_sync_service.dart) | 242, 392, 689, 720, 768, 830, 875, 966, 1205, 1241, 1267, 1294, 1323, 1356, 1370, 1396, 1508, 1560, 1693, 1721, 1749, 1788, 1845, 1869, 1894, 1943, 1970, 1997, 2015 | — | — | 1 → 175 | — | — | — |
| [J493](01_catalog_k.md#j493) | [`lib/services/offline_cache_interceptor.dart`](../../lib/services/offline_cache_interceptor.dart) | 180, 254, 272, 355 | — | — | 1 → 175 | — | — | — |
| [J494](01_catalog_k.md#j494) | [`lib/services/offline_cache_service.dart`](../../lib/services/offline_cache_service.dart) | 296, 453, 660, 699, 714, 1005, 1084, 1087, 1125, 1209, 1224, 1256, 1339, 1489, 1590, 1595, 1678 | 1590, 1595, 1678 | — | 1 → 225 | — | — | — |
| [J495](01_catalog_k.md#j495) | [`lib/services/offline_cache_store.dart`](../../lib/services/offline_cache_store.dart) | 406, 414, 462, 1397, 1419 | — | 1419 | — | — | — | — |
| [J499](01_catalog_k.md#j499) | [`lib/services/offline_mutation_router.dart`](../../lib/services/offline_mutation_router.dart) | 544, 585, 615, 730 | 730 | 544 | — | 4 → 433 | — | — |
| [J500](01_catalog_k.md#j500) | [`lib/services/offline_resolver_domains.dart`](../../lib/services/offline_resolver_domains.dart) | — | — | — | — | — | — | — |
| [J504](01_catalog_k.md#j504) | [`lib/services/outbox_sync_service.dart`](../../lib/services/outbox_sync_service.dart) | 228, 403, 534, 543 | 543 | 403 | 1 → 124<br>2 → 554 | — | — | — |
| [J525](01_catalog_k.md#j525) | [`lib/services/reconnect_sync.dart`](../../lib/services/reconnect_sync.dart) | — | — | — | — | — | — | — |
| [J540](01_catalog_k.md#j540) | [`lib/services/sync_service.dart`](../../lib/services/sync_service.dart) | 184, 194 | — | — | — | — | — | — |
| [J541](01_catalog_k.md#j541) | [`lib/services/sync_worker.dart`](../../lib/services/sync_worker.dart) | 270, 403, 406, 547, 575, 656, 697, 857 | 656, 697, 857 | 406 | 1 → 156 | 4 → 582 | — | — |
| [J600](01_catalog_k.md#j600) | [`lib/utils/offline_write.dart`](../../lib/utils/offline_write.dart) | 58 | — | — | — | — | — | — |
| [J617](01_catalog_k.md#j617) | [`lib/utils/single_flight_cache.dart`](../../lib/utils/single_flight_cache.dart) | — | — | — | — | — | — | — |
| [J779](01_catalog_k.md#j779) | [`lib/widgets/offline_guard.dart`](../../lib/widgets/offline_guard.dart) | — | — | — | — | — | — | — |
| [J786](01_catalog_k.md#j786) | [`lib/widgets/pending_conflict_dialog.dart`](../../lib/widgets/pending_conflict_dialog.dart) | 69 | — | — | — | 4 → 36, 71 | — | 15 → 101, 180 |
| [J816](01_catalog_k.md#j816) | [`lib/widgets/sync_center_sheet.dart`](../../lib/widgets/sync_center_sheet.dart) | — | — | — | — | 4 → 66, 77, 104 | 7 → 315, 376<br>10 → 378 | 15 → 114, 146, 229<br>16 → 22 |
| [J817](01_catalog_k.md#j817) | [`lib/widgets/sync_status_badge.dart`](../../lib/widgets/sync_status_badge.dart) | — | — | — | — | — | — | — |

## [K06](01_catalog_k.md#k06) · 12 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J517](01_catalog_k.md#j517) | [`lib/services/realtime_cursor.dart`](../../lib/services/realtime_cursor.dart) | — | — | — | — | — | — | — |
| [J518](01_catalog_k.md#j518) | [`lib/services/realtime_cursor_web.dart`](../../lib/services/realtime_cursor_web.dart) | 11, 20 | 20 | 11 | — | — | — | — |
| [J519](01_catalog_k.md#j519) | [`lib/services/realtime_event_bus.dart`](../../lib/services/realtime_event_bus.dart) | — | — | — | — | — | — | — |
| [J520](01_catalog_k.md#j520) | [`lib/services/realtime_scopes.dart`](../../lib/services/realtime_scopes.dart) | 177 | — | — | — | — | — | — |
| [J521](01_catalog_k.md#j521) | [`lib/services/realtime_service.dart`](../../lib/services/realtime_service.dart) | 252, 319, 382, 407, 540, 572, 586, 727, 736, 870, 877, 908 | 319, 736 | — | — | — | — | — |
| [J522](01_catalog_k.md#j522) | [`lib/services/realtime_transport.dart`](../../lib/services/realtime_transport.dart) | 258, 272, 385, 539, 541, 546 | 258 | — | — | — | — | — |
| [J609](01_catalog_k.md#j609) | [`lib/utils/realtime_list_patcher.dart`](../../lib/utils/realtime_list_patcher.dart) | — | — | — | — | — | — | — |
| [J610](01_catalog_k.md#j610) | [`lib/utils/realtime_screen_mixin.dart`](../../lib/utils/realtime_screen_mixin.dart) | — | — | — | — | — | — | — |
| [J629](01_catalog_k.md#j629) | [`lib/utils/ws_connector.dart`](../../lib/utils/ws_connector.dart) | — | — | — | — | — | — | — |
| [J630](01_catalog_k.md#j630) | [`lib/utils/ws_connector_io.dart`](../../lib/utils/ws_connector_io.dart) | — | — | — | — | — | — | — |
| [J631](01_catalog_k.md#j631) | [`lib/utils/ws_connector_web.dart`](../../lib/utils/ws_connector_web.dart) | — | — | — | — | — | — | — |
| [J821](01_catalog_k.md#j821) | [`lib/widgets/websocket_diagnostics_sheet.dart`](../../lib/widgets/websocket_diagnostics_sheet.dart) | 173, 303, 329 | 303, 329 | 173 | — | 4 → 341 | 7 → 456, 701<br>10 → 783<br>13 → 377 | 16 → 24 |

## [K07](01_catalog_k.md#k07) · 6 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J341](01_catalog_k.md#j341) | [`lib/screens/ios_push_settings_screen.dart`](../../lib/screens/ios_push_settings_screen.dart) | 47, 59 | — | — | — | — | — | — |
| [J485](01_catalog_k.md#j485) | [`lib/services/mobile_push_service.dart`](../../lib/services/mobile_push_service.dart) | 114, 161, 231, 256, 396, 486 | — | 161 | — | — | — | — |
| [J548](01_catalog_k.md#j548) | [`lib/services/windows_notification_service.dart`](../../lib/services/windows_notification_service.dart) | 220, 233, 262, 320, 322, 340, 356 | — | 356 | — | — | — | — |
| [J549](01_catalog_k.md#j549) | [`lib/services/wns_push_service.dart`](../../lib/services/wns_push_service.dart) | 61, 112 | — | — | — | — | — | — |
| [J828](01_catalog_k.md#j828) | [`lib/widgets/windows_notification_banner.dart`](../../lib/widgets/windows_notification_banner.dart) | — | — | — | — | — | — | — |
| [J829](01_catalog_k.md#j829) | [`lib/widgets/windows_notification_settings_panel.dart`](../../lib/widgets/windows_notification_settings_panel.dart) | 50 | — | — | — | — | 14 → 72 | — |

## [K08](01_catalog_k.md#k08) · 26 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J447](01_catalog_k.md#j447) | [`lib/services/file_export_helper.dart`](../../lib/services/file_export_helper.dart) | — | — | — | — | — | — | — |
| [J492](01_catalog_k.md#j492) | [`lib/services/offline_blob_store.dart`](../../lib/services/offline_blob_store.dart) | — | — | — | — | — | — | — |
| [J496](01_catalog_k.md#j496) | [`lib/services/offline_document_files.dart`](../../lib/services/offline_document_files.dart) | 176 | — | — | — | — | — | — |
| [J497](01_catalog_k.md#j497) | [`lib/services/offline_file_staging_service.dart`](../../lib/services/offline_file_staging_service.dart) | — | — | — | — | — | — | — |
| [J498](01_catalog_k.md#j498) | [`lib/services/offline_media_cache.dart`](../../lib/services/offline_media_cache.dart) | 66 | — | — | — | — | — | — |
| [J507](01_catalog_k.md#j507) | [`lib/services/print_service.dart`](../../lib/services/print_service.dart) | 445, 447, 449, 451, 453, 485, 519, 534, 536, 538, 540, 542, 603, 644, 646, 648, 650, 652, 673, 680, 687, 694, 701, 746, 770, 772, 774, 776, 778 | 519, 644, 646, 648, 650, 652 | 445, 447, 449, 451, 453, 485, 534, 536, 538, 540, 542, 603, 673, 680, 687, 694, 701, 746, 770, 772, 774, 776, 778 | — | — | — | — |
| [J586](01_catalog_k.md#j586) | [`lib/utils/image_cache_budget.dart`](../../lib/utils/image_cache_budget.dart) | — | — | — | — | — | — | — |
| [J595](01_catalog_k.md#j595) | [`lib/utils/media_permission_helper.dart`](../../lib/utils/media_permission_helper.dart) | — | — | — | 2 → 44 | 4 → 26, 42<br>6 → 30 | — | — |
| [J599](01_catalog_k.md#j599) | [`lib/utils/offline_files.dart`](../../lib/utils/offline_files.dart) | — | — | — | — | — | — | — |
| [J605](01_catalog_k.md#j605) | [`lib/utils/private_doc_web_viewer.dart`](../../lib/utils/private_doc_web_viewer.dart) | — | — | — | — | — | — | — |
| [J606](01_catalog_k.md#j606) | [`lib/utils/private_doc_web_viewer_stub.dart`](../../lib/utils/private_doc_web_viewer_stub.dart) | — | — | — | — | — | — | — |
| [J607](01_catalog_k.md#j607) | [`lib/utils/private_doc_web_viewer_web.dart`](../../lib/utils/private_doc_web_viewer_web.dart) | 59 | 59 | — | — | — | — | — |
| [J615](01_catalog_k.md#j615) | [`lib/utils/safe_filename.dart`](../../lib/utils/safe_filename.dart) | — | — | — | — | — | — | — |
| [J621](01_catalog_k.md#j621) | [`lib/utils/upload_file.dart`](../../lib/utils/upload_file.dart) | — | — | — | — | — | — | — |
| [J622](01_catalog_k.md#j622) | [`lib/utils/web_download.dart`](../../lib/utils/web_download.dart) | — | — | — | — | — | — | — |
| [J623](01_catalog_k.md#j623) | [`lib/utils/web_download_io.dart`](../../lib/utils/web_download_io.dart) | — | — | — | — | — | — | — |
| [J624](01_catalog_k.md#j624) | [`lib/utils/web_download_web.dart`](../../lib/utils/web_download_web.dart) | — | — | — | — | — | — | — |
| [J625](01_catalog_k.md#j625) | [`lib/utils/web_print.dart`](../../lib/utils/web_print.dart) | — | — | — | — | — | — | — |
| [J626](01_catalog_k.md#j626) | [`lib/utils/web_print_io.dart`](../../lib/utils/web_print_io.dart) | — | — | — | — | — | — | — |
| [J627](01_catalog_k.md#j627) | [`lib/utils/web_print_outcome.dart`](../../lib/utils/web_print_outcome.dart) | — | — | — | — | — | — | — |
| [J628](01_catalog_k.md#j628) | [`lib/utils/web_print_web.dart`](../../lib/utils/web_print_web.dart) | 36, 39, 50, 56, 133, 154, 160 | 36, 39, 50, 160 | 56, 154 | — | — | — | — |
| [J780](01_catalog_k.md#j780) | [`lib/widgets/offline_photo_image.dart`](../../lib/widgets/offline_photo_image.dart) | 30 | — | — | — | — | 7 → 109 | — |
| [J787](01_catalog_k.md#j787) | [`lib/widgets/pending_photo_image.dart`](../../lib/widgets/pending_photo_image.dart) | — | — | — | — | — | 7 → 19 | — |
| [J789](01_catalog_k.md#j789) | [`lib/widgets/print_preview_pane.dart`](../../lib/widgets/print_preview_pane.dart) | — | — | — | — | — | — | — |
| [J790](01_catalog_k.md#j790) | [`lib/widgets/printer_selector_bar.dart`](../../lib/widgets/printer_selector_bar.dart) | — | — | — | — | — | 7 → 140 | — |
| [J791](01_catalog_k.md#j791) | [`lib/widgets/private_document_viewer.dart`](../../lib/widgets/private_document_viewer.dart) | 125, 169, 207 | — | — | — | 4 → 162, 171, 193, 209 | 7 → 350<br>10 → 409 | — |

## [K09](01_catalog_k.md#k09) · 10 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J445](01_catalog_k.md#j445) | [`lib/services/device_id_service.dart`](../../lib/services/device_id_service.dart) | 108, 162, 177, 214 | — | 214 | — | — | — | — |
| [J557](01_catalog_k.md#j557) | [`lib/utils/app_logger.dart`](../../lib/utils/app_logger.dart) | — | — | — | — | — | — | — |
| [J568](01_catalog_k.md#j568) | [`lib/utils/cp1251.dart`](../../lib/utils/cp1251.dart) | — | — | — | — | — | — | — |
| [J569](01_catalog_k.md#j569) | [`lib/utils/delivery_retry.dart`](../../lib/utils/delivery_retry.dart) | 42 | — | 42 | — | — | — | — |
| [J597](01_catalog_k.md#j597) | [`lib/utils/money_format.dart`](../../lib/utils/money_format.dart) | — | — | — | — | — | — | — |
| [J602](01_catalog_k.md#j602) | [`lib/utils/platform_info.dart`](../../lib/utils/platform_info.dart) | — | — | — | — | — | — | — |
| [J603](01_catalog_k.md#j603) | [`lib/utils/platform_info_io.dart`](../../lib/utils/platform_info_io.dart) | 18, 26, 34, 42, 53, 185, 212, 230 | 53, 212, 230 | 18, 26, 34, 42, 185 | — | — | — | — |
| [J604](01_catalog_k.md#j604) | [`lib/utils/platform_info_web.dart`](../../lib/utils/platform_info_web.dart) | — | — | — | — | — | — | — |
| [J614](01_catalog_k.md#j614) | [`lib/utils/ru_phone_formatter.dart`](../../lib/utils/ru_phone_formatter.dart) | — | — | — | — | — | — | — |
| [J619](01_catalog_k.md#j619) | [`lib/utils/time_formatter.dart`](../../lib/utils/time_formatter.dart) | — | — | — | — | — | — | — |

## [K10](01_catalog_k.md#k10) · 10 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J241](01_catalog_k.md#j241) | [`lib/providers/app_update_provider.dart`](../../lib/providers/app_update_provider.dart) | — | — | — | — | — | — | — |
| [J471](01_catalog_k.md#j471) | [`lib/services/installer_downloads.dart`](../../lib/services/installer_downloads.dart) | — | — | — | — | — | — | — |
| [J472](01_catalog_k.md#j472) | [`lib/services/installer_http_io.dart`](../../lib/services/installer_http_io.dart) | — | — | — | — | — | — | — |
| [J473](01_catalog_k.md#j473) | [`lib/services/installer_http_web.dart`](../../lib/services/installer_http_web.dart) | — | — | — | — | — | — | — |
| [J474](01_catalog_k.md#j474) | [`lib/services/ios_updates.dart`](../../lib/services/ios_updates.dart) | 99, 101, 103, 118 | — | 99, 101, 103 | — | — | — | — |
| [J487](01_catalog_k.md#j487) | [`lib/services/native_installer_io.dart`](../../lib/services/native_installer_io.dart) | 140 | 140 | — | — | — | — | — |
| [J488](01_catalog_k.md#j488) | [`lib/services/native_installer_stub.dart`](../../lib/services/native_installer_stub.dart) | — | — | — | — | — | — | — |
| [J754](01_catalog_k.md#j754) | [`lib/widgets/ios_update_panel.dart`](../../lib/widgets/ios_update_panel.dart) | 24, 64 | — | 24 | — | — | 8 → 128 | — |
| [J778](01_catalog_k.md#j778) | [`lib/widgets/native_update_panel.dart`](../../lib/widgets/native_update_panel.dart) | 222, 224, 233 | — | — | — | 4 → 159 | 8 → 265 | 15 → 43, 151 |
| [J820](01_catalog_k.md#j820) | [`lib/widgets/web_update_panel.dart`](../../lib/widgets/web_update_panel.dart) | 45 | 45 | — | — | 4 → 49 | — | 15 → 18 |

## [P01](01_catalog_p.md#p01) · 26 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J228](01_catalog_p.md#j228) | [`lib/models/pulse_query_result.dart`](../../lib/models/pulse_query_result.dart) | 86, 88 | — | — | — | — | — | — |
| [J230](01_catalog_p.md#j230) | [`lib/models/pulse_search.dart`](../../lib/models/pulse_search.dart) | — | — | — | — | — | — | — |
| [J231](01_catalog_p.md#j231) | [`lib/models/pulse_suggestion.dart`](../../lib/models/pulse_suggestion.dart) | — | — | — | — | — | — | — |
| [J316](01_catalog_p.md#j316) | [`lib/screens/command_palette.dart`](../../lib/screens/command_palette.dart) | 456, 488 | — | — | — | 4 → 42 | 8 → 569 | 15 → 67 |
| [J508](01_catalog_p.md#j508) | [`lib/services/pulse_intent.dart`](../../lib/services/pulse_intent.dart) | — | — | — | — | — | — | — |
| [J509](01_catalog_p.md#j509) | [`lib/services/pulse_intent_weights.dart`](../../lib/services/pulse_intent_weights.dart) | — | — | — | — | — | — | — |
| [J510](01_catalog_p.md#j510) | [`lib/services/pulse_microphone.dart`](../../lib/services/pulse_microphone.dart) | — | — | — | — | — | — | — |
| [J511](01_catalog_p.md#j511) | [`lib/services/pulse_query_export.dart`](../../lib/services/pulse_query_export.dart) | — | — | — | — | — | — | — |
| [J514](01_catalog_p.md#j514) | [`lib/services/pulse_search_service.dart`](../../lib/services/pulse_search_service.dart) | 56 | — | — | — | — | — | — |
| [J515](01_catalog_p.md#j515) | [`lib/services/pulse_voice_service.dart`](../../lib/services/pulse_voice_service.dart) | — | — | — | — | — | — | — |
| [J608](01_catalog_p.md#j608) | [`lib/utils/pulse_ai.dart`](../../lib/utils/pulse_ai.dart) | — | — | — | — | — | — | — |
| [J781](01_catalog_p.md#j781) | [`lib/widgets/operator_shortcuts.dart`](../../lib/widgets/operator_shortcuts.dart) | — | — | — | — | — | — | — |
| [J793](01_catalog_p.md#j793) | [`lib/widgets/pulse_assistant_composer.dart`](../../lib/widgets/pulse_assistant_composer.dart) | 144 | — | — | — | — | — | 16 → 175 |
| [J794](01_catalog_p.md#j794) | [`lib/widgets/pulse_house_coordinates.dart`](../../lib/widgets/pulse_house_coordinates.dart) | 77, 101 | — | — | — | — | 8 → 148, 274 | — |
| [J795](01_catalog_p.md#j795) | [`lib/widgets/pulse_query/number_card.dart`](../../lib/widgets/pulse_query/number_card.dart) | — | — | — | — | — | — | — |
| [J796](01_catalog_p.md#j796) | [`lib/widgets/pulse_query/result_actions.dart`](../../lib/widgets/pulse_query/result_actions.dart) | 65 | — | — | — | 4 → 52 | 8 → 242 | 15 → 112 |
| [J797](01_catalog_p.md#j797) | [`lib/widgets/pulse_query/result_chart.dart`](../../lib/widgets/pulse_query/result_chart.dart) | — | — | — | — | — | — | — |
| [J798](01_catalog_p.md#j798) | [`lib/widgets/pulse_query/result_table.dart`](../../lib/widgets/pulse_query/result_table.dart) | — | — | — | — | — | — | — |
| [J799](01_catalog_p.md#j799) | [`lib/widgets/pulse_query/result_view.dart`](../../lib/widgets/pulse_query/result_view.dart) | — | — | — | — | — | — | — |
| [J801](01_catalog_p.md#j801) | [`lib/widgets/pulse_search/notice.dart`](../../lib/widgets/pulse_search/notice.dart) | — | — | — | — | — | — | — |
| [J802](01_catalog_p.md#j802) | [`lib/widgets/pulse_search/panels.dart`](../../lib/widgets/pulse_search/panels.dart) | 40 | — | — | — | — | 7 → 166<br>8 → 178, 243, 407, 479<br>13 → 162, 475 | 15 → 62, 110 |
| [J803](01_catalog_p.md#j803) | [`lib/widgets/pulse_search/results.dart`](../../lib/widgets/pulse_search/results.dart) | 65, 89, 393 | 393 | — | — | — | 7 → 178, 444, 544<br>8 → 327<br>13 → 440, 540 | 15 → 73<br>16 → 133 |
| [J804](01_catalog_p.md#j804) | [`lib/widgets/pulse_search/suggestions.dart`](../../lib/widgets/pulse_search/suggestions.dart) | — | — | — | — | — | — | — |
| [J805](01_catalog_p.md#j805) | [`lib/widgets/pulse_search/workspace.dart`](../../lib/widgets/pulse_search/workspace.dart) | — | — | — | — | 4 → 247 | 7 → 81<br>13 → 75 | 15 → 256 |
| [J806](01_catalog_p.md#j806) | [`lib/widgets/pulse_table_export.dart`](../../lib/widgets/pulse_table_export.dart) | 99, 126, 168 | — | 126 | — | — | 8 → 192 | — |
| [J807](01_catalog_p.md#j807) | [`lib/widgets/pulse_voice_input.dart`](../../lib/widgets/pulse_voice_input.dart) | 149 | — | — | — | — | — | 15 → 112 |

## [P02](01_catalog_p.md#p02) · 5 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J229](01_catalog_p.md#j229) | [`lib/models/pulse_review.dart`](../../lib/models/pulse_review.dart) | — | — | — | — | — | — | — |
| [J364](01_catalog_p.md#j364) | [`lib/screens/pulse_review_queue_screen.dart`](../../lib/screens/pulse_review_queue_screen.dart) | 231, 294, 408, 1286 | — | — | 1 → 202 | 4 → 288, 306, 368, 382, 406, 417 | 7 → 670<br>8 → 598 | 15 → 347, 934, 992 |
| [J512](01_catalog_p.md#j512) | [`lib/services/pulse_review_batch.dart`](../../lib/services/pulse_review_batch.dart) | 124 | — | — | — | — | — | — |
| [J513](01_catalog_p.md#j513) | [`lib/services/pulse_review_service.dart`](../../lib/services/pulse_review_service.dart) | — | — | — | — | — | — | — |
| [J800](01_catalog_p.md#j800) | [`lib/widgets/pulse_review_batch_dialog.dart`](../../lib/widgets/pulse_review_batch_dialog.dart) | 57, 97 | — | — | — | — | 8 → 132, 137 | — |

## [P03](01_catalog_p.md#p03) · 10 файлов

| ID | Файл | Все catch | Пустые | Только return | Ошибки | Уведомления | Состояния | Модальные |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [J195](01_catalog_p.md#j195) | [`lib/models/ai_analytics.dart`](../../lib/models/ai_analytics.dart) | — | — | — | — | — | — | — |
| [J196](01_catalog_p.md#j196) | [`lib/models/ai_report.dart`](../../lib/models/ai_report.dart) | — | — | — | — | — | — | — |
| [J197](01_catalog_p.md#j197) | [`lib/models/ai_report_labels.dart`](../../lib/models/ai_report_labels.dart) | — | — | — | — | — | — | — |
| [J240](01_catalog_p.md#j240) | [`lib/providers/ai_analytics_provider.dart`](../../lib/providers/ai_analytics_provider.dart) | — | — | — | — | — | — | — |
| [J293](01_catalog_p.md#j293) | [`lib/screens/ai_analytics_screen.dart`](../../lib/screens/ai_analytics_screen.dart) | 559, 814 | — | — | — | 4 → 561, 572, 753, 761, 816 | 7 → 148, 411, 949<br>10 → 135 | 16 → 591, 794 |
| [J429](01_catalog_p.md#j429) | [`lib/services/ai_record_export.dart`](../../lib/services/ai_record_export.dart) | — | — | — | — | — | — | — |
| [J430](01_catalog_p.md#j430) | [`lib/services/ai_report_export.dart`](../../lib/services/ai_report_export.dart) | — | — | — | — | — | — | — |
| [J431](01_catalog_p.md#j431) | [`lib/services/ai_report_pdf.dart`](../../lib/services/ai_report_pdf.dart) | — | — | — | — | — | — | — |
| [J642](01_catalog_p.md#j642) | [`lib/widgets/ai_data_consent_dialog.dart`](../../lib/widgets/ai_data_consent_dialog.dart) | — | — | — | — | — | — | 15 → 24 |
| [J643](01_catalog_p.md#j643) | [`lib/widgets/ai_report_sheet.dart`](../../lib/widgets/ai_report_sheet.dart) | 540, 601, 765, 792, 815 | — | — | — | 4 → 618 | 8 → 907, 996, 1144 | 15 → 679<br>16 → 43, 100 |
