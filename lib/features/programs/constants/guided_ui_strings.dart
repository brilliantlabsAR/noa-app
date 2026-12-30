/// User-visible UI strings for the Guided Program Editor feature.
///
/// All labels, hints, tooltips, dialog copy, and empty-state messages for the
/// guided builder live here.  Keep this file free of business logic — it is
/// purely a string registry.  Translatable strings should be migrated to ARB
/// files when l10n is introduced; update references to this class at that point.
abstract final class GuidedUiStrings {
  GuidedUiStrings._();

  // ── App-bar / header ───────────────────────────────────────────────────────

  /// Shown in a slim sub-bar while unsaved changes are being debounced.
  static const String autoSaving = 'Auto saving\u2026';

  /// Shown while the AI agent is appending new steps to the program.
  static const String noaAddingSteps = 'Noa is adding steps\u2026';

  // ── Empty-canvas state ─────────────────────────────────────────────────────

  static const String emptyStateTitle = 'No steps yet';
  static const String emptyStateSubtitle =
      'Tap the button below to add your first step.';
  static const String emptyStateButton = 'Add First Step';

  // ── Validation / pre-flight ────────────────────────────────────────────────

  /// Snackbar shown when the user tries to run a program with invalid nodes.
  static const String fixHighlightedSteps =
      'Fix the highlighted steps before running';

  /// Preflight / runtime failure with a concrete reason after the highlight cue.
  static String fixHighlightedStepsWithReason(String reason) {
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      return fixHighlightedSteps;
    }
    return '$fixHighlightedSteps\n$trimmed';
  }

  /// Snackbar shown when a deviceControl node needs Bluetooth but it is off.
  static const String connectGlassesToRun =
      'Connect your glasses to run this mini-app.';

  // ── Execution ─────────────────────────────────────────────────────────────

  /// Snackbar message prefix for execution failures (append the error).
  static const String runFailedPrefix = 'Run failed: ';

  // ── Add/remove node ───────────────────────────────────────────────────────

  /// Snackbar shown when adding a node fails unexpectedly.
  static const String addStepError =
      'Could not add this step. Please try again.';

  // ── Exit guard dialog ──────────────────────────────────────────────────────

  static const String unsavedChangesTitle = 'Unsaved Changes';
  static const String unsavedChangesBody =
      'You have unsaved changes. Are you sure you want to leave?';
  static const String unsavedChangesStay = 'Stay';
  static const String unsavedChangesLeave = 'Leave';

  // ── Delete step bottom sheet ───────────────────────────────────────────────

  static const String moveStepUpAction = 'Move up';
  static const String moveStepDownAction = 'Move down';
  static const String deleteStepAction = 'Remove this step';
  static const String cancelAction = 'Cancel';

  // ── Node panel (step picker) ───────────────────────────────────────────────

  static const String addStepPanelTitle = 'Add Step';
  static const String addStepPanelClose = 'Close';
  static const String searchStepsHint = 'Search steps\u2026';
  static const String noStepsFound = 'No steps found';

  // ── Node detail screen ─────────────────────────────────────────────────────

  static const String stepNameLabel = 'Step Name';
  static const String stepNameHint = 'Give this step a name\u2026';
  static const String aboutThisStep = 'About this step';
  static const String testRunTooltip = 'Test run this step';
  static const String stopRunTooltip = 'Running. Tap to stop';
  static const String ranSuccessfully = 'Ran successfully';
  static const String applyLabel = 'Apply';

  static const String webhookSectionTitle = 'Incoming webhook';
  static const String webhookSectionBody =
      'Create a URL, copy it into n8n or another service, then tap Play. '
      'Each POST runs the steps after this one until you tap Stop.';
  static const String webhookCreateAction = 'Create webhook URL';
  static const String webhookCreating = 'Creating\u2026';
  static const String webhookCreated = 'Webhook URL created';
  static const String webhookUrlLabel = 'Webhook URL';
  static const String webhookSecretLabel = 'API key (shown once)';
  static const String webhookSecretOnceHint =
      'Copy this key now. It will not be shown again.';
  static const String webhookEnabledLabel = 'Enabled';
  static const String webhookLastTriggeredLabel = 'Last triggered';
  static const String webhookCopyTooltip = 'Copy';
  static const String webhookUrlCopied = 'Webhook URL copied';
  static const String webhookSecretCopied = 'API key copied';
  static const String webhookDefaultName = 'Incoming webhook';
  static const String webhookDefaultKeyName = 'Mini-app webhook';
  static String webhookKeyInUse(String name, String prefix) =>
      prefix.isEmpty ? 'API key: $name' : 'API key: $name ($prefix…)';
  static const String webhookKeySharedHint =
      'Your webhooks share this key. Lost it? Make a new key.';
  static const String webhookNewKeyAction = 'Make a new key';
  static const String webhookNewKeyBusy = 'Making a new key…';
  static const String webhookNewKeyTitle = 'Make a new key?';
  static const String webhookNewKeyBody =
      'Your current key stops working right away. Your webhooks stay '
      'connected; paste the new key into n8n or any other service that '
      'calls them.';
  static const String webhookNewKeyCancel = 'Cancel';
  static const String webhookNewKeyConfirm = 'Make new key';
  static const String webhookNewKeyDone = 'New key made. Copy it now.';
  static const String webhookNewKeyError =
      'Could not make a new key. Please try again.';
  static const String webhookLoadError =
      'Could not load this webhook. Pull this step open again to retry.';
  static const String webhookCreateError =
      'Could not create the webhook URL. Please try again.';
  static const String webhookUpdateError =
      'Could not update the webhook. Please try again.';

  static const String outputSectionTitle = 'Output';
  static const String outputExpand = 'Show';
  static const String outputCollapse = 'Hide';

  static String outputAudioBytes(int length) =>
      'Audio captured ($length bytes). Use Play Media or STT to hear or transcribe.';

  static const String outputImageDecodeFailed =
      'Could not display image preview.';

  static const String upstreamRunPromptTitle =
      'Run upstream steps for live fields';
  static const String upstreamRunPromptBody =
      'An API or webhook reply is only known after it runs. Run the step '
      'above once to pick a real field (like apiResponse.body.message). '
      'This also runs the steps before it.';
  static const String upstreamRunAction = 'Run';

  static const String upstreamWebhookHint =
      'A webhook step waits until your webhook URL is called — call it now '
      'after tapping Run.';
  static const String upstreamWaitingWebhook = 'Waiting for webhook call…';

  static String upstreamRunSuccess(String stepName) =>
      '“$stepName” finished — pick a field below.';

  static const String noUpstreamOutputYet =
      'No upstream output yet — run the previous step first.';

  static const String ttsNoUpstreamTypeBelow =
      'No text source above — type the words to speak below.';

  /// Prefix for the "still needs" chip shown in the NodeInfoAccordion.
  static const String stillNeedsPrefix = 'Still needs: ';

  /// Prefix for the "produces" chip shown in the NodeInfoAccordion.
  static const String producesPrefix = 'Produces: ';

  // ── On-device speech (TTS / STT) ───────────────────────────────────────────

  /// Shown on TTS/STT node cards when on-device speech is unavailable.
  static const String onDeviceSpeechUnavailable =
      'On-device speech is off — this step uses cloud speech if needed.';

  /// Executor skip reason when TTS/STT cannot run on this device.
  static const String onDeviceSpeechSkipped =
      'On-device speech is not available. Cloud speech will be used when this step runs.';

  // ── On-device vision (Caption) ─────────────────────────────────────────────

  /// Shown on Caption node cards when on-device vision is unavailable.
  static const String onDeviceVisionUnavailable =
      'On-device vision is off — this step needs a supported phone in Halo mode.';

  /// Executor failure reason when the Caption step cannot run on this device.
  static const String onDeviceVisionSkipped =
      'On-device vision is not available. Describe Image needs a supported phone in Halo mode.';

  /// Executor failure reason when the VLM was busy, interrupted by voice, or
  /// returned nothing.
  static const String onDeviceVisionFailed =
      'Describe Image could not run — on-device vision was busy or interrupted. Try again.';

  static const String cloudSpeechQuotaDenied =
      'Cloud speech quota exceeded. Try again later.';

  static const String cloudSpeechAudioTooLarge =
      'That recording is too large for cloud speech recognition (max 10 MB).';

  static const String cloudSpeechFailed =
      'Cloud speech failed. Check your connection and try again.';

  static const String teleprompterNoText =
      'Teleprompter has no text. Type it, or pick a step that makes text.';

  // ── Live Captions / Live Translator ───────────────────────────────────────

  static const String liveCaptionsBusy =
      'Live Captions is already running. Finish it first.';
  static const String liveCaptionsNoSpeech =
      'Live Captions needs on-device speech-to-text, which this phone does '
      'not have.';
  static const String liveCaptionsModelNotReady =
      'The speech model is still getting ready. Try again in a moment.';
  static const String liveTranslatorOnPhone =
      'Translating on your phone: free, and works offline.';
  static const String liveTranslatorDownloading =
      'Downloading the languages to translate on your phone. Noa translates '
      'in the cloud until they are ready.';
  static const String liveTranslatorDownloadingPhoneOnly =
      'Downloading the languages to translate on your phone. Sentences show '
      'untranslated until they are ready.';
  static const String liveTranslatorAddInSettings =
      'The languages are not on this iPhone yet: tap Download in the step '
      'settings. Noa translates in the cloud for now.';
  static const String liveTranslatorAddInSettingsPhoneOnly =
      'The languages are not on this iPhone yet: tap Download in the step '
      'settings. Sentences show untranslated until then.';
  static const String liveTranslatorNeedsNewerIos =
      'Translating on iPhone needs iOS 26 or later, so sentences show '
      'untranslated. Choose Auto or Cloud to translate them.';
  static const String liveTranslatorNoSpace =
      'Not enough free space to download the languages (about 30 MB each), '
      'so Noa translates in the cloud.';
  static const String liveTranslatorNoSpacePhoneOnly =
      'Not enough free space to download the languages (about 30 MB each), '
      'so sentences show untranslated.';
  static const String liveTranslatorDownloadFailed =
      'Could not download the languages, so Noa translates in the cloud.';
  static const String liveTranslatorDownloadFailedPhoneOnly =
      'Could not download the languages, so sentences show untranslated. '
      'Check your connection and try again.';
  static const String liveTranslatorPhoneCannot =
      'This phone cannot translate these languages, so sentences show '
      'untranslated. Choose Auto or Cloud to translate them.';
  static const String liveTranslatorQuota =
      'Daily limit reached: showing captions without translation.';
  static String liveCaptionsClosingIn(int seconds) =>
      'Nobody has spoken for a while. Closing in $seconds s.';
  static const String liveCaptionsOnHalo =
      'Also on your glasses (Halo shows Latin letters only). Hold the Halo '
      'button to finish.';
  static const String liveCaptionsOnPhone =
      'Showing here because Halo is not connected.';
  static const String liveCaptionsWaiting = 'Listening…';
  static const String liveCaptionsLanguage = 'Spoken language';
  static const String liveCaptionsSourceLanguage = 'They speak';
  static const String liveCaptionsTargetLanguage = 'Translate into';
  static const String liveCaptionsAuto = 'Same as my voice language';
  static const String liveCaptionsPickTheirLanguage = 'Pick their language';
  static const String liveTranslatorNeedsLanguage =
      'Choose the language they speak in this step first.';
  static const String liveTranslatorSameLanguage =
      'They speak the language you translate into. Choose a different one, '
      'or use Live Captions.';
  static String liveCaptionsIdle(int seconds) =>
      'Close after ${seconds >= 60 && seconds % 60 == 0 ? '${seconds ~/ 60} min' : '$seconds s'} of silence';
  static const String liveCaptionsShowOriginal =
      'Show the original under each translation';
  static const String liveCaptionsEngine = 'Translate on';
  static const String liveCaptionsEngineAuto = 'Auto';
  static const String liveCaptionsEnginePhone = 'Phone';
  static const String liveCaptionsEngineCloud = 'Cloud';
  static const String liveCaptionsEngineAutoHint =
      'Translates on your phone when the languages are on it (free, works '
      'offline), else in the cloud (uses your daily limit).';
  static const String liveCaptionsEngineAutoHintIos =
      'Translates on your iPhone when the languages are on it (free, works '
      'offline), else in the cloud (uses your daily limit).';
  static const String liveCaptionsEnginePhoneHint =
      'Free and works offline; nothing leaves your phone. Until the '
      'languages are on it, sentences show untranslated.';
  static const String liveCaptionsEnginePhoneHintIos =
      'Free and works offline; nothing leaves your iPhone. Until the '
      'languages are on it, sentences show untranslated.';
  static const String phoneLanguagesChecking = 'Checking this phone…';
  static const String phoneLanguagesReady =
      'Languages are on this phone: translates offline.';
  static const String phoneLanguagesDownloading =
      'Downloading the languages to this phone (about 30 MB each)…';
  static const String phoneLanguagesNotDownloaded =
      'Not on this iPhone yet. Download them once to translate offline.';
  static const String phoneLanguagesDownload = 'Download';
  static const String phoneLanguagesNoSpace =
      'Not enough free space to download the languages (about 30 MB each).';
  static const String phoneLanguagesFailed =
      'Could not download the languages.';
  static const String phoneLanguagesRetry = 'Try again';
  static const String phoneLanguagesUnsupported =
      'This phone cannot translate between these languages.';
  static const String phoneLanguagesNeedsNewerOs =
      'Translating on iPhone needs iOS 26 or later.';
  static const String liveCaptionsEngineCloudHint =
      "Translated by Noa's server. Uses your daily limit and needs internet.";
  static const String liveCaptionsNonLatin =
      'Halo shows Latin letters only, so this language shows on your phone, '
      'not the glasses.';
  static const String liveCaptionsHint =
      'Speech stays on your phone. Halo shows "CC" while it listens. Hold the '
      'Halo button to finish; it also closes by itself after the quiet time '
      'below.';
  static const String liveCaptionsKeep =
      'Keep the last lines on Halo at the end';
  static const String liveCaptionsSample =
      'Hi! Are you coming to the market later? We could get lunch after.';
  static const String liveCaptionsSampleTranslation =
      'Hola, vienes al mercado luego? Podemos comer despues.';

  // ── Teleprompter ───────────────────────────────────────────────────────────

  static const String teleprompterMovesWith = 'Moves with';
  static const String teleprompterVoice = 'Voice';
  static const String teleprompterPace = 'Pace';
  static const String teleprompterButton = 'Button';
  static const String teleprompterVoiceHint =
      'Each word lights up as you read or sing it (speech stays on your '
      'phone). Halo button: press to skip a line, hold to finish.';
  static const String teleprompterPaceHint =
      'Scrolls by itself at the speed below. Halo button: press to pause or '
      'resume, hold to finish.';
  static const String teleprompterButtonHint =
      'Halo button: press for the next line, hold to finish.';
  static const String teleprompterAutoClose =
      'Ends at the last word, or by itself after a minute with no reading '
      '(no press in Button mode, or paused). Run it when you are ready.';
  static const String teleprompterNoVoice =
      'This phone cannot follow your voice, so it scrolls at the speed below.';
  static String teleprompterStartSpeed(int wpm) =>
      'Starting speed · $wpm words a minute';
  static String teleprompterSpeed(int wpm) => 'Speed · $wpm words a minute';
  static const String teleprompterTextSize = 'Text size';
  static String teleprompterLines(int rows) => 'Lines on screen · $rows';
  static String teleprompterPerLine(int cols) =>
      'About $cols letters fit on a line';
  static const String teleprompterTry = 'Try on glasses';
  static const String teleprompterTrying = 'Showing on glasses…';
  static const String teleprompterConnectToTry = 'Connect Halo to try it';
  static const String teleprompterKeep = 'Keep the text on Halo at the end';
  static const String teleprompterLiveLabel = 'Teleprompter text';
  static const String teleprompterButtonsHelp =
      'Halo button: press for the next line (pause in Pace), hold to finish.';
  static String teleprompterClosingIn(int seconds) =>
      'No reading for a while. Closing in $seconds s.';
  static const String teleprompterKeepGoing = 'Keep going';
  static String teleprompterCut(int words) =>
      'Long text: showing the first $words words.';
  static String teleprompterNoVoiceRun(int wpm) =>
      'This phone cannot follow your voice, so it scrolls at $wpm words a '
      'minute.';
  static String teleprompterModelNotReady(int wpm) =>
      'The speech model is still getting ready, so it scrolls at $wpm words '
      'a minute.';
  static const String teleprompterOnHalo = 'Also on your glasses.';
  static const String teleprompterOnPhone =
      'Showing here because Halo is not connected.';
  static const String teleprompterNextLine = 'Next line';
  static const String teleprompterPause = 'Pause';
  static const String teleprompterResume = 'Resume';
  static const String teleprompterFinish = 'Finish';
  static const String teleprompterSample =
      'Your words show here. The blue word follows you as you read, and the '
      'lines move up as you go.';
  static const String ttsSkippedPhoneCall =
      'Voice is in use by a phone call — program TTS skipped.';

  // ── What a step uses (editor list) ─────────────────────────────────────────

  static const String stepUsesText = 'Text';
  static const String stepUsesImage = 'Photo';
  static const String stepUsesAudio = 'Sound';

  /// e.g. "Photo from step 1".
  static String stepUsesFrom(String kind, int stepNumber) =>
      '$kind from step $stepNumber';

  // ── Error helper bottom sheet ──────────────────────────────────────────────

  static const String errorHelperTitle = 'This step needs attention';
  static const String errorHelperFallbackSubtitle =
      'Tap the step to open and fix it.';
  static const String errorHelperFallbackBody =
      'Open this step and check all required fields are filled in correctly.';
  static const String errorHelperGotIt = 'Got it';

  /// Pluralised subtitle shown when there are one or more guidance items.
  static String errorHelperItemCount(int count) =>
      '$count thing${count > 1 ? 's' : ''} to fix';
}
