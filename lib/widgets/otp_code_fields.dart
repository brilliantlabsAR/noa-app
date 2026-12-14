import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/widgets/otp_code_slot.dart';

export 'package:noa/widgets/otp_code_slot.dart' show OtpCodeFieldsVariant;

/// Keep only digits, capped at [maxLength].
@visibleForTesting
String otpDigitsOnly(String raw, {required int maxLength}) {
  final digits = StringBuffer();
  for (final rune in raw.runes) {
    final ch = String.fromCharCode(rune);
    if (ch.compareTo('0') >= 0 && ch.compareTo('9') <= 0) {
      digits.write(ch);
      if (digits.length >= maxLength) {
        break;
      }
    }
  }
  return digits.toString();
}

/// Six OTP input boxes driven by one hidden [TextField].
///
/// The boxes keep the original 6-field look. A single controller is required
/// for iOS software-keyboard backspace, digit replace, paste, and SMS autofill.
class OtpCodeFields extends StatefulWidget {
  const OtpCodeFields({
    super.key,
    this.length = 6,
    this.initialValue,
    this.onChanged,
    this.onCompleted,
    this.autofocus = true,
    this.enabled = true,
    this.variant = OtpCodeFieldsVariant.login,
    this.digitStyle,
  });

  final int length;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onCompleted;
  final bool autofocus;
  final bool enabled;
  final OtpCodeFieldsVariant variant;
  final TextStyle? digitStyle;

  @override
  State<OtpCodeFields> createState() => OtpCodeFieldsState();
}

class OtpCodeFieldsState extends State<OtpCodeFields> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late final Listenable _paintListenable;
  String _lastNotified = '';

  @override
  void initState() {
    super.initState();
    final initial = otpDigitsOnly(
      widget.initialValue ?? '',
      maxLength: widget.length,
    );
    _controller = TextEditingController(text: initial);
    _focusNode = FocusNode();
    _paintListenable = Listenable.merge([_controller, _focusNode]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (widget.autofocus && widget.enabled) {
        _focusNode.requestFocus();
      }
      _emit(_controller.text, forceCompleted: initial.length == widget.length);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String get value => _controller.text;

  void _emit(String code, {bool forceCompleted = false}) {
    final changed = code != _lastNotified;
    if (!changed && !forceCompleted) {
      return;
    }
    _lastNotified = code;
    if (changed) {
      widget.onChanged?.call(code);
    }
    if (code.length == widget.length && (changed || forceCompleted)) {
      widget.onCompleted?.call();
    }
  }

  void _onTextChanged(String raw) {
    final digits = otpDigitsOnly(raw, maxLength: widget.length);
    if (digits != _controller.text) {
      _controller.value = TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
    }
    _emit(digits);
  }

  void _onBoxTap(int index) {
    if (!widget.enabled) {
      return;
    }
    _focusNode.requestFocus();
    final text = _controller.text;
    if (index < text.length) {
      _controller.selection = TextSelection(
        baseOffset: index,
        extentOffset: index + 1,
      );
    } else {
      _controller.selection = TextSelection.collapsed(offset: text.length);
    }
  }

  int get _activeIndex {
    final text = _controller.text;
    final sel = _controller.selection;
    if (!_focusNode.hasFocus) {
      return text.length.clamp(0, widget.length - 1);
    }
    if (!sel.isValid) {
      return text.length.clamp(0, widget.length - 1);
    }
    final base = sel.baseOffset.clamp(0, widget.length);
    if (base >= widget.length) {
      return widget.length - 1;
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final isLogin = widget.variant == OtpCodeFieldsVariant.login;
    return AutofillGroup(
      child: AnimatedBuilder(
        animation: _paintListenable,
        builder: (context, _) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (widget.enabled) {
                _onBoxTap(_controller.text.length.clamp(0, widget.length - 1));
              }
            },
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0.01,
                      child: TextField(
                        key: const Key('otp-hidden-input'),
                        controller: _controller,
                        focusNode: _focusNode,
                        enabled: widget.enabled,
                        autofocus: widget.autofocus,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        showCursor: false,
                        enableInteractiveSelection: false,
                        autocorrect: false,
                        enableSuggestions: false,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        style: const TextStyle(
                          color: Colors.transparent,
                          fontSize: 16,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(widget.length),
                        ],
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          counterText: '',
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: _onTextChanged,
                        onSubmitted: (_) {
                          if (_controller.text.length == widget.length) {
                            widget.onCompleted?.call();
                          }
                        },
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: isLogin
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < widget.length; i++)
                      Flexible(
                        child: OtpCodeSlot(
                          key: ValueKey('otp-slot-$i'),
                          index: i,
                          digit: i < _controller.text.length
                              ? _controller.text[i]
                              : '',
                          focused:
                              widget.enabled &&
                              _focusNode.hasFocus &&
                              i == _activeIndex,
                          variant: widget.variant,
                          digitStyle: widget.digitStyle,
                          onTap: () => _onBoxTap(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
