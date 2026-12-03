import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:scene_speak/main.dart' as app;
import 'package:scene_speak/src/lesson_page.dart';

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the sample narration starts and completes', (tester) async {
    app.main();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('试试示例'));
    await tester.tap(find.text('试试示例'));
    await tester.pumpAndSettle();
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

  testWidgets('MiniCPM reads a menu and completes a local lesson', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();

    final ready = find.text('端侧模型就绪');
    if (ready.evaluate().isEmpty) {
      await tester.tap(find.text('端侧模型'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('下载模型'));
      await waitFor(
        tester,
        find.text('完成'),
        timeout: const Duration(minutes: 6),
      );
      await tester.tap(find.text('完成'));
      await tester.pumpAndSettle();
    }
    expect(ready, findsOneWidget);

    await tester.ensureVisible(find.text('试试示例'));
    await tester.tap(find.text('试试示例'));
    await tester.pumpAndSettle();
    final generate = find.text('用模型生成 · 英语');
    await tester.ensureVisible(generate);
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
