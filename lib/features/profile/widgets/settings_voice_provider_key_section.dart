import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/api/repositories/livekit_repository.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/widgets/candy/candy.dart';

/// Optional OpenAI or Gemini BYOK key for realtime voice (encrypted local storage).
class SettingsVoiceProviderKeySection extends ConsumerStatefulWidget {
  const SettingsVoiceProviderKeySection({super.key});

  @override
  ConsumerState<SettingsVoiceProviderKeySection> createState() =>
      _SettingsVoiceProviderKeySectionState();
}

class _SettingsVoiceProviderKeySectionState
    extends ConsumerState<SettingsVoiceProviderKeySection> {
  late final TextEditingController _controller;
  bool _obscure = true;
  bool _loaded = false;
  bool _isBusy = false;
  bool _busyIsClear = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadSavedKey() async {
    final saved = await ref.read(realtimeApiKeyStoreProvider).read() ?? '';
    if (!mounted) {
      return;
    }
    _controller.text = saved;
    setState(() => _loaded = true);
  }

  Future<void> _applyKeyChange({required bool cleared}) async {
    if (_isBusy) {
      return;
    }

    final trimmed = _controller.text.trim();
    if (!cleared) {
      final kind = classifyRealtimeVoiceProviderKey(trimmed);
      if (kind == RealtimeVoiceProviderKeyKind.invalid) {
        setState(() {
          _saveError =
              'Enter a valid OpenAI (sk-…) or Gemini (AIza… or AQ.…) API key';
        });
        return;
      }
    }

    setState(() {
      _isBusy = true;
      _busyIsClear = cleared;
      _saveError = null;
    });

    // Read before any await: if Settings closes while the key is checked,
    // this screen's ref is gone, but these keep working (the LiveKit
    // controller lives for the whole app) and the switch still happens.
    final repository = ref.read(livekitRepositoryProvider);
    final liveKit = ref.read(liveKitControllerProvider.notifier);
    try {
      if (cleared) {
        _controller.clear();
        await liveKit.applyByokKeyChange(null);
      } else {
        await repository.validateRealtimeVoiceKey(trimmed);
        await liveKit.applyByokKeyChange(trimmed);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saveError = byokTokenErrorMessage(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _busyIsClear = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_loadSavedKey());
      });
    }

    final kind = classifyRealtimeVoiceProviderKey(_controller.text);
    final captionStyle = SettingsTheme.caption(context);
    final valueStyle = SettingsTheme.pickerValue(context);
    final assistantLabel = realtimeVoiceAssistantLabel(kind);
    final canSave =
        !_isBusy &&
        (kind == RealtimeVoiceProviderKeyKind.openAi ||
            kind == RealtimeVoiceProviderKeyKind.gemini ||
            kind == RealtimeVoiceProviderKeyKind.empty);

    Color? badgeColor;
    String badgeText;
    if (_saveError != null) {
      badgeColor = Colors.red.shade700;
      badgeText = _saveError!;
    } else if (_isBusy && !_busyIsClear) {
      badgeColor = null;
      badgeText = 'Checking key…';
    } else {
      switch (kind) {
        case RealtimeVoiceProviderKeyKind.openAi:
          badgeColor = Colors.green;
          badgeText = 'OpenAI key';
        case RealtimeVoiceProviderKeyKind.gemini:
          badgeColor = Colors.blue;
          badgeText = 'Gemini key';
        case RealtimeVoiceProviderKeyKind.invalid:
          badgeColor = Colors.orange;
          badgeText =
              'OpenAI (sk-…) and Gemini (AIza… or AQ.…) API keys are supported';
        case RealtimeVoiceProviderKeyKind.empty:
          badgeColor = null;
          badgeText = '';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(realtimeVoiceKeyAbsentHint(), style: captionStyle),
        const SizedBox(height: 8),
        Text(
          kind == RealtimeVoiceProviderKeyKind.openAi ||
                  kind == RealtimeVoiceProviderKeyKind.gemini
              ? 'Active for voice: $assistantLabel'
              : 'Assistant: $assistantLabel',
          style: captionStyle.copyWith(
            fontWeight: FontWeight.w600,
            color:
                kind == RealtimeVoiceProviderKeyKind.openAi ||
                    kind == RealtimeVoiceProviderKeyKind.gemini
                ? (kind == RealtimeVoiceProviderKeyKind.openAi
                      ? Colors.green.shade700
                      : Colors.blue.shade700)
                : null,
          ),
        ),
        const SizedBox(height: 10),
        // The candy field used everywhere else (always light: dark ink).
        CandyFieldFace(
          child: TextField(
            controller: _controller,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            enabled: !_isBusy,
            cursorColor: AppColors.primary,
            onChanged: (_) => setState(() => _saveError = null),
            onSubmitted: canSave
                ? (_) => _applyKeyChange(cleared: false)
                : null,
            decoration: InputDecoration(
              hintText: 'sk-…, AIza… or AQ.…',
              hintStyle: valueStyle.copyWith(
                color: AppColors.textSecondaryLight,
              ),
              isDense: true,
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show key' : 'Hide key',
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                  color: AppColors.textOnLightIsland,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
            ),
            style: valueStyle.copyWith(
              fontWeight: FontWeight.w500,
              color: AppColors.textOnLightIsland,
            ),
          ),
        ),
        if (badgeText.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (badgeColor != null && _saveError == null)
                Icon(Icons.verified_outlined, size: 16, color: badgeColor),
              if (badgeColor != null && _saveError == null)
                const SizedBox(width: 6),
              Expanded(
                child: Text(
                  badgeText,
                  style: captionStyle.copyWith(
                    color: badgeColor ?? captionStyle.color,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (_controller.text.trim().isNotEmpty)
              TextButton(
                onPressed: _isBusy
                    ? null
                    : () => _applyKeyChange(cleared: true),
                child: _isBusy && _busyIsClear
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Clear key'),
              ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: canSave ? () => _applyKeyChange(cleared: false) : null,
              child: _isBusy && !_busyIsClear
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save key'),
            ),
          ],
        ),
      ],
    );
  }
}
