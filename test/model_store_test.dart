import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/llamadart.dart';
import 'package:scene_speak/src/model_store.dart';

void main() {
  test(
    'truncated model data is removed even when its metadata matches',
    () async {
      final cache = await Directory.systemTemp.createTemp('scene-speak-model-');
      addTearDown(() => cache.delete(recursive: true));
      final manager = DefaultModelDownloadManager.appPrivate(
        cacheDirectory: '${cache.path}/minicpm',
      );
      final source = ModelSource.huggingFace(
        repoId: 'openbmb/MiniCPM-V-4.7-1B-gguf',
        revision: 'e81247fa2eac0d99e43aeac55da199221959af15',
        filePath: 'MiniCPM-V-4_7-1B-Q4_K_M.gguf',
      );
      final truncated = await File(
        '${cache.path}/truncated.gguf',
      ).writeAsString('GGUF');
      final entry = await manager.importDownloadedFile(source, truncated.path);
      final cached = File(entry.filePath);
      final metadata = File('${cached.parent.path}/metadata.json');
      final oldMetadata =
          jsonDecode(await metadata.readAsString()) as Map<String, dynamic>;
      await metadata.writeAsString(
        jsonEncode({
          ...oldMetadata,
          'bytes': 672003680,
          'sha256':
              'f18f594747e5317ab490cff9c06339c9cfb89acbe2f02ebc48a4e167bc23576d',
        }),
      );

      final store = ModelStore(cacheDirectory: () async => cache);
      addTearDown(store.dispose);
      await store.check();
      expect(store.ready, isFalse);
      expect(store.needsRepair, isTrue);
      expect(store.progress, 0);
      expect(await cached.exists(), isFalse);

      await store.check(rehash: true);
      expect(store.needsRepair, isTrue);
    },
  );
}
