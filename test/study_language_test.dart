import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/study_language.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('detects copied English words regardless of casing', () async {
    const channel = MethodChannel('scene_speak/platform');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'identifyStudyLanguage');
      expect(call.arguments, 'trees');
      return {'en': 0.99};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(
      await copiedEnglishStudyWords(
        'Trees longent la rue.',
        'Trees line the street.',
        'fr',
      ),
      ['trees'],
    );
    expect(
      await copiedEnglishStudyWords(
        'Los TREES bordean la calle.',
        'Trees line the street.',
        'es',
      ),
      ['trees'],
    );
  });
}
