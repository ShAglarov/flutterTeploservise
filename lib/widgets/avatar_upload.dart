import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:universal_io/universal_io.dart' show File;

import '../database/offline_identity.dart';
import '../models/api_models.dart';
import '../providers/connectivity_provider.dart';
import '../services/avatar_cache_service.dart';
import '../services/tenant_service.dart';
import '../services/user_service.dart';
import '../utils/app_logger.dart';
import '../utils/error_message_mapper.dart';

// Оба экрана могут менять одно фото. Новый сеанс не наследует их запросы.
final _pendingAvatarsProvider = Provider<Set<int>>((ref) {
  ref.watch(tenantSessionProvider);
  ref.watch(offlineIdentityProvider);
  return <int>{};
});

/// Результат можно применить на экране только в исходном сеансе.
Future<bool> pickAndUploadAvatar(
  WidgetRef ref,
  APIUserResponse user, {
  bool Function()? stillAllowed,
}) async {
  final context = ref.context;
  bool online() {
    if (!ref.read(isOfflineProvider)) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(ErrorMessageMapper.noInternet)),
    );
    return false;
  }

  if (stillAllowed?.call() == false || !online()) return false;
  final pending = ref.read(_pendingAvatarsProvider);
  final service = ref.read(userServiceProvider);
  if (!pending.add(user.id)) return false;
  bool current() =>
      context.mounted &&
      stillAllowed?.call() != false &&
      identical(pending, ref.read(_pendingAvatarsProvider)) &&
      identical(service, ref.read(userServiceProvider));

  try {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null || !current()) return false;
    final APIUserResponse updated;
    if (kIsWeb) {
      final bytes = await picked.readAsBytes();
      if (!current() || !online()) return false;
      updated = await service.uploadAvatarBytes(
        user.id,
        bytes,
        picked.name.isNotEmpty ? picked.name : 'avatar.jpg',
      );
    } else {
      if (!online()) return false;
      updated = await service.uploadAvatar(user.id, File(picked.path));
    }
    if (!current()) return false;
    final cache = ref.read(avatarCacheServiceProvider);
    for (final url in {user.avatarUrl, updated.avatarUrl}) {
      if (url == null || url.isEmpty) continue;
      if (!current()) return false;
      try {
        await cache.invalidateAvatar(url);
      } catch (_) {
        // Сервер уже принял файл. Ошибка кэша не требует повторной отправки.
        logDebug('Не удалось очистить кэш аватара');
      }
    }
    return current();
  } catch (_) {
    if (!current()) return false;
    rethrow;
  } finally {
    pending.remove(user.id);
  }
}
