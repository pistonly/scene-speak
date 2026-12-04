import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cafe_sample.dart';
import 'design.dart';
import 'model_sheet.dart';
import 'model_store.dart';
import 'narration.dart';
import 'practice.dart';
import 'practice_request.dart';

class LessonPage extends StatefulWidget {
  const LessonPage({
    super.key,
    required this.scenario,
    required this.language,
    required this.level,
    required this.tutor,
    required this.photo,
  });

  final Scenario scenario;
  final PracticeLanguage language;
  final PracticeLevel level;
  final LocalTutor? tutor;
  final Uint8List? photo;

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> with Narration<LessonPage> {
  @override
  PracticeLanguage get narrationLanguage => widget.language;

  final _draft = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _history = <PracticeTurn>[];
  String? _pending;
  PracticeRequest? _request;
  String? _error;
  TurnResult? _lastReply;
  var _hintVisible = false;
  var _modelIssue = false;

  Scenario get _scenario => widget.scenario;
  bool get _done => _history.length == roundCount;
  String get _hint => _lastReply?.hint ?? _scenario.hint;

  @override
  void dispose() {
    _leave();
    _draft.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _leave() {
    final request = _request;
    _request = null;
    request?.cancel();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 230),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _send() async {
    final draft = _draft.value;
    final answer = draft.text.trim();
    if (_pending != null || _done || answer.isEmpty) return;
    final request = PracticeRequest();
    _draft.clear();
    _focus.unfocus();
    setState(() {
      _pending = answer;
      _request = request;
      _error = null;
      _hintVisible = false;
      _modelIssue = false;
    });
    _toBottom();

    try {
      final tutor = widget.tutor;
      final result = tutor == null
          ? CafeSample.next(_history, answer)
          : await request.run(
              () => tutor.continuePractice(
                scenario: _scenario,
                language: widget.language,
                level: widget.level,
                history: List.unmodifiable(_history),
                answer: answer,
                request: request,
              ),
              timeout: const Duration(seconds: 90),
            );
      if (!mounted || !identical(_request, request)) return;
      setState(() {
        _history.add(PracticeTurn(learner: answer, partner: result.reply));
        _pending = null;
        _request = null;
        _lastReply = result;
      });
      _toBottom();
    } catch (error) {
      if (!mounted || !identical(_request, request)) return;
      if (error is! PracticeCancelled) {
        debugPrint('Practice reply failed: $error');
      }
      _draft.value = draft;
      setState(() {
        _pending = null;
        _request = null;
        _modelIssue = error is ModelUnavailableException;
        _error = switch (error) {
          PracticeCancelled() => '已取消生成，你的回答已恢复。',
          TimeoutException() => '回复生成超时。你的回答已恢复，可以再次发送。',
          ModelUnavailableException() => '本地模型暂时不可用。你的回答已恢复。',
          _ => '这次回复生成失败。你的回答已恢复，可以再次发送。',
        };
      });
      _toBottom();
    }
  }

  void _toggleHint() {
    setState(() => _hintVisible = !_hintVisible);
    if (_hintVisible) _toBottom();
  }

  void _useHint() {
    _draft.value = TextEditingValue(
      text: _hint,
      selection: TextSelection.collapsed(offset: _hint.length),
    );
    setState(() => _hintVisible = false);
    _focus.requestFocus();
  }

  void _restart() {
    setState(() {
      _history.clear();
      _lastReply = null;
      _error = null;
      _hintVisible = false;
      _draft.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _done ? '练习完成' : '情景对话',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            if (_pending != null)
              TextButton(
                onPressed: _request?.cancel,
                child: const Text('取消生成'),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 22),
              child: Text(
                '${_history.length} / $roundCount 轮',
                style: const TextStyle(
                  color: Palette.petrol,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: PageWidth(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      for (var i = 0; i < roundCount; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: i < _history.length
                                  ? Palette.petrol
                                  : Palette.line,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    children: [
                      _SceneCard(
                        scenario: _scenario,
                        photo: widget.photo,
                        language: widget.language,
                        level: widget.level,
                        demo: widget.tutor == null,
                      ),
                      const SizedBox(height: 14),
                      _ChatBubble(
                        label: _scenario.role,
                        text: _scenario.opening,
                        onSpeak: () => playNarration(_scenario.opening),
                        speechStatus: narrationStatus(_scenario.opening),
                      ),
                      for (final turn in _history) ...[
                        _ChatBubble(
                          label: '你',
                          text: turn.learner,
                          fromUser: true,
                        ),
                        _ChatBubble(
                          label: _scenario.role,
                          text: turn.partner,
                          onSpeak: () => playNarration(turn.partner),
                          speechStatus: narrationStatus(turn.partner),
                        ),
                      ],
                      if (_pending case final pending?) ...[
                        _ChatBubble(label: '你', text: pending, fromUser: true),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                '正在准备下一句…',
                                style: TextStyle(color: Palette.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_error case final error?) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            error,
                            style: const TextStyle(color: Palette.error),
                          ),
                        ),
                      ],
                      if (_modelIssue)
                        TextButton(
                          onPressed: () =>
                              showModelSheet(context, widget.tutor!.store),
                          child: const Text('检查端侧模型'),
                        ),
                      if (_hintVisible)
                        SurfaceCard(
                          color: Palette.cream,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '你可以这样说',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Palette.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(_hint, style: theme.textTheme.titleMedium),
                              TextButton.icon(
                                onPressed: _useHint,
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                label: const Text('填入回复'),
                              ),
                            ],
                          ),
                        ),
                      if (_done) ...[
                        _FeedbackCard(
                          reply: _lastReply!,
                          onSpeak: () => playNarration(_lastReply!.phrase),
                          speechStatus: narrationStatus(_lastReply!.phrase),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _restart,
                          child: const Text('再练一次'),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!_done) _composer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _composer() => DecoratedBox(
    decoration: const BoxDecoration(
      color: Palette.background,
      border: Border(top: BorderSide(color: Palette.line)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 5, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: _pending == null ? _toggleHint : null,
            icon: Icon(
              _hintVisible ? Icons.lightbulb : Icons.lightbulb_outline,
              size: 17,
            ),
            label: Text(_hintVisible ? '收起提示' : '不知道怎么说？'),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _draft,
                  focusNode: _focus,
                  readOnly: _pending != null,
                  minLines: 1,
                  maxLines: 3,
                  inputFormatters: [LengthLimitingTextInputFormatter(220)],
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: '用${widget.language.label}回复…',
                    isDense: true,
                    filled: true,
                    fillColor: Palette.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(17),
                      borderSide: const BorderSide(color: Palette.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(17),
                      borderSide: const BorderSide(color: Palette.line),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder(
                valueListenable: _draft,
                builder: (context, value, _) => IconButton.filled(
                  onPressed: _pending == null && value.text.trim().isNotEmpty
                      ? _send
                      : null,
                  tooltip: '发送',
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  icon: const Icon(Icons.arrow_upward, size: 22),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _SceneCard extends StatelessWidget {
  const _SceneCard({
    required this.scenario,
    required this.photo,
    required this.language,
    required this.level,
    required this.demo,
  });

  final Scenario scenario;
  final Uint8List? photo;
  final PracticeLanguage language;
  final PracticeLevel level;
  final bool demo;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    color: Palette.green,
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 62,
            height: 70,
            child: photo != null
                ? Image.memory(
                    photo!,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const Icon(Icons.photo_outlined),
                  )
                : Image.asset(
                    samplePhoto,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${demo ? '内置示例 · ' : ''}${language.label} · ${level.label}',
                style: const TextStyle(fontSize: 11, color: Palette.muted),
              ),
              const SizedBox(height: 3),
              Text(
                scenario.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                scenario.goal,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: Palette.muted,
                ),
              ),
              if (!demo) ...[
                const SizedBox(height: 5),
                Text(
                  '照片线索 · ${scenario.evidence}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Palette.muted),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.label,
    required this.text,
    this.fromUser = false,
    this.onSpeak,
    this.speechStatus,
  });

  final String label;
  final String text;
  final bool fromUser;
  final VoidCallback? onSpeak;
  final String? speechStatus;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Align(
      alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.88),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 11),
          decoration: BoxDecoration(
            color: fromUser ? Palette.petrol : Palette.surface,
            borderRadius: BorderRadius.circular(17),
            border: fromUser ? null : Border.all(color: Palette.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: fromUser ? Palette.apricot : Palette.muted,
                      ),
                    ),
                  ),
                  if (onSpeak != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: onSpeak,
                      tooltip: speechStatus ?? '朗读',
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 30,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        speechStatus == null
                            ? Icons.volume_up_outlined
                            : Icons.graphic_eq,
                        size: 17,
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                text,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.42,
                  color: fromUser ? Palette.surface : Palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    required this.reply,
    required this.onSpeak,
    this.speechStatus,
  });

  final TurnResult reply;
  final VoidCallback onSpeak;
  final String? speechStatus;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    color: Palette.cream,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.task_alt, color: Palette.petrol, size: 20),
            SizedBox(width: 8),
            Text(
              '练习反馈',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(reply.feedback, style: const TextStyle(fontSize: 14, height: 1.5)),
        const SizedBox(height: 12),
        const Text(
          '下次可以这样说',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: Palette.muted,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                reply.phrase,
                style: const TextStyle(
                  fontSize: 17,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: speechStatus ?? '朗读这句话',
              onPressed: onSpeak,
              icon: Icon(
                speechStatus == null
                    ? Icons.volume_up_outlined
                    : Icons.graphic_eq,
              ),
            ),
          ],
        ),
        Text(reply.translation, style: const TextStyle(color: Palette.muted)),
      ],
    ),
  );
}
