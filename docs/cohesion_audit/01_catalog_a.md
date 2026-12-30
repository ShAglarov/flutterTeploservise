# 01 · Доступ и администрирование · A

[К инвентаризации](01_inventory_and_map.md) · [Реестр файлов](01_files.md) · [Матрица](01_matrix.md) · [Прямые импорты](01_boundary_imports.md)

Здесь собраны все файлы соответствующих функциональных областей из разных каталогов. В каждой записи указан полный путь. Идентификаторы J постоянны для этого снимка. Номер после имени обозначает строку объявления. Для класса в скобках приведён выбранный базовый тип из разрешённой иерархии Flutter, Riverpod или Drift, если он найден.

Связи указаны по строкам директив. I — import, E — export, P — part, знак + указывает на условную альтернативу. Обратная принадлежность part of указана у части. Внешние библиотеки сгруппированы по пакету. Служебные методы и поля классов в перечень верхнеуровневых объявлений не входят.

[A01 Сессия, пользователи, профиль и права](#a01) · [A02 Организации, реквизиты и выбор контекста](#a02) · [A03 Настройки, справка и юридические сведения](#a03) · [A04 Действия сотрудников, активность и присутствие](#a04) · [A05 Рабочая геолокация и расписание](#a05) · [A06 Резервные копии, выгрузки и фоновые задания](#a06)

<a id="a01"></a>
## A01 · Сессия, пользователи, профиль и права

Файлов 27, самостоятельных библиотек 24, частей 3. [Связи области](01_matrix.md#a01).

<a id="j199"></a>
### J199 · [`lib/models/api_models.dart`](../../lib/models/api_models.dart)

библиотека · 143 строк · 2 объявл. · из main NW

- `class` — `APIUserResponse:7`, `APILoginResponse:109`.
- **I** 2 → [J235](01_catalog_a.md#j235) · **P** 4 → [J200](01_catalog_a.md#j200)
- Вне lib · `json_annotation`.

<a id="j200"></a>
### J200 · [`lib/models/api_models.g.dart`](../../lib/models/api_models.g.dart)

часть · [J199](01_catalog_a.md#j199) · генерация · 87 строк · 4 объявл. · из main NW

- `function` — `_$APIUserResponseFromJson:9`, `_$APIUserResponseToJson:38`, `_$APILoginResponseFromJson:67`, `_$APILoginResponseToJson:78`.
- `part of` на строке 3 → [J199](01_catalog_a.md#j199).

<a id="j201"></a>
### J201 · [`lib/models/auth_user.dart`](../../lib/models/auth_user.dart)

библиотека · 62 строк · 1 объявл. · из main —

- `class` — `AuthUser:7`.
- **I** 2 → [J235](01_catalog_a.md#j235) · **P** 4 → [J202](01_catalog_a.md#j202)
- Вне lib · `json_annotation`.

<a id="j202"></a>
### J202 · [`lib/models/auth_user.g.dart`](../../lib/models/auth_user.g.dart)

часть · [J201](01_catalog_a.md#j201) · генерация · 37 строк · 2 объявл. · из main —

- `function` — `_$AuthUserFromJson:9`, `_$AuthUserToJson:27`.
- `part of` на строке 3 → [J201](01_catalog_a.md#j201).

<a id="j227"></a>
### J227 · [`lib/models/permission_key.dart`](../../lib/models/permission_key.dart)

библиотека · 257 строк · 1 объявл. · из main NW

- `class` — `PermissionKey:9`.

<a id="j235"></a>
### J235 · [`lib/models/user_role.dart`](../../lib/models/user_role.dart)

библиотека · 109 строк · 1 объявл. · из main NW

- `enum` — `UserRole:3`.
- Вне lib · `json_annotation`.

<a id="j242"></a>
### J242 · [`lib/providers/auth_providers.dart`](../../lib/providers/auth_providers.dart)

библиотека · 571 строк · 3 объявл. · из main NW

- `enum` — `AuthStatus:36`.
- `class` — `AuthState:42`, `Auth:77` (`AnyNotifier`).
- **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J224](01_catalog_a.md#j224) · **I** 8 → [J433](01_catalog_a.md#j433) · **I** 9 → [J485](01_catalog_k.md#j485) · **I** 10 → [J549](01_catalog_k.md#j549) · **I** 11 → [J548](01_catalog_k.md#j548) · **I** 12 → [J551](01_catalog_a.md#j551) · **I** 13 → [J602](01_catalog_k.md#j602) · **I** 14 → [J435](01_catalog_k.md#j435) · **I** 15 → [J437](01_catalog_k.md#j437)
- **I** 16 → [J259](01_catalog_h.md#j259) · **I** 17 → [J271](01_catalog_a.md#j271) · **I** 18 → [J489](01_catalog_a.md#j489) · **I** 19 → [J536](01_catalog_a.md#j536) · **I** 20 → [J506](01_catalog_a.md#j506) · **I** 21 → [J538](01_catalog_k.md#j538) · **I** 22 → [J543](01_catalog_a.md#j543) · **I** 23 → [J521](01_catalog_k.md#j521) · **I** 24 → [J519](01_catalog_k.md#j519) · **I** 25 → [J495](01_catalog_k.md#j495)
- **I** 26 → [J006](01_catalog_k.md#j006) · **I** 27 → [J544](01_catalog_a.md#j544) · **I** 28 → [J545](01_catalog_a.md#j545) · **I** 29 → [J567](01_catalog_k.md#j567) · **I** 30 → [J557](01_catalog_k.md#j557) · **I** 31 → [J572](01_catalog_k.md#j572) · **I** 32 → [J598](01_catalog_k.md#j598) · **P** 34 → [J243](01_catalog_a.md#j243)
- Вне lib · `connectivity_plus`, `dart:async`, `dart:convert`, `dio`, `riverpod_annotation`.

<a id="j243"></a>
### J243 · [`lib/providers/auth_providers.g.dart`](../../lib/providers/auth_providers.g.dart)

часть · [J242](01_catalog_a.md#j242) · генерация · 61 строк · 4 объявл. · из main NW

- `var` — `authProvider:13`.
- `class` — `AuthProvider:15`, `_$Auth:45` (`AnyNotifier`).
- `function` — `_$authHash:43`.
- `part of` на строке 3 → [J242](01_catalog_a.md#j242).

<a id="j271"></a>
### J271 · [`lib/providers/user_presence_provider.dart`](../../lib/providers/user_presence_provider.dart)

библиотека · 498 строк · 4 объявл. · из main NW

- `class` — `UserPresence:18`, `UsersState:28`, `UsersNotifier:97` (`AnyNotifier`).
- `var` — `usersWithPresenceProvider:90`.
- **I** 4 → [J006](01_catalog_k.md#j006) · **I** 5 → [J199](01_catalog_a.md#j199) · **I** 6 → [J434](01_catalog_a.md#j434) · **I** 7 → [J435](01_catalog_k.md#j435) · **I** 8 → [J519](01_catalog_k.md#j519) · **I** 9 → [J521](01_catalog_k.md#j521) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J545](01_catalog_a.md#j545) · **I** 12 → [J572](01_catalog_k.md#j572) · **I** 13 → [J598](01_catalog_k.md#j598)
- Вне lib · `dart:async`, `dart:developer`, `flutter_riverpod`.

<a id="j279"></a>
### J279 · [`lib/screens/account_deletion_screen.dart`](../../lib/screens/account_deletion_screen.dart)

библиотека · 374 строк · 2 объявл. · из main NW

- `class` — `AccountDeletionScreen:17` (`ConsumerStatefulWidget`), `_AccountDeletionScreenState:25` (`ConsumerState`).
- **I** 4 → [J242](01_catalog_a.md#j242) · **I** 5 → [J440](01_catalog_i.md#j440) · **I** 6 → [J532](01_catalog_a.md#j532) · **I** 7 → [J536](01_catalog_a.md#j536) · **I** 8 → [J544](01_catalog_a.md#j544) · **I** 9 → [J545](01_catalog_a.md#j545) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j344"></a>
### J344 · [`lib/screens/login_screen.dart`](../../lib/screens/login_screen.dart)

библиотека · 1 165 строк · 5 объявл. · из main NW

- `class` — `LoginScreen:18` (`ConsumerStatefulWidget`), `_LoginScreenState:25` (`ConsumerState`), `LoginInstallerButtons:973` (`ConsumerWidget`), `_GridPainter:1101`, `_PulseLinePainter:1125`.
- **I** 5 → [J242](01_catalog_a.md#j242) · **I** 6 → [J471](01_catalog_k.md#j471) · **I** 7 → [J537](01_catalog_k.md#j537) · **I** 8 → [J532](01_catalog_a.md#j532) · **I** 9 → [J556](01_catalog_a.md#j556) · **I** 10 → [J558](01_catalog_k.md#j558) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J778](01_catalog_k.md#j778) · **I** 13 → [J342](01_catalog_a.md#j342) · **I** 14 → [J408](01_catalog_k.md#j408)
- **I** 15 → [J290](01_catalog_k.md#j290) · **I** 16 → [J418](01_catalog_a.md#j418)
- Вне lib · `flutter`, `flutter_riverpod`, `url_launcher`.

<a id="j362"></a>
### J362 · [`lib/screens/permission_editor_screen.dart`](../../lib/screens/permission_editor_screen.dart)

библиотека · 1 288 строк · 8 объявл. · из main NW

- `function` — `_serverError:22`.
- `class` — `PermissionEditorScreen:40` (`ConsumerStatefulWidget`), `_PermissionEditorScreenState:54` (`ConsumerState`), `_RegistryItem:1086`, `_PermissionSection:1091`, `_PermissionItem:1098`, `_PermissionAuditSheet:1105` (`ConsumerStatefulWidget`), `_PermissionAuditSheetState:1121` (`ConsumerState`).
- **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J506](01_catalog_a.md#j506) · **I** 9 → [J519](01_catalog_k.md#j519) · **I** 10 → [J543](01_catalog_a.md#j543) · **I** 11 → [J545](01_catalog_a.md#j545) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J610](01_catalog_k.md#j610) · **I** 14 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j363"></a>
### J363 · [`lib/screens/profile_screen.dart`](../../lib/screens/profile_screen.dart)

библиотека · 870 строк · 2 объявл. · из main NW

- `class` — `ProfileScreen:27` (`ConsumerStatefulWidget`), `_ProfileScreenState:34` (`ConsumerState`).
- **I** 10 → [J199](01_catalog_a.md#j199) · **I** 11 → [J227](01_catalog_a.md#j227) · **I** 12 → [J242](01_catalog_a.md#j242) · **I** 13 → [J248](01_catalog_k.md#j248) · **I** 14 → [J445](01_catalog_k.md#j445) · **I** 15 → [J543](01_catalog_a.md#j543) · **I** 16 → [J545](01_catalog_a.md#j545) · **I** 17 → [J434](01_catalog_a.md#j434) · **I** 18 → [J506](01_catalog_a.md#j506) · **I** 19 → [J558](01_catalog_k.md#j558)
- **I** 20 → [J595](01_catalog_k.md#j595) · **I** 21 → [J602](01_catalog_k.md#j602) · **I** 22 → [J753](01_catalog_k.md#j753) · **I** 23 → [J818](01_catalog_a.md#j818) · **I** 24 → [J761](01_catalog_a.md#j761) · **I** 25 → [J279](01_catalog_a.md#j279)
- Вне lib · `cached_network_image`, `dio`, `flutter`, `flutter_riverpod`, `geolocator`, `image_picker`, `universal_io`, `url_launcher`.

<a id="j433"></a>
### J433 · [`lib/services/auth_service.dart`](../../lib/services/auth_service.dart)

библиотека · 134 строк · 2 объявл. · из main NW

- `var` — `authServiceProvider:12`.
- `class` — `AuthService:19`.
- **I** 3 → [J437](01_catalog_k.md#j437) · **I** 4 → [J536](01_catalog_a.md#j536) · **I** 5 → [J445](01_catalog_k.md#j445) · **I** 6 → [J199](01_catalog_a.md#j199) · **I** 7 → [J224](01_catalog_a.md#j224) · **I** 8 → [J543](01_catalog_a.md#j543) · **I** 9 → [J567](01_catalog_k.md#j567) · **I** 10 → [J557](01_catalog_k.md#j557)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j434"></a>
### J434 · [`lib/services/avatar_cache_service.dart`](../../lib/services/avatar_cache_service.dart)

библиотека · 33 строк · 2 объявл. · из main NW

- `var` — `avatarCacheServiceProvider:8`.
- `class` — `AvatarCacheService:12`.
- **I** 3 → [J567](01_catalog_k.md#j567)
- Вне lib · `flutter_cache_manager`, `flutter_riverpod`.

<a id="j489"></a>
### J489 · [`lib/services/offline_auth_vault_service.dart`](../../lib/services/offline_auth_vault_service.dart)

библиотека · 439 строк · 5 объявл. · из main NW

- `var` — `offlineAuthVaultProvider:14`.
- `enum` — `OfflineLoginStatus:23`.
- `class` — `OfflineLoginResult:30`, `OfflineAuthVaultEntry:65`, `OfflineAuthVaultService:172`.
- **I** 7 → [J199](01_catalog_a.md#j199) · **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J557](01_catalog_k.md#j557) · **I** 10 → [J506](01_catalog_a.md#j506) · **I** 11 → [J536](01_catalog_a.md#j536) · **I** 12 → [J544](01_catalog_a.md#j544)
- Вне lib · `crypto`, `dart:convert`, `dart:math`, `flutter_riverpod`.

<a id="j506"></a>
### J506 · [`lib/services/permission_service.dart`](../../lib/services/permission_service.dart)

библиотека · 366 строк · 7 объявл. · из main NW

- `var` — `permissionServiceProvider:17`, `permissionStateProvider:25`, `lastPermissionLoadError:249`.
- `class` — `PermissionSnapshot:34`, `PermissionStateNotifier:97` (`AnyNotifier`), `PermissionService:255`.
- `function` — `_permLog:251`.
- **I** 7 → [J437](01_catalog_k.md#j437) · **I** 8 → [J489](01_catalog_a.md#j489) · **I** 9 → [J227](01_catalog_a.md#j227) · **I** 10 → [J544](01_catalog_a.md#j544) · **I** 11 → [J543](01_catalog_a.md#j543) · **I** 12 → [J006](01_catalog_k.md#j006) · **I** 13 → [J557](01_catalog_k.md#j557)
- Вне lib · `dart:async`, `dart:convert`, `dio`, `flutter`, `flutter_riverpod`, `shared_preferences`.

<a id="j532"></a>
### J532 · [`lib/services/saved_credentials_service.dart`](../../lib/services/saved_credentials_service.dart)

библиотека · 90 строк · 3 объявл. · из main NW

- `class` — `SavedCredential:5`, `SavedCredentialsService:36`.
- `var` — `savedCredentialsServiceProvider:89`.
- **I** 3 → [J536](01_catalog_a.md#j536)
- Вне lib · `dart:convert`, `flutter_riverpod`.

<a id="j536"></a>
### J536 · [`lib/services/secure_storage_service.dart`](../../lib/services/secure_storage_service.dart)

библиотека · 392 строк · 14 объявл. · из main NW

- `var` — `_deviceIdKey:8`, `_matcherDadataApiKey:9`, `_matcherDadataSecretKey:10`, `_matcherDadataModeKey:11`, `_matcherLlmApiKey:12`, `_matcherLlmBaseUrlKey:13`, `_matcherLlmModelKey:14`, `_matcherMaxCallsKey:15`, `_matcherAiConsentLlmKey:16`, `_matcherAiConsentDadataKey:17`, `appSecureStorage:46`, `secureStorageServiceProvider:52`.
- `class` — `AddressMatcherApiCredentials:20`, `SecureStorageService:56`.
- **I** 5 → [J567](01_catalog_k.md#j567) · **I** 6 → [J557](01_catalog_k.md#j557)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`, `flutter_secure_storage`.

<a id="j544"></a>
### J544 · [`lib/services/user_cache_service.dart`](../../lib/services/user_cache_service.dart)

библиотека · 90 строк · 1 объявл. · из main NW

- `class` — `UserCacheService:21`.
- **I** 3 → [J199](01_catalog_a.md#j199) · **I** 4 → [J235](01_catalog_a.md#j235) · **I** 5 → [J543](01_catalog_a.md#j543) · **I** 6 → [J006](01_catalog_k.md#j006) · **I** 7 → [J567](01_catalog_k.md#j567) · **I** 8 → [J557](01_catalog_k.md#j557)
- Вне lib · `dart:convert`, `shared_preferences`.

<a id="j545"></a>
### J545 · [`lib/services/user_service.dart`](../../lib/services/user_service.dart)

библиотека · 349 строк · 6 объявл. · из main NW

- `var` — `userServiceProvider:19`, `usersProvider:253`, `usersMapProvider:264`, `currentUserProvider:286`, `currentUserIdProvider:346`.
- `class` — `UserService:24`.
- **I** 4 → [J199](01_catalog_a.md#j199) · **I** 5 → [J224](01_catalog_a.md#j224) · **I** 6 → [J543](01_catalog_a.md#j543) · **I** 7 → [J538](01_catalog_k.md#j538) · **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J271](01_catalog_a.md#j271) · **I** 10 → [J433](01_catalog_a.md#j433) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J489](01_catalog_a.md#j489) · **I** 13 → [J495](01_catalog_k.md#j495)
- **I** 14 → [J544](01_catalog_a.md#j544) · **I** 15 → [J551](01_catalog_a.md#j551) · **I** 16 → [J567](01_catalog_k.md#j567) · **I** 17 → [J598](01_catalog_k.md#j598)
- Вне lib · `dio`, `flutter_riverpod`, `universal_io`.

<a id="j676"></a>
### J676 · [`lib/widgets/create_user_sheet.dart`](../../lib/widgets/create_user_sheet.dart)

библиотека · 2 111 строк · 28 объявл. · из main NW

- `function` — `normalizePhoneForRegister:19`, `generateStrongPassword:32`, `formatRegisterError:50`, `validateFormUsername:542`, `validateFormEmail:550`, `validateFormOptionalPhone:559`, `_userRoleIcon:572`, `_userRoleColor:584`, `_userRoleDescription:596`, `_pickUserRoleSheet:608`, `_buildRoleSelectorCard:664`, `_guardEmployeeForm:723`.
- `function` — `showCreateUserSheet:733`, `showEditUserSheet:1028`, `showAdminChangePasswordSheet:1501`.
- `class` — `IosFormSheetShell:103` (`StatelessWidget`), `IosFormErrorBanner:222` (`StatelessWidget`), `IosFormSectionLabel:257` (`StatelessWidget`), `IosFormGroupCard:298` (`StatelessWidget`), `IosFormGroupDivider:315` (`StatelessWidget`), `IosFormInput:333` (`StatelessWidget`), `IosPasswordFieldBlock:399` (`StatelessWidget`), `CreateUserSheet:744` (`ConsumerStatefulWidget`), `_CreateUserSheetState:752` (`ConsumerState`), `EditUserSheet:1042` (`ConsumerStatefulWidget`), `_EditUserSheetState:1051` (`ConsumerState`), `AdminChangePasswordSheet:1519` (`StatefulWidget`).
- `class` — `_AdminChangePasswordSheetState:1534` (`State`).
- **I** 8 → [J199](01_catalog_a.md#j199) · **I** 9 → [J235](01_catalog_a.md#j235) · **I** 10 → [J519](01_catalog_k.md#j519) · **I** 11 → [J271](01_catalog_a.md#j271) · **I** 12 → [J545](01_catalog_a.md#j545) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J760](01_catalog_k.md#j760)
- Вне lib · `dart:math`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j695"></a>
### J695 · [`lib/widgets/google_verification_pane.dart`](../../lib/widgets/google_verification_pane.dart)

библиотека · 134 строк · 2 объявл. · из main NW

- `class` — `GoogleVerificationPane:8` (`StatefulWidget`), `_GoogleVerificationPaneState:17` (`State`).
- **I** 6 → [J460](01_catalog_i.md#j460)
- Вне lib · `dart:ui`, `flutter`.

<a id="j761"></a>
### J761 · [`lib/widgets/logout_confirm.dart`](../../lib/widgets/logout_confirm.dart)

библиотека · 341 строк · 3 объявл. · из main NW

- `function` — `confirmLogout:10`.
- `class` — `_LogoutConfirmDialog:25` (`StatefulWidget`), `_LogoutConfirmDialogState:40` (`State`).
- **I** 3 → [J267](01_catalog_k.md#j267) · **I** 4 → [J276](01_catalog_k.md#j276) · **I** 5 → [J558](01_catalog_k.md#j558) · **I** 6 → [J753](01_catalog_k.md#j753) · **I** 7 → [J816](01_catalog_k.md#j816)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j788"></a>
### J788 · [`lib/widgets/permission_gate.dart`](../../lib/widgets/permission_gate.dart)

библиотека · 100 строк · 2 объявл. · из main —

- `class` — `PermissionGate:19` (`ConsumerWidget`).
- `extension` — `PermissionGateExtension:77`.
- **I** 3 → [J506](01_catalog_a.md#j506)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j818"></a>
### J818 · [`lib/widgets/user_avatar_widget.dart`](../../lib/widgets/user_avatar_widget.dart)

библиотека · 117 строк · 1 объявл. · из main NW

- `class` — `UserAvatarWidget:10` (`ConsumerWidget`).
- **I** 4 → [J434](01_catalog_a.md#j434)
- Вне lib · `cached_network_image`, `flutter`, `flutter_riverpod`.

<a id="j819"></a>
### J819 · [`lib/widgets/user_profile_sheet.dart`](../../lib/widgets/user_profile_sheet.dart)

библиотека · 195 строк · 2 объявл. · из main NW

- `class` — `UserProfileSheet:11` (`ConsumerWidget`).
- `function` — `watchUserRemoval:183`.
- **I** 4 → [J199](01_catalog_a.md#j199) · **I** 5 → [J271](01_catalog_a.md#j271) · **I** 6 → [J434](01_catalog_a.md#j434) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J753](01_catalog_k.md#j753) · **I** 9 → [J818](01_catalog_a.md#j818)
- Вне lib · `cached_network_image`, `flutter`, `flutter_riverpod`.

<a id="a02"></a>
## A02 · Организации, реквизиты и выбор контекста

Файлов 8, самостоятельных библиотек 8, частей 0. [Связи области](01_matrix.md#a02).

<a id="j224"></a>
### J224 · [`lib/models/organization_models.dart`](../../lib/models/organization_models.dart)

библиотека · 191 строк · 4 объявл. · из main NW

- `enum` — `OrganizationFunction:5`.
- `class` — `OrganizationResponse:65`, `OrganizationCreate:118`, `OrganizationUpdate:162`.

<a id="j266"></a>
### J266 · [`lib/providers/organization_providers.dart`](../../lib/providers/organization_providers.dart)

библиотека · 23 строк · 1 объявл. · из main NW

- `var` — `organizationsProvider:10`.
- **I** 3 → [J006](01_catalog_k.md#j006) · **I** 4 → [J224](01_catalog_a.md#j224) · **I** 5 → [J503](01_catalog_a.md#j503) · **I** 6 → [J519](01_catalog_k.md#j519)
- Вне lib · `flutter_riverpod`.

<a id="j357"></a>
### J357 · [`lib/screens/org_requisites_screen.dart`](../../lib/screens/org_requisites_screen.dart)

библиотека · 2 073 строк · 10 объявл. · из main NW

- `class` — `OrgRequisitesScreen:21` (`ConsumerStatefulWidget`), `_OrgRequisitesScreenState:29` (`ConsumerState`), `_RequisitePill:796` (`StatelessWidget`), `_BankInfoRow:841` (`StatelessWidget`), `_OrgRequisitesFormDialog:892` (`ConsumerStatefulWidget`), `_OrgRequisitesFormDialogState:902` (`ConsumerState`), `_SoftDigitsFormatter:2012`.
- `function` — `_str:2046`, `_strMultiline:2055`, `_formatApiError:2068`.
- **I** 6 → [J519](01_catalog_k.md#j519) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J535](01_catalog_b.md#j535) · **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J369](01_catalog_b.md#j369) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J558](01_catalog_k.md#j558) · **I** 13 → [J572](01_catalog_k.md#j572) · **I** 14 → [J598](01_catalog_k.md#j598) · **I** 15 → [J600](01_catalog_k.md#j600)
- **I** 16 → [J610](01_catalog_k.md#j610) · **I** 17 → [J753](01_catalog_k.md#j753) · **I** 18 → [J760](01_catalog_k.md#j760)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`, `url_launcher`.

<a id="j358"></a>
### J358 · [`lib/screens/organization_form_screen.dart`](../../lib/screens/organization_form_screen.dart)

библиотека · 1 495 строк · 4 объявл. · из main NW

- `class` — `OrganizationFormScreen:24` (`ConsumerStatefulWidget`), `_OrganizationFormScreenState:35` (`ConsumerState`), `_IosGroupedFieldRow:1304` (`StatelessWidget`), `_IosCompactActionChip:1428` (`StatelessWidget`).
- **I** 8 → [J224](01_catalog_a.md#j224) · **I** 9 → [J519](01_catalog_k.md#j519) · **I** 10 → [J503](01_catalog_a.md#j503) · **I** 11 → [J526](01_catalog_h.md#j526) · **I** 12 → [J543](01_catalog_a.md#j543) · **I** 13 → [J558](01_catalog_k.md#j558) · **I** 14 → [J753](01_catalog_k.md#j753) · **I** 15 → [J760](01_catalog_k.md#j760) · **I** 16 → [J782](01_catalog_a.md#j782) · **I** 17 → [J373](01_catalog_h.md#j373)
- Вне lib · `dart:math`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j359"></a>
### J359 · [`lib/screens/organizations_screen.dart`](../../lib/screens/organizations_screen.dart)

библиотека · 742 строк · 4 объявл. · из main NW

- `enum` — `_OrganizationFilter:17`.
- `class` — `OrganizationsScreen:20` (`ConsumerStatefulWidget`), `_OrganizationsScreenState:28` (`ConsumerState`), `_OrganizationTile:556` (`StatelessWidget`).
- **I** 4 → [J224](01_catalog_a.md#j224) · **I** 5 → [J266](01_catalog_a.md#j266) · **I** 6 → [J526](01_catalog_h.md#j526) · **I** 7 → [J543](01_catalog_a.md#j543) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J572](01_catalog_k.md#j572) · **I** 10 → [J598](01_catalog_k.md#j598) · **I** 11 → [J753](01_catalog_k.md#j753) · **I** 12 → [J779](01_catalog_k.md#j779) · **I** 13 → [J782](01_catalog_a.md#j782)
- **I** 14 → [J298](01_catalog_a.md#j298) · **I** 15 → [J358](01_catalog_a.md#j358)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j503"></a>
### J503 · [`lib/services/organization_service.dart`](../../lib/services/organization_service.dart)

библиотека · 73 строк · 2 объявл. · из main NW

- `var` — `organizationServiceProvider:8`.
- `class` — `OrganizationService:17`.
- **I** 4 → [J224](01_catalog_a.md#j224) · **I** 5 → [J600](01_catalog_k.md#j600) · **I** 6 → [J437](01_catalog_k.md#j437)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j543"></a>
### J543 · [`lib/services/tenant_service.dart`](../../lib/services/tenant_service.dart)

библиотека · 197 строк · 6 объявл. · из main NW

- `class` — `TenantService:26`, `CurrentOrganization:160` (`AnyNotifier`), `CurrentOrganizationFunction:176` (`AnyNotifier`).
- `var` — `currentOrganizationProvider:169`, `currentOrganizationFunctionProvider:185`, `tenantSessionProvider:191`.
- **I** 5 → [J224](01_catalog_a.md#j224) · **I** 6 → [J557](01_catalog_k.md#j557)
- Вне lib · `flutter`, `flutter_riverpod`, `shared_preferences`.

<a id="j782"></a>
### J782 · [`lib/widgets/organization_function_selector.dart`](../../lib/widgets/organization_function_selector.dart)

библиотека · 195 строк · 3 объявл. · из main NW

- `function` — `organizationFunctionColor:8`, `organizationFunctionIcon:17`.
- `class` — `OrganizationFunctionSelector:29` (`StatelessWidget`).
- **I** 3 → [J224](01_catalog_a.md#j224) · **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="a03"></a>
## A03 · Настройки, справка и юридические сведения

Файлов 15, самостоятельных библиотек 11, частей 4. [Связи области](01_matrix.md#a03).

<a id="j156"></a>
### J156 · [`lib/help/accountant_account.dart`](../../lib/help/accountant_account.dart)

часть · [J157](01_catalog_a.md#j157) · 109 строк · 1 объявл. · из main NW

- `var` — `accountArticles:3`.
- `part of` на строке 1 → [J157](01_catalog_a.md#j157).

<a id="j157"></a>
### J157 · [`lib/help/accountant_guide.dart`](../../lib/help/accountant_guide.dart)

библиотека · 141 строк · 8 объявл. · из main NW

- `enum` — `AccountantTopic:7`, `GuideDestination:31`.
- `class` — `GuideArticle:42`, `GuideMatch:95`.
- `var` — `accountantGuide:74`, `_articles:115`.
- `function` — `_normalize:85`, `findAccountantHelp:122`.
- **P** 1 → [J156](01_catalog_a.md#j156) · **P** 2 → [J158](01_catalog_a.md#j158) · **P** 3 → [J159](01_catalog_a.md#j159) · **P** 4 → [J160](01_catalog_a.md#j160)

<a id="j158"></a>
### J158 · [`lib/help/accountant_output.dart`](../../lib/help/accountant_output.dart)

часть · [J157](01_catalog_a.md#j157) · 147 строк · 2 объявл. · из main NW

- `var` — `receiptArticles:3`, `gisArticles:55`.
- `part of` на строке 1 → [J157](01_catalog_a.md#j157).

<a id="j159"></a>
### J159 · [`lib/help/accountant_setup.dart`](../../lib/help/accountant_setup.dart)

часть · [J157](01_catalog_a.md#j157) · 256 строк · 3 объявл. · из main NW

- `var` — `startArticles:3`, `tariffArticles:73`, `houseArticles:167`.
- `part of` на строке 1 → [J157](01_catalog_a.md#j157).

<a id="j160"></a>
### J160 · [`lib/help/accountant_workflow.dart`](../../lib/help/accountant_workflow.dart)

часть · [J157](01_catalog_a.md#j157) · 259 строк · 2 объявл. · из main NW

- `var` — `billingArticles:3`, `errorArticles:70`.
- `part of` на строке 1 → [J157](01_catalog_a.md#j157).

<a id="j284"></a>
### J284 · [`lib/screens/accountant_help_screen.dart`](../../lib/screens/accountant_help_screen.dart)

библиотека · 899 строк · 7 объявл. · из main NW

- `function` — `openAccountantHelp:19`.
- `class` — `AccountantHelpButton:29` (`StatelessWidget`), `AccountantHelpScreen:43` (`StatefulWidget`), `_AccountantHelpScreenState:55` (`State`), `_Directory:758` (`StatelessWidget`), `_HotWaterExample:835` (`StatefulWidget`), `_HotWaterExampleState:842` (`State`).
- **I** 4 → [J157](01_catalog_a.md#j157) · **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J506](01_catalog_a.md#j506) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J596](01_catalog_b.md#j596) · **I** 9 → [J753](01_catalog_k.md#j753) · **I** 10 → [J779](01_catalog_k.md#j779) · **I** 11 → [J300](01_catalog_b.md#j300) · **I** 12 → [J328](01_catalog_d.md#j328) · **I** 13 → [J350](01_catalog_b.md#j350)
- **I** 14 → [J371](01_catalog_b.md#j371) · **I** 15 → [J407](01_catalog_b.md#j407) · **E** 17 → [J157](01_catalog_a.md#j157)
- Вне lib · `flutter`, `flutter_riverpod`.

<a id="j314"></a>
### J314 · [`lib/screens/cashier_help_screen.dart`](../../lib/screens/cashier_help_screen.dart)

библиотека · 373 строк · 1 объявл. · из main NW

- `class` — `CashierHelpScreen:7` (`StatelessWidget`).
- **I** 2 → [J558](01_catalog_k.md#j558) · **I** 3 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`.

<a id="j342"></a>
### J342 · [`lib/screens/legal_info_screen.dart`](../../lib/screens/legal_info_screen.dart)

библиотека · 717 строк · 4 объявл. · из main NW

- `enum` — `LegalInfoMode:12`.
- `class` — `LegalInfoScreen:17` (`StatelessWidget`), `SupportInstallerDownloads:554` (`ConsumerWidget`), `_LegalSectionCard:631` (`StatelessWidget`).
- **I** 6 → [J471](01_catalog_k.md#j471) · **I** 7 → [J556](01_catalog_a.md#j556) · **I** 8 → [J558](01_catalog_k.md#j558) · **I** 9 → [J753](01_catalog_k.md#j753) · **I** 10 → [J778](01_catalog_k.md#j778)
- Вне lib · `flutter`, `flutter_riverpod`, `url_launcher`.

<a id="j409"></a>
### J409 · [`lib/screens/settings/finance_search.dart`](../../lib/screens/settings/finance_search.dart)

библиотека · 392 строк · 1 объявл. · из main NW

- `function` — `financeSearchGroup:11`.
- **I** 3 → [J069](01_catalog_f.md#j069) · **I** 4 → [J075](01_catalog_f.md#j075) · **I** 5 → [J227](01_catalog_a.md#j227) · **I** 6 → [J506](01_catalog_a.md#j506) · **I** 7 → [J411](01_catalog_a.md#j411)
- Вне lib · `flutter`.

<a id="j411"></a>
### J411 · [`lib/screens/settings/settings_catalog.dart`](../../lib/screens/settings/settings_catalog.dart)

библиотека · 394 строк · 8 объявл. · из main NW

- `class` — `SettingsEntry:8`, `SettingsSubgroup:85`, `SettingsCategory:110`, `SettingsSearchMatch:236`.
- `function` — `settingsDownloadsCategory:154`, `normalizeSettingsQuery:258`, `searchSettingsCatalog:271`, `availableQuickSearches:373`.
- Вне lib · `flutter`.

<a id="j412"></a>
### J412 · [`lib/screens/settings/settings_category_screen.dart`](../../lib/screens/settings/settings_category_screen.dart)

библиотека · 313 строк · 3 объявл. · из main NW

- `class` — `SettingsCategoryScreen:14` (`ConsumerWidget`), `SettingsCategoryBody:69` (`StatefulWidget`), `_SettingsCategoryBodyState:87` (`State`).
- **I** 4 → [J558](01_catalog_k.md#j558) · **I** 5 → [J411](01_catalog_a.md#j411) · **I** 6 → [J413](01_catalog_a.md#j413) · **I** 7 → [J753](01_catalog_k.md#j753)
- Вне lib · `dart:async`, `flutter`, `flutter_riverpod`.

<a id="j413"></a>
### J413 · [`lib/screens/settings/settings_ios_widgets.dart`](../../lib/screens/settings/settings_ios_widgets.dart)

библиотека · 934 строк · 14 объявл. · из main NW

- `class` — `SettingsSquircleIcon:7` (`StatelessWidget`), `SettingsGlassGroup:63` (`StatelessWidget`), `SettingsSectionLabel:255` (`StatelessWidget`), `SettingsSectionFooter:278` (`StatelessWidget`), `SettingsCategoryIntroCard:303` (`StatelessWidget`), `SettingsNavTile:462` (`StatelessWidget`), `SettingsSearchBar:715` (`StatelessWidget`), `HighlightedText:840` (`StatelessWidget`).
- `function` — `settingsSecondaryTextColor:165`, `_formatSettingsTypography:183`, `_settingsReadableText:221`.
- `var` — `_settingsCodeHyphenRe:171`, `_settingsPrepWordRe:174`, `_settingsShortTailRe:178`.
- **I** 2 → [J558](01_catalog_k.md#j558) · **I** 3 → [J411](01_catalog_a.md#j411)
- Вне lib · `flutter`.

<a id="j414"></a>
### J414 · [`lib/screens/settings_screen.dart`](../../lib/screens/settings_screen.dart)

библиотека · 5 871 строк · 15 объявл. · из main NW

- `class` — `SettingsScreen:120` (`ConsumerStatefulWidget`), `_SettingsScreenState:142` (`ConsumerState`), `UserManagementScreen:3562` (`ConsumerStatefulWidget`), `_UserManagementScreenState:3569` (`ConsumerState`), `UserProfileScreen:4099` (`ConsumerWidget`), `_UserAccountActivityList:5144` (`ConsumerStatefulWidget`), `_UserAccountActivityListState:5168` (`ConsumerState`), `_MapTileStrip:5346` (`StatefulWidget`), `_MapTileStripState:5359` (`State`), `_SettingsChoiceGroup:5424` (`StatefulWidget`), `_SettingsChoiceGroupState:5441` (`State`), `_FocusableSettingsChoice:5500` (`StatefulWidget`).
- `class` — `_FocusableSettingsChoiceState:5524` (`State`), `OrganizationFunctionScreen:5562` (`ConsumerStatefulWidget`), `_OrganizationFunctionScreenState:5577` (`ConsumerState`).
- **I** 10 → [J199](01_catalog_a.md#j199) · **I** 11 → [J224](01_catalog_a.md#j224) · **I** 12 → [J219](01_catalog_h.md#j219) · **I** 13 → [J235](01_catalog_a.md#j235) · **I** 14 → [J227](01_catalog_a.md#j227) · **I** 15 → [J020](01_catalog_f.md#j020) · **I** 16 → [J073](01_catalog_f.md#j073) · **I** 17 → [J241](01_catalog_k.md#j241) · **I** 18 → [J242](01_catalog_a.md#j242) · **I** 19 → [J259](01_catalog_h.md#j259)
- **I** 20 → [J271](01_catalog_a.md#j271) · **I** 21 → [J272](01_catalog_a.md#j272) · **I** 22 → [J830](01_catalog_a.md#j830) · **I** 23 → [J819](01_catalog_a.md#j819) · **I** 24 → [J269](01_catalog_k.md#j269) · **I** 25 → [J261](01_catalog_h.md#j261) · **I** 26 → [J438](01_catalog_h.md#j438) · **I** 27 → [J248](01_catalog_k.md#j248) · **I** 28 → [J265](01_catalog_k.md#j265) · **I** 29 → [J494](01_catalog_k.md#j494)
- **I** 30 → [J503](01_catalog_a.md#j503) · **I** 31 → [J539](01_catalog_k.md#j539) · **I** 32 → [J545](01_catalog_a.md#j545) · **I** 33 → [J434](01_catalog_a.md#j434) · **I** 34 → [J437](01_catalog_k.md#j437) · **I** 35 → [J506](01_catalog_a.md#j506) · **I** 36 → [J535](01_catalog_b.md#j535) · **I** 37 → [J543](01_catalog_a.md#j543) · **I** 38 → [J450](01_catalog_a.md#j450) · **I** 39 → [J471](01_catalog_k.md#j471)
- **I** 40 → [J444](01_catalog_k.md#j444) · **I** 41 → [J507](01_catalog_k.md#j507) · **I** 42 → [J556](01_catalog_a.md#j556) · **I** 43 → [J558](01_catalog_k.md#j558) · **I** 44 → [J595](01_catalog_k.md#j595) · **I** 45 → [J602](01_catalog_k.md#j602) · **I** 46 → [J610](01_catalog_k.md#j610) · **I** 47 → [J619](01_catalog_k.md#j619) · **I** 48 → [J818](01_catalog_a.md#j818) · **I** 49 → [J676](01_catalog_a.md#j676)
- **I** 50 → [J677](01_catalog_b.md#j677) · **I** 51 → [J723](01_catalog_i.md#j723) · **I** 52 → [J778](01_catalog_k.md#j778) · **I** 53 → [J820](01_catalog_k.md#j820) · **I** 54 → [J753](01_catalog_k.md#j753) · **I** 55 → [J782](01_catalog_a.md#j782) · **I** 56 → [J821](01_catalog_k.md#j821) · **I** 57 → [J829](01_catalog_k.md#j829) · **I** 58 → [J284](01_catalog_a.md#j284) · **I** 59 → [J286](01_catalog_b.md#j286)
- **I** 60 → [J287](01_catalog_b.md#j287) · **I** 61 → [J314](01_catalog_a.md#j314) · **I** 62 → [J325](01_catalog_d.md#j325) · **I** 63 → [J335](01_catalog_i.md#j335) · **I** 64 → [J341](01_catalog_k.md#j341) · **I** 65 → [J423](01_catalog_a.md#j423) · **I** 66 → [J288](01_catalog_a.md#j288) · **I** 67 → [J362](01_catalog_a.md#j362) · **I** 68 → [J363](01_catalog_a.md#j363) · **I** 69 → [J418](01_catalog_a.md#j418)
- **I** 70 → [J360](01_catalog_b.md#j360) · **I** 71 → [J368](01_catalog_b.md#j368) · **I** 72 → [J369](01_catalog_b.md#j369) · **I** 73 → [J354](01_catalog_b.md#j354) · **I** 74 → [J318](01_catalog_d.md#j318) · **I** 75 → [J332](01_catalog_d.md#j332) · **I** 76 → [J334](01_catalog_d.md#j334) · **I** 77 → [J289](01_catalog_a.md#j289) · **I** 78 → [J328](01_catalog_d.md#j328) · **I** 79 → [J357](01_catalog_a.md#j357)
- **I** 80 → [J359](01_catalog_a.md#j359) · **I** 81 → [J405](01_catalog_b.md#j405) · **I** 82 → [J322](01_catalog_b.md#j322) · **I** 83 → [J295](01_catalog_i.md#j295) · **I** 84 → [J420](01_catalog_i.md#j420) · **I+** 84 → [J419](01_catalog_k.md#j419) · **I** 85 → [J528](01_catalog_b.md#j528) · **I** 86 → [J417](01_catalog_b.md#j417) · **I** 87 → [J324](01_catalog_b.md#j324) · **I** 88 → [J300](01_catalog_b.md#j300)
- **I** 89 → [J403](01_catalog_d.md#j403) · **I+** 89 → [J419](01_catalog_k.md#j419) · **I** 90 → [J293](01_catalog_p.md#j293) · **I** 91 → [J375](01_catalog_d.md#j375) · **I** 92 → [J299](01_catalog_b.md#j299) · **I** 93 → [J352](01_catalog_b.md#j352) · **I** 94 → [J350](01_catalog_b.md#j350) · **I** 95 → [J319](01_catalog_b.md#j319) · **I** 96 → [J415](01_catalog_b.md#j415) · **I** 97 → [J371](01_catalog_b.md#j371)
- **I** 98 → [J296](01_catalog_b.md#j296) · **I** 99 → [J317](01_catalog_d.md#j317) · **I** 100 → [J297](01_catalog_b.md#j297) · **I** 101 → [J291](01_catalog_h.md#j291) · **I** 102 → [J292](01_catalog_d.md#j292) · **I+** 102 → [J419](01_catalog_k.md#j419) · **I** 103 → [J279](01_catalog_a.md#j279) · **I** 104 → [J330](01_catalog_i.md#j330) · **I** 105 → [J342](01_catalog_a.md#j342) · **I** 106 → [J167](01_catalog_h.md#j167)
- **I** 107 → [J170](01_catalog_h.md#j170) · **I** 108 → [J761](01_catalog_a.md#j761) · **I** 109 → [J267](01_catalog_k.md#j267) · **I** 110 → [J268](01_catalog_b.md#j268) · **I** 111 → [J416](01_catalog_k.md#j416) · **I** 112 → [J779](01_catalog_k.md#j779) · **I** 113 → [J410](01_catalog_h.md#j410) · **I** 114 → [J402](01_catalog_d.md#j402) · **I** 115 → [J409](01_catalog_a.md#j409) · **I** 116 → [J411](01_catalog_a.md#j411)
- **I** 117 → [J413](01_catalog_a.md#j413) · **I** 118 → [J412](01_catalog_a.md#j412)
- Вне lib · `cached_network_image`, `dio`, `flutter`, `flutter_riverpod`, `image_picker`, `universal_io`, `url_launcher`.

<a id="j418"></a>
### J418 · [`lib/screens/vpn_help_screen.dart`](../../lib/screens/vpn_help_screen.dart)

библиотека · 563 строк · 8 объявл. · из main NW

- `var` — `_pulseHost:14`, `_pulseRoute:15`.
- `class` — `VpnHelpScreen:17` (`ConsumerWidget`), `VpnGuide:32` (`StatefulWidget`), `_VpnGuideState:48` (`State`), `_Note:443` (`StatelessWidget`), `_Step:505` (`StatelessWidget`).
- `function` — `_launchHapp:29`.
- **I** 7 → [J537](01_catalog_k.md#j537) · **I** 8 → [J538](01_catalog_k.md#j538) · **I** 9 → [J558](01_catalog_k.md#j558) · **I** 10 → [J567](01_catalog_k.md#j567)
- Вне lib · `flutter`, `flutter_riverpod`, `url_launcher`.

<a id="j556"></a>
### J556 · [`lib/utils/app_legal_config.dart`](../../lib/utils/app_legal_config.dart)

библиотека · 33 строк · 1 объявл. · из main NW

- `class` — `AppLegalConfig:7`.

<a id="a04"></a>
## A04 · Действия сотрудников, активность и присутствие

Файлов 11, самостоятельных библиотек 9, частей 2. [Связи области](01_matrix.md#a04).

<a id="j191"></a>
### J191 · [`lib/models/action_log_models.dart`](../../lib/models/action_log_models.dart)

библиотека · 399 строк · 2 объявл. · из main NW

- `class` — `ActionLogEntry:9`, `ActionLogUser:377`.
- **I** 7 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`, `intl`.

<a id="j192"></a>
### J192 · [`lib/models/activity_models.dart`](../../lib/models/activity_models.dart)

библиотека · 85 строк · 2 объявл. · из main NW

- `class` — `ActivityChange:6`, `IncidentActivity:24`.
- **P** 3 → [J193](01_catalog_a.md#j193)
- Вне lib · `json_annotation`.

<a id="j193"></a>
### J193 · [`lib/models/activity_models.g.dart`](../../lib/models/activity_models.g.dart)

часть · [J192](01_catalog_a.md#j192) · генерация · 47 строк · 4 объявл. · из main NW

- `function` — `_$ActivityChangeFromJson:9`, `_$ActivityChangeToJson:16`, `_$IncidentActivityFromJson:23`, `_$IncidentActivityToJson:36`.
- `part of` на строке 3 → [J192](01_catalog_a.md#j192).

<a id="j237"></a>
### J237 · [`lib/providers/action_log_providers.dart`](../../lib/providers/action_log_providers.dart)

библиотека · 87 строк · 3 объявл. · из main NW

- `var` — `actionLogListProvider:10`, `actionLogUsersProvider:33`.
- `class` — `ActionLogFilter:42`.
- **I** 2 → [J006](01_catalog_k.md#j006) · **I** 3 → [J191](01_catalog_a.md#j191) · **I** 4 → [J426](01_catalog_a.md#j426) · **I** 5 → [J519](01_catalog_k.md#j519) · **I** 6 → [J543](01_catalog_a.md#j543)
- Вне lib · `flutter_riverpod`.

<a id="j238"></a>
### J238 · [`lib/providers/activity_providers.dart`](../../lib/providers/activity_providers.dart)

библиотека · 122 строк · 1 объявл. · из main NW

- `class` — `IncidentActivityFeed:12` (`AnyNotifier`).
- **I** 2 → [J006](01_catalog_k.md#j006) · **I** 3 → [J192](01_catalog_a.md#j192) · **I** 4 → [J427](01_catalog_a.md#j427) · **I** 5 → [J521](01_catalog_k.md#j521) · **I** 6 → [J519](01_catalog_k.md#j519) · **P** 9 → [J239](01_catalog_a.md#j239)
- Вне lib · `dart:developer`, `riverpod_annotation`.

<a id="j239"></a>
### J239 · [`lib/providers/activity_providers.g.dart`](../../lib/providers/activity_providers.g.dart)

часть · [J238](01_catalog_a.md#j238) · генерация · 107 строк · 5 объявл. · из main NW

- `var` — `incidentActivityFeedProvider:13`.
- `class` — `IncidentActivityFeedProvider:15`, `IncidentActivityFeedFamily:57`, `_$IncidentActivityFeed:82` (`AnyNotifier`).
- `function` — `_$incidentActivityFeedHash:54`.
- `part of` на строке 3 → [J238](01_catalog_a.md#j238).

<a id="j288"></a>
### J288 · [`lib/screens/action_log_list_screen.dart`](../../lib/screens/action_log_list_screen.dart)

библиотека · 1 087 строк · 4 объявл. · из main NW

- `class` — `ActionLogListScreen:23` (`ConsumerStatefulWidget`), `_ActionLogListScreenState:33` (`ConsumerState`), `_EntityOption:1077`, `_PeriodOption:1083`.
- **I** 6 → [J006](01_catalog_k.md#j006) · **I** 7 → [J191](01_catalog_a.md#j191) · **I** 8 → [J227](01_catalog_a.md#j227) · **I** 9 → [J207](01_catalog_f.md#j207) · **I** 10 → [J573](01_catalog_b.md#j573) · **I** 11 → [J686](01_catalog_b.md#j686) · **I** 12 → [J506](01_catalog_a.md#j506) · **I** 13 → [J237](01_catalog_a.md#j237) · **I** 14 → [J426](01_catalog_a.md#j426) · **I** 15 → [J519](01_catalog_k.md#j519)
- **I** 16 → [J543](01_catalog_a.md#j543) · **I** 17 → [J553](01_catalog_a.md#j553) · **I** 18 → [J558](01_catalog_k.md#j558) · **I** 19 → [J753](01_catalog_k.md#j753) · **I** 20 → [J756](01_catalog_k.md#j756) · **I** 21 → [J356](01_catalog_a.md#j356)
- Вне lib · `dart:async`, `dart:math`, `dio`, `flutter`, `flutter_riverpod`.

<a id="j289"></a>
### J289 · [`lib/screens/activity_monitor_screen.dart`](../../lib/screens/activity_monitor_screen.dart)

библиотека · 1 615 строк · 3 объявл. · из main NW

- `enum` — `_ActivityCategory:29`.
- `class` — `ActivityMonitorScreen:53` (`ConsumerStatefulWidget`), `_ActivityMonitorScreenState:61` (`ConsumerState`).
- **I** 11 → [J217](01_catalog_b.md#j217) · **I** 12 → [J227](01_catalog_a.md#j227) · **I** 13 → [J437](01_catalog_k.md#j437) · **I** 14 → [J447](01_catalog_k.md#j447) · **I** 15 → [J506](01_catalog_a.md#j506) · **I** 16 → [J519](01_catalog_k.md#j519) · **I** 17 → [J558](01_catalog_k.md#j558) · **I** 18 → [J572](01_catalog_k.md#j572) · **I** 19 → [J597](01_catalog_k.md#j597) · **I** 20 → [J598](01_catalog_k.md#j598)
- **I** 21 → [J600](01_catalog_k.md#j600) · **I** 22 → [J602](01_catalog_k.md#j602) · **I** 23 → [J610](01_catalog_k.md#j610) · **I** 24 → [J753](01_catalog_k.md#j753) · **I** 25 → [J757](01_catalog_b.md#j757) · **I** 26 → [J758](01_catalog_b.md#j758) · **I** 27 → [J360](01_catalog_b.md#j360)
- Вне lib · `dart:async`, `dart:typed_data`, `dio`, `file_picker`, `flutter`, `flutter_riverpod`, `path_provider`, `share_plus`, `universal_io`.

<a id="j426"></a>
### J426 · [`lib/services/action_log_service.dart`](../../lib/services/action_log_service.dart)

библиотека · 62 строк · 2 объявл. · из main NW

- `var` — `actionLogServiceProvider:6`.
- `class` — `ActionLogService:11`.
- **I** 3 → [J191](01_catalog_a.md#j191) · **I** 4 → [J437](01_catalog_k.md#j437)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j427"></a>
### J427 · [`lib/services/activity_service.dart`](../../lib/services/activity_service.dart)

библиотека · 35 строк · 2 объявл. · из main NW

- `var` — `activityServiceProvider:7`.
- `class` — `ActivityService:12`.
- **I** 3 → [J192](01_catalog_a.md#j192) · **I** 4 → [J437](01_catalog_k.md#j437)
- Вне lib · `dart:developer`, `dio`, `flutter_riverpod`.

<a id="j553"></a>
### J553 · [`lib/utils/action_log_format.dart`](../../lib/utils/action_log_format.dart)

библиотека · 399 строк · 7 объявл. · из main NW

- `class` — `JournalField:9`, `JournalEvent:20`.
- `var` — `_metadata:288`, `_statuses:327`, `_labels:343`.
- `function` — `_hiddenSecret:320`, `_hidden:325`.
- **I** 3 → [J191](01_catalog_a.md#j191) · **I** 4 → [J206](01_catalog_h.md#j206) · **I** 5 → [J235](01_catalog_a.md#j235)
- Вне lib · `intl`.

<a id="a05"></a>
## A05 · Рабочая геолокация и расписание

Файлов 5, самостоятельных библиотек 5, частей 0. [Связи области](01_matrix.md#a05).

<a id="j272"></a>
### J272 · [`lib/providers/work_location_requests.dart`](../../lib/providers/work_location_requests.dart)

библиотека · 176 строк · 7 объявл. · из main NW

- `var` — `_currentStaffProvider:13`, `workLocationViewerProvider:27`, `workLocationManagerProvider:34`, `workLocationRequestsProvider:57`.
- `function` — `canLocateStaffMember:41`.
- `class` — `WorkLocationRequest:44`, `WorkLocationRequests:62` (`AnyNotifier`).
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J199](01_catalog_a.md#j199) · **I** 7 → [J506](01_catalog_a.md#j506) · **I** 8 → [J545](01_catalog_a.md#j545) · **I** 9 → [J551](01_catalog_a.md#j551) · **I** 10 → [J248](01_catalog_k.md#j248) · **I** 11 → [J271](01_catalog_a.md#j271)
- Вне lib · `dart:async`, `flutter_riverpod`.

<a id="j423"></a>
### J423 · [`lib/screens/work_location_settings.dart`](../../lib/screens/work_location_settings.dart)

библиотека · 1 167 строк · 12 объявл. · из main NW

- `var` — `_days:11`, `_zones:12`, `myWorkLocationProvider:49`.
- `function` — `_pad:26`, `_clock:27`, `workLocationTime:28`, `_message:33`, `workScheduleLabel:37`.
- `class` — `WorkLocationInfoPanel:64` (`ConsumerStatefulWidget`), `_WorkLocationInfoPanelState:72` (`ConsumerState`), `WorkLocationPolicyScreen:544` (`ConsumerStatefulWidget`), `_WorkLocationPolicyScreenState:558` (`ConsumerState`).
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J248](01_catalog_k.md#j248) · **I** 7 → [J272](01_catalog_a.md#j272) · **I** 8 → [J551](01_catalog_a.md#j551) · **I** 9 → [J602](01_catalog_k.md#j602)
- Вне lib · `flutter`, `flutter_riverpod`, `geolocator`.

<a id="j550"></a>
### J550 · [`lib/services/work_location_device.dart`](../../lib/services/work_location_device.dart)

библиотека · 223 строк · 12 объявл. · из main NW

- `var` — `_channel:14`, `_key:15`, `_inFlight:120`.
- `function` — `validWorkLocationApi:17`, `workLocationPermission:28`, `workLocationBinding:49`, `saveWorkLocationBinding:59`, `clearWorkLocationBinding:69`, `acceptsLocationRequest:78`, `handleBackgroundLocationMessage:123`, `handleWorkLocationRequest:129`.
- `get` — `_seconds:119`.
- **I** 11 → [J602](01_catalog_k.md#j602) · **I** 12 → [J536](01_catalog_a.md#j536)
- Вне lib · `dart:async`, `dart:convert`, `dio`, `firebase_messaging`, `flutter`, `geolocator`, `uuid`.

<a id="j551"></a>
### J551 · [`lib/services/work_location_service.dart`](../../lib/services/work_location_service.dart)

библиотека · 401 строк · 14 объявл. · из main NW

- `function` — `mayRequestWorkLocation:19`, `mayManageWorkLocation:24`, `_time:36`, `_failure:120`, `workLocationOptions:142`.
- `class` — `WorkLocationException:29`, `WorkLocationPolicy:40`, `WorkLocationState:68`, `WorkLocationPoint:88`, `WorkLocationService:156`.
- `var` — `workLocationServiceProvider:102`, `_expired:112`, `_changed:115`, `_connection:116`.
- **I** 8 → [J006](01_catalog_k.md#j006) · **I** 9 → [J602](01_catalog_k.md#j602) · **I** 10 → [J437](01_catalog_k.md#j437) · **I** 11 → [J445](01_catalog_k.md#j445) · **I** 12 → [J493](01_catalog_k.md#j493) · **I** 13 → [J506](01_catalog_a.md#j506) · **I** 14 → [J522](01_catalog_k.md#j522) · **I** 15 → [J530](01_catalog_k.md#j530) · **I** 16 → [J543](01_catalog_a.md#j543) · **I** 17 → [J550](01_catalog_a.md#j550)
- Вне lib · `dart:async`, `dart:math`, `dio`, `flutter_riverpod`, `uuid`.

<a id="j830"></a>
### J830 · [`lib/widgets/work_location_result.dart`](../../lib/widgets/work_location_result.dart)

библиотека · 329 строк · 3 объявл. · из main NW

- `function` — `showWorkLocation:14`.
- `class` — `WorkLocationResult:24` (`ConsumerWidget`), `_LocationMap:267` (`ConsumerWidget`).
- **I** 6 → [J245](01_catalog_h.md#j245) · **I** 7 → [J261](01_catalog_h.md#j261) · **I** 8 → [J271](01_catalog_a.md#j271) · **I** 9 → [J272](01_catalog_a.md#j272) · **I** 10 → [J423](01_catalog_a.md#j423) · **I** 11 → [J558](01_catalog_k.md#j558)
- Вне lib · `flutter`, `flutter_map`, `flutter_riverpod`, `latlong2`.

<a id="a06"></a>
## A06 · Резервные копии, выгрузки и фоновые задания

Файлов 6, самостоятельных библиотек 6, частей 0. [Связи области](01_matrix.md#a06).

<a id="j298"></a>
### J298 · [`lib/screens/backups_screen.dart`](../../lib/screens/backups_screen.dart)

библиотека · 1 499 строк · 6 объявл. · из main NW

- `var` — `backupsProvider:19`, `fullDumpManifestPreviewProvider:36`.
- `class` — `BackupsScreen:47` (`ConsumerStatefulWidget`), `_BackupsScreenState:56` (`ConsumerState`), `_RestoreScrollArea:1382` (`StatefulWidget`), `_RestoreScrollAreaState:1395` (`State`).
- **I** 5 → [J006](01_catalog_k.md#j006) · **I** 6 → [J224](01_catalog_a.md#j224) · **I** 7 → [J436](01_catalog_a.md#j436) · **I** 8 → [J248](01_catalog_k.md#j248) · **I** 9 → [J543](01_catalog_a.md#j543) · **I** 10 → [J276](01_catalog_k.md#j276) · **I** 11 → [J444](01_catalog_k.md#j444) · **I** 12 → [J450](01_catalog_a.md#j450) · **I** 13 → [J519](01_catalog_k.md#j519) · **I** 14 → [J540](01_catalog_k.md#j540)
- **I** 15 → [J558](01_catalog_k.md#j558) · **I** 16 → [J674](01_catalog_k.md#j674) · **I** 17 → [J753](01_catalog_k.md#j753)
- Вне lib · `dio`, `flutter`, `flutter_riverpod`.

<a id="j356"></a>
### J356 · [`lib/screens/operation_jobs_screen.dart`](../../lib/screens/operation_jobs_screen.dart)

библиотека · 378 строк · 2 объявл. · из main NW

- `class` — `OperationJobsScreen:13` (`ConsumerStatefulWidget`), `_OperationJobsScreenState:21` (`ConsumerState`).
- **I** 5 → [J437](01_catalog_k.md#j437) · **I** 6 → [J543](01_catalog_a.md#j543) · **I** 7 → [J558](01_catalog_k.md#j558) · **I** 8 → [J572](01_catalog_k.md#j572) · **I** 9 → [J610](01_catalog_k.md#j610) · **I** 10 → [J753](01_catalog_k.md#j753)
- Вне lib · `flutter`, `flutter_riverpod`, `intl`.

<a id="j436"></a>
### J436 · [`lib/services/backup_service.dart`](../../lib/services/backup_service.dart)

библиотека · 156 строк · 5 объявл. · из main NW

- `var` — `backupServiceProvider:6`.
- `class` — `BackupInfo:11`, `BackupList:75`, `RestoreResult:102`, `BackupService:124`.
- **I** 4 → [J437](01_catalog_k.md#j437)
- Вне lib · `dio`, `flutter_riverpod`.

<a id="j448"></a>
### J448 · [`lib/services/full_dump_platform_native.dart`](../../lib/services/full_dump_platform_native.dart)

библиотека · 373 строк · 8 объявл. · из main N

- `class` — `NativeLocalDumpPackage:28`.
- `function` — `verifySqliteDumpFile:46`, `_verifySnapshot:62`, `createVerifiedLocalDumpZip:128`, `restoreAndVerifyLocalDumpZip:246`, `_discoverDefaultLocalMediaDirs:322`, `exportLocalDatabaseDumpPlatform:341`, `_formatStamp:370`.
- **I** 12 → [J004](01_catalog_k.md#j004) · **I** 13 → [J447](01_catalog_k.md#j447) · **I** 14 → [J449](01_catalog_a.md#j449) · **E** 20 → [J449](01_catalog_a.md#j449)
- Вне lib · `archive`, `crypto`, `dart:convert`, `dart:isolate`, `dart:typed_data`, `drift`, `path`, `path_provider`, `universal_io`.

<a id="j449"></a>
### J449 · [`lib/services/full_dump_platform_stub.dart`](../../lib/services/full_dump_platform_stub.dart)

библиотека · 172 строк · 7 объявл. · из main NW

- `class` — `LocalDumpVerificationException:11`, `LocalDumpArtifact:20`.
- `function` — `quoteSqliteIdentifier:32`, `inspectDriftTablesAndCounts:36`, `_jsonSafeValue:53`, `exportLocalDatabaseDumpPlatform:68`, `_formatStamp:169`.
- **I** 7 → [J004](01_catalog_k.md#j004) · **I** 8 → [J447](01_catalog_k.md#j447)
- Вне lib · `archive`, `crypto`, `dart:convert`, `dart:typed_data`.

<a id="j450"></a>
### J450 · [`lib/services/full_dump_service.dart`](../../lib/services/full_dump_service.dart)

библиотека · 244 строк · 4 объявл. · из main NW

- `var` — `fullDumpServiceProvider:19`.
- `class` — `FullDumpManifestPreview:27`, `ServerFullDumpResult:84`, `FullDumpService:103`.
- **I** 10 → [J004](01_catalog_k.md#j004) · **I** 11 → [J437](01_catalog_k.md#j437) · **I** 12 → [J447](01_catalog_k.md#j447) · **I** 13 → [J449](01_catalog_a.md#j449) · **I+** 14 → [J448](01_catalog_a.md#j448) · **E** 16 → [J449](01_catalog_a.md#j449)
- Вне lib · `dart:typed_data`, `dio`, `flutter`, `flutter_riverpod`, `path`, `path_provider`, `universal_io`.
