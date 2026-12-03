import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';

class ModelStore extends ChangeNotifier {
  static const _network = MethodChannel('scene_speak/platform');
  static const _repo = 'openbmb/MiniCPM-V-4.7-1B-gguf';
  static const _revision = 'e81247fa2eac0d99e43aeac55da199221959af15';
  static const _weights = [
    (
      name: 'MiniCPM-V-4_7-1B-Q4_K_M.gguf',
      bytes: 672003680,
      sha256:
          'f18f594747e5317ab490cff9c06339c9cfb89acbe2f02ebc48a4e167bc23576d',
    ),
    (
      name: 'mmproj-model-f16.gguf',
      bytes: 1110117984,
      sha256:
          'fb9cc047a3cdad5317fd8433a4aeda2d22f00f02ca4bd93b34ad84165b25a900',
    ),
  ];

  static final totalBytes = _weights.fold(
    0,
    (total, file) => total + file.bytes,
  );
  static final _sources = [
    for (final file in _weights)
      ModelSource.huggingFace(
        repoId: _repo,
        filePath: file.name,
        revision: _revision,
      ),
  ];

  final _entries = <String, ModelCacheEntry>{};
  late final _setup = _initialize();
  ModelDownloadController? _download;
  var _finishedBytes = 0;
  var _activeBytes = 0;
  var _disposed = false;
  var _pauseRequested = false;
  var _running = false;
  var _checking = true;
  var _verifying = false;
  String? _status;

  bool get checking => _checking;
  bool get running => _running;
  bool get ready => _entries.length == _weights.length;
  bool get verifying => _verifying;
  String? get status => _status;
  double get progress =>
      ready ? 1 : (_finishedBytes + _activeBytes) / totalBytes;
  String get modelPath => _entries[_weights.first.name]!.filePath;
  String get projectorPath => _entries[_weights.last.name]!.filePath;

  Future<DefaultModelDownloadManager> _manager() async {
    final cache = await getApplicationCacheDirectory();
    return DefaultModelDownloadManager.appPrivate(
      cacheDirectory: '${cache.path}/minicpm',
    );
  }

  Future<void> _initialize() async {
    try {
      await _findCached(await _manager());
    } catch (error) {
      debugPrint('Model cache check failed: $error');
      _status = '未能检查本地模型。可重试下载。';
    } finally {
      _checking = false;
      _notify();
    }
  }

  Future<void> _findCached(DefaultModelDownloadManager manager) async {
    _entries.clear();
    _finishedBytes = 0;
    for (var i = 0; i < _weights.length; i++) {
      final file = _weights[i];
      final entry = await manager.get(_sources[i].cacheKey);
      if (entry?.bytes == file.bytes && entry?.sha256 == file.sha256) {
        _entries[file.name] = entry!;
        _finishedBytes += file.bytes;
      }
    }
  }

  Future<void> check() => _setup;

  Future<void> download() async {
    await check();
    if (_running || ready || _disposed) return;
    _running = true;
    _pauseRequested = false;
    _status = null;
    _notify();
    StreamSubscription<ModelDownloadTaskSnapshot>? subscription;
    try {
      final manager = await _manager();
      final proxy = await _systemProxy();
      final controller = ModelDownloadController(manager: manager);
      _download = controller;
      var lastPercent = -1;
      subscription = controller.snapshots.listen((snapshot) {
        final received = snapshot.progress?.receivedBytes;
        if (received != null) {
          _activeBytes = received.clamp(0, totalBytes - _finishedBytes);
        }
        final verifying = snapshot.stage == ModelDownloadTaskStage.verifying;
        final percent = (progress * 100).floor();
        if (percent != lastPercent || verifying != _verifying) {
          lastPercent = percent;
          _verifying = verifying;
          _notify();
        }
      });
      for (var i = 0; i < _weights.length && !_pauseRequested; i++) {
        final file = _weights[i];
        if (_entries.containsKey(file.name)) continue;
        _activeBytes = 0;
        Future<ModelCacheEntry> fetch() => controller.start(
          _sources[i],
          options: ModelLoadOptions(sha256: file.sha256),
        );
        final entry = await (proxy == null
            ? fetch()
            : HttpOverrides.runZoned(
                fetch,
                findProxyFromEnvironment: (_, _) => 'PROXY $proxy',
              ));
        _activeBytes = 0;
        _entries[file.name] = entry;
        _finishedBytes += file.bytes;
        _notify();
      }
    } catch (error) {
      if (!_pauseRequested) {
        debugPrint('Model download failed: $error');
        _status = '下载未完成。请检查网络和可用空间，然后重试。';
      }
    } finally {
      if (_pauseRequested && !ready) _status = '下载已暂停，可以继续。';
      await subscription?.cancel();
      await _download?.dispose();
      _download = null;
      _running = false;
      _verifying = false;
      _notify();
    }
  }

  Future<String?> _systemProxy() async {
    try {
      return await _network.invokeMethod<String>(
        'modelDownloadProxy',
        _sources.first.url.toString(),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void pause() {
    _pauseRequested = true;
    _download?.cancel();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}
