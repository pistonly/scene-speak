import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:scene_speak/main.dart' as app;
import 'package:scene_speak/src/lesson_page.dart';
import 'package:scene_speak/src/picture_lesson_page.dart';
import 'package:scene_speak/src/study_language.dart';

Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(minutes: 2),
}) async {
  final until = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(until)) {
      final visible = find.byType(Text).evaluate().map((element) {
        return (element.widget as Text).data;
      }).whereType<String>();
      fail(
        'Timed out waiting for $finder. Visible text: ${visible.join(' | ')}',
      );
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> prepareModel(WidgetTester tester) async {
  final ready = find.text('端侧模型就绪');
  final modelButton = find.text('端侧模型');
  await waitFor(
    tester,
    find.byWidgetPredicate(
      (widget) =>
          widget is Text && const ['端侧模型就绪', '端侧模型'].contains(widget.data),
    ),
  );
  if (ready.evaluate().isEmpty) {
    await tester.tap(modelButton);
    await tester.pumpAndSettle();
    final repair = find.text('修复下载');
    await tester.tap(repair.evaluate().isEmpty ? find.text('下载模型') : repair);
    await waitFor(tester, find.text('完成'), timeout: const Duration(minutes: 6));
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
  }
  expect(ready, findsOneWidget);
}

Future<void> openMenuSample(WidgetTester tester) async {
  await tester.ensureVisible(find.text('试试示例'));
  await tester.tap(find.text('试试示例'));
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the offline language check rejects mixed study text', (
    tester,
  ) async {
    expect(await isPracticeText('Une avenue avec des arbres.', 'fr'), isTrue);
    expect(
      await isPracticeText(
        'Une avenue avec des arbres. (The trees have yellow leaves.)',
        'fr',
      ),
      isFalse,
    );
    expect(await isPracticeText('is yellow', 'fr', allowShort: true), isFalse);
    expect(await isPracticeText('El tree has yellow leaves.', 'es'), isFalse);
    expect(await isPracticeText('Los árboles bordean la calle.', 'es'), isTrue);
    expect(
      await copiedEnglishStudyWords(
        'Los trees bordean la calle.',
        'Trees line the street.',
        'es',
      ),
      ['trees'],
    );
    expect(
      await copiedEnglishStudyWords(
        'La route longe un restaurant.',
        'The route passes a restaurant.',
        'fr',
      ),
      isEmpty,
    );
    expect(await isPracticeText('木々が道に並んでいます。', 'ja'), isTrue);
    expect(await isPracticeText('きいろいはっぱがみえます。', 'ja'), isTrue);
    expect(await isPracticeText('道路を走る摩托车が見えます。', 'ja'), isFalse);
    expect(await isPracticeText('木々が sidewalk に並んでいます。', 'ja'), isFalse);
    expect(isChineseStudyText('树木沿着街道排列。'), isTrue);
    expect(isChineseStudyText('Yellow leaves cover the road'), isFalse);
    expect(isChineseStudyText('木々が道に並んでいます。'), isFalse);
    expect(isChineseStudyText('这条 avenue 上有很多树。'), isFalse);
    expect(isChineseStudyText('这是 LED 指示牌。'), isTrue);
    expect(isChineseStudyText('这是 Daybreak 咖啡店的菜单。'), isTrue);
  });

  testWidgets('the sample narration starts and completes', (tester) async {
    app.main();
    await tester.pumpAndSettle();
    await openMenuSample(tester);
    await tester.ensureVisible(find.text('开始英语示例'));
    await tester.tap(find.text('开始英语示例'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('朗读'));
    await waitFor(
      tester,
      find.byTooltip('正在朗读'),
      timeout: const Duration(seconds: 15),
    );
    await waitFor(
      tester,
      find.byTooltip('朗读'),
      timeout: const Duration(seconds: 15),
    );
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('MiniCPM describes the picture with playable study lines', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();
    await prepareModel(tester);
    await openMenuSample(tester);

    final openPicture = find.text('看图学');
    await tester.ensureVisible(openPicture);
    await tester.tap(openPicture);
    final lessonPage = find.byType(PictureLessonPage);
    await waitFor(
      tester,
      find.byWidgetPredicate(
        (widget) =>
            widget is PictureLessonPage ||
            widget is Text &&
                (widget.data ?? '').startsWith(RegExp(r'未能生成|生成超时|这张照片暂时')),
      ),
      timeout: const Duration(minutes: 3),
    );
    await tester.pumpAndSettle();

    expect(lessonPage, findsOneWidget);
    final lesson = tester.widget<PictureLessonPage>(lessonPage).lesson;
    expect(lesson.sentences, isNotEmpty);
    expect(lesson.sentences.length, lessThanOrEqualTo(2));
    expect(lesson.phrases.length, lessThanOrEqualTo(3));
    final description = lesson.sentences.map((line) => line.text).join(' ');
    expect(description, isNot(matches(RegExp(r'[{}]'))));
    final sentences = lesson.sentences.map((line) => line.text);
    for (final item in lesson.phrases) {
      expect(
        sentences.any(
          (line) =>
              line.replaceFirst(RegExp(r'[.!?]+$'), '').trim() != item.text &&
              line.contains(item.text),
        ),
        isTrue,
      );
      expect(item.translation, isNotEmpty);
    }
    expect(
      description,
      matches(
        RegExp(
          r'coffee|menu|daybreak|latte|espresso|cup',
          caseSensitive: false,
        ),
      ),
    );
    for (final line in [...lesson.sentences, ...lesson.phrases]) {
      expect(isChineseStudyText(line.translation), isTrue);
    }

    final translation = find.text(lesson.sentences.first.translation);
    expect(translation, findsNothing);
    await tester.tap(find.text('看中文').first);
    await tester.pumpAndSettle();
    expect(translation, findsOneWidget);
    await tester.tap(find.text('收起中文'));
    await tester.pumpAndSettle();
    expect(translation, findsNothing);

    final playSentence = find.byTooltip('朗读句子 1');
    await tester.tap(playSentence);
    await waitFor(
      tester,
      find.byTooltip('正在朗读'),
      timeout: const Duration(seconds: 15),
    );
    await waitFor(tester, playSentence, timeout: const Duration(seconds: 20));
    expect(find.byType(SnackBar), findsNothing);

    if (lesson.phrases.isNotEmpty) {
      final playPhrase = find.byTooltip('朗读词组 1');
      await tester.scrollUntilVisible(playPhrase, 200);
      await tester.pumpAndSettle();
      await tester.tap(playPhrase.hitTestable());
      await waitFor(
        tester,
        find.byTooltip('正在朗读'),
        timeout: const Duration(seconds: 15),
      );
      await waitFor(tester, playPhrase, timeout: const Duration(seconds: 20));
      expect(find.byType(SnackBar), findsNothing);
    }
  }, timeout: const Timeout(Duration(minutes: 12)));

  testWidgets('MiniCPM reads a menu and completes a local lesson', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();

    await prepareModel(tester);
    await openMenuSample(tester);
    final generate = find.text('生成情景对话 · 英语');
    await tester.scrollUntilVisible(generate, 150);
    await tester.tap(generate);
    await waitFor(
      tester,
      find.text('情景对话'),
      timeout: const Duration(minutes: 3),
    );
    await tester.pumpAndSettle();
    expect(find.text('内置示例 · 英语 · 入门'), findsNothing);
    expect(find.text('0 / 3 轮'), findsOneWidget);
    expect(find.byTooltip('朗读'), findsOneWidget);
    final scenario = tester
        .widget<LessonPage>(find.byType(LessonPage))
        .scenario;
    final observed = [
      scenario.title,
      scenario.goal,
      scenario.evidence,
      scenario.opening,
    ].join(' | ');
    expect(
      observed,
      matches(
        RegExp(
          r'咖啡|拿铁|菜单|饮[品料]|点[单餐]|可颂|燕麦|coffee|latte|espresso|'
          r'americano|croissant|menu|barista|daybreak',
          caseSensitive: false,
        ),
      ),
      reason: 'Scenario generated from the menu: $observed',
    );

    for (var round = 1; round <= 3; round++) {
      await tester.tap(find.text('不知道怎么说？'));
      await tester.pumpAndSettle();
      final useHint = find.text('填入回复');
      await tester.ensureVisible(useHint);
      await tester.tap(useHint);
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isNotEmpty,
      );
      await tester.tap(find.byTooltip('发送'));
      await waitFor(tester, find.text('$round / 3 轮'));
      await tester.pumpAndSettle();
    }

    expect(find.text('练习完成'), findsOneWidget);
    expect(find.text('练习反馈'), findsOneWidget);
    expect(find.text('下次可以这样说'), findsOneWidget);
    expect(find.byTooltip('朗读这句话'), findsOneWidget);
  }, timeout: const Timeout(Duration(minutes: 12)));
}
