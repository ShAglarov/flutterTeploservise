import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/permission_key.dart';
import '../services/permission_service.dart';
import 'billing_screen.dart';
import 'receipt_generation_screen.dart';

/// Доступ к форме не заменяет проверки прав на операции в ней.
abstract final class BillingAccess {
  static bool appliesTo(Widget page) =>
      page is BillingScreen || page is ReceiptGenerationScreen;

  static bool allowed(PermissionSnapshot rights) =>
      rights.isLoaded && rights.hasPermission(PermissionKey.accountRead);

  static const _denied =
      'Нет доступа к разделу. Проверьте права в выбранной организации.';

  static void open(
    BuildContext context,
    Widget page, {
    RouteSettings? settings,
  }) {
    if (!context.mounted) return;
    // Поиск и палитра могут сохранить действие из предыдущего каталога.
    final scope = ProviderScope.containerOf(context, listen: false);
    if (!allowed(scope.read(permissionStateProvider))) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(_denied)));
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Consumer(
          builder: (_, ref, _) => allowed(ref.watch(permissionStateProvider))
              ? page
              : Scaffold(
                  appBar: AppBar(),
                  body: const Center(child: Text(_denied)),
                ),
        ),
      ),
    );
  }
}
