import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cafe_sample.dart';
import 'design.dart';
import 'lesson_page.dart';
import 'model_sheet.dart';
import 'model_store.dart';
import 'practice.dart';

class PhotoPage extends StatefulWidget {
  const PhotoPage({
    super.key,
    required this.photo,
    required this.store,
    required this.tutor,
    required this.language,
    required this.level,
  });

  final Uint8List? photo;
  final ModelStore store;
  final LocalTutor tutor;
  final PracticeLanguage language;
  final PracticeLevel level;

  @override
  State<PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends State<PhotoPage> {
  static const _platform = MethodChannel('scene_speak/platform');
  var _generating = false;
  String? _error;
  bool get _sample => widget.photo == null;

  Future<void> _generate() async {
    if (_generating) return;
    if (!widget.store.ready) {
      await showModelSheet(context, widget.store);
      return;
    }
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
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

      final scenario = await widget.tutor.createScenario(
        await _prepareForModel(source),
        widget.language,
      );
      if (!mounted) return;
      setState(() => _generating = false);
      await _openLesson(scenario, demo: false);
    } catch (error) {
      debugPrint('Scene generation failed: $error');
      if (!mounted) return;
      setState(() {
        _generating = false;
        _error = '这张照片暂时未能生成练习。可以重试，或选一张更清楚的照片。';
      });
    }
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
      canPop: !_generating,
      child: Scaffold(
        appBar: AppBar(title: Text(_sample ? '咖啡店点单' : '练习照片')),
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
                            ? '试着点一杯咖啡，请店员把牛奶换成燕麦奶。'
                            : '模型会根据照片中的线索安排一个角色和任务，然后陪你练三轮。',
                        style: const TextStyle(
                          height: 1.5,
                          color: Palette.muted,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 11),
                      Text(
                        _sample
                            ? '示例 · 英语 · 入门'
                            : '${widget.language.label} · ${widget.level.label}',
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
                if (_generating) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  const Text(
                    '正在本机读图并准备对话。首次载入模型可能需要一点时间。',
                    style: TextStyle(color: Palette.muted),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_sample) ...[
                  FilledButton.icon(
                    onPressed: _generating
                        ? null
                        : () => _openLesson(CafeSample.scenario, demo: true),
                    icon: const Icon(Icons.chat_bubble_outline, size: 19),
                    label: const Text('开始英语示例'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _generating ? null : _generate,
                    icon: const Icon(Icons.document_scanner_outlined, size: 19),
                    label: Text(
                      _generating ? '正在生成' : '用模型生成 · ${widget.language.label}',
                    ),
                  ),
                ] else
                  FilledButton.icon(
                    onPressed: _generating ? null : _generate,
                    icon: const Icon(Icons.chat_bubble_outline, size: 19),
                    label: Text(_generating ? '正在生成' : '生成练习'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
