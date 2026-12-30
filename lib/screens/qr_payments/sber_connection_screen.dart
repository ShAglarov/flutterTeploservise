import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

class _ConnectionState extends State<_Connection> {
  final _scroll = ScrollController();
  SberConnectionStatus? _status;
  String? _error;
  Timer? _timer;
  bool _busy = false;
  bool _replace = false;
  int _polls = 0;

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
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
    setState(() {
      _busy = true;
      _error = null;
      _replace = false;
    });
    try {
      final result = await action();
      if (!mounted) return;
      _status = result;
      if (result.state == 'checking' && ++_polls <= 40) {
        _timer = Timer(
          const Duration(seconds: 3),
          () => _run(widget.api.status, poll: true),
        );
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
        (!data.connected || _replace);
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
            if (editing && !_busy)
              _CredentialsForm(
                replace: data.connected,
                submit: (id, secret, token, certificate, password) => _run(
                  () => widget.api.connect(
                    current: data,
                    clientId: id,
                    clientSecret: secret,
                    refreshToken: token,
                    certificate: certificate,
                    password: password,
                  ),
                ),
              ),
            if (!checking && data.canConnect && data.connected && !_busy)
              OutlinedButton(
                onPressed: () => setState(() => _replace = !_replace),
                child: Text(_replace ? 'Отменить замену' : 'Заменить ключи'),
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
    final date = MaterialLocalizations.of(context);
    final sync = data.lastSync?.toLocal();
    final expiry = data.certExpires?.toLocal();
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
            if (sync != null)
              Text(
                'Последняя сверка · ${date.formatShortDate(sync)}, ${date.formatTimeOfDay(TimeOfDay.fromDateTime(sync), alwaysUse24HourFormat: true)}',
              ),
            if (expiry != null)
              Text(
                'Сертификат действует до ${date.formatShortDate(expiry)}',
                style:
                    expiry.isBefore(
                      DateTime.now().add(const Duration(days: 30)),
                    )
                    ? TextStyle(color: colors.error)
                    : null,
              ),
            if (data.state == 'connected' && data.connected)
              const Text(
                'Откройте последний платёжный документ онлайн и нажмите «Чек». Передайте новую квитанцию жителю. В старых квитанциях код счёта не появится.',
              ),
            if (data.state == 'connected' && data.canConnect)
              const Text(
                'У Client Secret ограничен срок действия. До его окончания обновите данные в СберБизнесе и нажмите здесь «Заменить ключи».',
              ),
          ],
        ),
      ),
    );
  }
}

typedef _Submit =
    Future<void> Function(
      String id,
      String secret,
      String token,
      Uint8List certificate,
      String password,
    );

class _CredentialsForm extends ConsumerStatefulWidget {
  const _CredentialsForm({required this.submit, required this.replace});
  final _Submit submit;
  final bool replace;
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
        _clientId.text.trim(),
        _secret.text.trim(),
        _token.text.trim(),
        bytes,
        _password.text,
      );
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Widget _field(String label, TextEditingController controller, int limit) =>
      TextFormField(
        key: ValueKey(label),
        controller: controller,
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
          Text('Сертификат TLS', style: text.titleMedium),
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
              'Разрешаю серверу Pulse хранить ключи, читать выписку по этому счёту и автоматически учитывать подтверждённые оплаты по QR.',
              style: text.bodyMedium,
            ),
          ),
          FilledButton(
            onPressed: _approved && !_picking ? _submit : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(
              widget.replace ? 'Проверить и заменить' : 'Подключить',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
