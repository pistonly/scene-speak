import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';

class ModelUnavailableException implements Exception {
  const ModelUnavailableException();
}

class ModelStore extends ChangeNotifier {
  ModelStore({
    Future<Directory> Function() cacheDirectory = getApplicationCacheDirectory,
  }) : _getCacheDirectory = cacheDirectory;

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

  final Future<Directory> Function() _getCacheDirectory;
  var _entries = <String, ModelCacheEntry>{};
  Future<void>? _checkTask;
  ModelDownloadController? _download;
  var _cacheVersion = 0;
  var _activeBytes = 0;
  var _disposed = false;
  var _pauseRequested = false;
  var _running = false;
  var _checking = true;
  var _rehashing = false;
  var _verifying = false;
  var _needsRepair = false;
  String? _status;

  bool get checking => _checking;
  bool get running => _running;
  bool get ready => _entries.length == _weights.length;
  bool get verifying => _verifying;
  bool get needsRepair => _needsRepair;
  int get cacheVersion => _cacheVersion;
  String? get status => _status;
  int get _finishedBytes => _weights.fold(
    0,
    (total, file) => total + (_entries.containsKey(file.name) ? file.bytes : 0),
  );
  double get progress =>
      ((_finishedBytes + _activeBytes) / totalBytes).clamp(0.0, 1.0);
  String get modelPath => _entries[_weights.first.name]!.filePath;
  String get projectorPath => _entries[_weights.last.name]!.filePath;

  Future<DefaultModelDownloadManager> _manager() async {
    final cache = await _getCacheDirectory();
    return DefaultModelDownloadManager.appPrivate(
      cacheDirectory: '${cache.path}/minicpm',
    );
  }

  Future<void> check({bool rehash = false}) {
    if (_running || _disposed) return Future.value();
    final current = _checkTask;
    if (current != null) {
      return rehash && !_rehashing
          ? current.then((_) => check(rehash: true))
          : current;
    }
    _rehashing = rehash;
    return _checkTask = Future.microtask(() => _checkCached(rehash));
  }

  Future<void> _checkCached(bool rehash) async {
    _checking = true;
    _notify();
    final entries = <String, ModelCacheEntry>{};
    try {
      final manager = await _manager();
      for (var i = 0; i < _weights.length; i++) {
        final file = _weights[i];
        final source = _sources[i];
        final existed =
            _entries.containsKey(file.name) ||
            await manager.get(source.cacheKey) != null;
        try {
          final entry = await manager.ensureModel(
            source,
            options: ModelLoadOptions(
              cachePolicy: ModelCachePolicy.cacheOnly,
              sha256: file.sha256,
              // A directory override asks the manager to recompute the hash.
              cacheDirectory: rehash ? manager.defaultCacheDirectory : null,
            ),
          );
          if (entry.bytes == file.bytes) entries[file.name] = entry;
        } on LlamaStateException {
          // An absent or invalid cache entry is a cache-only miss.
        }
        if (existed && !entries.containsKey(file.name)) _needsRepair = true;
      }
      if (entries.length == _weights.length) {
        _needsRepair = false;
        if (rehash) _status = '模型文件校验通过。';
      } else if (_needsRepair) {
        _status = '模型文件缺失或损坏。可重新下载缺少的文件。';
      }
    } catch (error) {
      debugPrint('Model cache check failed: $error');
      _status = '未能检查本地模型。请重新校验。';
    } finally {
      if (_entries.length != entries.length ||
          entries.entries.any((item) {
            return _entries[item.key]?.filePath != item.value.filePath;
          })) {
        _cacheVersion++;
      }
      _entries = entries;
      _activeBytes = 0;
      _checking = false;
      _checkTask = null;
      _notify();
    }
  }

  Future<void> checkAfterLoadFailure() async {
    await check(rehash: true);
    if (ready) {
      _status = '模型文件校验通过，但暂时无法加载。请重试生成。';
      _notify();
    }
  }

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
        if (entry.bytes != file.bytes) {
          throw StateError('Unexpected size for ${file.name}');
        }
        _activeBytes = 0;
        _entries[file.name] = entry;
        _cacheVersion++;
        if (ready) _needsRepair = false;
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
