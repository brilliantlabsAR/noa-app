import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/input_theme.dart';
import 'package:noa/widgets/candy/candy.dart';

/// A clean, modern text input component that consolidates functionality from
/// multiple legacy input widgets (RetroTextField, PixelInput, Pixel3DInput,
/// Smooth3DInput, Pixel3DTextArea, RetroFormInput).
///
/// This component provides a Material-inspired design with subtle animations
/// and comprehensive input handling capabilities.
///
/// Example usage:
/// ```dart
/// BaseInput(
///   labelText: 'Email',
///   hintText: 'Enter your email',
///   keyboardType: TextInputType.emailAddress,
///   prefixIcon: Icon(Icons.email),
///   validator: (value) => value?.isEmpty ?? true ? 'Required' : null,
///   onChanged: (value) => print('Changed: $value'),
/// )
/// ```
class BaseInput extends StatefulWidget {
  /// Placeholder text displayed when the input is empty.
  final String? hintText;

  /// Label text displayed above the input field.
  final String? labelText;

  /// Helper text displayed below the input field.
  final String? helperText;

  /// Error text displayed below the input field (overrides helperText).
  final String? errorText;

  /// Controller for the text input.
  final TextEditingController? controller;

  /// Callback when the input value changes.
  final ValueChanged<String>? onChanged;

  /// Callback when the user submits the input (e.g., presses done/enter).
  final ValueChanged<String>? onSubmitted;

  /// Callback when editing is complete.
  final VoidCallback? onEditingComplete;

  /// Validator function that returns an error message or null if valid.
  final String? Function(String?)? validator;

  /// Widget displayed before the input field.
  final Widget? prefixIcon;

  /// Widget displayed after the input field.
  final Widget? suffixIcon;

  /// Whether to obscure the text (for passwords).
  final bool obscureText;

  /// The type of keyboard to display.
  final TextInputType keyboardType;

  /// Maximum number of lines for the input (use null for unlimited).
  final int? maxLines;

  /// Minimum number of lines for the input.
  final int? minLines;

  /// Maximum length of the input text.
  final int? maxLength;

  /// Whether the input is enabled.
  final bool enabled;

  /// Whether to autofocus the input when it appears.
  final bool autofocus;

  /// Focus node for the input.
  final FocusNode? focusNode;

  /// Width of the input field.
  final double? width;

  /// Height of the input field (default 56.0 for single-line inputs).
  final double? height;

  /// Input formatters to apply to the input.
  final List<TextInputFormatter>? inputFormatters;

  /// Text capitalization behavior.
  final TextCapitalization textCapitalization;

  /// Text input action (e.g., done, next, search).
  final TextInputAction? textInputAction;

  /// Whether to show a password visibility toggle for obscured text.
  final bool showPasswordToggle;

  /// Whether to validate on every change (vs. only on blur/submit).
  final bool autovalidate;

  /// Whether to show character count when maxLength is set.
  final bool showCounter;

  /// Whether this field is required (shows indicator in label).
  final bool required;

  /// Initial value for the input (ignored if controller is provided).
  final String? initialValue;

  /// Border radius for the input field.
  final double borderRadius;

  /// Content padding inside the input field.
  final EdgeInsetsGeometry? contentPadding;

  /// Text style for the input.
  final TextStyle? style;

  /// Text style for the hint.
  final TextStyle? hintStyle;

  /// Maximum number of lines for the hint text.
  final int? hintMaxLines;

  /// Text style for the label.
  final TextStyle? labelStyle;

  /// Background color of the input field.
  final Color? backgroundColor;

  /// Border color of the input field.
  final Color? borderColor;

  /// Border color when the input is focused (defaults to the same dark
  /// outline: the caret shows focus).
  final Color? focusedBorderColor;

  /// Color of the edge under the face when the input has an error.
  final Color? errorBorderColor;

  /// Whether the text should be read-only.
  final bool readOnly;

  /// Border width of the input field.
  final double? borderWidth;

  /// Callback when the input is tapped.
  final VoidCallback? onTap;

  const BaseInput({
    super.key,
    this.hintText,
    this.labelText,
    this.helperText,
    this.errorText,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.validator,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.enabled = true,
    this.autofocus = false,
    this.focusNode,
    this.width,
    this.height,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.showPasswordToggle = false,
    this.autovalidate = false,
    this.showCounter = false,
    this.required = false,
    this.initialValue,
    this.borderRadius = CandyStyle.fieldRadius,
    this.contentPadding,
    this.style,
    this.hintStyle,
    this.hintMaxLines,
    this.labelStyle,
    this.backgroundColor,
    this.borderColor,
    this.focusedBorderColor,
    this.errorBorderColor,
    this.readOnly = false,
    this.onTap,
    this.borderWidth,
  });

  @override
  State<BaseInput> createState() => _BaseInputState();
}

class _BaseInputState extends State<BaseInput>
    with SingleTickerProviderStateMixin {
  late FocusNode _focusNode;
  late TextEditingController _controller;
  late AnimationController _focusAnimationController;
  late Animation<double> _focusAnimation;

  bool _isFocused = false;
  bool _obscureText = true;
  String? _validationError;
  bool _hasInteracted = false;

  // Defaults sourced from [InputTheme].
  static const Color _defaultErrorBorderColor = InputTheme.borderError;

  @override
  void initState() {
    super.initState();

    _focusNode = widget.focusNode ?? FocusNode();
    _controller =
        widget.controller ?? TextEditingController(text: widget.initialValue);

    _obscureText = widget.obscureText;

    // Focus animation setup
    _focusAnimationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _focusAnimation = CurvedAnimation(
      parent: _focusAnimationController,
      curve: Curves.easeOutCubic,
    );

    _focusNode.addListener(_handleFocusChange);

    if (_focusNode.hasFocus) {
      _isFocused = true;
      _focusAnimationController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(BaseInput oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Handle controller changes
    if (widget.controller != oldWidget.controller) {
      if (oldWidget.controller == null) {
        _controller.dispose();
      }
      _controller =
          widget.controller ?? TextEditingController(text: widget.initialValue);
    }

    // Handle focusNode changes
    if (widget.focusNode != oldWidget.focusNode) {
      _focusNode.removeListener(_handleFocusChange);
      if (oldWidget.focusNode == null) {
        _focusNode.dispose();
      }
      _focusNode = widget.focusNode ?? FocusNode();
      _focusNode.addListener(_handleFocusChange);
    }

    // Handle obscureText changes
    if (widget.obscureText != oldWidget.obscureText) {
      _obscureText = widget.obscureText;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    if (widget.controller == null) {
      _controller.dispose();
    }
    _focusAnimationController.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    final hasFocus = _focusNode.hasFocus;
    if (hasFocus != _isFocused) {
      setState(() {
        _isFocused = hasFocus;
      });

      if (hasFocus) {
        _focusAnimationController.forward();
      } else {
        _focusAnimationController.reverse();
        // Validate on blur if autovalidate is enabled and user has interacted
        if (widget.autovalidate && _hasInteracted) {
          _validate();
        }
      }
    }
  }

  void _handleChanged(String value) {
    _hasInteracted = true;
    widget.onChanged?.call(value);

    // Clear validation error on change if autovalidating
    if (widget.autovalidate && _validationError != null) {
      _validate();
    }
  }

  void _validate() {
    if (widget.validator != null) {
      final error = widget.validator!(_controller.text);
      if (error != _validationError) {
        setState(() {
          _validationError = error;
        });
      }
    }
  }

  void _togglePasswordVisibility() {
    setState(() {
      _obscureText = !_obscureText;
    });
  }

  Widget? _buildSuffixIcon(Color hintColor) {
    // Password toggle takes precedence if enabled
    if (widget.showPasswordToggle && widget.obscureText) {
      return IconButton(
        icon: Icon(
          _obscureText
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          color: hintColor,
          size: 20,
        ),
        onPressed: _togglePasswordVisibility,
        splashRadius: 20,
      );
    }
    return widget.suffixIcon;
  }

  // Border/width logic is now inlined into build() using theme-aware colors.

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Theme-aware color derivations — all prefer explicit caller overrides.
    final effectiveHintColor = AppColors.inputHint(context);
    final effectiveLabelColor = AppColors.textPrimary(context);
    // Candy field (the Lab bar): cream unless the caller picks a colour.
    final effectiveBackgroundColor = widget.backgroundColor ?? CandyStyle.cream;
    final faceIsLight = effectiveBackgroundColor.computeLuminance() >= 0.3;
    final effectiveDisabledBackground = colorScheme.onSurface.withValues(
      alpha: 0.04,
    );
    final effectiveBorderColor =
        widget.borderColor ?? AppColors.overlayBubbleBorder;
    // Candy: one dark outline focused or not (the caret shows focus).
    final effectiveFocusedBorderColor =
        widget.focusedBorderColor ?? effectiveBorderColor;
    final effectiveDisabledBorderColor = colorScheme.outline.withValues(
      alpha: 0.2,
    );

    final hasError = widget.errorText != null || _validationError != null;
    final displayedError = widget.errorText ?? _validationError;
    final suffixIcon = _buildSuffixIcon(effectiveHintColor);

    final effectiveContentPadding =
        widget.contentPadding ??
        const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0);

    final inputDecoration = InputDecoration(
      hintText: widget.hintText != null
          ? AppTypography.structuralLabel(widget.hintText!)
          : null,
      hintStyle:
          widget.hintStyle ??
          (faceIsLight
              ? InputTheme.hint(context)
                    .copyWith(color: AppColors.textSecondaryLight)
              : InputTheme.hint(context)),
      hintMaxLines: widget.hintMaxLines,
      prefixIcon: widget.prefixIcon,
      prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      contentPadding: effectiveContentPadding,
      counterText: '', // Hide default counter, we manage our own
    );

    final textField = TextField(
      controller: _controller,
      focusNode: _focusNode,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      autofocus: widget.autofocus,
      obscureText: _obscureText,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      maxLines: widget.obscureText ? 1 : widget.maxLines,
      minLines: widget.minLines,
      maxLength: widget.maxLength,
      inputFormatters: widget.inputFormatters,
      onChanged: _handleChanged,
      onSubmitted: widget.onSubmitted,
      onEditingComplete: widget.onEditingComplete,
      onTap: widget.onTap,
      cursorColor: effectiveFocusedBorderColor,
      // A light face keeps dark ink in dark mode too.
      style:
          widget.style ??
          (faceIsLight
              ? InputTheme.text(
                  context,
                  enabled: widget.enabled,
                ).copyWith(color: AppColors.textOnLightIsland)
              : InputTheme.text(context, enabled: widget.enabled)),
      decoration: inputDecoration,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Label
        if (widget.labelText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.labelText!,
                  style:
                      widget.labelStyle ??
                      InputTheme.label(context).copyWith(
                        color: hasError
                            ? (widget.errorBorderColor ??
                                  _defaultErrorBorderColor)
                            : effectiveLabelColor,
                      ),
                ),
                if (widget.required)
                  Text(
                    ' *',
                    style: InputTheme.label(context).copyWith(
                      color:
                          widget.errorBorderColor ?? _defaultErrorBorderColor,
                    ),
                  ),
              ],
            ),
          ),

        // Input field container with height constraint for single-line inputs
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: widget.maxLines == 1 ? (widget.height ?? 56.0) : 0,
          ),
          child: AnimatedBuilder(
            animation: _focusAnimation,
            builder: (context, child) {
              final containerColor = widget.enabled
                  ? effectiveBackgroundColor
                  : effectiveDisabledBackground;
              final errorColor =
                  widget.errorBorderColor ?? _defaultErrorBorderColor;
              // An error keeps the outline; the edge under the face turns
              // red, above the red message.
              final borderColor = !widget.enabled
                  ? effectiveDisabledBorderColor
                  : _isFocused
                  ? effectiveFocusedBorderColor
                  : effectiveBorderColor;
              final radius = BorderRadius.circular(widget.borderRadius);
              final outline = Border.all(
                color: borderColor,
                width: widget.borderWidth ?? CandyStyle.outline,
              );
              // Candy: the face sits on a darker edge of its own colour.
              return Container(
                width: widget.width,
                decoration: BoxDecoration(
                  color: hasError
                      ? errorColor
                      : CandyStyle.edgeOf(containerColor),
                  borderRadius: radius,
                  border: outline,
                ),
                padding: const EdgeInsets.only(bottom: CandyStyle.edge),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: containerColor,
                    borderRadius: radius,
                    border: outline,
                  ),
                  child: child,
                ),
              );
            },
            child: textField,
          ),
        ),

        // Helper text, error text, or counter
        if (displayedError != null ||
            widget.helperText != null ||
            (widget.showCounter && widget.maxLength != null))
          Padding(
            padding: const EdgeInsets.only(top: 6.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Error or helper text
                if (displayedError != null)
                  Expanded(
                    child: Text(
                      displayedError,
                      style: InputTheme.error(context),
                    ),
                  )
                else if (widget.helperText != null)
                  Expanded(
                    child: Text(
                      widget.helperText!,
                      style: InputTheme.helper(context),
                    ),
                  )
                else
                  const Spacer(),

                // Character counter
                if (widget.showCounter && widget.maxLength != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8.0),
                    child: Text(
                      '${_controller.text.length}/${widget.maxLength}',
                      style: InputTheme.helper(context).copyWith(
                        color: _controller.text.length >= widget.maxLength!
                            ? (widget.errorBorderColor ??
                                  _defaultErrorBorderColor)
                            : AppColors.textSecondary(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A multi-line text area component built on top of [BaseInput].
///
/// This component provides appropriate defaults for multi-line text input,
/// making it semantically suitable for longer content such as descriptions,
/// comments, notes, or any text that may span multiple lines.
///
/// Example usage:
/// ```dart
/// BaseTextArea(
///   labelText: 'Description',
///   hintText: 'Enter a detailed description...',
///   onChanged: (value) => print('Changed: $value'),
/// )
/// ```
///
/// For expandable text areas that fill available space:
/// ```dart
/// Expanded(
///   child: BaseTextArea(
///     expands: true,
///     labelText: 'Notes',
///   ),
/// )
/// ```
class BaseTextArea extends StatelessWidget {
  /// Placeholder text displayed when the input is empty.
  final String? hintText;

  /// Label text displayed above the input field.
  final String? labelText;

  /// Helper text displayed below the input field.
  final String? helperText;

  /// Error text displayed below the input field (overrides helperText).
  final String? errorText;

  /// Controller for the text input.
  final TextEditingController? controller;

  /// Callback when the input value changes.
  final ValueChanged<String>? onChanged;

  /// Callback when the user submits the input.
  final ValueChanged<String>? onSubmitted;

  /// Callback when editing is complete.
  final VoidCallback? onEditingComplete;

  /// Validator function that returns an error message or null if valid.
  final String? Function(String?)? validator;

  /// Widget displayed before the input field.
  final Widget? prefixIcon;

  /// Widget displayed after the input field.
  final Widget? suffixIcon;

  /// The type of keyboard to display.
  final TextInputType keyboardType;

  /// Minimum number of lines for the text area.
  /// Defaults to 3 for a comfortable multi-line input.
  final int minLines;

  /// Maximum number of lines for the text area.
  /// Defaults to 5. Set to null for unlimited lines.
  /// Ignored when [expands] is true.
  final int? maxLines;

  /// Whether the text area should expand to fill its parent.
  /// When true, [minLines] and [maxLines] are ignored and the text area
  /// will expand to fill available vertical space.
  /// The parent widget should provide height constraints (e.g., Expanded).
  final bool expands;

  /// Maximum length of the input text.
  final int? maxLength;

  /// Whether the input is enabled.
  final bool enabled;

  /// Whether to autofocus the input when it appears.
  final bool autofocus;

  /// Focus node for the input.
  final FocusNode? focusNode;

  /// Width of the input field.
  final double? width;

  /// Input formatters to apply to the input.
  final List<TextInputFormatter>? inputFormatters;

  /// Text capitalization behavior.
  final TextCapitalization textCapitalization;

  /// Text input action (e.g., done, next, newline).
  final TextInputAction? textInputAction;

  /// Whether to validate on every change (vs. only on blur/submit).
  final bool autovalidate;

  /// Whether to show character count when maxLength is set.
  final bool showCounter;

  /// Whether this field is required (shows indicator in label).
  final bool required;

  /// Initial value for the input (ignored if controller is provided).
  final String? initialValue;

  /// Border radius for the input field.
  final double borderRadius;

  /// Content padding inside the input field.
  final EdgeInsetsGeometry? contentPadding;

  /// Text style for the input.
  final TextStyle? style;

  /// Text style for the hint.
  final TextStyle? hintStyle;

  /// Text style for the label.
  final TextStyle? labelStyle;

  /// Background color of the input field.
  final Color? backgroundColor;

  /// Border color of the input field.
  final Color? borderColor;

  /// Border color when the input is focused (defaults to the same dark
  /// outline: the caret shows focus).
  final Color? focusedBorderColor;

  /// Color of the edge under the face when the input has an error.
  final Color? errorBorderColor;

  /// Whether the text should be read-only.
  final bool readOnly;

  /// Callback when the input is tapped.
  final VoidCallback? onTap;

  const BaseTextArea({
    super.key,
    this.hintText,
    this.labelText,
    this.helperText,
    this.errorText,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.validator,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType = TextInputType.multiline,
    this.minLines = 3,
    this.maxLines = 5,
    this.expands = false,
    this.maxLength,
    this.enabled = true,
    this.autofocus = false,
    this.focusNode,
    this.width,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.sentences,
    this.textInputAction,
    this.autovalidate = false,
    this.showCounter = false,
    this.required = false,
    this.initialValue,
    this.borderRadius = CandyStyle.fieldRadius,
    this.contentPadding,
    this.style,
    this.hintStyle,
    this.labelStyle,
    this.backgroundColor,
    this.borderColor,
    this.focusedBorderColor,
    this.errorBorderColor,
    this.readOnly = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // When expands is true, we set both minLines and maxLines to null
    // to allow the text field to expand. The parent widget should
    // provide height constraints.
    final effectiveMinLines = expands ? null : minLines;
    final effectiveMaxLines = expands ? null : maxLines;

    return BaseInput(
      hintText: hintText,
      labelText: labelText,
      helperText: helperText,
      errorText: errorText,
      controller: controller,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onEditingComplete: onEditingComplete,
      validator: validator,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      obscureText: false, // Text areas should never obscure text
      keyboardType: keyboardType,
      minLines: effectiveMinLines,
      maxLines: effectiveMaxLines,
      maxLength: maxLength,
      enabled: enabled,
      autofocus: autofocus,
      focusNode: focusNode,
      width: width,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction ?? TextInputAction.newline,
      showPasswordToggle: false, // Not applicable for text areas
      autovalidate: autovalidate,
      showCounter: showCounter,
      required: required,
      initialValue: initialValue,
      borderRadius: borderRadius,
      contentPadding:
          contentPadding ??
          const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      style: style,
      hintStyle: hintStyle,
      labelStyle: labelStyle,
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      focusedBorderColor: focusedBorderColor,
      errorBorderColor: errorBorderColor,
      readOnly: readOnly,
      onTap: onTap,
    );
  }
}
