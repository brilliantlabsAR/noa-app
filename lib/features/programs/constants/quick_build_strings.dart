import 'package:noa/features/programs/models/quick_build_plan.dart';

/// Copy for the Quick / Studio choice and the Quick steps in the create sheet.
abstract final class QuickBuildStrings {
  QuickBuildStrings._();

  static const modeQuick = 'Quick';
  static const modeStudio = 'Studio';
  static const quickSubtitle = 'Answer three questions. Noa sets up the steps.';
  static const studioSubtitle = 'Set up every step yourself.';

  static const stepOf = 'STEP';
  static const inputTitle = 'What starts it?';
  static const taskTitle = 'What should Noa do?';
  static const taskHint = 'Say it like you would to a friend';
  static const taskTryLabel = 'Try one';
  static const outputTitle = 'Where does the answer go?';
  static const outputHint = 'Pick one or both.';
  static const readyTitle = 'Ready to make';
  static const readyIn = 'IN';
  static const readyDoes = 'DOES';
  static const readyOut = 'OUT';
  static const readyNote = 'You can change any step after.';
  static const nameLabel = 'App Name';
  static const nameHint = 'Give it a name';

  static const cancel = 'Cancel';
  static const back = 'Back';
  static const next = 'Next';
  static const make = 'Make it';

  static String inputLabel(QuickBuildInput input) => switch (input) {
    QuickBuildInput.haloPhoto => 'Take a photo',
    QuickBuildInput.voice => 'Listen to me',
    QuickBuildInput.phonePhoto => 'Pick a photo',
    QuickBuildInput.words => 'Just tap Run',
  };

  static String inputDetail(QuickBuildInput input) => switch (input) {
    QuickBuildInput.haloPhoto => "Halo's camera takes a picture",
    QuickBuildInput.voice => 'Halo, or your phone, records what you say',
    QuickBuildInput.phonePhoto => 'Choose one from your phone',
    QuickBuildInput.words => 'Noa works from your words alone',
  };

  static String outputLabel(QuickBuildOutput output) => switch (output) {
    QuickBuildOutput.halo => 'Show on Halo',
    QuickBuildOutput.speak => 'Say it out loud',
  };

  static String outputDetail(QuickBuildOutput output) => switch (output) {
    QuickBuildOutput.halo =>
      'The answer appears on the glasses, or your phone without them',
    QuickBuildOutput.speak => 'Noa reads the answer to you',
  };

  /// Example tasks that fit what starts the app.
  static List<String> taskExamples(QuickBuildInput input) => switch (input) {
    QuickBuildInput.haloPhoto => const [
      "Tell me what I'm looking at",
      'Read out any text you see',
      'Translate the sign into English',
    ],
    QuickBuildInput.voice => const [
      'Answer my question',
      'Translate what I said into Spanish',
      'Sum up what I said in one line',
    ],
    QuickBuildInput.phonePhoto => const [
      'Describe this photo',
      'What plant is this?',
      'Write a fun caption for it',
    ],
    QuickBuildInput.words => const [
      'Give me a fun fact',
      'Give me a short pep talk',
      'Suggest a quick stretch',
    ],
  };
}
