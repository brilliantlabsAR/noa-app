import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/map_style_constants.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/world/theme/world_theme.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:url_launcher/url_launcher.dart';

final _log = Logger('MapCreditChip');

/// Map data credit in the thin strip under the dock, bottom-right, beside
/// the system home indicator.
///
/// Opens showing the full credit, folds to an (i) after a few seconds, and
/// the (i) shows it again. Tapping the words opens OpenStreetMap's licence
/// page. Hidden while an overlay (NPC talk, game, challenge) owns the
/// screen, like the map's own bubbles.
class MapCreditChip extends ConsumerStatefulWidget {
  const MapCreditChip({super.key});

  /// How long the full credit stays before folding to the (i).
  static const Duration showFor = Duration(seconds: 5);

  /// Small enough to fit the strip under the dock.
  static const double _iconBox = 22;

  @override
  ConsumerState<MapCreditChip> createState() => _MapCreditChipState();
}

class _MapCreditChipState extends ConsumerState<MapCreditChip> {
  bool _expanded = true;
  Timer? _foldTimer;

  @override
  void initState() {
    super.initState();
    _scheduleFold();
  }

  @override
  void dispose() {
    _foldTimer?.cancel();
    super.dispose();
  }

  void _scheduleFold() {
    _foldTimer?.cancel();
    _foldTimer = Timer(MapCreditChip.showFor, () {
      if (mounted) {
        setState(() => _expanded = false);
      }
    });
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _scheduleFold();
    } else {
      _foldTimer?.cancel();
    }
  }

  Future<void> _openLicence() async {
    try {
      await launchUrl(
        Uri.parse(MapStyleConstants.creditUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      _log.warning('Could not open map licence page: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final overlayActive =
        ref.watch(appOverlayManagerProvider) ||
        ref.watch(challengeWizardProvider.select((w) => w.isActive));
    if (overlayActive) {
      return const SizedBox.shrink();
    }
    final media = MediaQuery.of(context);
    // Centred in the strip under the dock (the system's bottom inset).
    final bottomPad = ((media.padding.bottom - MapCreditChip._iconBox) / 2)
        .clamp(0.0, double.infinity);

    return Positioned(
      right: 12,
      bottom: bottomPad,
      child: Material(
        // No pill: text and (i) sit straight on the map, with a soft white
        // halo so they stay readable on the blues.
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_expanded)
              ConstrainedBox(
                constraints: BoxConstraints(
                  // Whole screen less the side margins and the (i).
                  maxWidth: media.size.width - 24 - MapCreditChip._iconBox,
                ),
                child: InkWell(
                  onTap: _openLicence,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8, top: 3, bottom: 3),
                    child: Text(
                      MapStyleConstants.creditShortText,
                      style: WorldTheme.mapCredit(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            SizedBox.square(
              dimension: MapCreditChip._iconBox,
              child: IconButton(
                onPressed: _toggle,
                padding: EdgeInsets.zero,
                tooltip: 'Map data credits',
                icon: const Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: WorldTheme.mapControlIcon,
                  shadows: WorldTheme.mapCreditHalo,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
