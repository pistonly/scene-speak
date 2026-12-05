import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/practice.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('scene_speak/platform');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'identifyStudyLanguage');
      return {'en': 0.99};
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  const example =
      '[A small dog|一只小狗] sleeps [on the sofa|在沙发上].\n'
      '译文：一只小狗在沙发上睡觉。\n'
      '[Its paws|它的爪子] are white.\n它的爪子是白色的。';

  test(
    'extracts literal phrases and pairs translations with their own sentence',
    () async {
      final lesson = (await parseEnglishPicture(example, 2))!;
      expect(lesson.sentences.map((line) => line.text), [
        'A small dog sleeps on the sofa.',
        'Its paws are white.',
      ]);
      expect(lesson.sentences.first.translation, '一只小狗在沙发上睡觉。');
      expect(lesson.phrases.map((line) => line.text), [
        'A small dog',
        'on the sofa',
        'Its paws',
      ]);
      expect(lesson.phrases.last.translation, '它的爪子');
    },
  );

  test(
    'can repair individual phrases without re-encoding a valid image description',
    () async {
      final lesson = (await parseEnglishPicture(
        example.replaceFirst('它的爪子]', 'paws]'),
        2,
      ))!;
      expect(lesson.sentences.length, 2);
      expect(lesson.phrases.length, 2);
      expect(
        await parseEnglishPicture(
          example.replaceFirst('它的爪子是白色的。', 'Incomplete.'),
          2,
        ),
        isNull,
      );
    },
  );

  test(
    'rejects repeated descriptions despite different phrase markings',
    () async {
      const duplicate =
          '[A small dog|一只小狗] sleeps [on the sofa|在沙发上].\n'
          '一只小狗在沙发上睡觉。\n'
          '[a small dog sleeps|一只小狗在睡觉] on the sofa.\n'
          '一只小狗在沙发上睡觉。';
      expect(await parseEnglishPicture(duplicate, 2), isNull);
    },
  );

  test(
    'separates grammar rules and requires one translated row per sentence',
    () {
      for (final count in [2, 3]) {
        final rules = englishPictureGrammar(count).trim().split('\n');
        expect(rules[1], startsWith('word ::='));
        expect('translation'.allMatches(rules.first).length, count);
        expect('mark'.allMatches(rules.first).length, 3);
      }
    },
  );
}
