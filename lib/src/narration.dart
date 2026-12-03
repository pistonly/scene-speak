import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'practice.dart';

mixin Narration<T extends StatefulWidget> on State<T> {
  PracticeLanguage get narrationLanguage;

  final _voice = FlutterTts();
  String? _speechText;
  Completer<bool>? _speechResult;
  var _speechStarted = false;
  var _iosPlaybackActive = false;

  @override
  void initState() {
    super.initState();
    _voice.setStartHandler(() {
      if (mounted && _speechResult?.isCompleted == false) {
        setState(() => _speechStarted = true);
      }
    });
    _voice.setCompletionHandler(() => _finishSpeech(_speechStarted));
    _voice.setCancelHandler(() => _finishSpeech(false));
    _voice.setErrorHandler((_) => _finishSpeech(false));
  }

  @override
  void dispose() {
    if (_speechText != null) unawaited(_stopSpeech());
    super.dispose();
  }

  Future<void> playNarration(String text) async {
    if (_speechText != null || text.trim().isEmpty) return;
    final result = Completer<bool>();
    _speechResult = result;
    setState(() {
      _speechText = text;
      _speechStarted = false;
    });
    Timer? startTimeout;
    try {
      if (!await _selectSpeechLanguage()) {
        _showSpeechMessage('系统缺少${narrationLanguage.label}语音，请在系统设置中添加。');
        return;
      }
      await _voice.setSpeechRate(0.43);
      if (!mounted) return;
      if (Platform.isIOS) {
        // User-initiated speech is media playback, including in silent mode.
        final configured = await _voice.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [IosTextToSpeechAudioCategoryOptions.mixWithOthers],
          IosTextToSpeechAudioMode.spokenAudio,
        );
        if (configured != 1) throw StateError('Cannot configure audio session');
        if (!mounted) return;
        _iosPlaybackActive = await _voice.setSharedInstance(true) == 1;
        if (!_iosPlaybackActive) {
          throw StateError('Cannot activate audio session');
        }
      }
      if (!mounted) return;

      // Cancellation on iOS is reported as an event. Waiting on the
      // plugin's speak method for completion would leave it pending.
      final accepted = await _voice
          .speak(text)
          .timeout(const Duration(seconds: 8));
      startTimeout = Timer(const Duration(seconds: 8), () {
        if (!_speechStarted) _finishSpeech(false);
      });
      if (accepted != 1 ||
          !await result.future.timeout(const Duration(minutes: 1))) {
        throw StateError('Speech did not complete');
      }
    } catch (error) {
      if (!mounted) return;
      debugPrint('Speech playback failed: $error');
      await _stopSpeech();
      _showSpeechMessage('朗读未能完成。请检查媒体音量或音频输出，再点一次重试。');
    } finally {
      startTimeout?.cancel();
      await _deactivateSpeechAudio();
      _speechResult = null;
      if (mounted) setState(() => _speechText = null);
    }
  }

  Future<bool> _selectSpeechLanguage() async {
    final locale = narrationLanguage.locale;
    if (await _voice.setLanguage(locale) == 1) return true;

    final language = locale.split('-').first.toLowerCase();
    final available = await _voice.getLanguages;
    if (available is! List) return false;
    for (final voice in available.whereType<String>()) {
      final sameLanguage =
          voice.toLowerCase().split(RegExp('[-_]')).first == language;
      if (sameLanguage && await _voice.setLanguage(voice) == 1) return true;
    }
    return false;
  }

  void _finishSpeech(bool completed) {
    final result = _speechResult;
    if (result != null && !result.isCompleted) result.complete(completed);
  }

  Future<void> _stopSpeech() async {
    _finishSpeech(false);
    try {
      await _voice.stop();
    } catch (error) {
      debugPrint('Stopping speech failed: $error');
    }
    await _deactivateSpeechAudio();
  }

  Future<void> _deactivateSpeechAudio() async {
    if (!_iosPlaybackActive) return;
    _iosPlaybackActive = false;
    try {
      await _voice.setSharedInstance(false);
    } catch (error) {
      debugPrint('Deactivating speech audio failed: $error');
    }
  }

  void _showSpeechMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String? narrationStatus(String text) {
    if (_speechText != text) return null;
    return _speechStarted ? '正在朗读' : '正在准备朗读';
  }
}
