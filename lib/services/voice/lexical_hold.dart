/// Lexical end-of-turn veto. Mirrors TheStage AppleSDK
/// `examples/voice_assistant/lib/lexical_hold.dart`; keep the tables in sync
/// with it (formatter off so they stay diffable). Noa-only: [_noaWhClosers].
///
/// Whisper's speculative transcript at a pause reliably carries the last
/// word the user said, but its punctuation is meaningless there ("to fly
/// to." / "capital of um?") — so the signal is the trailing TOKENS, never
/// the punctuation. A transcript that ends in a way that cannot close an
/// English request (a preposition awaiting its object, a modal awaiting
/// its verb, a question word with nothing after it, a filler) is not a
/// finished turn, whatever the acoustic model says; the session keeps
/// listening for a short lexical floor instead of committing.
///
/// Rules are written over WORD CLASSES and small grammar patterns rather
/// than lists of exact phrases, so a new phrasing of a known pattern is
/// covered without a new entry:
///
///  1. trailing softeners ("please", "just", "maybe", "really", "though",
///     "also", …) are stripped first, so "could you please" is judged as
///     "could you" and "turn it off please" as "turn it off";
///  2. a hesitation filler, an open-class tail (preposition, conjunction,
///     determiner) or a dangling contraction ("it's", "I'm", "what's")
///     holds;
///  3. an auxiliary with its subject but no verb holds ("could you",
///     "I was wondering if, is it", "is there"); an auxiliary + subject +
///     transitive verb with no object holds ("can you make", "do you
///     have");
///  4. "to" + transitive verb with no object holds ("to send");
///  5. a trailing question word holds ("tell me a bit how"), except as a
///     bare echo ("How?", "And why?") or closing a complete phrase ("tell
///     me why", "you know what", "no idea where", "for what");
///  6. first-person desire without its object holds ("I want", "I'd
///     like", "I was wondering", "I mean"), unless it closes a relative
///     clause ("that's all I need", "you know what I mean");
///  7. a setup clause ending in a copula holds ("the question is", "my
///     name is", "what time is", "all I need is").
///
/// Every rule has its inverse checked: a question whose object IS the
/// question word is complete ("what do you want to watch", "what can you
/// make", "what is it", "where are you from", "what's it for"), an echo
/// question is complete ("Is it?", "Do you?", "How much?"), and
/// sentence-final "though", "as well", "another", "a while", "his",
/// "sort of", "good to know", "not that I know of" are complete.
///
/// Precision over recall: a wrong hold costs the user the whole lexical
/// floor on a finished turn, a missed hold costs nothing new. Anything
/// genuinely ambiguous releases. `test/lexical_hold_corpus_test.dart`
/// asserts zero holds over a corpus of complete requests and a hold on
/// every labelled cut-off.
///
/// Pure Dart; English only. Unknown language → never holds.
library;

// dart format off
// ---------------------------------------------------------------------------
// Word classes (en)
// ---------------------------------------------------------------------------

/// Hesitation vocalisations. Always a hold as the last token.
const Set<String> _fillers = {
  'um', 'umm', 'ummm', 'uh', 'uhh', 'uhm', 'er', 'err', 'erm', 'hmm',
  'hmmm', 'hm', 'mm', 'mmm', 'ah', 'eh', 'soo', 'sooo',
};

/// Sentence-final softeners that carry no completion signal of their own.
/// Stripped from the tail before the rules run; the word BEFORE them is
/// judged ("could you please" → "could you", "turn it off please" →
/// "turn it off"). A transcript made only of softeners releases.
/// "now" / "then" / "too" are not here: "how about now", "okay then",
/// "I'm wondering too" are complete and would be mis-judged stripped.
const Set<String> _softeners = {
  'please', 'just', 'maybe', 'really', 'actually', 'basically', 'honestly',
  'perhaps', 'also', 'though', 'anyway', 'again', 'kinda', 'sorta',
};

/// Tokens that are not content when counting "is there anything before
/// this" — lead-ins, reactions and fillers.
const Set<String> _leadIns = {
  'yes', 'yeah', 'yep', 'no', 'nope', 'oh', 'okay', 'ok', 'so', 'well',
  'and', 'but', 'or', 'right', 'really', 'hey', 'hi', 'hello', 'wait',
  'now', 'then', 'alright', 'like', 'basically', 'actually', 'anyway',
  'also', 'please', 'just', 'sorry', ..._fillers,
};

/// Open-class tails: a word in this set essentially never ends a request
/// to an assistant. Exceptions are handled in [_tailRelease]. Words that
/// do end sentences are deliberately absent: "though", "another",
/// "along", "across", "besides", "near", "against", "before", "after".
const Set<String> _tails = {
  // prepositions that demand an object
  'to', 'of', 'for', 'from', 'about', 'into', 'onto', 'than', 'between',
  'towards', 'toward', 'under', 'until', 'during', 'via', 'per', 'versus',
  'regarding', 'without', 'within', 'among', 'beside', 'despite', 'except',
  'upon', 'unlike', 'with', 'at', 'as', 'concerning',
  // conjunctions / subordinators
  'and', 'or', 'but', 'nor', 'because', 'if', 'when', 'while', 'whether',
  'unless', 'although', 'since', 'whereas', 'plus', 'minus',
  // determiners and possessives that cannot end a sentence
  'the', 'a', 'an', 'my', 'your', 'his', 'their', 'our', 'its', 'every',
  // contracted intentions
  'gonna', 'wanna', 'gotta',
};

/// Prepositions a wh-question may strand at the end ("what is it for").
const Set<String> _strandable = {
  'for', 'from', 'about', 'with', 'at', 'of', 'to',
};

/// Right before a stranded preposition in a wh-question, these mark the
/// question word as the preposition's object (complete): "what are you
/// talking about", "where are you from", "what's it for".
const Set<String> _strandReleasers = {
  'it', 'this', 'that', 'them', 'him', 'her', 'you', 'me', 'us', 'these',
  'those', 'there', 'here', 'talking', 'talk', 'looking', 'look', 'waiting',
  'wait', 'made', 'come', 'coming', 'been', 'interested', 'go', 'going',
};

/// For "to" only pronoun objects strand ("who did you send it to"); a verb
/// before "to" is an infinitive waiting for its verb ("what are you going
/// to"). "where are you going to" is the one complete verb form.
const Set<String> _strandReleasersTo = {
  'it', 'this', 'that', 'them', 'him', 'her', 'you', 'me', 'us', 'these',
  'those',
};

/// Dangling contractions: a pronoun/question word fused with its
/// auxiliary and nothing after it. "don't" / "can't" / "won't" / "isn't"
/// are NOT here ("Please don't.", "I can't.", "It isn't." are complete).
const Set<String> _contractionTails = {
  "it's", "there's", "here's", "he's", "she's", "they're", "we're",
  "you're", "i'm", "that's", "what's", "where's", "who's", "how's",
  "when's", "why's", "let's", "i've", "we've", "you've", "they've", "i'll",
  "we'll", "you'll", "it'll", "he'll", "she'll", "they'll", "there'll",
  "that'll", "i'd", "we'd", "you'd", "he'd", "she'd", "they'd",
};

const Set<String> _modals = {
  'can', 'could', 'would', 'will', 'shall', 'should', 'may', 'might', 'must',
  "can't", "couldn't", "wouldn't", "won't", "shouldn't",
};

/// do-support and have-auxiliaries (hold with a subject, no verb).
const Set<String> _doAux = {
  'do', 'does', 'did', "don't", "doesn't", "didn't",
};
const Set<String> _haveAux = {
  'have', 'has', 'had', "haven't", "hasn't", "hadn't",
};

/// Copulas: "what is it" is a complete question, "the question is, is it"
/// is not.
const Set<String> _copulas = {
  'is', 'are', 'am', 'was', 'were', "isn't", "aren't", "wasn't", "weren't",
};

const Set<String> _subjects = {
  'you', 'i', 'we', 'they', 'he', 'she', 'it', 'this', 'that', 'there',
  'one', 'someone', 'somebody', 'anyone', 'anybody',
};

/// Subjects that, after do/have/a modal, are far more often OBJECTS of a
/// main verb or an echo ("do it", "have one", "did that", "would it?").
const Set<String> _objectLikeSubjects = {'it', 'this', 'that', 'one'};

/// Question words.
const Set<String> _wh = {
  'what', 'why', 'how', 'when', 'where', 'which', 'who', 'whom', 'whose',
};

/// Question words that stand for the missing OBJECT: a question built on
/// them is complete without one ("what can you make"). "how / why / when
/// / where" are adverbial — the object is still missing ("how do I get").
const Set<String> _objectWh = {'what', 'which', 'who', 'whom', 'whatever'};

const Set<String> _whContractions = {
  "what's", "where's", "who's", "how's", "when's", "why's",
};

/// "how" + degree word: "how much", "how long" (hold after content, echo
/// alone).
const Set<String> _howDegree = {
  'much', 'many', 'long', 'far', 'old', 'often', 'big', 'soon', 'late',
  'early', 'high', 'tall', 'heavy', 'fast', 'hot', 'cold', 'close',
};

/// Right before a trailing question word, these make the phrase complete:
/// "you know what", "no idea where", "find out how". "me" is handled
/// separately: "tell me why" closes, "call me when" does not.
const Set<String> _whReleasers = {
  'know', 'knows', 'knew', 'wonder', 'wondering', 'wondered', 'guess',
  'sure', 'matter', 'matters', 'care', 'idea', 'remember', 'forget', 'see',
  'understand', 'explain', 'ask', 'asked', 'tell', 'told', 'decide',
  'decided', 'figure', 'question', 'learn', 'learned', 'discover', 'find',
  'found', 'out',
};

/// `VERB me <question word>` that is a complete request ("tell me why",
/// "show me how"); "call me when" / "remind me where" are not.
const Set<String> _tellMeVerbs = {
  'tell', 'told', 'show', 'ask', 'asked', 'teach', 'explain',
};

/// Prepositions before a question word release only the echo forms ("for
/// what", "since when"); "in which" / "for how" are still open.
const Set<String> _whPrepReleasers = {
  'of', 'for', 'with', 'to', 'by', 'since', 'until', 'till', 'from',
};

/// Transitive verbs for "aux + subject + verb": with nothing after them
/// the object is missing ("can you make", "do you have"). Verbs that are
/// natural as the last word of a question ("can you help", "could you
/// stop", "can you see", "do you know", "can you explain", "can we meet")
/// are deliberately absent.
const Set<String> _transitive = {
  'have', 'want', 'need', 'get', 'find', 'make', 'give', 'send', 'tell',
  'show', 'set', 'play', 'call', 'book', 'order', 'turn', 'add', 'remove',
  'open', 'search', 'put', 'take', 'bring', 'buy', 'schedule', 'remind',
  'recommend', 'suggest', 'define', 'describe', 'create', 'delete',
  'change', 'update', 'text', 'email', 'message', 'use', 'fix', 'calculate',
  'compute', 'say', 'spell', 'pronounce', 'teach', 'like', 'do', 'mean',
  'learn', 'avoid',
};

/// Verbs after "to" that are waiting for an object ("I want to send",
/// "I'd like to know"). "to do" / "to go" / "to eat" / "to help" close an
/// infinitive on their own and are absent.
const Set<String> _toVerbs = {
  'have', 'want', 'need', 'get', 'find', 'make', 'give', 'send', 'tell',
  'show', 'set', 'play', 'call', 'book', 'order', 'turn', 'add', 'remove',
  'open', 'search', 'put', 'take', 'bring', 'buy', 'schedule', 'remind',
  'recommend', 'suggest', 'define', 'describe', 'create', 'delete',
  'change', 'update', 'text', 'email', 'message', 'use', 'fix', 'calculate',
  'compute', 'say', 'spell', 'pronounce', 'teach', 'learn', 'avoid', 'know',
  'see', 'ask', 'understand', 'read', 'write', 'check', 'cancel',
  'translate', 'convert', 'summarize', 'summarise', 'choose', 'pick', 'meet',
  'watch', 'move', 'fly', 'visit', 'hear',
};

/// Adjective + "to" + verb is a complete predicate ("good to know", "nice
/// to meet", "hard to say", "happy to help").
const Set<String> _adjectivesBeforeTo = {
  'good', 'nice', 'great', 'glad', 'happy', 'hard', 'easy', 'difficult',
  'impossible', 'able', 'ready', 'free', 'welcome', 'sure', 'pleased',
  'lovely', 'interesting', 'important', 'fun', 'okay', 'fine', 'enough',
  'amazing', 'awesome', 'cool', 'wonderful',
};

/// Forms of "get" before "to know" ("hard to get to know").
const Set<String> _getForms = {'get', 'gets', 'got', 'getting', 'gotten'};

/// Nouns that, right before a trailing copula, open a setup clause ("the
/// question is", "my name is", "the address is").
const Set<String> _setupNouns = {
  'question', 'problem', 'thing', 'point', 'reason', 'issue', 'idea',
  'answer', 'plan', 'situation', 'truth', 'fact', 'difference', 'trouble',
  'goal', 'topic', 'subject', 'task', 'name', 'address', 'number',
  'password', 'code', 'date', 'title', 'email', 'word', 'phrase', 'message',
};

/// Before "I want" / "you need" / "I mean" these open a relative clause —
/// the verb is then the END of a complete sentence ("that's all I need",
/// "do what you want", "if you want", "you know what I mean").
const Set<String> _relativeMarkers = {
  'what', 'that', 'all', 'everything', 'anything', 'something', 'whatever',
  'which', 'if', 'know', 'think', 'thing', 'things', 'than', 'as', 'more',
  'whenever', 'however', 'wherever', 'where', 'when', 'like',
};

/// Whole-utterance tokens that hold only when they are the entire
/// transcript so far ("So," / "Well," / "Actually," as a lead-in) — as
/// sentence endings they are legitimate ("I think so", "I'm not feeling
/// well"). "Okay." / "Yeah." / "Then." alone are complete and NOT here.
const Set<String> _holdAlone = {
  'so', 'well', 'actually', 'basically', 'also', 'and', 'but', 'because',
  'like',
};

/// Fixed 2–3 token phrases that hold regardless of the last word alone:
/// thinking aloud, self-corrections, "VERB me" waiting for its content,
/// and the few conjunction phrases whose last word is a legitimate ending
/// on its own ("even though", "as soon").
const Set<String> _holdPhrases = {
  // thinking aloud / lead-ins
  'let me think', 'let me see', 'let me check', 'lemme think', 'let me',
  "let's see", "let's think", 'okay so', 'ok so', 'and so', 'well so',
  'alright so', 'right so', 'you know',
  // self-corrections
  'oh wait', 'actually no', 'no wait', 'wait no', 'hold on', 'hang on',
  // list / sequence openers
  'and then', 'or maybe', 'first of all', 'number one', 'as well as',
  'even though', 'as though', 'as soon', 'as long', 'so that', 'such as',
  'in order', 'instead of',
  // "VERB me" waiting for its content ("remind me", "show me")
  'remind me', 'tell me', 'show me', 'give me', 'send me', 'get me',
  'find me', 'book me', 'order me', 'make me', 'bring me', 'wake me',
  'set me',
  // "VERB some" ("play some")
  'play some',
};

/// Hedges that are a complete answer alone ("Sort of.") but a lead-in
/// after content ("I kind of").
const Set<String> _hedgePhrases = {'kind of', 'sort of'};

// dart format on

final RegExp _nonWord = RegExp(r"[^a-z0-9']+");
final RegExp _edgeApostrophes = RegExp(r"^'+|'+$");

List<String> _tokenize(String text) => text
    .toLowerCase()
    .replaceAll('’', "'")
    .split(_nonWord)
    .map((t) => t.replaceAll(_edgeApostrophes, ''))
    .where((t) => t.isNotEmpty)
    .toList();

/// Last [n] lowercase word tokens of [text], punctuation stripped.
List<String> trailingTokens(String text, {int n = 2}) {
  final tokens = _tokenize(text);
  if (tokens.length <= n) {
    return tokens;
  }
  return tokens.sublist(tokens.length - n);
}

/// True when [text] ends in a way that cannot be a finished turn.
bool lexicalHold(String text, {String language = 'en'}) =>
    lexicalHoldReason(text, language: language) != null;

/// Why [text] holds (a short rule tag, for logs and replay), or `null`
/// when it releases. The tag carries `+softener` when the rule matched
/// only after trailing softeners were stripped.
String? lexicalHoldReason(String text, {String language = 'en'}) {
  if (language.toLowerCase() != 'en') {
    return null;
  }
  final tokens = _tokenize(text);
  if (tokens.isEmpty) {
    return null;
  }

  final raw = _check(tokens);
  if (raw != null) {
    return raw;
  }

  final stripped = _stripSofteners(tokens);
  if (stripped.length == tokens.length || stripped.isEmpty) {
    return null;
  }
  final r = _check(stripped);
  return r == null ? null : '$r+softener';
}

List<String> _stripSofteners(List<String> tokens) {
  var end = tokens.length;
  while (end > 0 && _softeners.contains(tokens[end - 1])) {
    end--;
  }
  return tokens.sublist(0, end);
}

/// Number of content tokens in `tokens[0, end)` — lead-ins and fillers do
/// not count.
int _contentBefore(List<String> tokens, int end) {
  var n = 0;
  for (var i = 0; i < end && i < tokens.length; i++) {
    if (!_leadIns.contains(tokens[i])) {
      n++;
    }
  }
  return n;
}

/// Index of the first content token, or -1.
int _firstContent(List<String> tokens) {
  for (var i = 0; i < tokens.length; i++) {
    if (!_leadIns.contains(tokens[i])) {
      return i;
    }
  }
  return -1;
}

bool _isAuxLike(String t) =>
    _modals.contains(t) ||
    _doAux.contains(t) ||
    _haveAux.contains(t) ||
    _copulas.contains(t);

bool _isObjectWhToken(String t) =>
    _objectWh.contains(t) ||
    (_whContractions.contains(t) &&
        _objectWh.contains(t.substring(0, t.length - 2)));

/// True when the transcript is a direct question built on a question
/// word: the question word (or its contraction) is followed by an
/// auxiliary within two tokens ("what time is this for").
/// [objectOnly] restricts to [_objectWh].
bool _isWhQuestion(List<String> tokens, {bool objectOnly = false}) {
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (_whContractions.contains(t)) {
      if (!objectOnly || _isObjectWhToken(t)) {
        return true;
      }
      continue;
    }
    if (!_wh.contains(t)) {
      continue;
    }
    if (objectOnly && !_objectWh.contains(t)) {
      continue;
    }
    for (var j = i + 1; j <= i + 2 && j < tokens.length; j++) {
      if (_isAuxLike(tokens[j])) {
        return true;
      }
    }
  }
  return false;
}

/// Is there an object question word in `tokens[from - 3, from)`.
bool _objectWhBefore(List<String> tokens, int from) {
  for (var i = from - 1; i >= 0 && i >= from - 3; i--) {
    final t = tokens[i];
    if (_isObjectWhToken(t)) {
      return true;
    }
    // "how much do I need" — the degree phrase is the object.
    if (_howDegree.contains(t) && i > 0 && tokens[i - 1] == 'how') {
      return true;
    }
  }
  return false;
}

/// Is there any question word in `tokens[from - 3, from)`.
bool _anyWhBefore(List<String> tokens, int from) {
  for (var i = from - 1; i >= 0 && i >= from - 3; i--) {
    final t = tokens[i];
    if (_wh.contains(t) || _whContractions.contains(t)) {
      return true;
    }
  }
  return false;
}

String? _check(List<String> t) {
  final n = t.length;
  final last = t[n - 1];
  final prev = n >= 2 ? t[n - 2] : null;
  final prev2 = n >= 3 ? t[n - 3] : null;

  // 1. Hesitation.
  if (_fillers.contains(last)) {
    return 'filler';
  }

  // 2. Lead-in alone ("So," / "Well," / "Actually,").
  if (_holdAlone.contains(last) &&
      _contentBefore(t, n - 1) == 0 &&
      !(last == 'so' && prev == 'like')) {
    return 'alone';
  }

  // 3. Fixed phrases (self-corrections, "remind me", "even though").
  if (prev != null) {
    final bigram = '$prev $last';
    if (_holdPhrases.contains(bigram) && !_phraseRelease(t, bigram)) {
      return 'phrase';
    }
    if (_hedgePhrases.contains(bigram) && _contentBefore(t, n - 2) > 0) {
      return 'phrase';
    }
  }
  if (prev2 != null && _holdPhrases.contains('$prev2 $prev $last')) {
    return 'phrase';
  }

  // 4. Dangling contraction ("it's", "I'm", "what's", "let's").
  if (_contractionTails.contains(last)) {
    return 'contraction';
  }

  // 5. Trailing question word. Decisive: "when" / "where" / "which" /
  // "who" are also conjunction tails, and the echo / "tell me why"
  // exceptions must win over that.
  if (_wh.contains(last)) {
    return _whTail(t, last, prev);
  }
  // "how much" / "how long": the degree word is the tail.
  if (prev == 'how' && _howDegree.contains(last)) {
    if (_contentBefore(t, n - 2) == 0) {
      // "How much?"
      return null;
    }
    if (prev2 != null && _whReleasers.contains(prev2)) {
      return null;
    }
    return 'wh-degree';
  }

  // 6. Open-class tails, with their exceptions.
  if (_tails.contains(last) && !_tailRelease(t, last, prev)) {
    return 'tail:$last';
  }

  // 7. Auxiliary + subject, no verb.
  if (prev != null && _subjects.contains(last)) {
    final r = _auxSubject(t, prev, last);
    if (r != null) {
      return r;
    }
  }

  // 8. Auxiliary + subject + transitive verb, no object.
  if (n >= 3 &&
      (_modals.contains(t[n - 3]) || _doAux.contains(t[n - 3])) &&
      _subjects.contains(prev) &&
      !_objectLikeSubjects.contains(prev) &&
      _transitive.contains(last) &&
      !_objectWhBefore(t, n - 3)) {
    return 'aux-subject-verb';
  }

  // 9. "to" + transitive verb, no object.
  if (prev == 'to' && _toVerbs.contains(last)) {
    final afterObjectWh = prev2 != null && _objectWh.contains(prev2);
    final adjective = prev2 != null && _adjectivesBeforeTo.contains(prev2);
    // "get to know" is a complete phrase, not "to know" waiting for an object.
    final getToKnow = last == 'know' && _getForms.contains(prev2);
    if (!afterObjectWh &&
        !adjective &&
        !getToKnow &&
        !_isWhQuestion(t, objectOnly: true)) {
      return 'to-verb';
    }
  }
  // "going to be", "it will be", "I'll be" — the predicate is missing.
  if (last == 'be' &&
      const {
        'to',
        'will',
        'gonna',
        "i'll",
        "it'll",
        "we'll",
        "you'll",
        "they'll",
        "he'll",
        "she'll",
        "there'll",
        "that'll",
      }.contains(prev)) {
    return 'be';
  }

  // 10. First-person desire without its object.
  if (prev != null) {
    final r = _desire(t, prev, last, prev2);
    if (r != null) {
      return r;
    }
  }

  // 11. Setup clause ending in a copula.
  if (const {'is', 'are', 'was', 'were'}.contains(last) && prev != null) {
    if (_setupNouns.contains(prev)) {
      return 'setup';
    }
    final first = _firstContent(t);
    if (first >= 0 &&
        first < n - 1 &&
        (_wh.contains(t[first]) ||
            t[first] == 'all' ||
            t[first] == 'everything')) {
      return 'cleft';
    }
  }

  return null;
}

/// Exceptions to the fixed phrases. True = release.
bool _phraseRelease(List<String> t, String bigram) {
  final n = t.length;
  final prev2 = n >= 3 ? t[n - 3] : null;
  switch (bigram) {
    case 'you know':
      // "do you know?" is a question, not the filler.
      return prev2 != null && _doAux.contains(prev2);
    case 'tell me':
      // "you tell me." — but "can you tell me" is still waiting.
      return prev2 == 'you' && (n == 3 || !_isAuxLike(t[n - 4]));
  }
  return false;
}

String? _whTail(List<String> t, String last, String? prev) {
  final n = t.length;
  // Bare echo: "How?", "And why?", "So what?", "Sorry, what?".
  if (_contentBefore(t, n - 1) == 0) {
    return null;
  }
  if (prev != null) {
    if (prev == 'me') {
      // "tell me why" / "show me how" close; "call me when" / "text me
      // where" are waiting for the clause.
      final prev2 = n >= 3 ? t[n - 3] : null;
      return prev2 != null && _tellMeVerbs.contains(prev2) ? null : 'wh';
    }
    if (_noaWhClosers.contains('$prev $last')) {
      return null;
    }
    if (_whPrepReleasers.contains(prev)) {
      // "for what", "since when" are echoes; "in which", "for how" are not.
      if (last != 'how' && last != 'which') {
        return null;
      }
    } else if (_whReleasers.contains(prev)) {
      return null; // "tell me why", "you know what", "no idea where"
    }
  }
  return 'wh';
}

/// Noa-only: a trailing question word after "that's" or a joining conjunction
/// closes the request ("That's why.", "Which one is better and why?").
const Set<String> _noaWhClosers = {
  "that's why",
  'thats why',
  'so what',
  'and why',
  'and how',
  'and what',
  'but why',
  'but how',
  'or what',
};

/// Exceptions to the open-class tails. True = release.
bool _tailRelease(List<String> t, String last, String? prev) {
  final n = t.length;
  if (prev == null) {
    // "His." as an answer
    return last == 'his';
  }
  switch (last) {
    case 'while':
      return prev == 'a'; // "wait a while"
    case 'since':
      return prev == 'ever'; // "ever since"
    case 'his':
      return const {
        'is',
        'was',
        'are',
        'were',
        "it's",
        "that's",
        'it',
        'this',
        'that',
      }.contains(prev); // "it's his", "is it his"
    case 'between':
      return prev == 'in'; // "in between"
    case 'if':
      return prev == 'as'; // "as if"
    case 'of':
      if (prev == 'know' && t.contains('that')) {
        // "not that I know of"
        return true;
      }
      if (_hedgePhrases.contains('$prev of') && _contentBefore(t, n - 2) == 0) {
        return true; // "Sort of."
      }
    case 'with':
      if (prev == 'come') {
        // "come with"
        return true;
      }
    case 'a':
      return const {
        'grade',
        'plan',
        'type',
        'vitamin',
        'class',
        'option',
        'team',
        'side',
        'exhibit',
      }.contains(prev); // "plan A"
    case 'my':
      return prev == 'oh'; // "oh my"
  }
  // "What for?", "Where from?", "Who with?" — echo with a stranded
  // preposition and nothing else. "What about" / "How about" are open.
  if (_strandable.contains(last) &&
      last != 'about' &&
      _wh.contains(prev) &&
      _contentBefore(t, n - 2) == 0) {
    return true;
  }
  if (last == 'to' && prev == 'where') {
    // "Where to?"
    return true;
  }
  // Stranded preposition in a question whose object is the question
  // word: "what are you talking about", "where are you from".
  if (_strandable.contains(last) && _isWhQuestion(t)) {
    if (last == 'to') {
      if (_strandReleasersTo.contains(prev)) {
        return true;
      }
      // "where are you going to" is complete; "what are you going to"
      // is not.
      if ((prev == 'going' || prev == 'go') && t.contains('where')) {
        return true;
      }
    } else if (_strandReleasers.contains(prev)) {
      return true;
    }
  }
  return false;
}

String? _auxSubject(List<String> t, String aux, String subject) {
  final n = t.length;
  final contentBefore = _contentBefore(t, n - 2);
  if (_modals.contains(aux)) {
    // "Can you" / "Could I" start a request even as the whole utterance;
    // "Would it?" / "May I?" / "Shall we?" alone are complete.
    if (contentBefore == 0) {
      if (_objectLikeSubjects.contains(subject)) {
        return null;
      }
      if (aux == 'may' || aux == 'shall') {
        return null;
      }
    }
    return 'modal-subject';
  }
  if (_doAux.contains(aux) || _haveAux.contains(aux)) {
    if (_objectLikeSubjects.contains(subject)) {
      // "do it"
      return null;
    }
    if (contentBefore == 0) {
      // "Do you?" echo
      return null;
    }
    return 'aux-subject';
  }
  if (_copulas.contains(aux)) {
    if (_anyWhBefore(t, n - 2)) {
      // "what is it", "where are you"
      return null;
    }
    // Existential "is there" needs its noun even as the whole utterance.
    if (subject == 'there') {
      return 'copula-there';
    }
    if (contentBefore == 0) {
      // "Is it?"
      return null;
    }
    return 'copula-subject';
  }
  return null;
}

String? _desire(List<String> t, String prev, String last, String? prev2) {
  final n = t.length;
  const desireVerbs = {'want', 'need', 'wish', 'prefer', 'mean', 'meant'};
  const desireSubjects = {'i', 'we', 'you'};
  if (desireVerbs.contains(last) && desireSubjects.contains(prev)) {
    if (prev2 != null && _relativeMarkers.contains(prev2)) {
      return null;
    }
    if (_isWhQuestion(t, objectOnly: true)) {
      // "what do you want"
      return null;
    }
    if (_objectWhBefore(t, n - 2)) {
      // "how much do I need"
      return null;
    }
    return 'desire';
  }
  if (last == 'like' &&
      const {
        'would',
        "i'd",
        "we'd",
        "you'd",
        "he'd",
        "she'd",
        "they'd",
      }.contains(prev)) {
    if (_objectWhBefore(t, n - 2)) {
      // "what would you like"
      return null;
    }
    return 'would-like';
  }
  if (const {'wondering', 'thinking', 'hoping', 'planning'}.contains(last) &&
      const {'was', 'am', 'were', "i'm", "we're", 'm'}.contains(prev)) {
    if (_isWhQuestion(t)) {
      // "what are you thinking"
      return null;
    }
    return 'progressive';
  }
  if (last == 'wonder' && (prev == 'i' || prev == 'we')) {
    return 'desire';
  }
  return null;
}
