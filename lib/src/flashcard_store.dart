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

class DuplicateFlashcardException implements Exception {
  const DuplicateFlashcardException();
}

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
    this.title,
  }) : cards = List.unmodifiable(cards);

  factory PhotoFlashcards.fromJson(Map<String, dynamic> json) =>
      PhotoFlashcards(
        id: json['id'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        title: json['title'] as String?,
        cards: (json['cards'] as List).cast<Map<String, dynamic>>().map(
          Flashcard.fromJson,
        ),
      );

  static const sampleId = 'sample';

  final String id;
  final DateTime createdAt;
  final List<Flashcard> cards;
  final String? title;

  bool get isSample => id == sampleId;
  String get displayTitle =>
      title ?? (isSample ? '咖啡店菜单' : cards.first.line.translation);

  PhotoFlashcards copyWith({String? title, Iterable<Flashcard>? cards}) =>
      PhotoFlashcards(
        id: id,
        createdAt: createdAt,
        title: title ?? this.title,
        cards: cards ?? this.cards,
      );

  Map<String, Object> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'title': ?title,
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
  static final _photoIdPattern = RegExp(r'^[0-9a-f]{64}$');
  Map<String, PhotoFlashcards> _groups = {};
  Set<String> _pendingPhotoDeletes = {};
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
  PhotoFlashcards? groupById(String id) => _groups[id];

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
        _pendingPhotoDeletes = {
          for (final id in (data['pendingPhotoDeletes'] as List?) ?? const [])
            if (id is String &&
                _photoIdPattern.hasMatch(id) &&
                !_groups.containsKey(id))
              id,
        };
        await _cleanUpPhotos(directory);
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

    final group =
        existing?.copyWith(cards: cards) ??
        PhotoFlashcards(id: photoId, createdAt: _now(), cards: cards);
    await directory.create(recursive: true);
    if (photo != null) {
      final file = photoFile(group);
      if (!await file.exists()) await _replaceFile(file, photo);
    }
    await _saveGroup(directory, group);
    return added;
  });

  Future<void> grade(FlashcardEntry entry, FlashcardGrade grade) =>
      _write((directory) async {
        final (group, index) = _currentEntry(entry);
        final cards = group.cards.toList()
          ..[index] = entry.card.reviewed(grade, _today);
        await _saveGroup(directory, group.copyWith(cards: cards));
      });

  Future<void> renameGroup(String id, String title) =>
      _write((directory) async {
        final name = title.trim();
        if (name.isEmpty) throw ArgumentError.value(title, 'title');
        final group = _groups[id];
        if (group == null) throw StateError('Flashcard group no longer exists');
        if (name == group.title) return;
        await _saveGroup(directory, group.copyWith(title: name));
      });

  Future<void> editCard(FlashcardEntry entry, StudyLine line) => _write((
    directory,
  ) async {
    final text = line.text.trim();
    final translation = line.translation.trim();
    if (text.isEmpty || translation.isEmpty) {
      throw ArgumentError('Flashcard text and translation are required');
    }
    final (group, index) = _currentEntry(entry);
    final card = entry.card;
    if (text == card.line.text && translation == card.line.translation) return;
    if (text != card.line.text &&
        group.cards.any((other) {
          return other.language == card.language && other.line.text == text;
        })) {
      throw const DuplicateFlashcardException();
    }
    final updated = Flashcard(
      prompt: (
        line: StudyLine(text: text, translation: translation),
        kind: card.prompt.kind,
      ),
      language: card.language,
      stage: card.stage,
      dueOn: card.dueOn,
    );
    final cards = group.cards.toList()..[index] = updated;
    await _saveGroup(directory, group.copyWith(cards: cards));
  });

  Future<void> deleteCard(FlashcardEntry entry) => _write((directory) async {
    final (group, index) = _currentEntry(entry);
    if (group.cards.length == 1) {
      await _removeGroup(directory, group);
      return;
    }
    final cards = group.cards.toList()..removeAt(index);
    await _saveGroup(directory, group.copyWith(cards: cards));
  });

  Future<void> deleteGroup(String id) => _write((directory) async {
    if (_groups[id] case final group?) await _removeGroup(directory, group);
  });

  (PhotoFlashcards, int) _currentEntry(FlashcardEntry entry) {
    final group = _groups[entry.group.id];
    if (group == null) throw StateError('Flashcard group no longer exists');
    final index = group.cards.indexOf(entry.card);
    if (index == -1) throw StateError('Flashcard has already changed');
    return (group, index);
  }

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

  Future<void> _saveGroup(Directory directory, PhotoFlashcards group) =>
      _commit(directory, {
        ..._groups,
        group.id: group,
      }, {..._pendingPhotoDeletes}..remove(group.id));

  Future<void> _removeGroup(Directory directory, PhotoFlashcards group) async {
    final next = {..._groups}..remove(group.id);
    final photoDeletes = {
      ..._pendingPhotoDeletes,
      if (_photoIdPattern.hasMatch(group.id)) group.id,
    };
    // Commit the index before deleting the photo, so a failed write keeps the
    // original group usable. The index records cleanup across restarts.
    await _commit(directory, next, photoDeletes);
    await _cleanUpPhotos(directory);
  }

  Future<void> _commit(
    Directory directory,
    Map<String, PhotoFlashcards> next,
    Set<String> photoDeletes,
  ) async {
    final json = jsonEncode({
      'version': 1,
      'groups': next.values.map((group) => group.toJson()).toList(),
      if (photoDeletes.isNotEmpty) 'pendingPhotoDeletes': photoDeletes.toList(),
    });
    await _replaceFile(File('${directory.path}/index.json'), utf8.encode(json));
    _groups = next;
    _pendingPhotoDeletes = photoDeletes;
    if (!_disposed) notifyListeners();
  }

  Future<void> _cleanUpPhotos(Directory directory) async {
    for (final id in _pendingPhotoDeletes.toList()) {
      try {
        await File('${directory.path}/$id.image').delete();
      } on PathNotFoundException {
        // A previous attempt already removed the photo.
      } on FileSystemException catch (error) {
        debugPrint('Cleaning up a flashcard photo failed: $error');
        continue;
      }
      _pendingPhotoDeletes.remove(id);
    }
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
