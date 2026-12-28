import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/installer_downloads.dart';
import '../utils/app_legal_config.dart';
import '../utils/app_theme.dart';
import '../widgets/ios_ui.dart';
import '../widgets/native_update_panel.dart';

enum LegalInfoMode { privacy, support, terms }

/// Встроенный экран «Политика конфиденциальности» / «Условия использования» / «Поддержка».
/// Тексты и контакты доступны офлайн. Проверка обновлений на поддерживаемых
/// платформах не мешает открывать экран отдельно от основного приложения.
class LegalInfoScreen extends StatelessWidget {
  final LegalInfoMode mode;

  const LegalInfoScreen({
    super.key,
    required this.mode,
  });

  String get _appBarTitle => switch (mode) {
        LegalInfoMode.privacy => 'Политика конфиденциальности',
        LegalInfoMode.support => 'Поддержка',
        LegalInfoMode.terms => 'Условия использования',
      };

  Future<void> _openExternalUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть ссылку: $url')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть ссылку: $url')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final muted = dark ? const Color(0xFFD1D1D6) : const Color(0xFF44444C);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _appBarTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
        centerTitle: true,
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: IosAdaptiveBody(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
            child: switch (mode) {
              LegalInfoMode.privacy =>
                _buildPrivacyContent(context, accent, onSurface, muted),
              LegalInfoMode.support => ProviderScope(
                child: _buildSupportContent(context, accent, onSurface, muted),
              ),
              LegalInfoMode.terms =>
                _buildTermsContent(context, accent, onSurface, muted),
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTermsContent(
    BuildContext context,
    Color accent,
    Color onSurface,
    Color muted,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosGlassCard(
          padding: const EdgeInsets.all(18),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final stackIntro = constraints.maxWidth < 260 && scale >= 1.25;
              final icon = IosSquircleIcon(
                icon: Icons.gavel_rounded,
                color: accent,
                size: 46,
                iconSize: 24,
              );
              final texts = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Условия использования ${AppLegalConfig.appName}',
                    style: TextStyle(
                      color: onSurface,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Правила корпоративного использования и модерации контента (EULA).',
                    style: TextStyle(
                      color: muted,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                ],
              );
              if (stackIntro) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const SizedBox(height: 12),
                    texts,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  icon,
                  const SizedBox(width: 14),
                  Expanded(child: texts),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        const _LegalSectionCard(
          title: '1. Назначение и корпоративный доступ',
          body:
              'Приложение предназначено для служебной работы сотрудников управляющих и теплоснабжающих компаний. '
              'Учётные записи создаются и управляются администратором вашей организации.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          title: '2. Нулевая терпимость к неприемлемому контенту',
          body:
              'В корпоративных чатах инцидентов и при загрузке файлов действует политика нулевой терпимости к оскорбительному, '
              'непристойному, дискриминационному, спам- и противоправному контенту.\n\nЗапрещены угрозы, травля, нецензурная брань '
              'и распространение персональных данных третьих лиц без законных оснований.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          title: '3. Жалобы, скрытие пользователей и модерация',
          body:
              'Любой пользователь может пожаловаться на сообщение в чате администратору организации (долгое нажатие → «Пожаловаться администратору») '
              'и локально скрыть сообщения выбранного собеседника («Скрыть сообщения пользователя»). '
              'Администратор организации вправе немедленно удалять нарушающие сообщения и блокировать аккаунты нарушителей.',
        ),
        const SizedBox(height: 12),
        const _LegalSectionCard(
          title: '4. Обязательства пользователя',
          body:
              'Пользователь обязуется хранить пароль в тайне, использовать приложение в рамках служебных полномочий '
              'и соблюдать требования законодательства и настоящих Условий использования.',
        ),
        const SizedBox(height: 18),
        FilledButton.tonalIcon(
          key: const ValueKey('open_terms_web_btn'),
          onPressed: () =>
              _openExternalUrl(context, AppLegalConfig.termsOfUseUrl),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text(
            'Открыть полную версию на сайте',
            textAlign: TextAlign.start,
            textWidthBasis: TextWidthBasis.longestLine,
          ),
        ),
      ],
    );
  }

  Widget _buildPrivacyContent(
    BuildContext context,
    Color accent,
    Color onSurface,
    Color muted,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosGlassCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IosSquircleIcon(
                icon: Icons.shield_outlined,
                color: accent,
                size: 46,
                iconSize: 24,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Конфиденциальность в ${AppLegalConfig.appName}',
                      style: TextStyle(
                        color: onSurface,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Мы не отслеживаем пользователей и не передаём данные рекламным сетям.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _LegalSectionCard(
          title: '1. Какие данные обрабатываются',
          body:
              'Для работы сотрудников управляющих и теплоснабжающих компаний приложение обрабатывает:\n'
              '• учётные данные профиля (ФИО, логин, email, телефон, должность);\n'
              '• идентификатор устройства (Device ID) для синхронизации и защиты сессий;\n'
              '• геолокацию для работы с картой при использовании приложения. Если сотрудник отдельно дал согласие, '
              'администратор зарегистрировал его и задал график, а телефон разрешает доступ, в рабочее время '
              'приложение может передать одну точку в ответ на запрос, в том числе в фоне. '
              'Точку видит только запросивший её уполномоченный сотрудник до двух минут и не дольше смены.\n'
              '• фотографии и документы, прикрепляемые пользователем к заявкам, объектам и чату инцидентов.',
        ),
        const SizedBox(height: 12),
        _LegalSectionCard(
          title: '2. Как используются и защищаются данные',
          body:
              'Данные используются исключительно для функционирования корпоративной системы управления ЖКХ на сервере вашей организации. '
              'Передача данных осуществляется по защищённому протоколу HTTPS/TLS. '
              'Токены доступа и пользовательские API-ключи хранятся в защищённом хранилище устройства (iOS Keychain).',
        ),
        const SizedBox(height: 12),
        _LegalSectionCard(
          title: '3. Передача в сторонние ИИ-сервисы и DaData',
          body:
              'Отправка спорных адресов во внешнюю нейросеть (LLM) или сервис DaData в модуле «Сравнение адресов» является необязательной '
              'и выполняется только после вашего явного согласия. Передаётся только текст спорного адреса — без паролей и платёжных реквизитов. '
              'Согласие можно отозвать в любой момент в настройках модуля.\n\n'
              'При подготовке ответа на инцидент сервер может передать внешнему сервису текст обращения '
              'и указания сотрудника. Маскировка зависит от настроек организации и режима ответа. '
              'Перед отправкой проверьте, нет ли в тексте личных данных.\n\n'
              'Для ИИ-отчётов по инцидентам, финансам, обращениям, домам и оборудованию Pulse AI передаёт внешнему сервису период, '
              'сводные показатели и пояснения к ним только после нажатия кнопки формирования отчёта. '
              'Сводные показатели не содержат ФИО, адресов, номеров лицевых счетов или текстов обращений. '
              'Приложение подставляет адреса и названия объектов на устройстве, включая текст для копирования, PDF, DOCX и Markdown.\n\n'
              'В Pulse AI вопрос поступает на сервер Pulse. В режиме «Поиск по базе» сотрудники могут найти '
              'доступные им записи организации, включая сведения о жильцах и сотрудниках. Кнопка «Найти в базе» '
              'запускает поиск и расчёты на сервере организации. Там же формируются документы по рассчитанным показателям. '
              'По умолчанию разбор сложных вопросов с помощью ИИ выключен. Администратор может включить '
              'автоматическую обработку. В прежнем режиме поиска доступен также ручной вызов модели. '
              'Локальная модель Ollama или внешний сервис Gemini получает '
              'вопрос после маскировки и описание полей только по кнопке «Уточнить с Ollama» или «Уточнить с Gemini».\n\n'
              'Если включён «Режим ИИ Google · автоматически» и Pulse не понимает вопрос, сервер без дополнительного '
              'подтверждения отправляет его после маскировки в Google Поиск в режиме ИИ через Chromium. '
              'Цифры удаляются перед отправкой. Сервер повторно разбирает короткую формулировку от Google локально. '
              'Записи и результаты расчётов для разбора вопросов не передаются. Уберите личные данные из вопроса перед отправкой.\n\n'
              'В «Настройках поиска» организация может отдельно разрешить передачу исходного вопроса в Google Поиск '
              'в режиме ИИ. По умолчанию эта настройка выключена. Если она включена и у сотрудника есть право '
              'передачи исходного текста, при неудачном разборе Google автоматически получит весь вопрос без '
              'маскировки, включая введённые цифры, ФИО, адреса и номера счетов. Предупреждение видно перед вводом. '
              'Уберите из текста конфиденциальные сведения. Сами записи и результаты расчётов остаются в Pulse.\n\n'
              'История и избранные запросы доступны на сервере организации. При повторном запуске Pulse проверяет '
              'текущие права сотрудника. Не указывайте личные данные в названиях общих запросов.\n\n'
              'При поиске отдельных записей в прежнем режиме администратор может дополнительно запросить комментарий '
              'по кнопке «Спросить Pulse AI» или «Отправить в Pulse AI». Только в этом случае внешний сервис '
              'получит описание задачи и обезличенную сводку по найденным записям. Сами записи и текст поиска '
              'останутся в Pulse. Для типовых задач Pulse может использовать ранее составленный промпт. '
              'В других режимах Pulse AI может передавать внешнему сервису вопрос после маскировки. '
              'Проверьте, что в нём нет личных данных. '
              'При диктовке речь распознаёт служба устройства или браузера, которая может передавать звук через интернет.\n\n'
              'В «Автоподборе» по кнопке «Понять поручение с Pulse AI» Pulse передаёт текст после маскировки '
              'внешнему сервису, чтобы определить, хотите ли вы заполнить координаты домов. '
              'Если поручение распознано, Pulse откроет настройки. Для записи в карточки нужно отдельно запустить поиск.\n\n'
              'В разделе «Координаты домов» после запуска поиска Pulse AI по очереди передаёт адреса домов '
              'внешнему сервису с просьбой найти дом на карте 2ГИС, затем проверяет точку '
              'повторным запросом. Если написание адреса различается, Pulse AI может передать '
              'варианты адреса тому же сервису для сверки. Широта и долгота сохраняются в карточках '
              'автоматически. По умолчанию обновляются только отсутствующие и недопустимые координаты, '
              'включая пару нулей и стандартную точку импорта ГИС. '
              'Закрытие экрана не останавливает поиск. Остановить его можно в этом же разделе.\n\n'
              'В диалогах WhatsApp можно включить «Pulse AI по переписке». Для подготовки черновика ответа '
              'помощник дважды обращается к внешнему сервису. '
              'Сервер маскирует личные данные в обоих запросах. Проверьте черновик перед отправкой собеседнику.\n\n'
              'В WhatsApp автоответы Pulse AI включены по умолчанию в личных чатах и группах с мониторингом, '
              'если работает бот и доступен внешний сервис. После восстановления связи автоответы возобновятся. '
              'Если вы отключили Pulse AI вручную, этот выбор сохраняется и при повторном включении мониторинга.\n\n'
              'Настройка «Pulse AI в личных чатах» действует для всей организации. '
              'Для ответа на свободный вопрос сервер может передать внешнему сервису последние реплики диалога, '
              'тему обращения и справочные сведения организации. Если Pulse AI недоступен, отвечает встроенный бот.\n\n'
              'Pulse AI в группах настраивается отдельно для каждой группы. Можно включить только мониторинг. '
              'На @упоминания и прямые вопросы бот отвечает сразу. Для остальных вопросов Pulse AI готовит '
              'общий ответ раз в час. Сервер передаёт внешнему сервису сообщения с условными номерами авторов. '
              'В группе бот подставляет настоящие @упоминания. Другие участники могут увидеть номера телефонов. '
              'При отключённом Pulse AI на прямые вопросы может отвечать встроенный бот.\n\n'
              'Автоответы отправляются без согласования с оператором. Сервер маскирует данные перед передачей '
              'внешнему сервису, но личные сведения могут остаться в тексте. Используйте функцию только при наличии '
              'разрешения на передачу данных и автоматическую публикацию. Отключить её можно на вкладке '
              '«Диалоги» в разделе «WhatsApp-рассылка».',
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF64B5FF)
                : const Color(0xFF0057B8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            alignment: Alignment.centerLeft,
          ),
          onPressed: () => _openExternalUrl(context, AppLegalConfig.searchPrivacyUrl),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text(
            'Политика конфиденциальности внешнего сервиса поиска',
            textAlign: TextAlign.start,
            textWidthBasis: TextWidthBasis.longestLine,
          ),
        ),
        const SizedBox(height: 12),
        _LegalSectionCard(
          title: '4. Удаление аккаунта и управление данными',
          body:
              'Вы можете самостоятельно удалить (деактивировать) свою учётную запись в разделе «Профиль → Удаление аккаунта» или «Настройки → О приложении и правовая информация». '
              'По вопросам обработки данных также можно обратиться к администратору вашей УК или в службу поддержки.',
        ),
        const SizedBox(height: 18),
        FilledButton.tonalIcon(
          key: const ValueKey('open_privacy_web_btn'),
          onPressed: () =>
              _openExternalUrl(context, AppLegalConfig.privacyPolicyUrl),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text(
            'Открыть полную версию на сайте',
            textAlign: TextAlign.start,
            textWidthBasis: TextWidthBasis.longestLine,
          ),
        ),
      ],
    );
  }

  Widget _buildSupportContent(
    BuildContext context,
    Color accent,
    Color onSurface,
    Color muted,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosGlassCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IosSquircleIcon(
                icon: Icons.support_agent_rounded,
                color: accent,
                size: 46,
                iconSize: 24,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Служба поддержки ${AppLegalConfig.appName}',
                      style: TextStyle(
                        color: onSurface,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Помощь по подключению сервера УК, авторизации и работе приложения.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'КОНТАКТЫ',
            style: TextStyle(
              color: muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
        ),
        Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              onSurface: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            ),
          ),
          child: IosGroupedSection(
            dividerIndent: 52,
            children: [
              IosNavTile(
                icon: Icons.mail_outline_rounded,
                iconColor: accent,
                title: 'Написать на почту',
                subtitle: AppLegalConfig.supportEmail,
                onTap: () => _openExternalUrl(
                  context,
                  'mailto:${AppLegalConfig.supportEmail}?subject=${Uri.encodeComponent('Поддержка Pulse (${AppLegalConfig.appVersion})')}',
                ),
              ),
              IosNavTile(
                icon: Icons.copy_rounded,
                iconColor: Colors.teal,
                title: 'Скопировать email поддержки',
                subtitle: AppLegalConfig.supportEmail,
                showChevron: false,
                onTap: () {
                  Clipboard.setData(
                    const ClipboardData(text: AppLegalConfig.supportEmail),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Email поддержки скопирован')),
                  );
                },
              ),
              IosNavTile(
                icon: Icons.language_rounded,
                iconColor: Colors.indigo,
                title: 'Портал поддержки',
                subtitle: Uri.parse(AppLegalConfig.supportUrl).host,
                showChevron: false,
                trailing: IconButton(
                  key: const ValueKey('support_url_show_full_btn'),
                  tooltip: 'Показать полный адрес портала',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  color: muted,
                  icon: const Icon(Icons.link_rounded, size: 19),
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (dlg) => AlertDialog(
                        title: const Text('Адрес портала поддержки'),
                        content: SelectableText(AppLegalConfig.supportUrl),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dlg),
                            child: const Text('Закрыть'),
                          ),
                          FilledButton.icon(
                            onPressed: () async {
                              await Clipboard.setData(
                                const ClipboardData(text: AppLegalConfig.supportUrl),
                              );
                              if (dlg.mounted) Navigator.pop(dlg);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Адрес портала скопирован'),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Копировать'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                onTap: () => _openExternalUrl(context, AppLegalConfig.supportUrl),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _LegalSectionCard(
          title: 'Выдача и восстановление доступа',
          body:
              '${AppLegalConfig.b2bAccessNote}. Если вы забыли логин, пароль или адрес сервера организации — '
              'обратитесь к администратору вашей управляющей компании или напишите в службу поддержки.',
        ),
        const SizedBox(height: 12),
        _LegalSectionCard(
          title: 'О приложении',
          body:
              '${AppLegalConfig.appName} — ${AppLegalConfig.appSubtitle}\n'
              '${kIsWeb ? "Версия сайта" : "Версия"} ${AppLegalConfig.appVersion}',
        ),
        if (kIsWeb) ...[
          const SizedBox(height: 12),
          SupportInstallerDownloads(
            onDownload: (uri) => _openExternalUrl(context, uri.toString()),
          ),
        ],
        if (NativeUpdatePanel.supported)
          const NativeUpdatePanel(onlyWhenAvailable: true),
      ],
    );
  }
}

class SupportInstallerDownloads extends ConsumerWidget {
  const SupportInstallerDownloads({super.key, required this.onDownload});

  final ValueChanged<Uri> onDownload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(installerDownloadsProvider);
    final windows = downloads.windowsChoices(ref.watch(windowsStoreIdProvider));

    IosNavTile tile(
      InstallerDownload file,
      String platform,
      String extension,
      IconData icon,
      Color color,
    ) {
      final uri = file.uri;
      return IosNavTile(
        icon: icon,
        iconColor: uri == null ? Colors.grey : color,
        title: 'Скачать для $platform',
        subtitle: file.withExtension(extension),
        showChevron: uri != null,
        onTap: uri == null
            ? null
            : () {
                if (extension == 'apk') {
                  downloadAndroidApk(context, file, onDownload);
                } else {
                  onDownload(uri);
                }
              },
      );
    }

    return IosGroupedSection(
      header: 'Скачать приложение',
      footer: windows.hint,
      dividerIndent: 52,
      children: [
        tile(
          windows.primary,
          'Windows',
          'exe',
          Icons.desktop_windows_rounded,
          Colors.blue,
        ),
        tile(
          downloads.android, 'Android', 'apk', Icons.android_rounded, Colors.green,
        ),
        if (windows.msix case final package?)
          tile(
            package,
            'Windows (MSIX)',
            'msix',
            Icons.inventory_2_outlined,
            Colors.indigo,
          ),
        if (windows.store case final store?)
          IosNavTile(
            icon: Icons.storefront_outlined,
            iconColor: Colors.blue,
            title: store.label,
            onTap: () => onDownload(store.uri!),
          ),
        if (downloads.hasError)
          TextButton.icon(
            onPressed: () => ref.invalidate(installerDownloadsProvider),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Проверить версии ещё раз'),
          ),
      ],
    );
  }
}

class _LegalSectionCard extends StatelessWidget {
  final String title;
  final String body;

  const _LegalSectionCard({
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = AppTheme.accent(context);
    final bodyStyle = TextStyle(
      color: dark ? const Color(0xFFDCE0E6) : const Color(0xFF2C2C32),
      fontSize: 13.5,
      height: 1.44,
    );
    final blocks = body.split('\n\n');

    Widget buildBlock(String block) {
      final lines = block.split('\n');
      final hasBullets = lines.any((l) => l.startsWith('• '));
      if (!hasBullets) {
        return Text(block, style: bodyStyle);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < lines.length; i++) ...[
            if (lines[i].startsWith('• ')) ...[
              if (i > 0) const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 16,
                    child: Text(
                      '•',
                      style: bodyStyle.copyWith(
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      lines[i].substring(2),
                      style: bodyStyle,
                    ),
                  ),
                ],
              ),
            ] else ...[
              if (i > 0) const SizedBox(height: 6),
              Text(lines[i], style: bodyStyle),
            ],
          ],
        ],
      );
    }

    return IosGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < blocks.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            buildBlock(blocks[i]),
          ],
        ],
      ),
    );
  }
}
