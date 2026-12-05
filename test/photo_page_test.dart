import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/flashcard_store.dart';
import 'package:scene_speak/src/model_store.dart';
import 'package:scene_speak/src/photo_page.dart';
import 'package:scene_speak/src/picture_lesson_page.dart';
import 'package:scene_speak/src/practice.dart';
import 'package:scene_speak/src/practice_request.dart';

void main() {
  for (final (orientation, name) in [(6, 'rotation'), (2, 'mirroring')]) {
    testWidgets('bakes EXIF $name into the photo sent to the model', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(414, 896));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = _ReadyModelStore();
      final tutor = _CapturePhotoTutor(store);
      final flashcards = FlashcardStore();
      addTearDown(store.dispose);
      addTearDown(tutor.dispose);
      addTearDown(flashcards.dispose);

      final original = File(samplePhoto).readAsBytesSync();
      final photo = _withExifOrientation(original, orientation);
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoPage(
            photo: photo,
            store: store,
            tutor: tutor,
            flashcards: flashcards,
            language: PracticeLanguage.english,
            level: PracticeLevel.beginner,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final generate = find.text('看图学表达');
      await tester.scrollUntilVisible(generate, 150);

      final comparison = (await tester.runAsync(() async {
        tutor.photo = Completer<Uint8List>();
        await tester.tap(generate);
        final input = await tutor.photo.future.timeout(
          const Duration(seconds: 5),
        );
        expect(input.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        return (input: await _decode(input), preview: await _decode(photo));
      }))!;
      await tester.pumpAndSettle();

      final (input: actual, preview: preview) = comparison;
      final expectedSize = orientation == 6 ? (920, 800) : (800, 920);
      expect(actual.size, expectedSize);
      expect(preview.size, expectedSize);
      expect(actual.pixels, preview.pixels);
      expect(find.byType(PictureLessonPage), findsOneWidget);
    });
  }
}

Uint8List _withExifOrientation(Uint8List jpeg, int orientation) {
  // JPEG APP1 segment with an EXIF header and one TIFF orientation entry.
  final segment = ByteData(36)
    ..setUint16(0, 0xffe1)
    ..setUint16(2, 34)
    ..setUint32(4, 0x45786966)
    ..setUint16(10, 0x4949)
    ..setUint16(12, 42, Endian.little)
    ..setUint32(14, 8, Endian.little)
    ..setUint16(18, 1, Endian.little)
    ..setUint16(20, 0x0112, Endian.little)
    ..setUint16(22, 3, Endian.little)
    ..setUint32(24, 1, Endian.little)
    ..setUint16(28, orientation, Endian.little);
  return Uint8List.fromList([
    ...jpeg.take(2),
    ...segment.buffer.asUint8List(),
    ...jpeg.skip(2),
  ]);
}

Future<({(int, int) size, Uint8List pixels})> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final data = (await image.toByteData())!;
      return (
        size: (image.width, image.height),
        pixels: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

class _ReadyModelStore extends ModelStore {
  @override
  bool get ready => true;
}

class _CapturePhotoTutor extends LocalTutor {
  _CapturePhotoTutor(super.store);

  late final Completer<Uint8List> photo;

  @override
  Future<PictureLesson> describePicture(
    Uint8List input,
    PracticeLanguage language,
    PracticeLevel level, {
    required PracticeRequest request,
    String? practiceGoal,
  }) async {
    photo.complete(input);
    return const PictureLesson(
      sentences: [StudyLine(text: 'This is a menu.', translation: '这是一张菜单。')],
      phrases: [],
    );
  }
}
