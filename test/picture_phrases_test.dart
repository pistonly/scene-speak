import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/picture_phrases.dart';

const _street = [
  'A tree with yellow leaves lines the road.',
  'Motorcycles ride along the tree-lined path.',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('English candidates follow noun groups and positions', () {
    final candidates = picturePhraseCandidates(_street, const Locale('en'));
    expect(
      candidates,
      containsAll(['yellow leaves', 'the road', 'along the tree-lined path']),
    );
    expect(candidates, isNot(contains('leaves lines')));
    expect(candidates, isNot(contains('lines the road')));
    expect(candidates, isNot(contains('ride along')));
  });

  test('word-boundary candidates keep exact text and skip whole sentences', () {
    final examples = {
      'en': 'A tree-lined path is nearby.',
      'fr': 'La fenêtre ouverte donne sur la rue.',
      'es': 'El árbol está al lado de la ventana.',
      'ja': '窓のそばに緑の植物があります。',
    };
    for (final entry in examples.entries) {
      final candidates = picturePhraseCandidates([
        entry.value,
      ], Locale(entry.key));
      expect(candidates, isNotEmpty, reason: entry.key);
      expect(
        candidates.every(
          (phrase) =>
              entry.value.contains(phrase) &&
              phrase.length < entry.value.length - 1,
        ),
        isTrue,
        reason: entry.key,
      );
      if (entry.key == 'en') {
        expect(candidates, contains('A tree-lined path'));
        expect(
          candidates.every((phrase) => !phrase.startsWith('lined')),
          isTrue,
        );
      }
    }
  });

  test(
    'removes contained choices and asks the model for remaining IDs',
    () async {
      const candidates = [
        'A tree with yellow leaves',
        'yellow leaves',
        'along the tree-lined path',
        'the tree-lined path',
        'the road',
      ];
      var calls = 0;
      final chosen = await selectPicturePhrases(
        candidates,
        locale: const Locale('en'),
        select: (options, count, accepted) async {
          if (calls++ == 0) {
            expect(count, 3);
            expect(options.values, candidates);
            return ['A', 'B', 'C'];
          }
          expect(count, 1);
          expect(accepted, [candidates[0], candidates[2]]);
          expect(options, {'E': 'the road'});
          return ['E'];
        },
      );
      expect(calls, 2);
      expect(chosen, {'A': candidates[0], 'C': candidates[2], 'E': 'the road'});
    },
  );

  test(
    'keeps valid IDs when the model returns malformed or repeated picks',
    () async {
      var calls = 0;
      final chosen = await selectPicturePhrases(
        ['the road', 'a blue sign', 'a tree'],
        locale: const Locale('en'),
        select: (options, count, accepted) async {
          calls++;
          if (calls == 1) return ['A', 'A', 'unknown'];
          expect(options.keys, ['B', 'C']);
          expect(accepted, ['the road']);
          if (calls == 2) throw const FormatException('Incomplete JSON');
          return ['unknown'];
        },
      );
      expect(calls, 3);
      expect(chosen, {'A': 'the road'});
    },
  );
}
