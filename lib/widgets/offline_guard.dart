import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/connectivity_provider.dart';
import '../utils/app_theme.dart';

/// Never unmount a screen on a network transition, including a cold offline start.
class OfflineGuard extends ConsumerStatefulWidget {
  final Widget child;

  /// Название раздела для индикатора связи.
  final String? feature;

  /// Задержка перед показом неблокирующего баннера обрыва связи,
  /// чтобы микрообрывы (1–2 сек) не вызывали мигание интерфейса.
  final Duration offlineBannerDelay;

  const OfflineGuard({
    super.key,
    required this.child,
    this.feature,
    this.offlineBannerDelay = const Duration(seconds: 3),
  });

  @override
  ConsumerState<OfflineGuard> createState() => _OfflineGuardState();
}

class _OfflineGuardState extends ConsumerState<OfflineGuard> {
  bool _showOfflineBanner = false;
  Timer? _bannerDelayTimer;

  @override
  void dispose() {
    _bannerDelayTimer?.cancel();
    super.dispose();
  }

  void _syncOfflineState(bool isOffline) {
    if (!isOffline) {
      _bannerDelayTimer?.cancel();
      _bannerDelayTimer = null;
      if (_showOfflineBanner) {
        _showOfflineBanner = false;
      }
      return;
    }

    if (!_showOfflineBanner && _bannerDelayTimer == null) {
      if (widget.offlineBannerDelay <= Duration.zero) {
        _showOfflineBanner = true;
      } else {
        _bannerDelayTimer = Timer(widget.offlineBannerDelay, () {
          _bannerDelayTimer = null;
          if (!mounted) return;
          if (ref.read(isOfflineProvider)) {
            setState(() => _showOfflineBanner = true);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOffline = ref.watch(isOfflineProvider);
    _syncOfflineState(isOffline);

    final showBanner = _showOfflineBanner && isOffline;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Keep the route under the same wrappers on every connectivity change.
    return Column(
      children: [
        if (showBanner)
          Material(
            key: const ValueKey('offline_guard_banner'),
            color: isDark ? const Color(0xFF3B2412) : const Color(0xFFFFF4E5),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Center(
                  child: Text(
                    'Автономный режим',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppTheme.orange(context) : const Color(0xFF934500),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: showBanner,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
