import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True once the user has started speaking into the current form-fill mic
/// (a story reply, an encounter answer…); false again when the next one
/// opens. It stays true after the reply is sent, so readers also check that
/// the mic is still listening: Story Mode shows a listening bubble on the
/// right only while both hold, like a Noa chat.
final formReplySpeechProvider = NotifierProvider<FormReplySpeech, bool>(
  FormReplySpeech.new,
);

class FormReplySpeech extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool heard) {
    if (state != heard) {
      state = heard;
    }
  }
}
