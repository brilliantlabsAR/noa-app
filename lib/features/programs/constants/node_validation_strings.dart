/// Human-readable validation error messages and actionable hints used by
/// [NodeValidationService].
///
/// Separating these strings from the service class means:
///   - A content writer can update copy without touching logic files.
///   - Strings are grep-able from a single location.
///   - Future l10n can be bootstrapped by replacing this class with an ARB
///     delegate without changing any call-sites.
abstract final class NodeValidationStrings {
  NodeValidationStrings._();

  // ── Generic fallback ───────────────────────────────────────────────────────

  static const String genericError =
      'Something is missing or incorrect in this step. Tap it to fix it.';

  static const String genericActionHint =
      'Tap this step to open its settings and fill in the missing details.';

  /// Returned by [_extractField] when no known field keyword is found.
  static const String unknownField = 'setting';

  // ── Field-specific human-readable error messages ───────────────────────────
  // Keys are lowercased field-name / error-keyword fragments that appear in the
  // raw validation error string. Values are user-facing plain-English copies.

  static const Map<String, String> fieldMessages = {
    'url': 'You need to enter a web address (URL) for this step.',
    'triggertype': 'You need to choose how this step starts.',
    'trigger_type': 'You need to choose how this step starts.',
    'targetlang': 'You need to choose a target language for translation.',
    'prompt': 'You need to write a prompt for the AI to follow.',
    'category': 'You need to choose a category for the device action.',
    'api_key': 'You need to enter your API key for this step.',
    'apikey': 'You need to enter your API key for this step.',
    'webhook': 'You need to create a webhook URL for this step.',
    'webhookurl': 'You need to create a webhook URL for this step.',
    'message': 'You need to write a message for this step to send.',
    'text source':
        'Pick a text source from a step above, or type the words to speak.',
    'textinputpath':
        'Pick a text source from a step above, or type the words to speak.',
    'required': 'One or more required settings are missing.',
    'valid url': 'The web address (URL) doesn\'t look right. Make sure it starts with https://.',
    'must be one of':
        'The selected option is no longer valid. Tap to choose again.',
    'between': 'A value is outside the allowed range. Tap to adjust it.',
    'length': 'Some text is too short or too long.',
    'json': 'There\'s a formatting issue with some JSON data. Tap to fix it.',
  };

  // ── Field-specific actionable hints ───────────────────────────────────────
  // Shown as secondary "how to fix it" chips in [GuidedErrorHelper].

  static const String hintUrl =
      'Tap this step \u2192 paste the web address in the URL field.';
  static const String hintTargetLang =
      'Tap this step \u2192 type the language code (e.g. "es" for Spanish).';
  static const String hintPrompt =
      'Tap this step \u2192 write what you want the AI to do.';
  static const String hintCategory =
      'Tap this step \u2192 choose the device action category.';
  static const String hintApiKey = 'Tap this step \u2192 enter your API key.';
  static const String hintWebhook =
      'Tap this step \u2192 create a webhook URL and copy it into n8n.';
  static const String hintMessage =
      'Tap this step \u2192 write the message to send.';
  static const String hintTtsText =
      'Tap this step \u2192 type the words to speak, or pick a Text Source from a previous step.';
}
