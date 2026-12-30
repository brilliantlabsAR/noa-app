import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/providers/translation_languages_provider.dart';

/// Whether this phone has a Live Translator step's languages, under
/// "Translate on". Android starts the download as soon as both languages are
/// set; iPhone offers Download, which opens Apple's own download sheet.
class LiveTranslatorPhoneStatus extends ConsumerStatefulWidget {
  const LiveTranslatorPhoneStatus({
    super.key,
    required this.source,
    required this.target,
  });

  final String source;
  final String target;

  @override
  ConsumerState<LiveTranslatorPhoneStatus> createState() =>
      _LiveTranslatorPhoneStatusState();
}

class _LiveTranslatorPhoneStatusState
    extends ConsumerState<LiveTranslatorPhoneStatus> {
  bool _asking = false;

  String get _pair => PhoneLanguagesNotifier.key(widget.source, widget.target);

  PhoneLanguagesNotifier get _languages =>
      ref.read(phoneLanguagesProvider.notifier);

  @override
  void initState() {
    super.initState();
    _ensure();
  }

  @override
  void didUpdateWidget(LiveTranslatorPhoneStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.target != widget.target) {
      _ensure();
    }
  }

  void _ensure() {
    // After this frame: the provider must not change while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_languages.ensure(widget.source, widget.target));
      }
    });
  }

  Future<void> _download() async {
    setState(() => _asking = true);
    await _languages.askToDownload(widget.source, widget.target);
    if (mounted) {
      setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(phoneLanguagesProvider.select((m) => m[_pair]));
    if (value == null) {
      return const SizedBox.shrink();
    }
    final muted = AppTypography.body(
      context,
      fontSize: 12,
    ).copyWith(color: AppColors.textSecondary(context));
    final (text, action) = switch (value) {
      PhoneLanguagesState.checking => (
        GuidedUiStrings.phoneLanguagesChecking,
        null,
      ),
      PhoneLanguagesState.ready => (GuidedUiStrings.phoneLanguagesReady, null),
      PhoneLanguagesState.downloading => (
        GuidedUiStrings.phoneLanguagesDownloading,
        null,
      ),
      PhoneLanguagesState.notDownloaded => (
        GuidedUiStrings.phoneLanguagesNotDownloaded,
        GuidedUiStrings.phoneLanguagesDownload,
      ),
      PhoneLanguagesState.noSpace => (
        GuidedUiStrings.phoneLanguagesNoSpace,
        GuidedUiStrings.phoneLanguagesRetry,
      ),
      PhoneLanguagesState.failed => (
        GuidedUiStrings.phoneLanguagesFailed,
        GuidedUiStrings.phoneLanguagesRetry,
      ),
      PhoneLanguagesState.unsupported => (
        GuidedUiStrings.phoneLanguagesUnsupported,
        null,
      ),
      PhoneLanguagesState.needsNewerOs => (
        GuidedUiStrings.phoneLanguagesNeedsNewerOs,
        null,
      ),
    };
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            style: value == PhoneLanguagesState.ready
                ? muted
                : muted.copyWith(color: AppColors.accent),
          ),
        ),
        if (action != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _asking
                  ? null
                  : () => value == PhoneLanguagesState.notDownloaded && ios
                        ? _download()
                        : _languages.ensure(widget.source, widget.target),
              child: Text(action),
            ),
          ),
      ],
    );
  }
}
