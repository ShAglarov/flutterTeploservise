import 'package:flutter/widgets.dart';

/// One registry per verified destination. No field value leaves the editor.
class AdvanceTaskSettings extends RouteSettings {
  AdvanceTaskSettings({required super.name, required super.arguments});

  final _checks = <bool Function()>{};

  bool get hasUnfinishedForm => _checks.any((pending) => pending());

  Widget trackForms(Widget child) => _FormScope(this, child);
}

class _FormScope extends InheritedWidget {
  const _FormScope(this.settings, Widget child) : super(child: child);

  final AdvanceTaskSettings settings;

  @override
  bool updateShouldNotify(_FormScope oldWidget) =>
      settings != oldWidget.settings;
}

/// A dedicated editor is unfinished until dismissed. Editors with a known
/// initial value can allow replacement while their fields are untouched.
mixin AdvanceEditor<T extends StatefulWidget> on State<T> {
  AdvanceTaskSettings? _owner;
  ModalRoute<dynamic>? _route;

  bool get hasPendingInput => true;

  bool _pending() => mounted && _route?.isActive == true && hasPendingInput;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    final owner = context
        .dependOnInheritedWidgetOfExactType<_FormScope>()
        ?.settings;
    if (_owner == owner) return;
    _owner?._checks.remove(_pending);
    _owner = owner;
    owner?._checks.add(_pending);
  }

  @override
  void dispose() {
    _owner?._checks.remove(_pending);
    super.dispose();
  }
}
