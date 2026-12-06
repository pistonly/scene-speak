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

  test(
    'renaming and editing preserve review progress across reloads',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'flashcard-edit-',
      );
      addTearDown(() => directory.delete(recursive: true));
      DateTime now() => DateTime(2026, 12, 6);
      final store = FlashcardStore(directory: () async => directory, now: now);
      addTearDown(store.dispose);

      Future<int> save(List<FlashcardPrompt> prompts) => store.save(
        photo: null,
        language: PracticeLanguage.english,
        prompts: prompts,
      );

      await save([_phrase]);
      await store.grade(store.due.single, FlashcardGrade.good);
      final original = store.groups.single.cards.single;
      await store.renameGroup(PhotoFlashcards.sampleId, '  秋天的词汇  ');
      await save([_sentence]);
      final group = store.groups.single;
      final entry = (group: group, card: group.cards.first);
      await expectLater(
        store.editCard(entry, _sentence.line),
        throwsA(isA<DuplicateFlashcardException>()),
      );
      await store.editCard(
        entry,
        const StudyLine(text: ' Golden leaves ', translation: ' 金黄色的叶子 '),
      );

      final reopened = FlashcardStore(
        directory: () async => directory,
        now: now,
      );
      addTearDown(reopened.dispose);
      await reopened.load();
      final saved = reopened.groups.single;
      expect(saved.displayTitle, '秋天的词汇');
      final updated = saved.cards.first;
      expect(updated.line.text, 'Golden leaves');
      expect(updated.line.translation, '金黄色的叶子');
      expect(updated.language, original.language);
      expect(updated.prompt.kind, original.prompt.kind);
      expect(updated.stage, original.stage);
      expect(updated.dueOn, original.dueOn);
      expect(reopened.due.single.card.line.text, _sentence.line.text);
    },
  );

  test('deleting the last card removes its group and saved photo', () async {
    final directory = await Directory.systemTemp.createTemp(
      'flashcard-delete-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = FlashcardStore(directory: () async => directory);
    addTearDown(store.dispose);
    final bytes = Uint8List.fromList([1, 2, 3]);
    await store.save(
      photo: bytes,
      language: PracticeLanguage.english,
      prompts: [_sentence, _phrase],
    );
    await store.save(
      photo: null,
      language: PracticeLanguage.english,
      prompts: [_sentence],
    );
    final groupId = FlashcardStore.photoId(bytes);
    final photo = store.photoFile(store.groupById(groupId)!);
    final entries = store.due
        .where((entry) => entry.group.id == groupId)
        .toList();
    await store.deleteCard(entries.first);
    expect(await photo.exists(), isTrue);
    expect(store.groupById(groupId)!.cards.single.line, _phrase.line);

    final index = File('${photo.parent.path}/index.json');
    final blockedWrite = await Directory('${index.path}.tmp').create();
    await expectLater(
      store.deleteCard(entries.last),
      throwsA(isA<FileSystemException>()),
    );
    expect(await photo.exists(), isTrue);
    expect(store.groupById(groupId)!.cards.single.line, _phrase.line);
    await blockedWrite.delete();

    await store.deleteCard(entries.last);
    expect(store.groupById(groupId), isNull);
    expect(await photo.exists(), isFalse);
    expect(store.due.single.group.isSample, isTrue);

    final reopened = FlashcardStore(directory: () async => directory);
    addTearDown(reopened.dispose);
    await reopened.load();
    expect(reopened.groups.single.isSample, isTrue);
  });

  test('finishes a group photo deletion after restarting', () async {
    final directory = await Directory.systemTemp.createTemp(
      'flashcard-cleanup-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = FlashcardStore(directory: () async => directory);
    addTearDown(store.dispose);
    final bytes = Uint8List.fromList([1, 2, 3]);
    await store.save(
      photo: bytes,
      language: PracticeLanguage.english,
      prompts: [_sentence, _phrase],
    );
    final group = store.groups.single;
    final photo = store.photoFile(group);
    await store.deleteGroup(group.id);
    expect(store.due, isEmpty);
    expect(await photo.exists(), isFalse);

    // Reproduce a stop after the index commit and before deleting the file.
    await photo.writeAsBytes(bytes);
    final reopened = FlashcardStore(directory: () async => directory);
    addTearDown(reopened.dispose);
    await reopened.load();
    expect(reopened.groups, isEmpty);
    expect(await photo.exists(), isFalse);
  });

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
