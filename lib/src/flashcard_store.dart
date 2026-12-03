import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'practice.dart';

enum FlashcardKind {
  sentence('句子'),
  phrase('词组');

  const FlashcardKind(this.label);

  final String label;
}

enum FlashcardGrade {
  again('忘记了'),
  hard('有点模糊'),
  good('记得');

  const FlashcardGrade(this.label);

  final String label;
}

typedef FlashcardPrompt = ({StudyLine line, FlashcardKind kind});
typedef FlashcardEntry = ({PhotoFlashcards group, Flashcard card});

class Flashcard {
  const Flashcard({
    required this.prompt,
    required this.language,
    required this.stage,
    required this.dueOn,
  });

  factory Flashcard.fromJson(Map<String, dynamic> json) {
    final dueOn = json['dueOn'] as String?;
    return Flashcard(
      prompt: (
        line: StudyLine(
          text: json['text'] as String,
          translation: json['translation'] as String,
        ),
        kind: FlashcardKind.values.byName(json['kind'] as String),
      ),
      language: PracticeLanguage.values.byName(json['language'] as String),
      stage: json['stage'] as int,
      dueOn: dueOn == null ? null : DateTime.parse(dueOn),
    );
  }

  // The day-based review intervals and rating rules come from 忆刻's scheduler.
  static const _intervals = [1, 2, 4, 7, 15, 30];

  final FlashcardPrompt prompt;
  final PracticeLanguage language;
  final int stage;
  final DateTime? dueOn;

  StudyLine get line => prompt.line;
  bool isDue(DateTime today) => dueOn?.isAfter(today) == false;

  Flashcard reviewed(FlashcardGrade grade, DateTime today) {
    final nextStage = switch (grade) {
      FlashcardGrade.good => stage + 1,
      FlashcardGrade.hard => stage,
      FlashcardGrade.again => 0,
    };
    final gap = switch (grade) {
      FlashcardGrade.good when nextStage >= _intervals.length => null,
      FlashcardGrade.good => _intervals[nextStage],
      FlashcardGrade.hard =>
        (_intervals[stage.clamp(0, _intervals.length - 1)] / 2).ceil(),
      FlashcardGrade.again => _intervals.first,
    };
    return Flashcard(
      prompt: prompt,
      language: language,
      stage: nextStage,
      dueOn: gap == null
          ? null
          : DateTime(today.year, today.month, today.day + gap),
    );
  }

  Map<String, Object?> toJson() => {
    'kind': prompt.kind.name,
    'text': line.text,
    'translation': line.translation,
    'language': language.name,
    'stage': stage,
    'dueOn': dueOn?.toIso8601String().split('T').first,
  };
}

class PhotoFlashcards {
  PhotoFlashcards({
    required this.id,
    required this.createdAt,
    required Iterable<Flashcard> cards,
  }) : cards = List.unmodifiable(cards);

  factory PhotoFlashcards.fromJson(Map<String, dynamic> json) =>
      PhotoFlashcards(
        id: json['id'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        cards: (json['cards'] as List).cast<Map<String, dynamic>>().map(
          Flashcard.fromJson,
        ),
      );

  static const sampleId = 'sample';

  final String id;
  final DateTime createdAt;
  final List<Flashcard> cards;

  bool get isSample => id == sampleId;

  Map<String, Object> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'cards': cards.map((card) => card.toJson()).toList(),
  };
}

class FlashcardStore extends ChangeNotifier {
  FlashcardStore({
    Future<Directory> Function() directory = getApplicationSupportDirectory,
    DateTime Function() now = DateTime.now,
  }) : _getDirectory = directory,
       _now = now;

  final Future<Directory> Function() _getDirectory;
  final DateTime Function() _now;
  Map<String, PhotoFlashcards> _groups = {};
  Directory? _directory;
  Future<void>? _loading;
  Future<void> _pending = Future.value();
  var _disposed = false;
  var _loadFailed = false;

  static String photoId(Uint8List? photo) => photo == null
      ? PhotoFlashcards.sampleId
      : sha256.convert(photo).toString();

  bool get ready => _directory != null;
  bool get loadFailed => _loadFailed;
  Iterable<PhotoFlashcards> get groups => _groups.values.toList().reversed;

  DateTime get _today {
    final now = _now();
    return DateTime(now.year, now.month, now.day);
  }

  List<FlashcardEntry> get due {
    final today = _today;
    return [
      for (final group in _groups.values)
        for (final card in group.cards)
          if (card.isDue(today)) (group: group, card: card),
    ];
  }

  Future<void> load() {
    if (ready) return Future.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final support = await Future.sync(_getDirectory);
      final directory = Directory('${support.path}/flashcards');
      final file = File('${directory.path}/index.json');
      if (await file.exists()) {
        final data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        if (data['version'] != 1) {
          throw const FormatException('Unsupported flashcard data version');
        }
        final groups = (data['groups'] as List)
            .cast<Map<String, dynamic>>()
            .map(PhotoFlashcards.fromJson);
        _groups = {for (final group in groups) group.id: group};
      }
      _directory = directory;
      _loadFailed = false;
    } catch (error) {
      debugPrint('Loading flashcards failed: $error');
      _loadFailed = true;
    } finally {
      _loading = null;
      if (!_disposed) notifyListeners();
    }
  }

  File photoFile(PhotoFlashcards group) =>
      File('${_directory!.path}/${group.id}.image');

  bool contains(String photoId, PracticeLanguage language, StudyLine line) =>
      _groups[photoId]?.cards.any(
        (card) => card.language == language && card.line.text == line.text,
      ) ??
      false;

  Future<int> save({
    required Uint8List? photo,
    required PracticeLanguage language,
    required Iterable<FlashcardPrompt> prompts,
  }) => _write((directory) async {
    final photoId = FlashcardStore.photoId(photo);
    final existing = _groups[photoId];
    final cards = [...?existing?.cards];
    final texts = {
      for (final card in cards)
        if (card.language == language) card.line.text,
    };
    final today = _today;
    for (final prompt in prompts) {
      if (texts.add(prompt.line.text)) {
        cards.add(
          Flashcard(
            prompt: prompt,
            language: language,
            stage: -1,
            dueOn: today,
          ),
        );
      }
    }
    final added = cards.length - (existing?.cards.length ?? 0);
    if (added == 0) return 0;

    final group = PhotoFlashcards(
      id: photoId,
      createdAt: existing?.createdAt ?? _now(),
      cards: cards,
    );
    await directory.create(recursive: true);
    if (photo != null) {
      final file = photoFile(group);
      if (!await file.exists()) await _replaceFile(file, photo);
    }
    await _commit(directory, group);
    return added;
  });

  Future<void> grade(FlashcardEntry entry, FlashcardGrade grade) => _write((
    directory,
  ) async {
    final group = _groups[entry.group.id]!;
    final cards = group.cards.toList();
    final index = cards.indexOf(entry.card);
    if (index == -1) throw StateError('Review already recorded');
    cards[index] = entry.card.reviewed(grade, _today);
    await _commit(
      directory,
      PhotoFlashcards(id: group.id, createdAt: group.createdAt, cards: cards),
    );
  });

  // Serialize read-modify-write operations, including retries after a failure.
  Future<T> _write<T>(Future<T> Function(Directory) update) {
    final result = _pending.then((_) async {
      await load();
      final directory = _directory;
      if (directory == null) throw StateError('Flashcard library unavailable');
      return update(directory);
    });
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _commit(Directory directory, PhotoFlashcards group) async {
    final next = {..._groups, group.id: group};
    final json = jsonEncode({
      'version': 1,
      'groups': next.values.map((group) => group.toJson()).toList(),
    });
    await _replaceFile(File('${directory.path}/index.json'), utf8.encode(json));
    _groups = next;
    if (!_disposed) notifyListeners();
  }

  Future<void> _replaceFile(File file, List<int> bytes) async {
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(file.path);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
