import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/widgets/candy/candy.dart';

/// Size and spacing of [OtpCodeFields] slots.
enum OtpCodeFieldsVariant {
  /// Login: larger boxes, centred, a wider gap after the third.
  login,

  /// Settings / sheets: smaller boxes spread across the row.
  outlined,
}

/// One of the six OTP boxes, a candy field face like every text field. The
/// blinking caret marks the box being typed in; the outline stays the same.
/// The hidden field in OtpCodeFields owns the keyboard.
class OtpCodeSlot extends StatelessWidget {
  const OtpCodeSlot({
    super.key,
    required this.index,
    required this.digit,
    required this.focused,
    required this.variant,
    required this.onTap,
    this.digitStyle,
  });

  final int index;
  final String digit;
  final bool focused;
  final OtpCodeFieldsVariant variant;
  final VoidCallback onTap;
  final TextStyle? digitStyle;

  @override
  Widget build(BuildContext context) {
    final login = variant == OtpCodeFieldsVariant.login;
    final base =
        digitStyle ??
        (login
            ? AppTypography.numberEmphasis(context, fontSize: 20)
            : AppTypography.body(
                context,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ));
    // Dark ink on the cream face in dark mode too.
    final style = base.copyWith(color: CandyStyle.inkOn(CandyStyle.cream));
    final box = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // Narrows on a small phone instead of overflowing the row.
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: login ? 45 : 44),
        child: CandyFieldFace(
          radius: _radius,
          child: SizedBox(
            height: login ? 50 : 44,
            child: Center(
              child: _OtpFieldContents(
                digit: digit,
                focused: focused,
                style: style,
                caretHeight: login ? 22 : 18,
              ),
            ),
          ),
        ),
      ),
    );
    if (!login) {
      return box;
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: index == 2 ? 7 : 4),
      child: box,
    );
  }

  static const double _radius = 10;
}

class _OtpFieldContents extends StatelessWidget {
  const _OtpFieldContents({
    required this.digit,
    required this.focused,
    required this.style,
    required this.caretHeight,
  });

  final String digit;
  final bool focused;
  final TextStyle style;
  final double caretHeight;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(digit, style: style, textAlign: TextAlign.center),
          if (focused)
            _OtpCaret(
              color:
                  Theme.of(context).textSelectionTheme.cursorColor ??
                  AppColors.primary,
              height: caretHeight,
            ),
        ],
      ),
    );
  }
}

class _OtpCaret extends StatefulWidget {
  const _OtpCaret({required this.color, required this.height});

  final Color color;
  final double height;

  @override
  State<_OtpCaret> createState() => _OtpCaretState();
}

class _OtpCaretState extends State<_OtpCaret>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: Container(
        width: 2,
        height: widget.height,
        margin: const EdgeInsets.only(left: 1),
        color: widget.color,
      ),
    );
  }
}
