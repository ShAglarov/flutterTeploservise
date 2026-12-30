import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/tenant_service.dart';
import 'assist_links.dart';

/// Only menu text goes to iOS. Never index a search result, a route with
/// arguments, a tenant or a user. Resolve the identifier again after sign-in.
class AdvanceSpotlight extends ConsumerStatefulWidget {
  const AdvanceSpotlight({super.key});
  @override
  ConsumerState<AdvanceSpotlight> createState() => _SpotlightState();
}

class _SpotlightState extends ConsumerState<AdvanceSpotlight> {
  static const _channel = MethodChannel('pulse/advance_search');
  bool get enabled => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  String? _pending;

  @override
  void initState() {
    super.initState();
    if (!enabled) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') await _take();
    });
    ref.listenManual(tenantSessionProvider, (_, _) => _pending = null);
    ref.listenManual(advanceMenuProvider, (_, value) {
      if (value.isLoading) return;
      final group = advanceSearchGroup(value.asData?.value ?? {});
      unawaited(
        _sync([
          if (group != null)
            for (final entry in group.entries)
              {
                'key': entry.id,
                'title': entry.title,
                'keywords': entry.keywords,
              },
        ]),
      );
      _open();
    }, fireImmediately: true);
    unawaited(_take());
  }

  Future<void> _sync(List<Map<String, Object>> entries) async {
    try {
      await _channel.invokeMethod<void>('replace', entries);
    } on PlatformException {
      // System search may be disabled. The in-app catalogue still works.
    } on MissingPluginException {
      // A client using an older engine does not have this optional channel.
    }
  }

  Future<void> _take() async {
    final session = ref.read(tenantSessionProvider);
    try {
      final key = await _channel.invokeMethod<String>('take');
      if (!mounted ||
          key == null ||
          ref.read(tenantSessionProvider) != session) {
        return;
      }
      _pending = key;
      _open();
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  void _open() {
    final key = _pending;
    if (key == null || ref.read(advanceMenuProvider).isLoading) return;
    _pending = null;
    final session = ref.read(tenantSessionProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(tenantSessionProvider) != session) return;
      final grants =
          ref.read(advanceMenuProvider).asData?.value ?? const <String>{};
      final entry = advanceSearchGroup(
        grants,
      )?.entries.where((e) => e.id == key).firstOrNull;
      if (entry?.routeName != null) {
        Navigator.of(context, rootNavigator: true).pushNamed(entry!.routeName!);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    if (enabled) {
      _channel.setMethodCallHandler(null);
      unawaited(_sync([]));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
