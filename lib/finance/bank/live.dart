part of 'screens.dart';

/// The queue, a pushed card and a full-screen editor each own a single bar.
/// An inline card and the day tab share the queue's bar.
class _BankPage extends StatelessWidget {
  const _BankPage({
    required this.api,
    required this.child,
    this.keys = const [],
  });
  final Iterable<String> keys;
  final FinanceApi api;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: box.maxHeight * .28),
          child: SingleChildScrollView(
            primary: false,
            child: FinanceSyncBar(api: api, keys: keys),
          ),
        ),
        Expanded(child: child),
      ],
    ),
  );
}

Widget _syncState(FinanceApi api, Widget Function() build) {
  final sync = financeSyncFor(api);
  if (sync == null) return build();
  return ListenableBuilder(listenable: sync, builder: (_, _) => build());
}

bool _unavailable(FinanceApi api) =>
    financeIsOffline(api) || financeSyncFor(api)?.denied == true;

/// A live signal must not supersede a later search, page or account selection.
Future<void> _afterRequest(
  Future<dynamic> current,
  bool Function() stillCurrent,
  Future<dynamic> Function() refresh,
) async {
  try {
    await current;
  } catch (_) {
    // The failed request is visible in _Result. Retry on the next change.
  }
  if (!stillCurrent()) return;
  final next = refresh();
  try {
    await next;
  } catch (_) {
    // _Result owns request errors, including those received after reconnect.
  }
}

class _BankDraft {
  const _BankDraft({
    required this.key,
    required this.capture,
    required this.restore,
  });
  final String key;
  final _Json Function() capture;
  final void Function(_Json data) restore;
}
