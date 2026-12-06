import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/flashcard_pages.dart';
import 'package:scene_speak/src/flashcard_store.dart';
import 'package:scene_speak/src/practice.dart';

void main() {
  testWidgets(
    'finds, edits, practices and deletes flashcards from the library',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(414, 896));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = (await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp(
          'flashcard-ui-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final store = FlashcardStore(directory: () async => directory);
        addTearDown(store.dispose);
        await store.save(
          photo: null,
          language: PracticeLanguage.english,
          prompts: const [
            (
              kind: FlashcardKind.sentence,
              line: StudyLine(
                text: 'I would like a latte.',
                translation: '我想要一杯拿铁。',
              ),
            ),
            (
              kind: FlashcardKind.phrase,
              line: StudyLine(text: 'oat milk', translation: '燕麦奶'),
            ),
          ],
        );
        return store;
      }))!;

      await tester.pumpWidget(
        MaterialApp(home: FlashcardLibraryPage(store: store)),
      );
      await tester.pumpAndSettle();

      final search = find.byType(TextField);
      await tester.enterText(search, 'espresso');
      await tester.pumpAndSettle();
      expect(find.text('没有找到匹配的闪卡或分组。'), findsOneWidget);
      await tester.enterText(search, 'LATTE');
      await tester.pumpAndSettle();
      await tester.tap(find.text('咖啡店菜单'));
      await tester.pumpAndSettle();

      await _select(tester, find.byTooltip('分组管理'), '重命名分组');
      await tester.enterText(find.byType(TextFormField), '咖啡练习');
      await tester.tap(find.text('保存'));
      await _waitFor(tester, () => find.byType(AlertDialog).evaluate().isEmpty);
      expect(find.text('咖啡练习'), findsOneWidget);

      final firstCard = find.byTooltip('管理闪卡').first;
      await _select(tester, firstCard, '编辑闪卡');
      await tester.enterText(find.byType(TextFormField).last, '请给我一杯拿铁。');
      await tester.tap(find.text('保存'));
      await _waitFor(tester, () => find.byType(AlertDialog).evaluate().isEmpty);
      expect(find.text('请给我一杯拿铁。'), findsOneWidget);

      await tester.tap(find.text('翻卡练习'));
      await tester.pumpAndSettle();
      expect(find.text('请给我一杯拿铁。'), findsOneWidget);
      await tester.tap(find.text('翻卡看答案'));
      await tester.pumpAndSettle();
      expect(find.text('I would like a latte.'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await _select(tester, firstCard, '删除闪卡');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(store.due, hasLength(2));
      await _select(tester, firstCard, '删除闪卡');
      await tester.tap(find.text('删除'));
      await _waitFor(tester, () => store.due.length == 1);
      expect(find.text('oat milk'), findsOneWidget);

      await _select(tester, find.byTooltip('分组管理'), '删除分组');
      await tester.tap(find.text('删除'));
      await _waitFor(
        tester,
        () => find.textContaining('还没有闪卡').evaluate().isNotEmpty,
      );
      expect(store.due, isEmpty);
    },
  );
}

Future<void> _select(WidgetTester tester, Finder menu, String action) async {
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
}

Future<void> _waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  expect(done(), isTrue);
}
