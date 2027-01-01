import 'package:flutter/material.dart';

import '../services/tenant_service.dart';

/// A live record can disappear while a form or a dialog is above it.
/// Never use pop here, including when the removal follows an awaited request.
mixin RecordRoute<T extends StatefulWidget> on State<T> {
  final _session = TenantService.sessionGeneration;
  ModalRoute<dynamic>? _owner;
  String? _removed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _owner = ModalRoute.of(context);
  }

  bool get recordRemoved => _removed != null;

  /// Also checked by child forms before committing on return from a dialog.
  bool get canUseRecord =>
      mounted &&
      !recordRemoved &&
      _session == TenantService.sessionGeneration &&
      (_owner?.isActive ?? true);

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? closeRecord(
    String message, {
    SnackBar? notice,
  }) {
    if (!canUseRecord) return null;
    final route = _owner;
    final navigator = route?.navigator;
    if (route != ModalRoute.of(context) ||
        (route != null && navigator != Navigator.maybeOf(context))) {
      return null;
    }
    setState(() => _removed = message);
    if (route == null || navigator == null || route.isFirst) return null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    navigator.removeRoute(route);
    return messenger?.showSnackBar(notice ?? SnackBar(content: Text(message)));
  }

  /// A navigator cannot lose its only page, even under a child editor.
  Widget? get removedPage {
    final message = _removed;
    if (message == null) return null;
    return Scaffold(
      appBar: AppBar(title: const Text('Запись недоступна')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
