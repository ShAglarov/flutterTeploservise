import 'package:flutter/material.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';

class PayrollSyncFake extends FinanceSync {
  @override
  bool offline = false;
  @override
  bool denied = false;
  @override
  DateTime? snapshotTime;
  @override
  int pending = 0;
  int reconnects = 0;
  int queueOpens = 0;
  final drafts = <String, Map<String, dynamic>>{};

  @override
  Future<Map<String, dynamic>?> readDraft(String key) async => drafts[key];

  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    drafts[key] = {...value};
  }

  @override
  Future<void> deleteDraft(String key) async {
    drafts.remove(key);
  }

  @override
  void openQueue(BuildContext context) => queueOpens++;

  @override
  void reconnect() => reconnects++;

  void update({bool? offline, bool? denied, int? pending}) {
    this.offline = offline ?? this.offline;
    this.denied = denied ?? this.denied;
    this.pending = pending ?? this.pending;
    notifyListeners();
  }
}
