// filepath: /Users/fernandomaceda/StudioProjects/engine_story/lib/repositories/file_story_repository.dart
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:archive/archive_io.dart';
import 'package:uuid/uuid.dart';

import 'story_repository.dart';

class FileStoryRepository implements StoryRepository {
  static const String storiesRoot = 'stories';
  static const String manifestName = 'manifest.json';

  Future<Directory> _baseDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return dir;
  }

  @override
  Future<String> createStory(String title) async {
    final id = _generateId();
    await ensureScaffold(id: id, title: title);
    return id;
  }

  String _generateId() {
    // Generar un ID único combinando UUID v4 con un timestamp.
    final uuid = Uuid().v4();
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    return '$uuid-$timestamp';
  }

  @override
  Future<void> ensureScaffold({required String id, required String title}) async {
    final base = await _baseDir();
    final dir = Directory(p.join(base.path, storiesRoot, id));
    await dir.create(recursive: true);

    // Subcarpetas
    await Directory(p.join(dir.path, 'assets')).create(recursive: true);
    await Directory(p.join(dir.path, 'db')).create(recursive: true);

    // Manifest
    final manifestFile = File(p.join(dir.path, manifestName));
    final now = DateTime.now();
    Map<String, dynamic> manifest;

    if (await manifestFile.exists()) {
      try {
        manifest = jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      } catch (_) {
        manifest = {};
      }
      // Conservar existentes y actualizar título/updatedAt
      manifest['id'] = manifest['id'] ?? id;
      manifest['title'] = title;
      manifest['synopsis'] = manifest['synopsis'] ?? null;
      manifest['cover'] = manifest['cover'] ?? null;
      manifest['genre'] = manifest['genre'] ?? '';
      manifest['subGenre'] = manifest['subGenre'] ?? '';
      // tags como lista; tolerar CSV/String
      final t = manifest['tags'];
      List<String> tags = const [];
      if (t is List) {
        tags = t.map((e) => e.toString()).toList();
      } else if (t is String && t.isNotEmpty) {
        try {
          final list = (jsonDecode(t) as List).map((e) => e.toString()).toList();
          tags = list;
        } catch (_) {
          tags = t.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
        }
      }
      manifest['tags'] = tags;
      manifest['updatedAt'] = now.toIso8601String();
      manifest['createdAt'] = manifest['createdAt'] ?? now.toIso8601String();
    } else {
      manifest = {
        'id': id,
        'title': title,
        'synopsis': null,
        'cover': null,
        'genre': '',
        'subGenre': '',
        'tags': <String>[],
        'createdAt': now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
      };
    }

    await manifestFile.writeAsString(const JsonEncoder.withIndent('  ').convert(manifest), flush: true);
  }

  @override
  Future<void> setOwner(String id, String ownerId) async {
    final dir = await getStoryDir(id);
    final file = File(p.join(dir.path, manifestName));
    Map<String, dynamic> manifest;
    if (await file.exists()) {
      try {
        manifest = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      } catch (_) {
        manifest = {'id': id};
      }
    } else {
      manifest = {'id': id};
    }
    manifest['ownerId'] = ownerId;
    manifest['updatedAt'] = DateTime.now().toIso8601String();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(manifest), flush: true);
  }

  @override
  Future<Map<String, dynamic>?> readManifest(String id) async {
    final dir = await getStoryDir(id);
    final file = File(p.join(dir.path, manifestName));
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> updateSynopsis(String id, String synopsis) async {
    final dir = await getStoryDir(id);
    final file = File(p.join(dir.path, manifestName));
    Map<String, dynamic> manifest = await readManifest(id) ?? {'id': id};
    manifest['synopsis'] = synopsis;
    // asegurar defaults para nuevos campos para mantener consistencia
    manifest['genre'] = manifest['genre'] ?? '';
    manifest['subGenre'] = manifest['subGenre'] ?? '';
    manifest['tags'] = (manifest['tags'] is List)
        ? (manifest['tags'] as List).map((e) => e.toString()).toList()
        : <String>[];
    manifest['updatedAt'] = DateTime.now().toIso8601String();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(manifest), flush: true);
  }

  @override
  Future<String> updateCover(String id, String sourceFilePath) async {
    final dir = await getStoryDir(id);
    final src = File(sourceFilePath);
    if (!await src.exists()) throw StateError('Cover source file not found');
    final ext = p.extension(src.path).toLowerCase();
    final coverRel = 'cover$ext';
    final coverAbs = p.join(dir.path, coverRel);

    // Escribir atómicamente
    final tmp = File('$coverAbs.tmp');
    await tmp.writeAsBytes(await src.readAsBytes(), flush: true);
    if (await File(coverAbs).exists()) {
      await File(coverAbs).delete();
    }
    await tmp.rename(coverAbs);

    // Actualizar manifest
    final file = File(p.join(dir.path, manifestName));
    Map<String, dynamic> manifest = await readManifest(id) ?? {'id': id};
    manifest['cover'] = coverRel; // guardar relativo a la carpeta de la historia
    manifest['updatedAt'] = DateTime.now().toIso8601String();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(manifest), flush: true);

    return coverAbs;
  }

  @override
  Future<Directory> getStoryDir(String id) async {
    final base = await _baseDir();
    final dir = Directory(p.join(base.path, storiesRoot, id));
    return dir;
  }

  @override
  Future<File> exportAsZip(String id, {String? fileName}) async {
    final storyDir = await getStoryDir(id);
    if (!await storyDir.exists()) {
      throw StateError('Story folder not found for id=$id');
    }

    final base = await _baseDir();
    final exportsDir = Directory(p.join(base.path, 'exports'));
    await exportsDir.create(recursive: true);

    final baseName = (fileName == null || fileName.trim().isEmpty) ? id : fileName.trim();
    final zipPath = p.join(exportsDir.path, '$baseName.zip');
    if (await File(zipPath).exists()) {
      await File(zipPath).delete();
    }

    final encoder = ZipFileEncoder();
    encoder.create(zipPath);
    // addDirectory es async en versiones recientes de archive
    await encoder.addDirectory(storyDir);
    // close puede ser sync; envolver en Future.sync para evitar warnings
    await Future.sync(() => encoder.close());

    return File(zipPath);
  }

  @override
  Future<File> writeDbSnapshot(String id, String jsonString) async {
    final dir = await getStoryDir(id);
    final dbDir = Directory(p.join(dir.path, 'db'));
    await dbDir.create(recursive: true);
    final file = File(p.join(dbDir.path, 'export.json'));
    await file.writeAsString(jsonString, flush: true);
    return file;
  }

  @override
  Future<void> deleteStoryFiles(String id) async {
    try {
      final base = await _baseDir();
      final storyDir = Directory(p.join(base.path, storiesRoot, id));

      // Leer manifest antes de borrar la carpeta para obtener el título
      String? titleForZip;
      try {
        final manifest = await readManifest(id);
        final t = manifest != null ? (manifest['title'] as String? ?? '') : '';
        if (t.trim().isNotEmpty) {
          var s = t.trim();
          s = s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
          s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
          if (s.length > 64) s = s.substring(0, 64).trim();
          titleForZip = s;
        }
      } catch (_) {
        titleForZip = null;
      }

      // 1) Borrar carpeta de la historia
      if (await storyDir.exists()) {
        await storyDir.delete(recursive: true);
      }

      // 2) Borrar zips en exports: por id y por título (si lo tenemos)
      final exportsDir = Directory(p.join(base.path, 'exports'));
      if (await exportsDir.exists()) {
        final byId = File(p.join(exportsDir.path, '$id.zip'));
        if (await byId.exists()) {
          await byId.delete();
        }
        if (titleForZip != null && titleForZip.isNotEmpty) {
          final byTitle = File(p.join(exportsDir.path, '$titleForZip.zip'));
          if (await byTitle.exists()) {
            try { await byTitle.delete(); } catch (_) {}
          }
        }
      }
    } catch (_) {
      // tolerante a fallos: no propagar
    }
  }

  @override
  Future<void> updateMetadata(String id, {String? genre, String? subGenre, List<String>? tags}) async {
    final dir = await getStoryDir(id);
    final file = File(p.join(dir.path, manifestName));
    Map<String, dynamic> manifest = await readManifest(id) ?? {'id': id};
    if (genre != null) manifest['genre'] = genre;
    if (subGenre != null) manifest['subGenre'] = subGenre;
    if (tags != null) {
      final sanitized = tags.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      final set = <String>{};
      final out = <String>[];
      for (final t in sanitized) {
        final k = t.toLowerCase();
        if (set.add(k)) out.add(t);
        if (out.length >= 5) break;
      }
      manifest['tags'] = out;
    }
    manifest['updatedAt'] = DateTime.now().toIso8601String();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(manifest), flush: true);
  }
}
