import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/cafe_sample.dart';
import 'package:scene_speak/src/lesson_page.dart';
import 'package:scene_speak/src/model_store.dart';
import 'package:scene_speak/src/practice.dart';
import 'package:scene_speak/src/practice_request.dart';

class _DelayedTutor extends LocalTutor {
  _DelayedTutor(super.store);

  final turns = <({PracticeRequest request, Completer<TurnResult> reply})>[];

  @override
  Future<TurnResult> continuePractice({
    required Scenario scenario,
    required PracticeLanguage language,
    required PracticeLevel level,
    required List<PracticeTurn> history,
    required String answer,
    required PracticeRequest request,
  }) {
    final reply = Completer<TurnResult>();
    turns.add((request: request, reply: reply));
    return reply.future;
  }
}

void main() {
  test('cancel stops the response subscription', () async {
    var stopped = false;
    final stream = StreamController<String>(onCancel: () => stopped = true);
    final request = PracticeRequest();
    final result = request.run(
      () => request.collectText(stream.stream, (chunk) => chunk),
      timeout: const Duration(minutes: 1),
    );
    final rejected = expectLater(result, throwsA(isA<PracticeCancelled>()));
    request.cancel();
    await rejected;
    expect(stopped, isTrue);
    await stream.close();
  });

  testWidgets('cancel and timeout restore the draft, and Back cancels', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(414, 896));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = ModelStore();
    addTearDown(store.dispose);
    final tutor = _DelayedTutor(store);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => LessonPage(
                    scenario: CafeSample.scenario,
                    language: CafeSample.language,
                    level: CafeSample.level,
                    tutor: tutor,
                    photo: null,
                  ),
                ),
              ),
              child: const Text('打开练习'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开练习'));
    await tester.pumpAndSettle();
    final composer = find.byType(TextField);
    final sendButton = find.byTooltip('发送');
    const draft = '  I’d like a latte, please. ';
    await tester.enterText(composer, draft);
    await tester.pump();
    await tester.tap(sendButton);
    await tester.pump();

    await tester.tap(find.text('取消生成'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(composer).controller!.text, draft);
    expect(
      tutor.turns.first.request.checkActive,
      throwsA(isA<PracticeCancelled>()),
    );
    tutor.turns.first.reply.complete(const TurnResult(reply: 'Late reply'));

    await tester.tap(sendButton);
    await tester.pump(const Duration(seconds: 90));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(composer).controller!.text, draft);
    expect(find.textContaining('回复生成超时'), findsOneWidget);
    expect(find.text('0 / 3 轮'), findsOneWidget);
    expect(find.text('Late reply'), findsNothing);
    expect(
      tutor.turns[1].request.checkActive,
      throwsA(isA<TimeoutException>()),
    );
    tutor.turns[1].reply.complete(
      const TurnResult(reply: 'Another late reply'),
    );

    await tester.tap(sendButton);
    await tester.pump();
    tutor.turns[2].reply.complete(const TurnResult(reply: 'Fresh reply'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh reply'), findsOneWidget);
    expect(find.text('1 / 3 轮'), findsOneWidget);

    await tester.enterText(composer, 'To go.');
    await tester.pump();
    await tester.tap(sendButton);
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(LessonPage), findsNothing);
    expect(
      tutor.turns.last.request.checkActive,
      throwsA(isA<PracticeCancelled>()),
    );
    tutor.turns.last.reply.complete(
      const TurnResult(reply: 'Reply after Back'),
    );
    await tester.pumpAndSettle();
  });
}
