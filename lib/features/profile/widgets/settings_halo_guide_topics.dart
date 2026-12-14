import 'package:material_ui/material_ui.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/settings_list_tile.dart';

/// How to use the Halo button and light: power, pairing, reset, recovery.
///
/// Timings come from the Halo firmware (halo-firmware `BUTTON_LED_GUIDE.md`,
/// `halo.overlay` long-press 1/2/5/15 s, `lua_button.c`). Keep them in sync
/// with the firmware if the button ladder changes.
class SettingsHaloGuideTopics extends StatelessWidget {
  const SettingsHaloGuideTopics({super.key});

  static const _topics = <_GuideTopic>[
    _GuideTopic(
      title: 'Turn on Halo',
      steps: [
        'Plug in the charger.',
        'The light turns on solid after 2–3 seconds. Halo is ready to pair.',
      ],
      note:
          'A new Halo arrives fully switched off. Only the charger turns it '
          'on, not the button.',
    ),
    _GuideTopic(
      title: 'Sleep and wake',
      steps: [
        'Hold the button next to the light for about 2 seconds.',
        'Let go when you hear a short beep. The light turns off.',
        'To wake Halo, press the button once.',
      ],
    ),
    _GuideTopic(
      title: 'Pair a phone',
      steps: [
        'Hold the button for about 5 seconds.',
        'You hear a short beep at 2 seconds. Keep holding.',
        'Let go at the coin chime (5 seconds). The light blinks fast.',
        'Connect from Noa within about 1 minute.',
      ],
      note:
          'Phones Halo already knows stay paired (up to 5). A Halo with no '
          'paired phones is always ready to pair. Let go before 15 seconds, '
          'or Halo resets and turns off.',
    ),
    _GuideTopic(
      title: "Phone finds Halo but won't connect",
      steps: [
        'This usually means Halo does not know this phone yet: another phone '
            'paired it, or Halo was removed from Bluetooth settings.',
        'Put Halo in pairing mode (hold about 5 seconds, see above), then '
            'connect again.',
      ],
      note:
          'To make Halo forget one phone, use "Forget This Device" in that '
          "phone's Bluetooth settings.",
    ),
    _GuideTopic(
      title: 'Restart Halo',
      steps: [
        'Hold the button.',
        'While holding, plug in the charger.',
        'Let go. Halo restarts.',
      ],
    ),
    _GuideTopic(
      title: 'Factory reset and turn off',
      steps: [
        'Unplug the charger first. This does not work while charging.',
        'Hold the button for about 15 seconds. Keep holding through the beep '
            'at 2 seconds and the coin chime at 5 seconds.',
        'Halo erases all pairings and files and turns fully off.',
        'To turn it on again, plug in the charger.',
      ],
      note:
          'Then pair again from Noa. Your phone may still list the old Halo: '
          'remove it from Bluetooth settings first.',
    ),
    _GuideTopic(
      title: 'Recovery mode',
      steps: [
        'Hold the button.',
        'While holding, plug in the charger.',
        'Keep holding for about 10 seconds, until the light blinks slowly '
            '(1 second on, 1 second off).',
        'To leave, press the button, or wait 2 minutes. Halo restarts.',
      ],
      note:
          'Recovery mode erases all settings and files. Use it only if Halo '
          'will not start normally. Noa cannot update Halo in recovery mode '
          'yet: use an SMP (MCUmgr) firmware update tool, or contact '
          'Brilliant support.',
    ),
    _GuideTopic(
      title: 'What the light means',
      steps: [
        'Solid: charging, or starting up.',
        'Breathing (slowly fading in and out) on the charger: fully charged.',
        'Fast blink (half a second): pairing mode.',
        'Slow blink (1 second): recovery mode.',
        'Off: asleep, or fully off (plug in the charger to turn on).',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < _topics.length; i++) {
      if (i > 0) {
        children.add(
          Divider(
            height: 1,
            color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
          ),
        );
      }
      children.add(_GuideTopicTile(topic: _topics[i]));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _GuideTopic {
  const _GuideTopic({required this.title, required this.steps, this.note});

  final String title;
  final List<String> steps;
  final String? note;
}

class _GuideTopicTile extends StatefulWidget {
  const _GuideTopicTile({required this.topic});

  final _GuideTopic topic;

  @override
  State<_GuideTopicTile> createState() => _GuideTopicTileState();
}

class _GuideTopicTileState extends State<_GuideTopicTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsListTile(
          title: topic.title,
          showChevron: false,
          onTap: () => setState(() => _expanded = !_expanded),
          suffix: AnimatedRotation(
            turns: _expanded ? 0.5 : 0,
            duration: const Duration(milliseconds: 200),
            child: Icon(
              Icons.expand_more,
              size: 20,
              color: SettingsTheme.muted(context),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _expanded
              ? _GuideTopicBody(topic: topic)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _GuideTopicBody extends StatelessWidget {
  const _GuideTopicBody({required this.topic});

  final _GuideTopic topic;

  @override
  Widget build(BuildContext context) {
    final stepStyle = SettingsTheme.listTileSubtitle(context);
    final note = topic.note;
    return Padding(
      padding: const EdgeInsets.only(right: 16, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < topic.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 20,
                    child: Text('${i + 1}.', style: stepStyle),
                  ),
                  Expanded(child: Text(topic.steps[i], style: stepStyle)),
                ],
              ),
            ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(note, style: SettingsTheme.captionSmall(context)),
            ),
        ],
      ),
    );
  }
}
