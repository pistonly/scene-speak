import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/flashcard_store.dart';
import 'package:scene_speak/src/practice.dart';

const _sentence = (
  line: StudyLine(
    text: 'The trees have yellow leaves.',
    translation: '树上长着黄色的叶子。',
  ),
  kind: FlashcardKind.sentence,
);
const _phrase = (
  line: StudyLine(text: 'yellow leaves', translation: '黄色的叶子'),
  kind: FlashcardKind.phrase,
);

void main() {
  test(
    'saving one card then the lesson preserves the photo and review',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'flashcard-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      var now = DateTime(2026, 12, 3, 18);
      final store = FlashcardStore(
        directory: () async => directory,
        now: () => now,
      );
      addTearDown(store.dispose);
      final photo = Uint8List.fromList([1, 2, 3]);

      Future<int> save(List<FlashcardPrompt> prompts) => store.save(
        photo: photo,
        language: PracticeLanguage.english,
        prompts: prompts,
      );

      expect(await save([_phrase]), 1);
      expect(store.due.single.card.line, _phrase.line);
      await store.grade(store.due.single, FlashcardGrade.good);
      expect(await save([_sentence, _phrase]), 1);
      expect(await save([_sentence, _phrase]), 0);

      final reopened = FlashcardStore(
        directory: () async => directory,
        now: () => now,
      );
      addTearDown(reopened.dispose);
      await reopened.load();
      expect(reopened.groups, hasLength(1));
      final group = reopened.groups.single;
      expect(group.cards, hasLength(2));
      expect(await reopened.photoFile(group).readAsBytes(), photo);
      expect(reopened.due.single.card.line.text, _sentence.line.text);

      now = DateTime(2026, 12, 4);
      expect(reopened.due, hasLength(2));
      final phrase = reopened.due.first;
      expect(phrase.card.stage, 0);
      await reopened.grade(phrase, FlashcardGrade.good);
      expect(reopened.groups.single.cards.first.dueOn, DateTime(2026, 12, 6));
    },
  );

  test('review grades advance, shorten, or restart the intervals', () {
    final today = DateTime(2026, 12, 31);
    const intervals = [1, 2, 4, 7, 15, 30];
    var card = Flashcard(
      prompt: _phrase,
      language: PracticeLanguage.english,
      stage: -1,
      dueOn: today,
    );
    for (final gap in intervals) {
      card = card.reviewed(FlashcardGrade.good, today);
      expect(card.dueOn, DateTime(2026, 12, 31 + gap));
    }
    final hard = card.reviewed(FlashcardGrade.hard, today);
    expect(hard.stage, 5);
    expect(hard.dueOn, DateTime(2027, 1, 15));
    final again = card.reviewed(FlashcardGrade.again, today);
    expect(again.stage, 0);
    expect(again.dueOn, DateTime(2027, 1, 1));
    expect(card.reviewed(FlashcardGrade.good, today).dueOn, isNull);
  });
}
