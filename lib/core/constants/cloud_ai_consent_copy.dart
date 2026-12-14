/// Copy for the pre-login data-sharing consent sheet (App Review 5.1.1 /
/// 5.1.2), reused by the Settings "Data sharing" row.
///
/// The promise first (no photos or voice saved, cloud is for answering live),
/// then three plain sections. Every line is checked against the app, the
/// agent and Narrative — change this file and the Privacy Policy together.
abstract final class CloudAiConsentCopy {
  CloudAiConsentCopy._();

  static const String title = 'Enable Noa';

  static const String intro =
      'Noa does not save your photos or your voice. The cloud is used for '
      'one main job: answering you while you talk to Noa. Everything else '
      'happens on your phone.';

  // ── Section 1: on your phone ──────────────────────────────────────────
  static const String onDeviceTitle = 'On your phone';

  /// Two variants: the widget picks the vision one only on phones that
  /// describe photos on-device, so the sentence is always true.
  static const String onDeviceBody =
      'Hearing "Hey Noa", noticing when you speak, and knowing your voice.';
  static const String onDeviceBodyWithVision =
      'Hearing "Hey Noa", noticing when you speak, knowing your voice, and '
      'describing what you see. Nothing leaves your phone until you talk '
      'to Noa.';
  static const String onDeviceToggle = 'See what runs on your phone';

  /// Plain-words rows for the on-device models. The widget drops rows this
  /// phone cannot run ([OnDeviceNeed]), so the list is always true.
  static const List<OnDeviceItem> onDeviceItems = [
    OnDeviceItem(
      text: 'Hears "Hey Noa" and only listens after it.',
      need: OnDeviceNeed.listening,
    ),
    OnDeviceItem(
      text:
          'Notices when someone is speaking, so the mic is never streamed '
          'while you are quiet.',
      need: OnDeviceNeed.listening,
    ),
    OnDeviceItem(
      text: 'Turns your voice into text, so Noa gets words, not a recording.',
      need: OnDeviceNeed.speech,
    ),
    OnDeviceItem(
      text: "Speaks Noa's replies out loud.",
      need: OnDeviceNeed.speech,
    ),
    OnDeviceItem(
      text:
          'Knows your voice from others. This stays on your phone and is '
          'never uploaded.',
      need: OnDeviceNeed.listening,
    ),
    OnDeviceItem(
      text: 'Looks at what Halo sees and describes it in text.',
      need: OnDeviceNeed.vision,
    ),
  ];

  // ── Section 2: in the cloud ───────────────────────────────────────────
  static const String cloudTitle = 'In the cloud, while you talk to Noa';
  static const String cloudBody =
      'Your words, the photos you ask Noa about, and your location when a '
      'question needs it. Photos are used to answer and then deleted. Noa '
      'keeps only text.';

  /// Added only on phones that cannot describe photos on-device: their
  /// automatic photos go up so the cloud can describe them.
  static const String cloudAutoPhotosNote =
      "To help Noa remember your day, automatic photos are described in the "
      "cloud, as this phone can't do that itself. They're deleted once "
      'described.';

  // ── Section 3: who handles it ─────────────────────────────────────────
  static const String whoTitle = 'Who handles your data';
  static const String whoToggle = 'See the list';

  /// Recipient → role. Kept general on purpose: models and vendors change;
  /// the Privacy Policy carries the full list. [CloudAiRecipient.cloudSpeechOnly]
  /// rows show only on phones that send speech to the cloud for text.
  static const List<CloudAiRecipient> recipients = [
    CloudAiRecipient(
      name: 'Brilliant Labs (Noa)',
      receives:
          'Your account, and your voice, photos and text in real time, to '
          'answer you.',
    ),
    CloudAiRecipient(
      name: 'Google Gemini',
      receives: 'The AI that answers your questions.',
    ),
    CloudAiRecipient(
      name: 'Soniox',
      receives: 'Turns your voice into text.',
      cloudSpeechOnly: true,
    ),
  ];

  // ── Links and buttons ─────────────────────────────────────────────────
  static const String privacyPolicyLink = 'Privacy Policy';
  static const String allowLabel = 'Enable Noa';
  static const String notNowLabel = 'Not now';

  /// Shown under the buttons after "Not now".
  static const String notNowNote =
      "Noa can't answer, see or remember without this. You can come back "
      'and enable it any time.';

  // ── Settings row + withdrawal ─────────────────────────────────────────
  static const String settingsTitle = 'Data sharing';
  static const String settingsSubtitle = 'Allowed · tap for details';
  static const String withdrawLabel = 'Withdraw and sign out';
  static const String withdrawConfirmTitle = 'Withdraw sharing?';
  static const String withdrawConfirmBody =
      "Noa can't work without sharing. Withdrawing stops all sharing from "
      'now and signs you out. If you sign in again, Noa will ask you first.';
  static const String withdrawConfirmAction = 'Withdraw';
  static const String cancelLabel = 'Cancel';
  static const String closeLabel = 'Close';
}

/// What a row in "See what runs on your phone" needs from this phone.
enum OnDeviceNeed {
  /// VAD + wake word + speaker ID: every phone that runs Noa's listening.
  listening,

  /// Whisper + the voice model: on-device speech-to-text and voice.
  speech,

  /// On-device VLM caption.
  vision,
}

class OnDeviceItem {
  const OnDeviceItem({required this.text, required this.need});

  final String text;
  final OnDeviceNeed need;
}

class CloudAiRecipient {
  const CloudAiRecipient({
    required this.name,
    required this.receives,
    this.cloudSpeechOnly = false,
  });

  final String name;
  final String receives;

  /// Shown only where speech-to-text runs in the cloud (hybrid phones), not
  /// on phones that transcribe on-device.
  final bool cloudSpeechOnly;
}
