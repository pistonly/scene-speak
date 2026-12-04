import 'dart:async';

import 'package:flutter/foundation.dart';

class PracticeCancelled implements Exception {
  const PracticeCancelled();
}

/// The lifetime of one user-initiated generation, including its retries.
class PracticeRequest {
  final _stopped = Completer<void>();
  Object? _stopReason;
  VoidCallback? _stopStream;

  void cancel() => _stop(const PracticeCancelled());

  void checkActive() {
    if (_stopReason case final reason?) throw reason;
  }

  Future<T> run<T>(
    Future<T> Function() work, {
    required Duration timeout,
  }) async {
    checkActive();
    final timer = Timer(timeout, () => _stop(TimeoutException('Generation')));
    try {
      final result = await Future.any([
        Future.sync(work),
        _stopped.future.then<T>((_) => throw _stopReason!),
      ]);
      checkActive();
      return result;
    } finally {
      timer.cancel();
    }
  }

  Future<String> collectText<T>(
    Stream<T> stream,
    String Function(T) textOf,
  ) async {
    checkActive();
    final output = StringBuffer();
    final done = Completer<void>();
    final subscription = stream.listen(
      (chunk) => output.write(textOf(chunk)),
      onError: (Object error, StackTrace stack) {
        if (!done.isCompleted) done.completeError(error, stack);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    _stopStream = () {
      unawaited(
        Future<void>.sync(subscription.cancel).then<void>(
          (_) {},
          onError: (Object error, StackTrace _) {
            debugPrint('Stopping generation failed: $error');
          },
        ),
      );
      if (!done.isCompleted) done.complete();
    };
    try {
      await done.future;
      checkActive();
      return output.toString();
    } finally {
      _stopStream = null;
    }
  }

  void _stop(Object reason) {
    if (_stopped.isCompleted) return;
    _stopReason = reason;
    _stopped.complete();
    _stopStream?.call();
  }
}
