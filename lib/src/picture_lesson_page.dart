import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'design.dart';
import 'narration.dart';
import 'practice.dart';

class PictureLessonPage extends StatefulWidget {
  const PictureLessonPage({
    super.key,
    required this.lesson,
    required this.language,
    required this.level,
    required this.photo,
  });

  final PictureLesson lesson;
  final PracticeLanguage language;
  final PracticeLevel level;
  final Uint8List? photo;

  @override
  State<PictureLessonPage> createState() => _PictureLessonPageState();
}

class _PictureLessonPageState extends State<PictureLessonPage>
    with Narration<PictureLessonPage> {
  final _revealed = <int>{};

  @override
  PracticeLanguage get narrationLanguage => widget.language;

  void _toggleTranslation(int index) {
    setState(() {
      if (!_revealed.remove(index)) _revealed.add(index);
    });
  }

  Widget _line(StudyLine line, int index, String audioLabel) {
    return _StudyLineCard(
      line: line,
      revealed: _revealed.contains(index),
      audioLabel: audioLabel,
      audioStatus: narrationStatus(line.text),
      onToggleTranslation: () => _toggleTranslation(index),
      onSpeak: () => playNarration(line.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final sentences = widget.lesson.sentences;
    final phrases = widget.lesson.phrases;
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
              const SizedBox(height: 15),
              Text('场景描述', style: heading),
              const SizedBox(height: 10),
              for (var i = 0; i < sentences.length; i++)
                _line(sentences[i], i, '朗读句子 ${i + 1}'),
              const SizedBox(height: 12),
              Text('实用词组', style: heading),
              const SizedBox(height: 10),
              for (var i = 0; i < phrases.length; i++)
                _line(phrases[i], sentences.length + i, '朗读词组 ${i + 1}'),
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
    required this.revealed,
    required this.audioLabel,
    required this.audioStatus,
    required this.onToggleTranslation,
    required this.onSpeak,
  });

  final StudyLine line;
  final bool revealed;
  final String audioLabel;
  final String? audioStatus;
  final VoidCallback onToggleTranslation;
  final VoidCallback onSpeak;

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
