import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../providers/connectivity_provider.dart';
import '../../services/permission_service.dart';
import '../../services/sber_connection_service.dart';
import '../../services/tenant_service.dart';

final sberCertificatePickerProvider =
    Provider<Future<PlatformFile?> Function()>(
      (ref) => () async {
        final result = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['p12'],
          withReadStream: true,
        );
        return result?.files.singleOrNull;
      },
    );

final _sberNoticeProvider = FutureProvider.autoDispose<String?>((ref) async {
  try {
    final status = await ref.watch(sberConnectionProvider).status();
    return _notice(status);
  } on SberConnectionError {
    // This optional banner must not block other settings or retry a failed GET.
    return null;
  }
});

String? _notice(SberConnectionStatus data) {
  if (!data.attention) return null;
  return data.notice.isNotEmpty
      ? data.notice
      : 'Проверьте доступ к выписке в настройках подключения.';
}

class SberSettingsNotice extends ConsumerWidget {
  const SberSettingsNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Stop listening behind other pages. Returning from a replacement then
    // fetches the latest warning, scoped to the current session.
    if (ModalRoute.isCurrentOf(context) == false ||
        !canManageSber(
          ref.watch(permissionStateProvider),
          hasUk: ref.watch(currentOrganizationFunctionProvider).hasUk,
        ) ||
        ref.watch(currentOrganizationProvider) == null ||
        ref.watch(isOfflineProvider)) {
      return const SizedBox.shrink();
    }
    final notice = ref.watch(_sberNoticeProvider).asData?.value;
    if (notice == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final tint = theme.colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        borderRadius: BorderRadius.circular(16),
        color: tint.withValues(alpha: 0.1),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: Icon(Icons.notification_important_outlined, color: tint),
          title: Text('СберБизнес', style: theme.textTheme.titleMedium),
          subtitle: Text(notice),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const SberConnectionScreen(),
            ),
          ),
        ),
      ),
    );
  }
}

class SberConnectionScreen extends ConsumerStatefulWidget {
  const SberConnectionScreen({super.key});

  @override
  ConsumerState<SberConnectionScreen> createState() =>
      _SberConnectionScreenState();
}

class _SberConnectionScreenState extends ConsumerState<SberConnectionScreen> {
  late final _api = ref.read(sberConnectionProvider);

  @override
  Widget build(BuildContext context) {
    final access = canManageSber(
      ref.watch(permissionStateProvider),
      hasUk: ref.watch(currentOrganizationFunctionProvider).hasUk,
    );
    // Discard the whole form, including controllers and the private file,
    // when the original session, server, organization or grants change.
    final active = identical(_api, ref.watch(sberConnectionProvider)) && access;
    final offline = ref.watch(isOfflineProvider);
    return Scaffold(
      appBar: AppBar(title: const FittedBox(child: Text('СберБизнес API'))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: !active || offline
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      !active
                          ? 'Сеанс или доступ изменился. Откройте настройки заново.'
                          : 'Для подключения выписки нужен интернет.',
                    ),
                  )
                : _Connection(_api),
          ),
        ),
      ),
    );
  }
}

class _Connection extends StatefulWidget {
  const _Connection(this.api);
  final SberConnectionService api;
  @override
  State<_Connection> createState() => _ConnectionState();
}

enum _Edit { credentials, certificate }

class _ConnectionState extends State<_Connection> {
  final _scroll = ScrollController();
  SberConnectionStatus? _status;
  String? _error;
  Timer? _timer;
  bool _busy = false;
  _Edit? _replace;
  int _polls = 0;
  int _pendingPolls = 0;

  @override
  void initState() {
    super.initState();
    _run(widget.api.status);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<SberConnectionStatus> Function() action, {
    bool poll = false,
  }) async {
    if (_busy || !mounted) return;
    _timer?.cancel();
    if (!poll) {
      _polls = 0;
      _pendingPolls = 0;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    setState(() {
      _busy = true;
      _error = null;
      _replace = null;
    });
    try {
      final result = await action();
      if (!mounted) return;
      _status = result;
      final checking = result.state == 'checking' && ++_polls <= 40;
      final pending =
          result.state == 'connected' &&
          result.secretMode == 'pending' &&
          ++_pendingPolls <= 3;
      if (checking || pending) {
        _timer = Timer(Duration(seconds: checking ? 3 : 5), () {
          if (_replace == null) _run(widget.api.status, poll: true);
        });
      }
    } catch (e) {
      _status = null;
      _error = e is SberConnectionError
          ? e.message
          : 'Нет ответа от сервера. Проверьте статус подключения.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect(SberConnectionStatus current) async {
    _timer?.cancel();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Отключить выписку?'),
        content: const Text(
          'Pulse перестанет проверять переводы. Новые поступления по уже выданным QR нужно будет сверять вручную. Действующие ключи можно отозвать в СберБизнесе.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Отключить'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true && identical(_status, current)) {
      await _run(() => widget.api.disconnect(current));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _status;
    final checking = data?.state == 'checking';
    final editing =
        data != null &&
        !checking &&
        data.canConnect &&
        (!data.connected || _replace != null);
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy && !checking) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          if (data != null) ...[
            _StatusCard(data),
            if (data.connected && !checking && !editing) _AccessDetails(data),
            if (editing && !_busy)
              _CredentialsForm(
                replace: data.connected,
                certificateOnly: _replace == _Edit.certificate,
                supportsMaintenance: data.autoSecret != null,
                hasAutoSecret: data.autoSecret == true,
                submit: (certificate, password, keys) => _run(
                  () => keys == null
                      ? widget.api.replaceCertificate(
                          current: data,
                          certificate: certificate,
                          password: password,
                        )
                      : widget.api.connect(
                          current: data,
                          clientId: keys.id,
                          clientSecret: keys.secret,
                          refreshToken: keys.token,
                          certificate: certificate,
                          password: password,
                          autoSecret: keys.autoSecret,
                        ),
                ),
              ),
            if (!editing && !_busy && data.canReplaceCertificate)
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _replace = _Edit.certificate),
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text(
                  'Обновить сертификат',
                  textAlign: TextAlign.center,
                ),
              ),
            if (!checking && data.canConnect && data.connected && !_busy)
              OutlinedButton(
                onPressed: () => setState(
                  () => _replace = editing ? null : _Edit.credentials,
                ),
                child: Text(editing ? 'Отменить замену' : 'Заменить ключи'),
              ),
            if (checking && _polls > 40)
              const Text(
                'Проверка продолжается. Обновите статус через минуту.',
              ),
          ],
          if (!_busy && (!editing || data.state == 'error'))
            TextButton(
              onPressed: () => _run(widget.api.status),
              child: const Text('Обновить статус'),
            ),
          if (!_busy && !editing && !checking && data?.canDisconnect == true)
            TextButton(
              onPressed: () => _disconnect(data!),
              child: Text(
                'Отключить выписку',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard(this.data);
  final SberConnectionStatus data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (label, icon, tint) = switch (data.state) {
      'connected' => (
        'Выписка подключена',
        Icons.check_circle_outline,
        Colors.teal,
      ),
      'checking' => ('Проверяем доступ', Icons.sync, colors.primary),
      'disconnected' => (
        'Подключение выписки',
        Icons.account_balance_outlined,
        colors.primary,
      ),
      'external' => (
        'Настроено на сервере',
        Icons.dns_outlined,
        colors.primary,
      ),
      'error' => ('Нужна проверка', Icons.info_outline, colors.error),
      _ => ('Сервис недоступен', Icons.info_outline, colors.onSurfaceVariant),
    };
    final warning = _notice(data);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: tint.withValues(alpha: 0.09),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              children: [
                Icon(icon, color: tint),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            if (data.organizationName.isNotEmpty)
              Text(data.organizationName, style: theme.textTheme.bodyLarge),
            if (data.accountLast4.isNotEmpty)
              Text('Расчётный счёт •••• ${data.accountLast4}'),
            if (data.message.isNotEmpty) Text(data.message),
            if (warning != null && warning != data.message)
              Text(warning, style: TextStyle(color: colors.error)),
            if (data.state == 'checking' && data.message.isEmpty)
              const Text(
                'Ждём ответ от СберБизнеса. Статус обновится автоматически.',
              ),
            if (data.lastSync case final sync?)
              Text('Последняя сверка · ${_localTime(sync)}'),
            if (data.state == 'connected' && data.connected && !data.attention)
              const Text(
                'Откройте последний платёжный документ онлайн и нажмите «Чек». Передайте новую квитанцию жителю. В старых квитанциях код счёта не появится.',
              ),
          ],
        ),
      ),
    );
  }
}

String _localTime(DateTime instant) =>
    DateFormat('dd.MM.yyyy,\u00a0HH:mm').format(instant.toLocal());

class _AccessDetails extends StatelessWidget {
  const _AccessDetails(this.data);
  final SberConnectionStatus data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final now = DateTime.now();
    final expires = data.certExpires;
    final managed = data.autoSecret != null;
    final (label, hint) = switch (data.secretMode) {
      'permanent' => (
        'Бессрочный Client Secret',
        'Сбер подтвердил, что продлевать его не потребуется.',
      ),
      'pending' => (
        'Настраиваем обновление Client Secret',
        'Pulse проверяет, доступен ли бессрочный ключ. Можно закрыть экран.',
      ),
      'rotating' => (
        'Client Secret обновляется автоматически',
        data.nextRotation == null
            ? null
            : 'Следующая замена · ${_localTime(data.nextRotation!)}',
      ),
      'attention' => (
        'Проверьте Client Secret',
        'Если банк отозвал доступ, получите новые ключи в СберБизнесе и нажмите «Заменить ключи».',
      ),
      _ => (
        'Ручное обновление Client Secret',
        managed
            ? 'Чтобы включить автообновление, нажмите «Заменить ключи» и разрешите смену Client Secret.'
            : 'Пока сервер Pulse не поддерживает автообновление, следите за сроком ключа в СберБизнесе.',
      ),
    };

    Widget detail(
      IconData icon,
      String title,
      String? hint, {
      bool urgent = false,
    }) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 21, color: urgent ? colors.error : colors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: urgent ? colors.error : colors.onSurface,
                ),
              ),
              if (hint != null)
                Text(
                  hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            if (managed)
              detail(
                Icons.sync_rounded,
                'Автообновление токена доступа',
                data.lastCheck == null
                    ? 'Pulse проверяет доступ каждый день.'
                    : 'Последняя проверка · ${_localTime(data.lastCheck!)}',
              ),
            detail(
              Icons.key_outlined,
              label,
              hint,
              urgent: data.secretMode == 'attention',
            ),
            if (expires != null)
              detail(
                Icons.verified_user_outlined,
                expires.isAfter(now)
                    ? 'Сертификат до ${_localTime(expires)}'
                    : 'Сертификат истёк ${_localTime(expires)}',
                !managed
                    ? 'Для перевыпуска используйте «Заменить ключи».'
                    : !data.canReplaceCertificate
                    ? 'Обновить сертификат может администратор, подключивший выписку.'
                    : expires.isBefore(now.add(const Duration(days: 30)))
                    ? 'Скачайте новый .p12 в СберБизнесе и нажмите «Обновить сертификат».'
                    : 'Pulse напомнит о перевыпуске за 30, 14 и 3 дня.',
                urgent: expires.isBefore(now.add(const Duration(days: 30))),
              ),
          ],
        ),
      ),
    );
  }
}

typedef _Keys = ({String id, String secret, String token, bool autoSecret});
typedef _Submit =
    Future<void> Function(Uint8List certificate, String password, _Keys? keys);

class _CredentialsForm extends ConsumerStatefulWidget {
  const _CredentialsForm({
    required this.submit,
    required this.replace,
    required this.certificateOnly,
    required this.supportsMaintenance,
    required this.hasAutoSecret,
  });
  final _Submit submit;
  final bool replace, certificateOnly, supportsMaintenance, hasAutoSecret;
  @override
  ConsumerState<_CredentialsForm> createState() => _CredentialsFormState();
}

class _CredentialsFormState extends ConsumerState<_CredentialsForm> {
  final _form = GlobalKey<FormState>();
  final _clientId = TextEditingController();
  final _secret = TextEditingController();
  final _token = TextEditingController();
  final _password = TextEditingController();
  Uint8List? _certificate;
  String? _fileError;
  bool _picking = false;
  bool _approved = false;
  bool _autoSecret = false;

  void _forgetCertificate() {
    final bytes = _certificate;
    bytes?.fillRange(0, bytes.length, 0);
    _certificate = null;
  }

  @override
  void dispose() {
    _forgetCertificate();
    for (final field in [_clientId, _secret, _token, _password]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _select() async {
    if (_picking) return;
    setState(() {
      _picking = true;
      _fileError = null;
    });
    try {
      final file = await ref.read(sberCertificatePickerProvider)();
      if (file == null || !mounted) return;
      _forgetCertificate();
      _password.clear();
      if (file.extension?.toLowerCase() != 'p12' ||
          file.size > sberCertificateLimit) {
        throw const FormatException();
      }
      final input =
          file.readStream ??
          (file.bytes == null
              ? file.xFile.openRead()
              : Stream<List<int>>.value(file.bytes!));
      final buffer = BytesBuilder();
      var overflow = false;
      await input
          .takeWhile((chunk) {
            overflow = buffer.length + chunk.length > sberCertificateLimit;
            return mounted && !overflow;
          })
          .forEach(buffer.add);
      if (!mounted) return;
      if (overflow || buffer.isEmpty) throw const FormatException();
      _certificate = buffer.takeBytes();
    } catch (_) {
      _fileError = 'Выберите файл .p12 из СберБизнеса размером до 128 КБ.';
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    if (!_approved || _picking) return;
    final bytes = _certificate;
    if (bytes == null) {
      setState(() => _fileError = 'Добавьте сертификат из СберБизнеса.');
    }
    if (!_form.currentState!.validate() || bytes == null) return;
    FocusScope.of(context).unfocus();
    _certificate = null;
    try {
      await widget.submit(
        bytes,
        _password.text,
        widget.certificateOnly
            ? null
            : (
                id: _clientId.text.trim(),
                secret: _secret.text.trim(),
                token: _token.text.trim(),
                autoSecret: _autoSecret,
              ),
      );
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Widget _field(String label, TextEditingController controller, int limit) =>
      TextFormField(
        key: ValueKey(label),
        controller: controller,
        onChanged: controller != _clientId
            ? null
            : (_) {
                if (_autoSecret) setState(() => _autoSecret = false);
              },
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        autofillHints: null,
        enableIMEPersonalizedLearning: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        keyboardType: TextInputType.visiblePassword,
        textInputAction: controller == _password
            ? TextInputAction.done
            : TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          errorMaxLines: 3,
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) return 'Заполните поле';
          if (value.length > limit) {
            return 'Слишком много символов. Проверьте значение.';
          }
          return null;
        },
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (widget.certificateOnly) ...[
            Text('Новый сертификат', style: text.titleMedium),
            const Text(
              'В СберБизнесе откройте «Сертификаты шифрования» и скачайте новый .p12 для того же Client ID. Ключи и режим обновления сохранятся.',
            ),
          ] else ...[
            const Text(
              'Pulse проверяет поступления каждые 5 минут. Если код счёта и сумма совпали, оплата попадёт на лицевой счёт. Одного сканирования QR недостаточно.',
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: const Text('Где взять данные в СберБизнесе?'),
              children: [
                const Text(
                  '1. Откройте «Все продукты и услуги» → «Сбербанк API» → Sber API → «Компаниям». Активируйте сервис для вашей организации.',
                ),
                const SizedBox(height: 8),
                const Text(
                  '2. Проверьте доступ к выписке (GET_STATEMENT_ACCOUNT). В «Параметрах промышленного сервиса» найдите Client ID и Client Secret.',
                ),
                const SizedBox(height: 8),
                const Text(
                  '3. В «Ключах доступа» создайте отдельную пару для Pulse. Скопируйте только refresh_token.',
                ),
                const SizedBox(height: 8),
                const Text(
                  '4. В «Сертификатах шифрования» скачайте файл .p12 для этого же сервиса. Введите пароль, который задали при выпуске.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Сохраните права администратора, создания лицевых счетов и сверки переводов по QR у сотрудника, который подключил выписку.',
                ),
                if (ref.watch(currentOrganizationFunctionProvider).hasUk) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Также нужно право «Кассовые смены». Для финансового журнала отдельно подтвердите поступления в разделе «Банк и сверка».',
                  ),
                ],
                const SizedBox(height: 12),
              ],
            ),
            Text('Ключи сервиса', style: text.titleMedium),
            const Text(
              'Используйте только данные Sber API. Логин, пароль интернет-банка и коды из СМС здесь не нужны.',
            ),
            _field('Client ID', _clientId, 256),
            _field('Client Secret', _secret, 4096),
            _field('Refresh Token', _token, 8192),
            if (widget.supportsMaintenance)
              _RenewalConsent(
                enabled: _autoSecret,
                wasEnabled: widget.hasAutoSecret,
                onChanged: (value) => setState(() => _autoSecret = value),
              )
            else
              const Text(
                'Сервер Pulse пока не поддерживает автообновление Client Secret. Продлевайте ключ в СберБизнесе вручную.',
              ),
            Text('Сертификат TLS', style: text.titleMedium),
          ],
          OutlinedButton.icon(
            onPressed: _picking ? null : _select,
            icon: Icon(
              _certificate == null
                  ? Icons.attach_file
                  : Icons.check_circle_outline,
            ),
            label: Text(
              _certificate == null ? 'Выбрать файл .p12' : 'Заменить файл .p12',
              textAlign: TextAlign.center,
            ),
          ),
          if (_fileError != null)
            Text(_fileError!, style: TextStyle(color: theme.colorScheme.error)),
          _field('Пароль файла .p12', _password, 256),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _approved,
            onChanged: (value) => setState(() => _approved = value == true),
            title: Text(
              widget.certificateOnly
                  ? 'Разрешаю Pulse сохранить новый сертификат для чтения выписки.'
                  : 'Разрешаю серверу Pulse хранить ключи, читать выписку по этому счёту и автоматически учитывать подтверждённые оплаты по QR.',
              style: text.bodyMedium,
            ),
          ),
          FilledButton(
            onPressed: _approved && !_picking ? _submit : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(
              widget.certificateOnly
                  ? 'Проверить и обновить сертификат'
                  : widget.replace
                  ? 'Проверить и заменить'
                  : 'Подключить',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _RenewalConsent extends StatelessWidget {
  const _RenewalConsent({
    required this.enabled,
    required this.wasEnabled,
    required this.onChanged,
  });
  final bool enabled, wasEnabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      color: colors.primary.withValues(alpha: 0.08),
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text('Обновление доступа', style: theme.textTheme.titleMedium),
            const Text(
              'Pulse сам обновляет Refresh Token. С вашего разрешения он запросит бессрочный Client Secret. Если Сбер ограничит срок, Pulse заранее заменит ключ.',
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: colors.primary, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Используйте отдельный Client ID для Pulse. При смене общего секрета другие программы могут потерять доступ к банку.',
                  ),
                ),
              ],
            ),
            CheckboxListTile(
              key: const ValueKey('sber_auto_secret'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: enabled,
              onChanged: (value) => onChanged(value == true),
              title: Text(
                'Этот Client ID выделен для Pulse. Разрешаю Pulse автоматически менять Client Secret в СберБизнесе.',
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (!enabled)
              Text(
                wasEnabled
                    ? 'При замене ключей без этого разрешения автообновление отключится.'
                    : 'Без разрешения вы продлеваете Client Secret вручную.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: wasEnabled ? colors.error : colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
