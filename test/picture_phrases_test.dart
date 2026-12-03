import 'package:flutter_test/flutter_test.dart';
import 'package:scene_speak/src/practice.dart';

const _sentences = [
  StudyLine(
    text: 'A tree with yellow leaves stands beside a blue sign.',
    translation: '一棵黄叶树立在蓝色路牌旁。',
  ),
  StudyLine(text: 'The street is quiet.', translation: '街上很安静。'),
];

Map<String, dynamic> _phrase(String text, String translation) => {
  'text': text,
  'translation': translation,
};

void main() {
  test(
    'explains individual mistakes and requests only missing chunks',
    () async {
      final requests = <Map<String, Object>>[];
      final counts = <int>[];
      final responses = [
        [
          _phrase('yellow leaves', '黄叶'),
          _phrase('golden leaves', '金黄的叶子'),
          _phrase('The street is quiet.', '街上很安静。'),
        ],
        [_phrase('Yellow Leaves!', '黄色树叶'), _phrase('a blue sign', '一块蓝色路牌')],
        [_phrase('The street', '这条街')],
      ];
      final result = await extractPicturePhrases(
        _sentences,
        generate: (count, request) async {
          requests.add(request);
          counts.add(count);
          return {'phrases': responses[requests.length - 1]};
        },
      );

      expect(counts, [3, 2, 1]);
      expect(requests.first.keys, ['sentences']);
      expect(requests[1]['sentences'], [
        for (final line in _sentences) line.text,
      ]);
      expect(requests[1]['acceptedPhrases'], ['yellow leaves']);
      final firstIssues =
          requests[1]['previousIssues'] as List<Map<String, Object>>;
      expect(firstIssues.map((issue) => issue['text']), [
        'golden leaves',
        'The street is quiet.',
      ]);
      expect(firstIssues[0]['reason'], contains('not a consecutive span'));
      expect(firstIssues[1]['reason'], contains('whole sentence'));
      expect(requests[2]['acceptedPhrases'], ['yellow leaves', 'a blue sign']);
      final lastIssue =
          (requests[2]['previousIssues'] as List<Map<String, Object>>).single;
      expect(lastIssue['text'], 'Yellow Leaves!');
      expect(lastIssue['reason'], contains('repeats'));
      expect(result.map((line) => line.text), [
        'yellow leaves',
        'a blue sign',
        'The street',
      ]);
      expect(result.first.translation, '黄叶');
    },
  );

  test(
    'keeps accepted chunks after malformed and unsuccessful responses',
    () async {
      var attempts = 0;
      final result = await extractPicturePhrases(
        _sentences,
        generate: (count, request) async {
          attempts++;
          if (attempts == 1) throw const FormatException('Truncated output');
          final issues = request['previousIssues'] as List<Map<String, Object>>;
          if (attempts == 2) {
            expect(issues.single['reason'], contains('JSON'));
            return {
              'phrases': [
                _phrase('yellow leaves', '黄叶'),
                {'text': 'a blue sign'},
                _phrase('golden leaves', '金黄的叶子'),
              ],
            };
          }
          expect(count, 2);
          expect(issues.first['reason'], contains('translation'));
          return {
            'phrases': [
              _phrase('yellow leaves', '黄色树叶'),
              _phrase('golden leaves', '金黄的叶子'),
            ],
          };
        },
      );
      expect(attempts, 3);
      expect(result.single.text, 'yellow leaves');
      expect(result.single.translation, '黄叶');
    },
  );
}
