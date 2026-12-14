// Developer Tools only (debug and dev-flavour builds): isolated smart turn
// probe, with smart_turn_lab_engine and its models.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_engine.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_knobs.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_models.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_status.dart';
import 'package:noa/features/library/widgets/speaker_lab_mic_session.dart';
import 'package:noa/widgets/base_container.dart';

/// Isolated Smart Turn + Whisper pause-resume tester (no LiveKit / Hey Noa).
class SmartTurnLabPanel extends ConsumerStatefulWidget {
  const SmartTurnLabPanel({super.key});

  @override
  ConsumerState<SmartTurnLabPanel> createState() => _SmartTurnLabPanelState();
}

class _SmartTurnLabPanelState extends ConsumerState<SmartTurnLabPanel> {
  bool _panelEnabled = false;
  bool _booting = false;
  SmartTurnLabKnob _knob = SmartTurnLabKnob.full;
  SpeakerLabMicSource _micSource = SpeakerLabMicSource.halo;
  SmartTurnLabEngine? _engine;
  final _mic = SpeakerLabMicSession();

  @override
  void dispose() {
    unawaited(_teardown());
    super.dispose();
  }

  Future<void> _teardown() async {
    _engine?.stop();
    _engine?.dispose();
    _engine = null;
    await _mic.stop(ref);
  }

  bool get _running {
    final phase = _engine?.phase;
    return phase != null && phase != SmartTurnLabPhase.idle;
  }

  String _blocked() {
    final glassless = ref.read(glasslessModeNotifierProvider);
    final halo = ref.read(connectedBluetoothDeviceProvider) != null;
    final vad = ref.read(modelStatusProvider(ModelId.vad)).isReady;
    final turn = ref.read(modelStatusProvider(ModelId.smartTurn)).isReady;
    if (!vad || !turn) {
      return 'Load VAD + Smart Turn first (join a session or wait for models).';
    }
    if (_micSource == SpeakerLabMicSource.halo) {
      if (glassless) {
        return 'Switch to Halo mode to test glasses mic.';
      }
      if (!halo) {
        return 'Connect Halo first.';
      }
    } else if (!glassless) {
      return 'Switch to Phone mode to test phone mic.';
    }
    return '';
  }

  Future<void> _start() async {
    if (_booting || _running) {
      return;
    }
    final blocked = _blocked();
    if (blocked.isNotEmpty) {
      setState(() {});
      return;
    }
    setState(() => _booting = true);
    try {
      final engine = SmartTurnLabEngine(
        registry: ref.read(modelRegistryProvider.notifier),
        whisperLanguage: () =>
            ref.read(currentVoiceLanguageProvider).whisperCode,
        isSmartTurnReady: () =>
            ref.read(modelRegistryProvider)[ModelId.smartTurn]?.isReady ??
            false,
      );
      engine.setKnob(_knob);
      await engine.prepare();
      engine.startListening();
      await _mic.start(ref: ref, source: _micSource, onPcm: engine.addPcm);
      if (!mounted) {
        engine.dispose();
        await _mic.stop(ref);
        return;
      }
      _engine?.dispose();
      setState(() {
        _engine = engine;
        _booting = false;
      });
    } catch (e) {
      await _mic.stop(ref);
      if (mounted) {
        setState(() => _booting = false);
        showToast('Smart Turn lab: $e', context);
      }
    }
  }

  Future<void> _stop() async {
    _engine?.stop();
    await _mic.stop(ref);
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return BaseContainerWithHeader(
      title: 'Smart Turn Lab',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Pause / COMMIT vs Whisper (isolated)',
                style: LibraryDevPanelTheme.panelBody(context),
              ),
            ),
            Switch(
              value: _panelEnabled,
              onChanged: (v) async {
                if (!v) {
                  await _teardown();
                }
                if (!mounted) {
                  return;
                }
                setState(() => _panelEnabled = v);
              },
              activeThumbColor: Colors.green,
            ),
          ],
        ),
        if (!_panelEnabled)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Off by default. Enable to test jumpy early COMMIT and '
              'HOLD + Whisper rewrite without Hey Noa or the agent.',
              style: LibraryDevPanelTheme.panelBody(
                context,
              ).copyWith(fontStyle: FontStyle.italic, color: Colors.grey[700]),
            ),
          )
        else
          _buildBody(context),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    ref.watch(glasslessModeNotifierProvider);
    ref.watch(connectedBluetoothDeviceProvider);
    ref.watch(modelStatusProvider(ModelId.vad));
    ref.watch(modelStatusProvider(ModelId.smartTurn));
    final engine = _engine;
    final blocked = _running ? '' : _blocked();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          'Jumpy Noah: say a short thought, take a breath, keep talking. '
          'If Smart Turn COMMITs, the lab keeps recording — clip A is what '
          'Noah would answer; clip B is what you said after. '
          'Use Old knobs to match the snappy field build. No LiveKit send.',
          style: LibraryDevPanelTheme.panelBody(context),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final script in SmartTurnLabScripts.examples)
              ActionChip(
                label: Text(script.title, style: const TextStyle(fontSize: 11)),
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: script.clipboard),
                  );
                  if (context.mounted) {
                    showToast('Copied: ${script.lineA}', context);
                  }
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Mic', style: LibraryDevPanelTheme.panelLabel(context)),
        const SizedBox(height: 6),
        SegmentedButton<SpeakerLabMicSource>(
          segments: const [
            ButtonSegment(value: SpeakerLabMicSource.halo, label: Text('Halo')),
            ButtonSegment(
              value: SpeakerLabMicSource.phone,
              label: Text('Phone'),
            ),
          ],
          selected: {_micSource},
          onSelectionChanged: _running || _booting
              ? null
              : (set) => setState(() => _micSource = set.first),
        ),
        const SizedBox(height: 10),
        Text(
          'Smart Turn knobs',
          style: LibraryDevPanelTheme.panelLabel(context),
        ),
        const SizedBox(height: 6),
        SegmentedButton<SmartTurnLabKnob>(
          segments: const [
            ButtonSegment(value: SmartTurnLabKnob.full, label: Text('Full')),
            ButtonSegment(
              value: SmartTurnLabKnob.hybrid,
              label: Text('Hybrid'),
            ),
          ],
          selected: {_knob},
          onSelectionChanged: _booting
              ? null
              : (set) {
                  _knob = set.first;
                  engine?.setKnob(set.first);
                  setState(() {});
                },
        ),
        if (blocked.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            blocked,
            style: LibraryDevPanelTheme.panelBody(context)
                .copyWith(color: Colors.orange),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ElevatedButton(
              onPressed: _booting
                  ? null
                  : (_running ? _stop : (blocked.isEmpty ? _start : null)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _running
                    ? Colors.red.withValues(alpha: 0.2)
                    : Colors.green.withValues(alpha: 0.2),
                foregroundColor: _running ? Colors.red : Colors.green,
              ),
              child: Text(_booting ? '…' : (_running ? 'Stop' : 'Start')),
            ),
            ElevatedButton(
              onPressed:
                  (!_running || engine?.phase == SmartTurnLabPhase.transcribing)
                  ? null
                  : () => unawaited(engine?.commitNow()),
              child: const Text('Commit now'),
            ),
          ],
        ),
        if (engine != null) ...[
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: engine,
            builder: (context, _) => SmartTurnLabLiveStatus(engine: engine),
          ),
        ],
      ],
    );
  }
}
