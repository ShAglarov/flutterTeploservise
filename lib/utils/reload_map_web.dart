import 'package:web/web.dart' as web;

// Restart a stalled browser worker only after an explicit user action.
// Never clear IndexedDB, which also holds the user's unsent changes.
void reloadMapTab() => web.window.location.reload();
