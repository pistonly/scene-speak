import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'design.dart';
import 'flashcard_store.dart';
import 'narration.dart';
import 'practice.dart';

class PictureLessonPage extends StatefulWidget {
  const PictureLessonPage({
    super.key,
    required this.lesson,
    required this.flashcards,
    required this.language,
    required this.level,
    required this.photo,
  });

  final PictureLesson lesson;
  final FlashcardStore flashcards;
  final PracticeLanguage language;
  final PracticeLevel level;
  final Uint8List? photo;

  @override
  State<PictureLessonPage> createState() => _PictureLessonPageState();
}

class _PictureLessonPageState extends State<PictureLessonPage>
    with Narration<PictureLessonPage> {
  final _revealed = <int>{};
  late final _photoId = FlashcardStore.photoId(widget.photo);
  late final _prompts = <FlashcardPrompt>[
    for (final line in widget.lesson.sentences)
      (line: line, kind: FlashcardKind.sentence),
    for (final line in widget.lesson.phrases)
      (line: line, kind: FlashcardKind.phrase),
  ];
  var _saving = false;

  @override
  PracticeLanguage get narrationLanguage => widget.language;

  void _toggleTranslation(int index) {
    setState(() {
      if (!_revealed.remove(index)) _revealed.add(index);
    });
  }

  bool _isSaved(FlashcardPrompt prompt) =>
      widget.flashcards.contains(_photoId, widget.language, prompt.line);

  Future<void> _save(List<FlashcardPrompt> prompts) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final added = await widget.flashcards.save(
        photo: widget.photo,
        language: widget.language,
        prompts: prompts,
      );
      if (mounted) _showMessage(added == 0 ? '这些闪卡已在知识库中。' : '已保存 $added 张闪卡。');
    } catch (error) {
      debugPrint('Saving photo flashcards failed: $error');
      if (mounted) _showMessage('闪卡未能保存，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _line(int index, String audioLabel) {
    final prompt = _prompts[index];
    final line = prompt.line;
    return _StudyLineCard(
      line: line,
      saved: _isSaved(prompt),
      revealed: _revealed.contains(index),
      audioLabel: audioLabel,
      audioStatus: narrationStatus(line.text),
      onToggleTranslation: () => _toggleTranslation(index),
      onSpeak: () => playNarration(line.text),
      onSave: _saving || _isSaved(prompt) ? null : () => _save([prompt]),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.flashcards,
    builder: (context, _) => _buildLesson(context),
  );

  Widget _buildLesson(BuildContext context) {
    final photo = widget.photo;
    final sentences = widget.lesson.sentences;
    final phrases = widget.lesson.phrases;
    final savedAll = _prompts.every(_isSaved);
    final heading = Theme.of(
      context,
    ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800);

    return Scaffold(
      appBar: AppBar(title: const Text('看图学')),
      body: SafeArea(
        top: false,
        child: PageWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: ColoredBox(
                  color: Palette.petrol,
                  child: AspectRatio(
                    aspectRatio: 1.7,
                    child: photo == null
                        ? Image.asset(
                            samplePhoto,
                            fit: BoxFit.contain,
                            semanticLabel: '咖啡店菜单',
                          )
                        : Image.memory(
                            photo,
                            fit: BoxFit.contain,
                            semanticLabel: '练习照片',
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${widget.language.label} · ${widget.level.label}',
                style: const TextStyle(
                  fontSize: 13,
                  color: Palette.petrol,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _saving || savedAll ? null : () => _save(_prompts),
                icon: Icon(
                  savedAll ? Icons.bookmark_added : Icons.bookmark_add_outlined,
                ),
                label: Text(savedAll ? '整课已保存' : '保存整课到知识库'),
              ),
              const SizedBox(height: 15),
              Text('场景描述', style: heading),
              const SizedBox(height: 10),
              for (var i = 0; i < sentences.length; i++)
                _line(i, '朗读句子 ${i + 1}'),
              if (phrases.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('实用词组', style: heading),
                const SizedBox(height: 10),
                for (var i = 0; i < phrases.length; i++)
                  _line(sentences.length + i, '朗读词组 ${i + 1}'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StudyLineCard extends StatelessWidget {
  const _StudyLineCard({
    required this.line,
    required this.saved,
    required this.revealed,
    required this.audioLabel,
    required this.audioStatus,
    required this.onToggleTranslation,
    required this.onSpeak,
    required this.onSave,
  });

  final StudyLine line;
  final bool saved;
  final bool revealed;
  final String audioLabel;
  final String? audioStatus;
  final VoidCallback onToggleTranslation;
  final VoidCallback onSpeak;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SurfaceCard(
      padding: const EdgeInsets.fromLTRB(15, 10, 8, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.text,
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (revealed)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      line.translation,
                      style: const TextStyle(color: Palette.muted, height: 1.4),
                    ),
                  ),
                TextButton(
                  onPressed: onToggleTranslation,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.centerLeft,
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                  child: Text(revealed ? '收起中文' : '看中文'),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onSave,
            tooltip: saved ? '已保存闪卡' : '保存为闪卡',
            icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border_outlined),
          ),
          IconButton(
            onPressed: onSpeak,
            tooltip: audioStatus ?? audioLabel,
            icon: Icon(
              audioStatus == null ? Icons.volume_up_outlined : Icons.graphic_eq,
              color: Palette.petrol,
            ),
          ),
        ],
      ),
    ),
  );
}
