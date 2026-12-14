import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_models.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_wav.dart';
import 'package:share_plus/share_plus.dart';

/// Play / save / share WAV clips from a Smart Turn lab trial.
class SmartTurnLabAudioBar extends StatefulWidget {
  const SmartTurnLabAudioBar({super.key, required this.trial});

  final SmartTurnLabTrial trial;

  @override
  State<SmartTurnLabAudioBar> createState() => _SmartTurnLabAudioBarState();
}

class _SmartTurnLabAudioBarState extends State<SmartTurnLabAudioBar> {
  final _player = AudioPlayer();
  String? _playingPath;
  bool _busy = false;

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  Rect _origin() {
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      return box.localToGlobal(Offset.zero) & box.size;
    }
    return const Rect.fromLTWH(0, 0, 1, 1);
  }

  Future<String> _ensurePath({
    required List<double> pcm,
    required String? existing,
    required String fileName,
  }) async {
    if (existing != null &&
        existing.isNotEmpty &&
        File(existing).existsSync()) {
      return existing;
    }
    if (pcm.isEmpty) {
      throw StateError('No audio captured');
    }
    return SmartTurnLabWav.writeWavFile(samples: pcm, fileName: fileName);
  }

  Future<void> _play(String path) async {
    if (_playingPath == path && _player.playing) {
      await _player.stop();
      if (mounted) {
        setState(() => _playingPath = null);
      }
      return;
    }
    try {
      await _player.setFilePath(path);
      _playingPath = path;
      if (mounted) {
        setState(() {});
      }
      await _player.play();
    } catch (e) {
      if (mounted) {
        showToast('Play failed: $e', context, kind: AppToastKind.warning);
      }
    }
    if (mounted) {
      setState(() => _playingPath = null);
    }
  }

  Future<void> _shareAll() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      final trial = widget.trial;
      final stamp = SmartTurnLabWav.fileStamp(DateTime.now());
      final paths = <String>[...trial.wavPaths];
      if (paths.isEmpty && trial.combinedPcm.isNotEmpty) {
        paths.add(
          await SmartTurnLabWav.writeWavFile(
            samples: trial.combinedPcm,
            fileName: 'smart-turn-$stamp-combined.wav',
          ),
        );
        for (final slice in trial.slices) {
          paths.add(
            await SmartTurnLabWav.writeWavFile(
              samples: slice.pcm,
              fileName: 'smart-turn-$stamp-slice-${slice.index}.wav',
            ),
          );
        }
        paths.add(
          await SmartTurnLabWav.writeTextFile(
            text: trial.shareText,
            fileName: 'smart-turn-$stamp-notes.txt',
          ),
        );
      }
      if (paths.isEmpty) {
        if (mounted) {
          showToast('No audio to save', context, kind: AppToastKind.warning);
        }
        return;
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [for (final p in paths) XFile(p)],
          text: trial.shareText,
          sharePositionOrigin: _origin(),
        ),
      );
      await Clipboard.setData(ClipboardData(text: paths.join('\n')));
      if (mounted) {
        showToast(
          'Saved ${paths.length} files. Paths copied.',
          context,
          kind: AppToastKind.success,
        );
      }
    } catch (e) {
      if (mounted) {
        showToast('Save failed: $e', context, kind: AppToastKind.warning);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final trial = widget.trial;
    if (!trial.hasAudio) {
      return const SizedBox.shrink();
    }
    final body = LibraryDevPanelTheme.panelBody(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Audio (compare vs Whisper)',
          style: LibraryDevPanelTheme.panelLabel(context),
        ),
        const SizedBox(height: 4),
        Text(
          trial.combinedWavPath ??
              'In memory — Save/Share writes Documents/smart_turn_lab',
          style: body.copyWith(fontSize: 11),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _clipButton(
              label: _playingPath == trial.combinedWavPath && _player.playing
                  ? 'Stop combined'
                  : 'Play combined',
              onPressed: () async {
                final path = await _ensurePath(
                  pcm: trial.combinedPcm,
                  existing: trial.combinedWavPath,
                  fileName:
                      'smart-turn-${SmartTurnLabWav.fileStamp(DateTime.now())}-combined.wav',
                );
                await _play(path);
              },
            ),
            for (final slice in trial.slices)
              _clipButton(
                label: _playingPath == slice.wavPath && _player.playing
                    ? 'Stop slice ${slice.index}'
                    : 'Play slice ${slice.index}',
                onPressed: () async {
                  final path = await _ensurePath(
                    pcm: slice.pcm,
                    existing: slice.wavPath,
                    fileName:
                        'smart-turn-${SmartTurnLabWav.fileStamp(DateTime.now())}-slice-${slice.index}.wav',
                  );
                  await _play(path);
                },
              ),
            _clipButton(
              label: _busy ? 'Saving…' : 'Save / Share all',
              onPressed: _busy ? null : _shareAll,
            ),
          ],
        ),
      ],
    );
  }

  Widget _clipButton({
    required String label,
    required VoidCallback? onPressed,
  }) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      child: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }
}
