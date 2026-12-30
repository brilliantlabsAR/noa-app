import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/cloud_ai_consent_copy.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/core/utils/vlm_capability.dart';

/// The three data-sharing sections: on your phone / in the cloud / who
/// handles it. Shared by the consent sheet and the Settings "Data sharing"
/// row so both always say the same thing.
///
/// The on-device list is filtered to what this phone can run, so a reader
/// only sees rows that are true for them.
class CloudAiConsentSections extends StatefulWidget {
  const CloudAiConsentSections({
    super.key,
    required this.textColor,
    this.compact = false,
  });

  final Color textColor;

  /// Smaller type for the Settings sheet.
  final bool compact;

  @override
  State<CloudAiConsentSections> createState() => _CloudAiConsentSectionsState();
}

class _CloudAiConsentSectionsState extends State<CloudAiConsentSections> {
  bool _onDeviceOpen = false;
  bool _whoOpen = false;

  /// The phone checks behind the copy (iOS version, Android NPU probe) start
  /// at launch and read "not capable" until they finish. Until they answer,
  /// the fully on-device wording shows (the default); a phone they find
  /// hybrid switches to the hybrid wording.
  bool _capabilityKnown = false;

  /// Longest wait; with no answer the fully on-device wording stays.
  static const Duration _capabilityTimeout = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    _awaitCapability();
  }

  Future<void> _awaitCapability() async {
    try {
      await Future.wait([
        VlmCapability.warmCache(),
        OnDeviceAiCapability.startupProbe(),
      ]).timeout(_capabilityTimeout);
    } catch (_) {
      return;
    }
    // Probe ran offline: no answer either, keep the default.
    if (OnDeviceAiCapability.lastProbeNetworkUnreachable) {
      return;
    }
    if (mounted) {
      setState(() => _capabilityKnown = true);
    }
  }

  /// Speech runs on this phone (no cloud speech-to-text).
  bool get _speechOnDevice =>
      !_capabilityKnown || !VasCapability.usesCloudAgentSpeech();

  /// Photos are described on this phone only in a full on-device or own-key
  /// session with captions on — the same gates the photo upload uses; otherwise
  /// automatic photos go up for a cloud description.
  bool get _describesPhotosOnDevice =>
      !_capabilityKnown ||
      ((!VasCapability.usesCloudAgentSpeech() ||
              VlmCapability.runsWithOwnKey) &&
          VlmCapability.isPlatformVlmCapable &&
          VisionPipelineConfig.captionEnabled);

  List<OnDeviceItem> _onDeviceItemsForThisPhone() {
    final listening = VasCapability.isOnDeviceListeningSupported();
    final speech = _speechOnDevice;
    final vision = _describesPhotosOnDevice;
    return [
      for (final item in CloudAiConsentCopy.onDeviceItems)
        if (switch (item.need) {
          OnDeviceNeed.listening => listening,
          OnDeviceNeed.speech => speech,
          OnDeviceNeed.vision => vision,
        })
          item,
    ];
  }

  /// Speech-to-text vendors only where speech goes to the cloud (hybrid);
  /// the same hardware check the voice pipeline uses, so it works pre-login.
  List<CloudAiRecipient> _recipientsForThisPhone() {
    final cloudSpeech = !_speechOnDevice;
    return [
      for (final r in CloudAiConsentCopy.recipients)
        if (!r.cloudSpeechOnly || cloudSpeech) r,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final onDevice = _onDeviceItemsForThisPhone();
    final visionOnDevice = _describesPhotosOnDevice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: CloudAiConsentCopy.onDeviceTitle,
          body: visionOnDevice
              ? CloudAiConsentCopy.onDeviceBodyWithVision
              : CloudAiConsentCopy.onDeviceBody,
          textColor: widget.textColor,
          compact: widget.compact,
          toggleLabel: onDevice.isEmpty
              ? null
              : CloudAiConsentCopy.onDeviceToggle,
          open: _onDeviceOpen,
          onToggle: () => setState(() => _onDeviceOpen = !_onDeviceOpen),
          expanded: _Bullets(
            lines: [for (final i in onDevice) i.text],
            textColor: widget.textColor,
            compact: widget.compact,
          ),
        ),
        _Section(
          title: CloudAiConsentCopy.cloudTitle,
          body: visionOnDevice
              ? CloudAiConsentCopy.cloudBody
              : '${CloudAiConsentCopy.cloudBody} '
                    '${CloudAiConsentCopy.cloudAutoPhotosNote}',
          textColor: widget.textColor,
          compact: widget.compact,
        ),
        _Section(
          title: CloudAiConsentCopy.whoTitle,
          textColor: widget.textColor,
          compact: widget.compact,
          toggleLabel: CloudAiConsentCopy.whoToggle,
          open: _whoOpen,
          onToggle: () => setState(() => _whoOpen = !_whoOpen),
          expanded: _Bullets(
            lines: [
              for (final r in _recipientsForThisPhone())
                '${r.name}: ${r.receives}',
            ],
            textColor: widget.textColor,
            compact: widget.compact,
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.textColor,
    required this.compact,
    this.body,
    this.toggleLabel,
    this.open = false,
    this.onToggle,
    this.expanded,
  });

  final String title;
  final String? body;
  final Color textColor;
  final bool compact;
  final String? toggleLabel;
  final bool open;
  final VoidCallback? onToggle;
  final Widget? expanded;

  @override
  Widget build(BuildContext context) {
    final bodySize = compact ? 12.0 : 14.0;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTextStyles.primary(
              context,
              fontSize: compact ? 13 : 15,
            ).copyWith(color: textColor, fontWeight: FontWeight.w700),
          ),
          if (body != null) ...[
            const SizedBox(height: 4),
            Text(
              body!,
              style: AppTextStyles.primary(
                context,
                fontSize: bodySize,
              ).copyWith(color: textColor, height: 1.5),
            ),
          ],
          if (toggleLabel != null && onToggle != null) ...[
            InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        toggleLabel!,
                        style:
                            AppTextStyles.primary(
                              context,
                              fontSize: bodySize,
                            ).copyWith(
                              color: textColor,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: textColor,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: open
                  ? Padding(
                      padding: const EdgeInsets.only(top: 4, left: 4),
                      child: expanded,
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ],
      ),
    );
  }
}

class _Bullets extends StatelessWidget {
  const _Bullets({
    required this.lines,
    required this.textColor,
    required this.compact,
  });

  final List<String> lines;
  final Color textColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.primary(
      context,
      fontSize: compact ? 11.5 : 13,
    ).copyWith(color: textColor.withValues(alpha: 0.8), height: 1.45);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: style),
                Expanded(child: Text(line, style: style)),
              ],
            ),
          ),
      ],
    );
  }
}
