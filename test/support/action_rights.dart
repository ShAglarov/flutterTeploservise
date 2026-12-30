import 'package:teploservice_flutter/services/permission_service.dart';

export 'package:teploservice_flutter/models/permission_key.dart';
export 'package:teploservice_flutter/services/permission_service.dart';

class ActionRights extends PermissionStateNotifier {
  final Set<String> initial;
  final bool admin;

  ActionRights(this.initial, {this.admin = false});

  @override
  PermissionSnapshot build() => _snapshot(initial, admin, true);

  PermissionSnapshot _snapshot(Set<String> keys, bool admin, bool loaded) =>
      PermissionSnapshot(
        permissions: {for (final key in keys) key: true},
        isAdmin: admin,
        isLoaded: loaded,
      );

  void change(Set<String> keys, {bool admin = false, bool loaded = true}) {
    state = _snapshot(keys, admin, loaded);
  }
}
