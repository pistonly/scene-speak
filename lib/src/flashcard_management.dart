part of 'flashcard_pages.dart';

class FlashcardLibraryPage extends StatefulWidget {
  const FlashcardLibraryPage({super.key, required this.store});

  final FlashcardStore store;

  @override
  State<FlashcardLibraryPage> createState() => _FlashcardLibraryPageState();
}

class _FlashcardLibraryPageState extends State<FlashcardLibraryPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('知识库')),
    body: SafeArea(
      top: false,
      child: PageWidth(
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) => _library(context),
        ),
      ),
    ),
  );

  Widget _library(BuildContext context) {
    final store = widget.store;
    if (store.loadFailed) {
      return Center(
        child: TextButton(
          onPressed: store.load,
          child: const Text('知识库未能打开，点此重试'),
        ),
      );
    }
    if (!store.ready) return const Center(child: CircularProgressIndicator());
    final groups = store.groups;
    if (groups.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(22),
        child: Text('还没有闪卡。在「看图学」结果页保存句子或词组后，就能在这里找到它们。'),
      );
    }

    final query = _search.text.trim().toLowerCase();
    bool matches(String text) => text.toLowerCase().contains(query);
    final results = groups.where((group) {
      return matches(group.displayTitle) ||
          group.cards.any(
            (card) => matches(card.line.text) || matches(card.line.translation),
          );
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: '搜索分组、外语或中文',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空搜索',
                      onPressed: () => setState(_search.clear),
                      icon: const Icon(Icons.clear),
                    ),
              filled: true,
              fillColor: Palette.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        Expanded(
          child: results.isEmpty
              ? const Center(child: Text('没有找到匹配的闪卡或分组。'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final group = results[index];
                    return SurfaceCard(
                      padding: const EdgeInsets.all(4),
                      child: Material(
                        type: MaterialType.transparency,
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
                            group.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(_groupSummary(group)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => _FlashcardGroupPage(
                                  store: store,
                                  groupId: group.id,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

String _groupSummary(PhotoFlashcards group) =>
    '${group.createdAt.month}月${group.createdAt.day}日 · '
    '${group.cards.length} 张闪卡';

enum _GroupAction { rename, delete }

enum _CardAction { edit, delete }

class _FlashcardGroupPage extends StatefulWidget {
  const _FlashcardGroupPage({required this.store, required this.groupId});

  final FlashcardStore store;
  final String groupId;

  @override
  State<_FlashcardGroupPage> createState() => _FlashcardGroupPageState();
}

class _FlashcardGroupPageState extends State<_FlashcardGroupPage> {
  var _deleting = false;

  Future<void> _rename(PhotoFlashcards group) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LibraryEditor(
      title: '重命名分组',
      fields: [(label: '分组名称', value: group.displayTitle, lines: 1)],
      save: (values) => widget.store.renameGroup(group.id, values.single),
    ),
  );

  Future<void> _edit(FlashcardEntry entry) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LibraryEditor(
      title: '编辑闪卡',
      fields: [
        (label: '外语', value: entry.card.line.text, lines: 3),
        (label: '中文释义', value: entry.card.line.translation, lines: 3),
      ],
      save: (values) => widget.store.editCard(
        entry,
        StudyLine(text: values.first, translation: values.last),
      ),
    ),
  );

  Future<void> _deleteGroup(PhotoFlashcards group) => _confirmDelete(
    title: '删除分组？',
    description:
        '将删除「${group.displayTitle}」中的 ${group.cards.length} 张闪卡及复习记录。'
        '${group.isSample ? '' : '知识库中的照片副本也会删除。'}',
    remove: () => widget.store.deleteGroup(group.id),
  );

  Future<void> _deleteCard(FlashcardEntry entry) => _confirmDelete(
    title: '删除闪卡？',
    description: switch (entry.group) {
      final group when group.cards.length == 1 && group.isSample =>
        '这是本组最后一张闪卡。删除后，分组和复习记录也会移除。',
      final group when group.cards.length == 1 =>
        '这是本组最后一张闪卡。删除后，分组、复习记录和知识库中的照片副本也会移除。',
      _ => '将删除这张闪卡及其复习记录。',
    },
    remove: () => widget.store.deleteCard(entry),
  );

  Future<void> _confirmDelete({
    required String title,
    required String description,
    required Future<void> Function() remove,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text('$description 此操作无法撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: Palette.error),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _deleting = true);
    try {
      await remove();
      if (mounted && widget.store.groupById(widget.groupId) == null) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      debugPrint('Deleting flashcards failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('未能删除，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final group = widget.store.groupById(widget.groupId);
      return PopScope(
        canPop: !_deleting,
        child: Scaffold(
          appBar: AppBar(
            title: Text(group?.displayTitle ?? '照片闪卡'),
            actions: [
              if (group != null)
                PopupMenuButton<_GroupAction>(
                  tooltip: '分组管理',
                  enabled: !_deleting,
                  onSelected: (action) => switch (action) {
                    _GroupAction.rename => _rename(group),
                    _GroupAction.delete => _deleteGroup(group),
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: _GroupAction.rename,
                      child: Text('重命名分组'),
                    ),
                    PopupMenuItem(
                      value: _GroupAction.delete,
                      child: Text(
                        '删除分组',
                        style: TextStyle(color: Palette.error),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: group == null ? null : _groupContent(group),
        ),
      );
    },
  );

  Widget _groupContent(PhotoFlashcards group) => SafeArea(
    top: false,
    child: PageWidth(
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
        itemCount: group.cards.length + 1,
        itemBuilder: (context, index) {
          if (index > 0) {
            return _card((group: group, card: group.cards[index - 1]));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.7,
                child: _SavedPhoto(store: widget.store, group: group),
              ),
              const SizedBox(height: 12),
              Text(
                _groupSummary(group),
                style: const TextStyle(color: Palette.muted),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _deleting
                    ? null
                    : () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => FlashcardReviewPage(
                            store: widget.store,
                            entries: [
                              for (final card in group.cards)
                                (group: group, card: card),
                            ],
                            scheduled: false,
                          ),
                        ),
                      ),
                icon: const Icon(Icons.style_outlined),
                label: const Text('翻卡练习'),
              ),
              const SizedBox(height: 14),
            ],
          );
        },
      ),
    ),
  );

  Widget _card(FlashcardEntry entry) {
    final card = entry.card;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SurfaceCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${card.language.label} · ${card.prompt.kind.label}',
                    style: const TextStyle(color: Palette.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    card.line.text,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(card.line.translation),
                ],
              ),
            ),
            PopupMenuButton<_CardAction>(
              tooltip: '管理闪卡',
              enabled: !_deleting,
              onSelected: (action) => switch (action) {
                _CardAction.edit => _edit(entry),
                _CardAction.delete => _deleteCard(entry),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: _CardAction.edit, child: Text('编辑闪卡')),
                PopupMenuItem(
                  value: _CardAction.delete,
                  child: Text('删除闪卡', style: TextStyle(color: Palette.error)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryEditor extends StatefulWidget {
  const _LibraryEditor({
    required this.title,
    required this.fields,
    required this.save,
  });

  final String title;
  final List<({String label, String value, int lines})> fields;
  final Future<void> Function(List<String>) save;

  @override
  State<_LibraryEditor> createState() => _LibraryEditorState();
}

class _LibraryEditorState extends State<_LibraryEditor> {
  final _form = GlobalKey<FormState>();
  late final _values = widget.fields.map((field) => field.value).toList();
  String? _error;
  var _saving = false;

  Future<void> _submit() async {
    final form = _form.currentState!;
    if (_saving || !form.validate()) return;
    form.save();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_values);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (error is! DuplicateFlashcardException) {
        debugPrint('Saving flashcard changes failed: $error');
      }
      if (mounted) {
        setState(() {
          _error = error is DuplicateFlashcardException
              ? '本组已有相同的外语闪卡。'
              : '未能保存修改，请重试。';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, field) in widget.fields.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextFormField(
                  initialValue: field.value,
                  readOnly: _saving,
                  minLines: 1,
                  maxLines: field.lines,
                  decoration: InputDecoration(labelText: field.label),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? '请输入${field.label}'
                      : null,
                  onSaved: (value) => _values[index] = value!.trim(),
                ),
              ),
            if (_error case final error?)
              Text(error, style: const TextStyle(color: Palette.error)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? '正在保存…' : '保存'),
        ),
      ],
    ),
  );
}
