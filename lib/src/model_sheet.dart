import 'dart:async';

import 'package:flutter/material.dart';

import 'design.dart';
import 'model_store.dart';

Future<void> showModelSheet(BuildContext context, ModelStore store) {
  unawaited(store.check());
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Palette.surface,
    builder: (context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '端侧模型',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'MiniCPM‑V 4.7 1B · 约 1.78 GB',
                style: TextStyle(
                  color: Palette.petrol,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 9),
              Text(
                store.checking
                    ? '正在校验本地模型…'
                    : store.ready
                    ? '模型已下载。照片和对话在本机处理。'
                    : '模型下载完成后，用自己的照片生成练习也可以离线完成。',
                style: const TextStyle(color: Palette.muted, height: 1.5),
              ),
              if (store.checking || store.running) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: store.checking ? null : store.progress,
                ),
                if (store.running) ...[
                  const SizedBox(height: 6),
                  Text(
                    store.verifying
                        ? '正在校验文件…'
                        : '正在下载 ${(store.progress * 100).floor()}%',
                    style: const TextStyle(color: Palette.muted),
                  ),
                ],
              ],
              if (store.status case final status? when !store.checking) ...[
                const SizedBox(height: 10),
                Text(status, style: const TextStyle(color: Palette.muted)),
              ],
              const SizedBox(height: 17),
              FilledButton(
                onPressed: store.checking
                    ? null
                    : store.ready
                    ? () => Navigator.of(context).pop()
                    : store.running
                    ? store.pause
                    : () => unawaited(store.download()),
                child: Text(
                  store.ready
                      ? '完成'
                      : store.running
                      ? '暂停下载'
                      : store.needsRepair
                      ? '修复下载'
                      : '下载模型',
                ),
              ),
              if (!store.running)
                TextButton(
                  onPressed: store.checking
                      ? null
                      : () => unawaited(store.check(rehash: true)),
                  child: const Text('重新校验'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
