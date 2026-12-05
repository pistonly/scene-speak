import 'package:flutter/services.dart';

const _platform = MethodChannel('scene_speak/platform');
final _han = RegExp(r'\p{Script=Han}', unicode: true);
final _kana = RegExp(r'[\u3041-\u3096\u30a1-\u30fa\uff66-\uff9d]');
final _japanese = RegExp(
  r'\p{Script=Han}|[\u3041-\u3096\u30a1-\u30fa\u30fc\uff66-\uff9d]',
  unicode: true,
);
final _latinWord = RegExp(r'\p{Script=Latin}+', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);
final _clauses = RegExp(r'[.!?。！？;；()（）\n]+');
final _formatting = RegExp(r'[{}\x60]');
final _initialism = RegExp(r'^[A-Z]{2,5}$');
final _nameWord = RegExp(r'^[A-Z]\p{Script=Latin}*$', unicode: true);

bool isChineseStudyText(String text) =>
    !_formatting.hasMatch(text) && _keepsScript(text, _han, _nameWord);

Future<bool> isPracticeText(
  String text,
  String languageCode, {
  bool allowShort = false,
}) async {
  if (_formatting.hasMatch(text)) return false;
  if (languageCode == 'ja') {
    final usesJapanese =
        _keepsScript(text, _japanese, _initialism) &&
        (allowShort ||
            text
                .split(_clauses)
                .every(
                  (part) => !_japanese.hasMatch(part) || _kana.hasMatch(part),
                ));
    if (!usesJapanese) return false;
    final kanji = _han.allMatches(text).map((match) => match[0]!).join();
    return kanji.isEmpty ||
        await _platform.invokeMethod<bool>('isJapaneseKanji', kanji) == true;
  }
  final words = _latinWord.allMatches(text).length;
  if (words == 0 ||
      _letter
          .allMatches(text)
          .any((letter) => !_latinWord.hasMatch(letter[0]!))) {
    return false;
  }
  final languages = await Future.wait([
    for (final part in text.split(_clauses))
      if (_latinWord.hasMatch(part)) _dominantLanguage(part.trim()),
  ]);
  if (languages.any((code) => code != null && code != languageCode)) {
    return false;
  }
  // Very short phrases can share a spelling or contain a brand name.
  return languages.contains(languageCode) || (allowShort && words <= 3);
}

Future<List<String>> copiedEnglishStudyWords(
  String text,
  String original,
  String languageCode,
) async {
  if (languageCode != 'fr' && languageCode != 'es') return const [];
  final source = {
    for (final word in _latinWord.allMatches(original)) word[0]!.toLowerCase(),
  };
  final candidates = {
    for (final word in _latinWord.allMatches(text))
      if (word[0]!.toLowerCase() case final value
          when value.length >= 4 && source.contains(value))
        value,
  };
  final words = await Future.wait(
    candidates.map((word) async {
      final scores = await _languageScores(word);
      final english = scores['en'] ?? 0;
      final target = scores[languageCode] ?? 0;
      // Only check words copied from the source. A high margin avoids rejecting
      // shared spellings such as « route » or « restaurant » on a weak guess.
      return english >= 0.3 &&
              english >= target * 4 &&
              scores.values.every((score) => score <= english)
          ? word
          : null;
    }),
  );
  return words.nonNulls.toList();
}

Future<String?> _dominantLanguage(String text) async {
  final scores = await _languageScores(text);
  String? language;
  num confidence = 0.6;
  for (final entry in scores.entries) {
    if (entry.value >= confidence) {
      language = entry.key;
      confidence = entry.value;
    }
  }
  return language;
}

Future<Map<String, num>> _languageScores(String text) async {
  final scores = await _platform.invokeMapMethod<String, num>(
    'identifyStudyLanguage',
    text,
  );
  return {
    for (final entry in (scores ?? const <String, num>{}).entries)
      if (entry.key != 'und') entry.key.split('-').first: entry.value,
  };
}

bool _keepsScript(String text, RegExp script, RegExp allowedLatinWord) {
  final characters = script.allMatches(text).length;
  final latinWords = _latinWord.allMatches(text).toList();
  if (characters == 0 ||
      latinWords.length > characters ||
      latinWords.any((word) => !allowedLatinWord.hasMatch(word[0]!))) {
    return false;
  }
  if (_letter.allMatches(text).any((letter) {
    final character = letter[0]!;
    return !script.hasMatch(character) && !_latinWord.hasMatch(character);
  })) {
    return false;
  }
  return !text
      .split(_clauses)
      .any(
        (part) =>
            !script.hasMatch(part) && _latinWord.allMatches(part).length > 1,
      );
}
