// Machine-readable input for the backend's scripts/check_permission_contract.py.
// Run directly with Dart. No Flutter engine, network, or project credentials.
import 'dart:convert';
import 'dart:io';

import 'package:teploservice_flutter/models/permission_key.dart';

void main() {
  stdout.writeln(
    jsonEncode({
      'keys': PermissionKey.allKeys,
      'legacy': PermissionKey.legacyOnly.toList(),
      'finance': PermissionKey.financeKeys.toList(),
      'advance': PermissionKey.advanceKeys.toList(),
      'assignments': PermissionKey.financialAssignments.toList(),
    }),
  );
}
