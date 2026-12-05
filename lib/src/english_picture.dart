part of 'practice.dart';

// The phrase is marked where it occurs, so the same generated words serve as
// both the sentence text and a literal, translated study phrase.
String englishPictureGrammar(int count) {
  const single = 'mark " " word (" " word){0,9} "."';
  const twoPhrases =
      'mark " " word (" " word){0,4} " " mark (" " word){0,5} "."';
  final rows = [
    for (int i = 0; i < count; i++) count == 2 && i == 0 ? twoPhrases : single,
  ];
  final body = rows.map((row) => '$row "\\n" translation').join(r' "\n" ');
  return 'root ::= $body\n'
      r"""word ::= [A-Za-z] [A-Za-z0-9'\-]*
mark ::= "[" word " " word (" " word){0,2} "|" gloss "]"
gloss ::= [一-鿿] [一-鿿〇0-9、·]{0,12}
translation ::= [一-鿿] [一-鿿〇0-9，、（）《》·：“”]{0,48} "。"
""";
}

final _mark = RegExp(r'\[([^\[\]|\r\n]+)\|([^\[\]|\r\n]+)\]');

Future<PictureLesson?> parseEnglishPicture(String raw, int count) async {
  final rows = raw.trim().split('\n');
  if (rows.length != 2 * count) return null;
  final sentences = <StudyLine>[];
  final phrases = <StudyLine>[];
  final sentenceKeys = <String>{};
  final phraseKeys = <String>{};
  for (var i = 0; i < count; ++i) {
    final marked = rows[i * 2];
    final translation = rows[i * 2 + 1].trim().replaceFirst(
      RegExp(r'^(?:中文译文|中文翻译|译文|翻译|中文)[：:]\s*'),
      '',
    );
    final text = marked.replaceAllMapped(_mark, (m) => m[1]!).trim();
    if (!isChineseStudyText(translation) ||
        !sentenceKeys.add(pictureSentenceKey(text)) ||
        !await isPracticeText(text, 'en')) {
      return null;
    }
    sentences.add(StudyLine(text: text, translation: translation));
    for (final match in _mark.allMatches(marked)) {
      final phrase = match[1]!.trim();
      final zh = match[2]!.trim();
      if (phrase == text.replaceFirst(RegExp(r'[.!?]+$'), '').trim() ||
          !isChineseStudyText(zh) ||
          !phraseKeys.add(phrase.toLowerCase()) ||
          !await isPracticeText(phrase, 'en', allowShort: true)) {
        continue;
      }
      phrases.add(StudyLine(text: phrase, translation: zh));
    }
  }

  return PictureLesson(
    sentences: List.unmodifiable(sentences),
    phrases: List.unmodifiable(phrases),
  );
}
