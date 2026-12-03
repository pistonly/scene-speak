import 'package:flutter/material.dart';

import 'design.dart';
import 'flashcard_store.dart';
import 'narration.dart';
import 'practice.dart';

class FlashcardLibraryPage extends StatelessWidget {
  const FlashcardLibraryPage({super.key, required this.store});

  final FlashcardStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('知识库')),
    body: SafeArea(
      top: false,
      child: PageWidth(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            if (store.loadFailed) {
              return Center(
                child: TextButton(
                  onPressed: store.load,
                  child: const Text('知识库未能打开，点此重试'),
                ),
              );
            }
            if (!store.ready) {
              return const Center(child: CircularProgressIndicator());
            }
            if (store.groups.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(22),
                child: Text('还没有闪卡。在「看图学」结果页保存句子或词组后，就能在这里找到它们。'),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
              children: [
                for (final group in store.groups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SurfaceCard(
                      padding: const EdgeInsets.all(4),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        leading: SizedBox(
                          width: 54,
                          height: 54,
                          child: _SavedPhoto(
                            store: store,
                            group: group,
                            fit: BoxFit.cover,
                          ),
                        ),
                        title: Text(
                          group.isSample
                              ? '咖啡店菜单'
                              : group.cards.first.line.translation,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${group.createdAt.month}月${group.createdAt.day}日 · '
                          '${group.cards.length} 张闪卡',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => FlashcardReviewPage(
                              store: store,
                              entries: [
                                for (final card in group.cards)
                                  (group: group, card: card),
                              ],
                              scheduled: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class FlashcardReviewPage extends StatefulWidget {
  const FlashcardReviewPage({
    super.key,
    required this.store,
    required this.entries,
    required this.scheduled,
  });

  final FlashcardStore store;
  final List<FlashcardEntry> entries;
  final bool scheduled;

  @override
  State<FlashcardReviewPage> createState() => _FlashcardReviewPageState();
}

class _FlashcardReviewPageState extends State<FlashcardReviewPage>
    with Narration<FlashcardReviewPage> {
  var _index = 0;
  var _revealed = false;
  var _grading = false;

  @override
  PracticeLanguage get narrationLanguage =>
      widget.entries[_index].card.language;

  void _advance() => setState(() {
    _index++;
    _revealed = false;
  });

  Future<void> _grade(FlashcardGrade grade) async {
    if (_grading) return;
    setState(() => _grading = true);
    try {
      await widget.store.grade(widget.entries[_index], grade);
      if (mounted) _advance();
    } catch (error) {
      debugPrint('Saving flashcard review failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('复习进度未能保存，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _grading = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_grading,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.scheduled ? '今日复习' : '照片闪卡')),
      body: SafeArea(
        top: false,
        child: PageWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
            children: _index == widget.entries.length
                ? [
                    SurfaceCard(
                      child: Text(
                        widget.entries.isEmpty
                            ? widget.store.groups.isEmpty
                                  ? '还没有闪卡。先在「看图学」保存想记的句子或词组。'
                                  : '今天没有到期的闪卡。'
                            : widget.scheduled
                            ? '已完成 ${widget.entries.length} 张闪卡，复习进度已保存。'
                            : '已浏览本组 ${widget.entries.length} 张闪卡。',
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('返回'),
                    ),
                  ]
                : _cardContent(context, widget.entries[_index]),
          ),
        ),
      ),
    ),
  );

  List<Widget> _cardContent(BuildContext context, FlashcardEntry entry) {
    final card = entry.card;
    final speech = narrationStatus(card.line.text);
    return [
      Text(
        '${card.language.label} · ${card.prompt.kind.label}  ·  '
        '${_index + 1} / ${widget.entries.length}',
        style: const TextStyle(
          color: Palette.petrol,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 12),
      AspectRatio(
        aspectRatio: 1.7,
        child: _SavedPhoto(store: widget.store, group: entry.group),
      ),
      const SizedBox(height: 12),
      SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              card.line.translation,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_revealed) ...[
              const Divider(height: 24, color: Palette.line),
              Text(
                card.line.text,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              TextButton.icon(
                onPressed: speech != null
                    ? null
                    : () => playNarration(card.line.text),
                icon: const Icon(Icons.volume_up_outlined),
                label: Text(speech ?? '朗读答案'),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (!_revealed)
        FilledButton(
          onPressed: () => setState(() => _revealed = true),
          child: const Text('翻卡看答案'),
        )
      else if (widget.scheduled) ...[
        const Text('刚才回想得怎么样？', style: TextStyle(color: Palette.muted)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final grade in FlashcardGrade.values)
              OutlinedButton(
                onPressed: _grading || speech != null
                    ? null
                    : () => _grade(grade),
                child: Text(grade.label),
              ),
          ],
        ),
      ] else
        FilledButton(
          onPressed: speech != null ? null : _advance,
          child: Text(_index + 1 == widget.entries.length ? '完成' : '下一张'),
        ),
    ];
  }
}

class _SavedPhoto extends StatelessWidget {
  const _SavedPhoto({
    required this.store,
    required this.group,
    this.fit = BoxFit.contain,
  });

  final FlashcardStore store;
  final PhotoFlashcards group;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: ColoredBox(
      color: Palette.petrol,
      child: group.isSample
          ? Image.asset(samplePhoto, fit: fit, semanticLabel: '咖啡店菜单')
          : Image.file(
              store.photoFile(group),
              fit: fit,
              semanticLabel: '闪卡照片',
              errorBuilder: (_, _, _) => const Center(
                child: Icon(Icons.broken_image_outlined, color: Colors.white),
              ),
            ),
    ),
  );
}
