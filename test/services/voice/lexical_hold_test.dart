import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/lexical_hold.dart';

/// Rule-level tests: one case per rule and per exception, with the
/// expected reason tag. The broad corpus is in
/// `lexical_hold_corpus_test.dart`.
void main() {
  // Tails observed in the ElevenLabs corpus recordings: whisper's
  // punctuation is noise, the trailing word is the signal.
  const holds = <String, String>{
    'I want to fly to.': 'tail:to',
    'Can you remind me to call?': 'to-verb',
    "What's the capital of um?": 'filler',
    'I was wondering if um.': 'filler',
    'Add milk, eggs, bread and.': 'tail:and',
    'Tell me about.': 'tail:about',
    'Let me think': 'phrase',
    'Turn on the heating. Actually no,': 'phrase',
    'Hey, umm,': 'filler',
    'And then, sooo,': 'filler',
    'So': 'alone',
    'Okay so': 'alone',
    'Let me see': 'phrase',
    'How do you spell, uh': 'filler',
    "What's the difference between": 'tail:between',
    'Order a pizza for tonight, oh wait': 'phrase',
    'Is it going to rain in Amsterdam this weekend or': 'tail:or',
    // customer-reported cut-offs (Halo, 2026-10)
    "I'm fine, could you please": 'modal-subject+softener',
    'Fine, could you please?': 'modal-subject+softener',
    'Can you please tell me a bit how': 'wh',
    'like the new technology of': 'tail:of',
    // softener stripping
    'Can you just': 'modal-subject+softener',
    'Could you maybe': 'modal-subject+softener',
    'Thanks, could you also': 'modal-subject+softener',
    'Send it to, please': 'tail:to+softener',
    'I want to though': 'tail:to+softener',
    'And also': 'alone',
    // auxiliary + subject, no verb
    'Can you': 'modal-subject',
    'Could I': 'modal-subject',
    'Hi, can you': 'modal-subject',
    "I'm fine, do you": 'aux-subject',
    'I was wondering, is it': 'copula-subject',
    'The question is, is it': 'copula-subject',
    'Is there': 'copula-there',
    'Are there': 'copula-there',
    'Will there': 'modal-subject',
    // auxiliary + subject + transitive verb, no object
    'Can you make': 'aux-subject-verb',
    'Do you have': 'aux-subject-verb',
    'Could you find': 'aux-subject-verb',
    'Would you like': 'aux-subject-verb',
    'How do I get': 'aux-subject-verb',
    'Where can I buy': 'aux-subject-verb',
    'Why did you send': 'aux-subject-verb',
    'Do you want': 'aux-subject-verb',
    'Do you mean': 'aux-subject-verb',
    // "to" + transitive verb
    'I want to send': 'to-verb',
    "I'd like to know": 'to-verb',
    'I need to check': 'to-verb',
    'Remind me to buy': 'to-verb',
    'How to make': 'to-verb',
    'How to get': 'to-verb',
    // question word tails
    'Tell me the time and where': 'wh',
    'The question is who': 'wh',
    'What time and where': 'wh',
    'Call me when': 'wh',
    'Text me where': 'wh',
    'Remind me when': 'wh',
    'Tell me the price and how much': 'wh-degree',
    'In which': 'wh',
    'For how': 'wh',
    // first-person desire
    'I want': 'desire',
    'I need': 'desire',
    "I'd like": 'would-like',
    'I would like': 'would-like',
    'I was wondering': 'progressive',
    "I'm wondering": 'progressive',
    'I was thinking': 'progressive',
    'I wonder': 'desire',
    'I mean': 'desire',
    'Sorry, I meant': 'desire',
    'You mean': 'desire',
    'Hello, I need': 'desire',
    // contractions and copula setups
    "It's": 'contraction',
    "I'm": 'contraction',
    "What's": 'contraction',
    "Let's": 'contraction',
    "Here's": 'contraction',
    'The question is': 'setup',
    'My name is': 'setup',
    'The address is': 'setup',
    'What time is': 'cleft',
    'Where is': 'cleft',
    'All I need is': 'cleft',
    "It's going to be": 'be',
    'It will be': 'be',
    'The weather will be': 'be',
    // lead-ins and hedges after content
    'I kind of': 'phrase',
    "Let's see": 'phrase',
    "I'm gonna": 'tail:gonna',
    'Do you wanna': 'tail:wanna',
    'Even though': 'phrase',
    'As soon as': 'tail:as',
    'What about': 'tail:about',
    'How about': 'tail:about',
    'Plan B and': 'tail:and',
  };
  // Finished requests that MUST NOT be held — a wrong hold costs the
  // user the whole lexical floor. Each is the inverse of a rule above.
  const releases = [
    "What's the weather like in Berlin tomorrow?",
    'Set a timer for twelve minutes.',
    'Yes.',
    'Okay.',
    'I think so.',
    'I am not feeling well.',
    'The address is forty two Baker Street, apartment',
    'The address is 42.',
    'My number is 555123.',
    'Book a table for two tonight?',
    'Turn off the lights!',
    'Turn it on.',
    'What does it look like?',
    'So what do you think about that?',
    'What do you think?',
    'What about this?',
    'Here it is.',
    'Yes I will.',
    'I want more.',
    "Please don't.",
    'Start over.',
    "I don't know what to do.",
    'Send a message to Anna.',
    'Baker Street, Apartment.',
    'It in Tokyo?',
    // softeners: the word before them is judged
    'Turn it off please.',
    'Turn it off, please.',
    'Can you turn it off, please?',
    'Yes please.',
    'Please.',
    'Maybe.',
    'Again.',
    'Add eggs also.',
    'Okay then.',
    'How about now?',
    "I'm wondering too.",
    // echo questions
    'Is it?',
    'Do you?',
    'Does it?',
    'Have you?',
    'Would it?',
    'May I?',
    'Shall we?',
    'Really, is it?',
    'How?',
    'Why?',
    'And why?',
    'So what?',
    'Sorry, what?',
    'Which?',
    'How much?',
    'How many?',
    'What for?',
    'Where to?',
    'Where from?',
    'Since when?',
    // the question word is the object
    'What do you want to watch?',
    'What can you make?',
    'What can you do?',
    'What should I buy?',
    'Who should I call?',
    'Which one should I buy?',
    'What time should I set?',
    'What would you like?',
    'What do you want?',
    'What do you mean?',
    'Which do you like?',
    'How much do I need?',
    'What is it?',
    'Where is it?',
    'Where are you?',
    'How are you?',
    'Who is it?',
    'Why is that?',
    'How old is she?',
    'What time is it?',
    // stranded prepositions in a question
    'Where are you from?',
    'What are you talking about?',
    'What is this for?',
    "What's it for?",
    'What did you do that for?',
    'Who is it from?',
    'Who are you waiting for?',
    'What is it made of?',
    'What are you looking at?',
    'Who did you send it to?',
    'What time is it at?',
    'Where are you going to?',
    'What do you want to go with?',
    // complete phrases that end in a question word
    'Tell me why.',
    'Show me how.',
    'Tell me when.',
    'Let me know when.',
    "I don't know why.",
    'No idea why.',
    'I wonder why.',
    'Guess what.',
    'You tell me.',
    'Do you know?',
    'Like so.',
    'Come with.',
    'You know what.',
    'Figure out how.',
    'Find out why.',
    // relative clauses that end in a desire verb
    "That's all I need.",
    "That's what I want.",
    'Do what you want.',
    'Whatever you want.',
    'If you want.',
    'You know what I mean.',
    'I know what you mean.',
    "That's not what I meant.",
    "I'm not sure what you mean.",
    // sentence-final words that look like tails but are not
    "It's cold though.",
    "I'd like coffee as well.",
    'Me as well.',
    'As well.',
    'I want another.',
    'Give me another.',
    "It's his.",
    'That was his.',
    'Is it his?',
    'His.',
    'Wait a while.',
    'Ever since.',
    'In between.',
    'As if.',
    'Not that I know of.',
    'Oh my.',
    'Plan A.',
    'Sort of.',
    'Kind of.',
    'Good to know.',
    'Nice to meet you.',
    'Hard to say.',
    'Happy to help.',
    "It's pretty amazing to have.",
    "He's hard to get to know.",
    'We got to know each other. Took a while to get to know.',
    'Let it be.',
    "I'll be back.",
    'Good to go.',
    // auxiliaries that are the main verb
    'Do it.',
    'Just do it.',
    'Have one.',
    'Did that.',
    'I did.',
    'I do.',
    'I have.',
    'So do I.',
    'Yes I can.',
    "I can't.",
    'It is.',
    "It isn't.",
    'Here it is.',
    'It is what it is.',
    'Tell me what it is.',
    // verbs that close a question on their own
    'Can you help?',
    'Could you stop?',
    'Can you see it?',
    'Do you know?',
    'Do you understand?',
    'Can we meet?',
    'Can you explain?',
    'Can you hear me?',
    'Would you mind?',
    'Let me know.',
    'Call me.',
    'Text me.',
    'Help me.',
    'Wake me up.',
    'Set me up.',
    'Tell me more.',
    'Tell me a joke.',
    // misc complete answers
    'Thank you.',
    'No thanks.',
    'Not really.',
    'Of course not.',
    'Not at all.',
    'Me too.',
    'Me neither.',
    'Same here.',
    'Both.',
    'Neither.',
    'Each.',
    'Every day.',
    'Right now.',
    'Not now.',
    'Half past.',
    'Twenty to five.',
    'Hers.',
    "John's.",
    'Hello?',
    'Come again?',
    'Say again?',
    "I'm just looking.",
    'What are you thinking?',
    'What are you going to do?',
    "What's going on?",
    'When is it?',
    'Are you there?',
    'Is anyone there?',
    'Is that right?',
    'You there?',
    'Is there a pharmacy nearby?',
  ];

  holds.forEach((text, reason) {
    test('holds [$reason]: $text', () {
      expect(lexicalHoldReason(text), reason);
    });
  });
  for (final s in releases) {
    test('releases: $s', () {
      expect(lexicalHoldReason(s), isNull, reason: 'must not hold');
    });
  }

  test('unknown language never holds', () {
    expect(lexicalHold('I want to fly to', language: 'xx'), isFalse);
  });

  test('empty and punctuation-only text release', () {
    expect(lexicalHold(''), isFalse);
    expect(lexicalHold('...'), isFalse);
  });

  test('trailingTokens strips punctuation and lowercases', () {
    expect(trailingTokens('To fly TO.'), ['fly', 'to']);
    expect(trailingTokens("Don't."), ["don't"]);
    expect(trailingTokens('It’s fine'), ["it's", 'fine']);
  });

  // Noa addition: a lone question word cut off by a thinking pause.
  group('lone question word after earlier words', () {
    test('holds when Whisper split it into its own last sentence', () {
      expect(lexicalHold('Can you tell me a bit? How?'), isTrue);
      expect(lexicalHold('I was looking at the report. What?'), isTrue);
      expect(lexicalHold('Tell me about the supplier. Why'), isTrue);
    });

    test('a lone question word as the whole turn is a finished question', () {
      expect(lexicalHold('How?'), isFalse);
      expect(lexicalHold('What?'), isFalse);
      expect(lexicalHold('Why?'), isFalse);
    });

    test('holds a trailing question word inside the sentence', () {
      expect(
        lexicalHold(
          'Can you tell me bit more how it goes? '
          'And maybe can you please tell me bit how?',
        ),
        isTrue,
      );
      expect(lexicalHold('I wanted to ask you what'), isTrue);
    });

    test('complete endings release', () {
      expect(lexicalHold('Tell me why.'), isFalse);
      expect(lexicalHold('I understand. Tell me how.'), isFalse);
      expect(lexicalHold('Can you show me how?'), isFalse);
      expect(lexicalHold('I wonder why.'), isFalse);
      expect(lexicalHold('You know what?'), isFalse);
      expect(lexicalHold("That's why."), isFalse);
      expect(lexicalHold('Which one is better and why?'), isFalse);
      expect(lexicalHold('Okay but how?'), isFalse);
    });

    test('a question word before the last word releases', () {
      expect(lexicalHold('Can you tell me a bit more how it goes?'), isFalse);
    });
  });

  // Noa addition: a polite request cut before its verb.
  group('polite request ending', () {
    test('holds could / can / would / will you please', () {
      expect(lexicalHold('Fine, could you please?'), isTrue);
      expect(lexicalHold("I'm fine. Can you please"), isTrue);
      expect(lexicalHold('Would you please.'), isTrue);
      expect(lexicalHold('Okay, will you please?'), isTrue);
    });

    test('complete endings release', () {
      expect(lexicalHold('Do as you please.'), isFalse);
      expect(lexicalHold('Take whatever you please.'), isFalse);
      expect(lexicalHold('Yes please.'), isFalse);
      expect(lexicalHold('Could you please repeat that?'), isFalse);
    });
  });
}
