import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:teploservice_flutter/finance/finance_vault.dart';
import 'package:teploservice_flutter/finance/finance_vault_memory.dart' as web;
import 'package:teploservice_flutter/services/secure_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late FinanceVault vault;
  const scope = 'private-uk-7-manager';
  const draft = 'draft/../employee-912/зарплата';
  const snapshot = 'get/accounts?person=private-employee';
  const payload = {
    'person': 'private-full-name',
    'amount': 10000015,
    'terms': [true, null, 'Номер договора'],
  };

  List<File> files() =>
      folder.listSync(recursive: true).whereType<File>().toList();

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('finance-vault-test-');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getApplicationSupportDirectory');
      return folder.path;
    });
    FlutterSecureStorage.setMockInitialValues({});
    vault = FinanceVault(scope: scope);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await folder.delete(recursive: true);
    });
    expect((await getApplicationSupportDirectory()).path, folder.path);
  });

  test(
    'records survive reopening without disclosing keys, names or amounts',
    () async {
      expect(await vault.read(draft), isNull);
      expect(await vault.keys(''), isEmpty);
      expect(await appSecureStorage.readAll(), isEmpty);
      await vault.write(draft, payload);
      await vault.write(snapshot, payload);
      final reopened = FinanceVault(scope: scope);
      expect(await reopened.read(draft), payload);
      expect(await reopened.read(snapshot), payload);
      expect(await reopened.keys('draft/'), [draft]);
      expect(await reopened.keys('get/'), [snapshot]);
      expect(await reopened.keys(''), [draft, snapshot]);
      expect(files(), hasLength(2));
      final secure = await appSecureStorage.readAll();
      expect(secure, hasLength(1));
      expect(secure.toString(), isNot(contains('private')));
      for (final file in files()) {
        final raw = utf8.decode(await file.readAsBytes(), allowMalformed: true);
        expect(file.path, isNot(contains('private')));
        expect(path.basename(file.path), matches(r'^[sd][a-f0-9]{64}$'));
        for (final fragment in [
          'private',
          'employee',
          '10000015',
          'Номер',
          secure.values.single,
        ]) {
          expect(raw, isNot(contains(fragment)));
        }
      }
    },
  );

  test(
    'another session cannot read or substitute ciphertext, clear rotates secret',
    () async {
      final other = FinanceVault(scope: 'other-grants');
      await vault.write(snapshot, payload);
      final original = files().single;
      final oldKey = (await appSecureStorage.readAll()).values.single;
      expect(await other.read(snapshot), isNull);
      await other.write(snapshot, {'amount': 17});
      final foreign = files().singleWhere((file) => file.path != original.path);
      await foreign.copy(original.path);
      expect(await vault.read(snapshot), isNull);
      await vault.clear();
      expect(await other.read(snapshot), {'amount': 17});
      expect(await vault.keys(''), isEmpty);
      await vault.write(snapshot, payload);
      expect(
        (await appSecureStorage.readAll()).values,
        isNot(contains(oldKey)),
      );
      await vault.remove(snapshot);
      expect(await vault.read(snapshot), isNull);
    },
  );

  test(
    'tampering or swapping data cannot produce a different offline operation',
    () async {
      await vault.write(snapshot, payload);
      final first = files().single;
      final bytes = await first.readAsBytes();
      await vault.write(snapshot, payload);
      expect(await first.readAsBytes(), isNot(equals(bytes)));
      await vault.write('get/another', {'amount': 42});
      await files().singleWhere((f) => f.path != first.path).copy(first.path);
      expect(await vault.read(snapshot), isNull);
      await vault.write(draft, payload);
      final damaged = files().singleWhere(
        (f) => path.basename(f.path).startsWith('d'),
      );
      final encrypted = await damaged.readAsBytes();
      encrypted[encrypted.length ~/ 2] ^= 1;
      await damaged.writeAsBytes(encrypted);
      await expectLater(vault.read(draft), throwsStateError);
      await expectLater(vault.keys('draft/'), throwsStateError);
      expect(await vault.keys('get/'), ['get/another']);
      expect(await damaged.exists(), isTrue);
      await vault.remove(draft);
      expect(await vault.keys('draft/'), isEmpty);
    },
  );

  test(
    'missing secret never replaces a draft, queue recovers after failure',
    () async {
      await vault.write(draft, payload);
      final encrypted = await files().single.readAsBytes();
      final secure = await appSecureStorage.readAll();
      FlutterSecureStorage.setMockInitialValues({});
      await expectLater(vault.write(draft, {'new': true}), throwsStateError);
      expect(await files().single.readAsBytes(), encrypted);
      FlutterSecureStorage.setMockInitialValues(secure);
      expect(await vault.read(draft), payload);
      await expectLater(
        vault.write(draft, {'bad': Object()}),
        throwsStateError,
      );
      expect(await vault.read(draft), payload);
      expect(files(), hasLength(1));
    },
  );

  test(
    'concurrent screens serialize replacement, removal and clearing',
    () async {
      final second = FinanceVault(scope: scope);
      await Future.wait([
        vault.write(draft, {'step': 1}),
        second.write(draft, {'step': 2}),
        vault.clear(),
        second.write(draft, {'step': 3}),
        vault.write(snapshot, payload),
        second.remove(snapshot),
      ]);
      expect(await vault.read(draft), {'step': 3});
      expect(await vault.read(snapshot), isNull);
      expect(files(), hasLength(1));
    },
  );

  test('snapshot eviction keeps unsent drafts intact', () async {
    await vault.write(draft, payload);
    for (int i = 0; i < 65; i++) {
      await vault.write('get/$i', {'index': i});
    }
    expect(files(), hasLength(65));
    expect(await vault.read('get/64'), {'index': 64});
    expect(await vault.read(draft), payload);
    expect(await vault.keys('draft/'), [draft]);
  });

  test(
    'web fallback never writes files or secrets and deep copies its data',
    () async {
      final memory = web.VaultStore(scope);
      await memory.write(draft, payload);
      final copy = await memory.read(draft);
      copy?['amount'] = 1;
      expect(await memory.read(draft), payload);
      expect(await web.VaultStore('other').read(draft), isNull);
      for (int i = 0; i < 66; i++) {
        await memory.write('get/$i', {'index': i});
      }
      expect(await memory.keys('get/'), hasLength(64));
      expect(await memory.keys('draft'), [draft]);
      expect(files(), isEmpty);
      expect(await appSecureStorage.readAll(), isEmpty);
      await memory.clear();
      expect(await memory.read(draft), isNull);
    },
  );
}
