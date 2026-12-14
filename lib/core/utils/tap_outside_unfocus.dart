import 'package:flutter/widgets.dart';

/// App-wide [WidgetsApp.actions]: a touch outside a text field drops its focus.
///
/// Flutter only unfocuses on a tap outside for mouse/desktop. iOS has no
/// keyboard-hide key, so without this the keyboard can't be dismissed and
/// comes back whenever focus is restored. Fields with their own
/// `onTapOutside` still win.
final Map<Type, Action<Intent>> tapOutsideUnfocusActions = {
  ...WidgetsApp.defaultActions,
  EditableTextTapOutsideIntent: CallbackAction<EditableTextTapOutsideIntent>(
    onInvoke: (intent) {
      intent.focusNode.unfocus();
      return null;
    },
  ),
};
