import 'dart:ui';

const _perSentence = 8;
const _word = r"[\p{L}\p{M}\p{N}]+(?:[-'’][\p{L}\p{M}\p{N}]+)*";
final _words = RegExp(_word, unicode: true);
final _span = RegExp('^$_word(?:\\s+$_word)*\$', unicode: true);
final _sentenceEnd = RegExp(r'[.!?。！？]+$');
final _whitespace = RegExp(r'\s+');
final _articlesPattern = RegExp(r'\b(?:a|an|the)\b');

String pictureSentenceKey(String sentence) => sentence
    .trim()
    .replaceFirst(_sentenceEnd, '')
    .replaceAll(_whitespace, ' ')
    .trimRight()
    .toLowerCase();

List<String> picturePhraseCandidates(List<String> sentences, Locale locale) => {
  for (final sentence in sentences) ..._wordSpans(sentence, locale),
}.toList();

List<String> _wordSpans(String sentence, Locale locale) {
  final words = locale.languageCode == 'ja'
      ? _japaneseWords(sentence, locale)
      : [
          for (final word in _words.allMatches(sentence))
            TextRange(start: word.start, end: word.end),
        ];
  final fullSentence = sentence.trim().replaceFirst(_sentenceEnd, '').trim();
  final spans = <String>{
    for (final (start, end)
        in locale.languageCode == 'en'
            ? _englishPhrases(sentence, words)
            : _consecutiveWords(words.length))
      if (sentence.substring(words[start].start, words[end - 1].end)
          case final String text
          when text != fullSentence && _span.hasMatch(text))
        text,
  }.toList();
  if (spans.length <= _perSentence) return spans;
  // Keep options from across the sentence and from each span length.
  return [
    for (var i = 0; i < _perSentence; i++)
      spans[i * (spans.length - 1) ~/ (_perSentence - 1)],
  ];
}

Iterable<(int, int)> _consecutiveWords(int wordCount) sync* {
  for (final size in [2, 3, 4]) {
    for (var start = 0; start + size <= wordCount; start++) {
      yield (start, start + size);
    }
  }
}

// The scene descriptions use short clauses. These boundaries let us extract
// noun groups and positions while keeping the original text and hyphenation.
const _articles = {'a', 'an', 'the'};
const _prepositions = {
  'above',
  'across',
  'along',
  'around',
  'at',
  'behind',
  'below',
  'beside',
  'between',
  'by',
  'from',
  'in',
  'inside',
  'near',
  'of',
  'on',
  'outside',
  'over',
  'through',
  'to',
  'under',
  'with',
  'without',
};
const _clauseWords = {
  'and',
  'but',
  'or',
  'that',
  'there',
  'this',
  'these',
  'those',
  'it',
  'they',
  'am',
  'are',
  'is',
  'was',
  'were',
  'be',
  'been',
  'being',
  'can',
  'could',
  'has',
  'have',
  'had',
  'appear',
  'appears',
  'contain',
  'contains',
  'cover',
  'covers',
  'fill',
  'fills',
  'grow',
  'grows',
  'growing',
  'hang',
  'hangs',
  'hanging',
  'hold',
  'holds',
  'lean',
  'leans',
  'lie',
  'lies',
  'line',
  'lines',
  'list',
  'lists',
  'look',
  'looks',
  'move',
  'moves',
  'parked',
  'rest',
  'rests',
  'ride',
  'rides',
  'riding',
  'say',
  'says',
  'see',
  'seems',
  'show',
  'shows',
  'sit',
  'sits',
  'sitting',
  'stand',
  'stands',
  'standing',
  'walk',
  'walks',
  'walking',
  'wear',
  'wears',
};

Iterable<(int, int)> _englishPhrases(
  String sentence,
  List<TextRange> words,
) sync* {
  final keys = [
    for (final word in words)
      sentence.substring(word.start, word.end).toLowerCase(),
  ];
  bool boundary(int index) =>
      index == 0 ||
      sentence
          .substring(words[index - 1].end, words[index].start)
          .trim()
          .isNotEmpty;
  bool isStop(String key) =>
      _articles.contains(key) ||
      _prepositions.contains(key) ||
      _clauseWords.contains(key);

  int groupEnd(int start) {
    var end = start;
    if (end < keys.length && _articles.contains(keys[end])) end++;
    final bodyStart = end;
    while (end < keys.length &&
        !isStop(keys[end]) &&
        (end == start || !boundary(end))) {
      end++;
    }
    return end > bodyStart ? end : start;
  }

  for (var start = 0; start < words.length; start++) {
    final isPosition = _prepositions.contains(keys[start]);
    final isGroupStart =
        boundary(start) ||
        isStop(keys[start - 1]) ||
        _articles.contains(keys[start]);
    if (!isPosition && !isGroupStart) continue;
    final end = groupEnd(isPosition ? start + 1 : start);
    if (end - start >= 2 && end - start <= 7) yield (start, end);

    // Include an object with its describing prepositional phrase.
    if (!isPosition &&
        end > start &&
        end < keys.length &&
        _prepositions.contains(keys[end]) &&
        !boundary(end)) {
      final extended = groupEnd(end + 1);
      if (extended > end + 1 && extended - start <= 7) {
        yield (start, extended);
      }
    }
  }
}

List<TextRange> _japaneseWords(String sentence, Locale locale) {
  final builder = ParagraphBuilder(ParagraphStyle(locale: locale))
    ..addText(sentence);
  final paragraph = builder.build()
    ..layout(const ParagraphConstraints(width: 800));
  try {
    final words = <TextRange>[];
    for (var offset = 0; offset < sentence.length;) {
      final range = paragraph.getWordBoundary(TextPosition(offset: offset));
      if (range.end <= offset) {
        offset++;
        continue;
      }
      if (_span.hasMatch(sentence.substring(range.start, range.end))) {
        words.add(range);
      }
      offset = range.end;
    }
    return words;
  } finally {
    paragraph.dispose();
  }
}

Future<Map<String, String>> selectPicturePhrases(
  List<String> candidates, {
  required Locale locale,
  required Future<List<Object?>> Function(
    Map<String, String> options,
    int count,
    List<String> accepted,
  )
  select,
}) async {
  const target = 3;
  final options = {
    for (var i = 0; i < candidates.length && i < 26; i++)
      String.fromCharCode(65 + i): candidates[i],
  };
  final accepted = <String, String>{};
  for (var attempt = 0; attempt < 3 && options.isNotEmpty; attempt++) {
    final count = attempt == 0 ? options.length.clamp(1, target) : 1;
    final List<Object?> ids;
    try {
      ids = await select(Map.of(options), count, accepted.values.toList());
    } on FormatException {
      continue;
    }
    for (final id in ids.take(count)) {
      if (id is! String || !options.containsKey(id)) continue;
      final phrase = options[id]!;
      accepted[id] = phrase;
      options.removeWhere((_, option) => _overlaps(phrase, option, locale));
    }
    if (accepted.length == target) break;
  }
  return accepted;
}

bool _overlaps(String first, String second, Locale locale) {
  String normalize(String text) {
    var key = text.toLowerCase();
    if (locale.languageCode == 'en') {
      key = key.replaceAll(_articlesPattern, ' ');
    }
    key = key.replaceAll(_whitespace, ' ').trim();
    return locale.languageCode == 'ja' ? key : ' $key ';
  }

  final a = normalize(first);
  final b = normalize(second);
  return a.contains(b) || b.contains(a);
}
