import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/windows_notification_service.dart';

/// Поверх навигатора, включая чаты и открытые диалоги. Вне карточки
/// указатель и клавиатура остаются у текущего экрана.
class WindowsNotificationBanner extends ConsumerWidget {
  const WindowsNotificationBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(windowsNotificationServiceProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ValueListenableBuilder<WindowsBanner?>(
      valueListenable: service.banner,
      builder: (context, banner, _) {
        if (banner == null) return const SizedBox.shrink();
        return SafeArea(
          minimum: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.topRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Semantics(
                liveRegion: true,
                child: Material(
                  color: colors.surfaceContainerHigh,
                  elevation: 8,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: banner.open == null
                              ? null
                              : () {
                                  if (service.banner.value != banner) return;
                                  service.dismissBanner();
                                  banner.open!();
                                },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.notifications_rounded,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        banner.title,
                                        style: theme.textTheme.titleSmall,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        banner.body,
                                        style: theme.textTheme.bodyMedium,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Закрыть уведомление',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: service.dismissBanner,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
