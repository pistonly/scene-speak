import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cafe_sample.dart';
import 'design.dart';
import 'flashcard_store.dart';
import 'lesson_page.dart';
import 'model_sheet.dart';
import 'model_store.dart';
import 'picture_lesson_page.dart';
import 'practice.dart';
import 'practice_request.dart';

enum _PhotoMode { picture, conversation }

class PhotoPage extends StatefulWidget {
  const PhotoPage({
    super.key,
    required this.photo,
    required this.store,
    required this.tutor,
    required this.flashcards,
    required this.language,
    required this.level,
  });

  final Uint8List? photo;
  final ModelStore store;
  final LocalTutor tutor;
  final FlashcardStore flashcards;
  final PracticeLanguage language;
  final PracticeLevel level;

  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  static const _platform = MethodChannel('scene_speak/platform');
  _PhotoMode? _activeMode;
  PracticeRequest? _request;
  String? _error;
  var _modelIssue = false;
  PictureLesson? _pictureLesson;
  Scenario? _scenario;

  bool get _generating => _activeMode != null;
  bool get _sample => widget.photo == null;

  void _leave() {
    final request = _request;
    _request = null;
    request?.cancel();
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }

  Future<T?> _generate<T>(
    _PhotoMode mode,
    Future<T> Function(Uint8List, PracticeRequest) create,
  ) async {
    if (_generating) return null;
    if (!widget.store.ready) {
      await showModelSheet(context, widget.store);
      return null;
    }
    final request = PracticeRequest();
    setState(() {
      _activeMode = mode;
      _request = request;
      _error = null;
      _modelIssue = false;
    });
    try {
      return await request.run(() async {
        final bytes = widget.photo;
        final Uint8List source;
        if (bytes == null) {
          final asset = await rootBundle.load(samplePhoto);
          source = asset.buffer.asUint8List(
            asset.offsetInBytes,
            asset.lengthInBytes,
          );
        } else {
          source = bytes;
        }
        request.checkActive();
        final prepared = await _prepareForModel(source);
        request.checkActive();
        return create(prepared, request);
      }, timeout: const Duration(minutes: 3));
    } catch (error) {
      if (!identical(_request, request)) return null;
      _modelIssue = error is ModelUnavailableException;
      _error = switch (error) {
        PracticeCancelled() => '已取消生成。',
        TimeoutException() => '生成超时。可以重试。',
        ModelUnavailableException() => '本地模型暂时不可用，请检查模型文件。',
        FormatException() => '未能生成符合练习语言的内容，请重试。',
        _ => '这张照片暂时未能生成练习。可以重试，或选一张更清楚的照片。',
      };
      if (error is! PracticeCancelled) {
        debugPrint('Photo exercise generation failed: $error');
      }
      return null;
    } finally {
      if (mounted && identical(_request, request)) {
        setState(() {
          _request = null;
          _activeMode = null;
        });
      }
    }
  }

  Future<void> _openPicture() async {
    final lesson =
        _pictureLesson ??
        await _generate(
          _PhotoMode.picture,
          (input, request) => widget.tutor.describePicture(
            input,
            widget.language,
            widget.level,
            request: request,
          ),
        );
    if (lesson == null ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _pictureLesson = lesson;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PictureLessonPage(
          lesson: lesson,
          flashcards: widget.flashcards,
          language: widget.language,
          level: widget.level,
          photo: widget.photo,
        ),
      ),
    );
  }

  Future<void> _openConversation() async {
    final scenario =
        _scenario ??
        await _generate(
          _PhotoMode.conversation,
          (input, request) => widget.tutor.createScenario(
            input,
            widget.language,
            request: request,
          ),
        );
    if (scenario == null ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _scenario = scenario;
    await _openLesson(scenario, demo: false);
  }

  Future<Uint8List> _prepareForModel(Uint8List bytes) async {
    // The simulator runs the vision encoder on CPU. One base 448-pixel
    // image avoids the larger multi-slice encoding used for device photos.
    final simulator =
        Platform.isIOS &&
        await _platform.invokeMethod<bool>('isSimulator') == true;
    final maxSide = simulator ? 448 : 1024;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final image = await ui.ImageDescriptor.encoded(buffer);
      try {
        final wider = image.width >= image.height;
        final longest = wider ? image.width : image.height;
        final resize = longest > maxSide;
        final supported =
            bytes.length > 3 &&
            ((bytes[0] == 0xff && bytes[1] == 0xd8) ||
                (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4e));
        if (!resize && supported) return bytes;

        final codec = await image.instantiateCodec(
          targetWidth: resize && wider ? maxSide : null,
          targetHeight: resize && !wider ? maxSide : null,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            final data = await frame.image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (data == null) {
              throw const FormatException('Cannot encode photo.');
            }
            return data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        image.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  Future<void> _openLesson(Scenario scenario, {required bool demo}) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => LessonPage(
            scenario: scenario,
            language: demo ? CafeSample.language : widget.language,
            level: demo ? CafeSample.level : widget.level,
            tutor: demo ? null : widget.tutor,
            photo: widget.photo,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_sample ? '咖啡店点单' : '练习照片'),
          actions: [
            if (_generating)
              TextButton(
                onPressed: _request?.cancel,
                child: const Text('取消生成'),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: PageWidth(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: ColoredBox(
                    color: Palette.petrol,
                    child: AspectRatio(
                      aspectRatio: 1.12,
                      child: _sample
                          ? Image.asset(
                              samplePhoto,
                              fit: BoxFit.cover,
                              alignment: const Alignment(0, -0.28),
                              semanticLabel: 'Daybreak 咖啡店菜单',
                            )
                          : Image.memory(
                              widget.photo!,
                              fit: BoxFit.contain,
                              semanticLabel: '选中的练习照片',
                              errorBuilder: (_, _, _) => const Center(
                                child: Text(
                                  '无法预览这张照片',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _sample ? '一杯燕麦奶拿铁' : '用这张照片练习',
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        _sample
                            ? '用菜单学习怎么描述眼前的东西，或试着和店员点单。'
                            : '听听眼前的东西怎么说，或用这张照片练三轮对话。',
                        style: const TextStyle(
                          height: 1.5,
                          color: Palette.muted,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 11),
                      Text(
                        '${_sample ? '示例照片 · ' : ''}'
                        '${widget.language.label} · ${widget.level.label}',
                        style: const TextStyle(
                          color: Palette.petrol,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_error case final error?) ...[
                  Text(error, style: const TextStyle(color: Palette.error)),
                  const SizedBox(height: 10),
                ],
                if (_modelIssue)
                  TextButton(
                    onPressed: () => showModelSheet(context, widget.store),
                    child: const Text('检查端侧模型'),
                  ),
                if (_activeMode case final mode?) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(
                    mode == _PhotoMode.picture
                        ? '正在本机读图并生成描述。'
                        : '正在本机读图并准备对话。',
                    style: const TextStyle(color: Palette.muted),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton.icon(
                  onPressed: _generating ? null : _openPicture,
                  icon: const Icon(Icons.image_outlined, size: 19),
                  label: const Text('看图学'),
                ),
                const SizedBox(height: 8),
                if (_sample) ...[
                  OutlinedButton.icon(
                    onPressed: _generating
                        ? null
                        : () => _openLesson(CafeSample.scenario, demo: true),
                    icon: const Icon(Icons.chat_bubble_outline, size: 19),
                    label: const Text('开始英语示例'),
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  onPressed: _generating ? null : _openConversation,
                  icon: const Icon(Icons.chat_bubble_outline, size: 19),
                  label: Text(
                    _sample ? '生成情景对话 · ${widget.language.label}' : '情景对话',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
