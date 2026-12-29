import 'package:flutter/material.dart';
import 'package:teploservice_flutter/finance/finance_sync.dart';

/// A status change (notifyListeners) is independent of a server event (changed).
class JournalTestSync extends FinanceSync {
  JournalTestSync({
    this.offline = false,
    this.pending = 0,
    this.denied = false,
    this.snapshotTime,
  });

  @override
  bool offline;
  @override
  bool denied;
  @override
  int pending;
  @override
  DateTime? snapshotTime;
  int reconnects = 0;
  int queueOpens = 0;
  int listeners = 0;
  final drafts = <String, Map<String, dynamic>>{};

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    listeners++;
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    listeners--;
  }

  void update({bool? offline, bool? denied, int? pending}) {
    this.offline = offline ?? this.offline;
    this.denied = denied ?? this.denied;
    this.pending = pending ?? this.pending;
    notifyListeners();
  }

  @override
  void openQueue(BuildContext context) => queueOpens++;
  @override
  void reconnect() => reconnects++;
  @override
  Future<void> deleteDraft(String key) async {
    drafts.remove(key);
  }

  @override
  Future<Map<String, dynamic>?> readDraft(String key) async => drafts[key];
  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    drafts[key] = {...value};
  }
}
