import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'design.dart';
import 'flashcard_pages.dart';
import 'flashcard_store.dart';
import 'model_sheet.dart';
import 'model_store.dart';
import 'photo_page.dart';
import 'practice.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.tutor,
    required this.flashcards,
  });

  final ModelStore store;
  final LocalTutor tutor;
  final FlashcardStore flashcards;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _picker = ImagePicker();
  var _language = PracticeLanguage.english;
  var _level = PracticeLevel.beginner;
  var _picking = false;
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshReviewDate);
    _scheduleMidnight();
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _restorePhoto());
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _refreshReviewDate() {
    setState(() {});
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), _refreshReviewDate);
  }

  Future<void> _restorePhoto() async {
    try {
      final data = await _picker.retrieveLostData();
      if (!mounted || data.isEmpty) return;
      final files = data.files;
      if (files != null && files.isNotEmpty) {
        await _showPhoto(await files.first.readAsBytes());
      } else if (data.exception != null) {
        _showMessage('上次的照片未能打开，请重新选择。');
      }
    } catch (_) {
      if (mounted) _showMessage('上次的照片未能打开，请重新选择。');
    }
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 88,
        requestFullMetadata: false,
      );
      if (file != null && mounted) {
        await _showPhoto(await file.readAsBytes());
      }
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showMessage(switch (error.code) {
        'camera_access_denied' ||
        'camera_access_restricted' => '无法使用相机。可在系统设置中检查相机权限，或从相册选图。',
        'photo_access_denied' ||
        'photo_access_restricted' => '无法读取相册。可在系统设置中检查照片权限。',
        _ when source == ImageSource.camera => '当前设备的相机不可用。可以从相册选图或体验示例。',
        _ => '照片未能打开，请重新选择。',
      });
    } catch (_) {
      if (mounted) _showMessage('照片未能打开，请重新选择。');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _showPhoto([Uint8List? photo]) async {
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PhotoPage(
          photo: photo,
          store: widget.store,
          tutor: widget.tutor,
          flashcards: widget.flashcards,
          language: _language,
          level: _level,
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
            children: [
              Row(
                children: [
                  const BrandMark(),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      '随拍外语',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Palette.ink,
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: widget.store,
                    builder: (context, _) => _ModelStatus(store: widget.store),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              const Text(
                '拍下眼前，\n练一句外语。',
                style: TextStyle(
                  fontSize: 45,
                  height: 1.12,
                  color: Palette.ink,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -2.3,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '从一张照片开始，在真实场景里练外语。',
                style: TextStyle(
                  fontSize: 14,
                  color: Palette.muted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _picking
                          ? null
                          : () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 20),
                      label: const Text('拍照'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _picking
                          ? null
                          : () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 19),
                      label: const Text('从相册选'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 13,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SettingLabel('练习语言'),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final language in PracticeLanguage.values)
                          _SettingChoice(
                            label: language.label,
                            selected: _language == language,
                            onTap: () => setState(() => _language = language),
                          ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Divider(height: 1, color: Palette.line),
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(right: 7),
                          child: _SettingLabel('难度'),
                        ),
                        for (final level in PracticeLevel.values)
                          _SettingChoice(
                            label: level.label,
                            selected: _level == level,
                            onTap: () => setState(() => _level = level),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: widget.flashcards,
                builder: (context, _) {
                  final store = widget.flashcards;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: !store.ready
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => FlashcardReviewPage(
                                    store: store,
                                    entries: store.due,
                                    scheduled: true,
                                  ),
                                ),
                              ),
                        icon: const Icon(Icons.style_outlined, size: 19),
                        label: Text(
                          store.ready ? '今日复习 · ${store.due.length}' : '今日复习',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => FlashcardLibraryPage(store: store),
                          ),
                        ),
                        icon: const Icon(
                          Icons.collections_bookmark_outlined,
                          size: 19,
                        ),
                        label: const Text('知识库'),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              _SampleCard(onTap: () => _showPhoto()),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: Palette.muted,
    ),
  );
}

class _SettingChoice extends StatelessWidget {
  const _SettingChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? Palette.green : Palette.background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: selected ? Palette.petrol : Palette.muted,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ),
    ),
  );
}

class _ModelStatus extends StatelessWidget {
  const _ModelStatus({required this.store});

  final ModelStore store;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => showModelSheet(context, store),
    style: TextButton.styleFrom(
      foregroundColor: Palette.petrol,
      backgroundColor: Palette.green,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
    ),
    icon: Icon(
      store.ready ? Icons.check_circle_outline : Icons.offline_bolt_outlined,
      size: 15,
    ),
    label: Text(
      store.checking
          ? '检查模型'
          : store.ready
          ? '端侧模型就绪'
          : '端侧模型',
    ),
  );
}

class _SampleCard extends StatelessWidget {
  const _SampleCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.petrol,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.51,
                heightFactor: 1,
                child: Image.asset(
                  samplePhoto,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0.2, -0.1),
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Palette.petrol, Palette.petrol, Color(0x00153F42)],
                  stops: [0, 0.47, 0.76],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(17, 15, 8, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '免下载 · 英语示例',
                  style: TextStyle(
                    color: Palette.apricot,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  '咖啡店点单',
                  style: TextStyle(
                    color: Palette.surface,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '试试示例',
                      style: TextStyle(color: Palette.cream, fontSize: 13),
                    ),
                    SizedBox(width: 5),
                    Icon(Icons.arrow_forward, color: Palette.cream, size: 15),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
