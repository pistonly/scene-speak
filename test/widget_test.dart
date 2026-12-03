import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/main.dart';

void main() {
  testWidgets('the English sample completes three rounds and can restart', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(414, 896));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const SceneSpeakApp());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('试试示例'));
    await tester.tap(find.text('试试示例'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('开始英语示例'));
    await tester.tap(find.text('开始英语示例'));
    await tester.pumpAndSettle();

    expect(find.text('0 / 3 轮'), findsOneWidget);
    await tester.tap(find.text('不知道怎么说？'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('填入回复'));
    await tester.tap(find.text('填入回复'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'I’d like a latte, please.',
    );
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    for (final answer in ['Could I get oat milk instead?', 'To go, please.']) {
      await tester.enterText(find.byType(TextField), answer);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    expect(find.text('3 / 3 轮'), findsOneWidget);
    expect(find.text('练习反馈'), findsOneWidget);
    expect(find.text('可以给我一杯燕麦奶拿铁吗？'), findsOneWidget);
    await tester.ensureVisible(find.text('再练一次'));
    await tester.tap(find.text('再练一次'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 3 轮'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}
