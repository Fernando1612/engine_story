// filepath: lib/services/import_service.dart
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/story_model.dart';
import '../models/page_model.dart';
import '../repositories/story_repository.dart';
import 'db_service.dart';

enum ConflictStrategy { keepRename, overwrite, skip }

class ImportResult {
  final String? storyId;
  final String? title;
  final List<String> warnings;
  final bool success;

  const ImportResult({this.storyId, this.title, this.warnings = const [], this.success = false});
}

class ImportService {
  final StoryRepository repo;
  final DBService db;

  ImportService({required this.repo, required this.db});

  // Límites anti zip-bomb y control de entradas
  static const int _maxZipBytes = 200 * 1024 * 1024; // 200 MB
  static const int _maxEntries = 10000; // máximo de archivos/entradas
  static const int _maxUncompressedBytes = 1024 * 1024 * 1024; // 1 GB total descomprimido
  static const int _maxEntryBytes = 200 * 1024 * 1024; // 200 MB por archivo individual

  static const Set<String> _allowedExtensions = {
    '.json', '.jpg', '.jpeg', '.png', '.gif', '.webp', '.mp4', '.webm', '.mov', '.wav', '.mp3', '.ogg', '.m4a', '.txt'
  };

  Future<Directory> _tempDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'tmp', 'import_${DateTime.now().millisecondsSinceEpoch}'));
    await dir.create(recursive: true);
    return dir;
  }

  // Helper: detecta si el nombre de archivo corresponde a un manifest válido (acepta el typo 'manfest.json')
  bool _isManifestFileName(String name) {
    final lower = name.toLowerCase();
    return lower == 'manifest.json' || lower == 'manfest.json';
  }

  // Encuentra el directorio raíz de la historia que contiene el manifest.
  // Acepta manifest en raíz o en stories/<id>/manifest.json. Si encuentra varios, toma el primero y advierte.
  Future<(Directory storyRoot, Map<String, dynamic> manifest, List<String> warnings)> _locateStoryRoot(Directory extractedRoot) async {
    final warnings = <String>[];

    // 0) Intento en raíz con 'manifest.json' o el typo 'manfest.json'
    for (final baseName in ['manifest.json', 'manfest.json']) {
      final candidate = File(p.join(extractedRoot.path, baseName));
      if (await candidate.exists()) {
        final map = jsonDecode(await candidate.readAsString()) as Map<String, dynamic>;
        return (extractedRoot, map, warnings);
      }
    }

    // 0.1) Estructura común: raíz contiene una única carpeta <storyId>/ con manifest.json dentro
    try {
      final entries = await extractedRoot.list(followLinks: false).toList();
      final onlyDirs = entries.whereType<Directory>().toList();
      final onlyFiles = entries.whereType<File>().toList();
      if (onlyDirs.length == 1 && onlyFiles.isEmpty) {
        final inner = onlyDirs.first;
        // Buscar manifest en esa carpeta
        for (final baseName in ['manifest.json', 'manfest.json']) {
          final candidate = File(p.join(inner.path, baseName));
          if (await candidate.exists()) {
            final map = jsonDecode(await candidate.readAsString()) as Map<String, dynamic>;
            return (inner, map, warnings);
          }
        }
      }
    } catch (_) {
      // no-op
    }

    // 1) Buscar stories/*/manifest.json (recursivo) — mantener comportamiento anterior
    Directory? foundDir;
    Map<String, dynamic>? foundManifest;

    await for (final entity in extractedRoot.list(recursive: true, followLinks: false)) {
      if (entity is File && _isManifestFileName(p.basename(entity.path))) {
        final segments = p.split(p.normalize(entity.path));
        final idx = segments.lastIndexOf('stories');
        if (idx != -1 && idx + 2 < segments.length && _isManifestFileName(segments.last)) {
          foundDir = Directory(p.joinAll(segments.sublist(0, segments.length - 1)));
          try {
            foundManifest = jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
          } catch (_) {
            // si no se puede parsear, seguimos buscando
          }
          break; // preferimos esta estructura
        }
      }
    }

    if (foundDir != null && foundManifest != null) {
      return (foundDir, foundManifest, warnings);
    }

    // 2) Fallback: cualquier manifest.json/manfest.json en cualquier ubicación
    await for (final entity in extractedRoot.list(recursive: true, followLinks: false)) {
      if (entity is File && _isManifestFileName(p.basename(entity.path))) {
        final dir = Directory(p.dirname(entity.path));
        try {
          final map = jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
          warnings.add('${p.basename(entity.path)} encontrado en ubicación no estándar: ${p.relative(entity.path, from: extractedRoot.path)}');
          return (dir, map, warnings);
        } catch (_) {
          continue;
        }
      }
    }

    throw StateError('No se encontró manifest.json en el paquete (en raíz, en carpeta raíz <storyId>/, o en stories/<id>).');
  }

  Future<void> _extractZipTo(Directory target, String zipPath, List<String> warnings) async {
    // Verificación previa del tamaño del .zip
    final srcFile = File(zipPath);
    final stat = await srcFile.stat();
    if (stat.size > _maxZipBytes) {
      throw StateError('El paquete supera el tamaño máximo permitido (${(_maxZipBytes / (1024 * 1024)).toStringAsFixed(0)} MB).');
    }

    final data = await srcFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(data, verify: true);

    if (archive.numberOfFiles() > _maxEntries) {
      throw StateError('El paquete contiene demasiadas entradas (> $_maxEntries).');
    }

    int totalUncompressed = 0;
    for (final entry in archive) {
      final size = entry.size;
      if (size > _maxEntryBytes) {
        throw StateError('Una entrada excede el tamaño máximo permitido (${(_maxEntryBytes / (1024 * 1024)).toStringAsFixed(0)} MB): ${entry.name}');
      }
      totalUncompressed += size;
      if (totalUncompressed > _maxUncompressedBytes) {
        throw StateError('Tamaño total descomprimido excede el límite (${(_maxUncompressedBytes / (1024 * 1024)).toStringAsFixed(0)} MB).');
      }
    }

    for (final entry in archive) {
      final sanitizedName = _sanitizePath(entry.name);
      if (sanitizedName == null) {
        warnings.add('Se ignoró una entrada con ruta insegura: ${entry.name}');
        continue; // ignorar entradas peligrosas
      }

      // Filtro de extensiones permitidas (sólo para archivos)
      if (entry.isFile) {
        final ext = p.extension(sanitizedName).toLowerCase();
        final baseName = p.basename(sanitizedName).toLowerCase();
        final isJson = baseName == 'manifest.json' || baseName == 'export.json';
        if (!_allowedExtensions.contains(ext) && !isJson) {
          warnings.add('Archivo con extensión no permitida omitido: $sanitizedName');
          continue;
        }
      }

      final outPath = p.join(target.path, sanitizedName);
      if (entry.isFile) {
        await File(outPath).create(recursive: true);
        await File(outPath).writeAsBytes(entry.content as List<int>);
      } else {
        await Directory(outPath).create(recursive: true);
      }
    }
  }

  String? _sanitizePath(String name) {
    // Evitar path traversal y rutas absolutas
    final normalized = p.normalize(name);
    if (normalized.startsWith('../') || normalized.contains('..${Platform.pathSeparator}') || p.isAbsolute(normalized)) return null;
    return normalized;
  }

  Future<ImportResult> importZip(String zipPath, {ConflictStrategy strategy = ConflictStrategy.keepRename}) async {
    final warnings = <String>[];

    // 1) Extraer a temporal con validaciones y filtros
    final tempRoot = await _tempDir();
    try {
      await _extractZipTo(tempRoot, zipPath, warnings);
    } catch (e) {
      // limpieza y retorno de error
      await _safeDelete(tempRoot);
      return ImportResult(warnings: ['Paquete inválido: $e'], success: false);
    }

    // 2) Localizar manifest.json (raíz o stories/<id>) y obtener root de la historia
    Map<String, dynamic> manifest;
    Directory storyBundleDir;
    try {
      final located = await _locateStoryRoot(tempRoot);
      storyBundleDir = located.$1;
      manifest = located.$2;
      warnings.addAll(located.$3);
    } catch (e) {
      await _safeDelete(tempRoot);
      return ImportResult(warnings: ['Paquete inválido: $e'], success: false);
    }

    String id = (manifest['id'] as String?)?.trim() ?? '';
    String title = (manifest['title'] as String?)?.trim() ?? 'Untitled';

    // 3) Resolver conflicto por id
    final storyDir = await repo.getStoryDir(id);
    if (id.isEmpty || (await storyDir.exists() && strategy != ConflictStrategy.overwrite)) {
      if (await storyDir.exists() && strategy == ConflictStrategy.skip) {
        await _safeDelete(tempRoot);
        return ImportResult(warnings: ['Historia existente. Importación omitida.'], success: false);
      }
      // keepRename: generar nuevo id
      final newId = '${const Uuid().v4()}-${DateTime.now().millisecondsSinceEpoch}';
      warnings.add('ID en conflicto o ausente. Se asignó un nuevo id: $newId');
      id = newId;
      manifest['id'] = id;
    }

    if (await storyDir.exists() && strategy == ConflictStrategy.overwrite) {
      try {
        await repo.deleteStoryFiles(id);
      } catch (_) {}
    }

    // 4) Instalar en stories/<id>
    await repo.ensureScaffold(id: id, title: title);
    final finalDir = await repo.getStoryDir(id);

    // 4.1) Copiar cover si existe (preferir ruta declarada en manifest)
    final coverRel = manifest['cover'] as String?;
    if (coverRel != null && coverRel.isNotEmpty) {
      final coverSrcCandidates = [
        File(p.join(storyBundleDir.path, coverRel)),
        File(p.join(storyBundleDir.path, 'cover.jpg')),
        File(p.join(storyBundleDir.path, 'cover.png')),
      ];
      File? src;
      for (final f in coverSrcCandidates) {
        if (await f.exists()) {
          src = f;
          break;
        }
      }
      if (src != null) {
        final ext = p.extension(src.path);
        final dest = File(p.join(finalDir.path, 'cover$ext'));
        await dest.writeAsBytes(await src.readAsBytes(), flush: true);
        manifest['cover'] = 'cover$ext';
      } else {
        warnings.add('Portada no encontrada en el paquete');
        manifest.remove('cover');
      }
    }

    // 4.2) Copiar assets/ (o carpetas alternativas conocidas)
    Directory? assetsSrc;
    final candAssets = [
      Directory(p.join(storyBundleDir.path, 'assets')),
      Directory(p.join(storyBundleDir.path, 'media')),
      Directory(p.join(storyBundleDir.path, 'images')),
      Directory(p.join(storyBundleDir.path, 'resources')),
    ];
    for (final d in candAssets) {
      if (await d.exists()) {
        assetsSrc = d;
        if (p.basename(d.path) != 'assets') {
          warnings.add('Carpeta de assets no estándar detectada: ${p.basename(d.path)} (se copiará a assets/)');
        }
        break;
      }
    }
    final assetsDst = Directory(p.join(finalDir.path, 'assets'));
    if (assetsSrc != null) {
      await _copyDirectory(assetsSrc, assetsDst);
    }

    // 5) Importar JSON a BD (normalizando rutas) si existe export.json
    // Buscamos db/export.json relativo al root detectado
    final exportJsonFile = File(p.join(storyBundleDir.path, 'db', 'export.json'));
    if (!await exportJsonFile.exists()) {
      // Intento extra: en raíz absoluta extraída
      final altExport = File(p.join(tempRoot.path, 'db', 'export.json'));
      if (await altExport.exists()) {
        await _processExportJson(altExport, id: id, storyDir: finalDir.path, warnings: warnings);
      } else {
        warnings.add('db/export.json no encontrado. Se importará sólo el manifest.');
        // Reconstrucción mínima: crear historia vacía con título e id
        final story = Story(id: id, title: title, pages: []);
        await db.insertStory(_normalizeStory(story, id: id, storyDir: finalDir.path, warnings: warnings));

        // Opcional: advertir si hay archivos media en assets pero no hay páginas.
        if (await assetsDst.exists()) {
          int mediaCount = 0;
          await for (final ent in assetsDst.list(recursive: true, followLinks: false)) {
            if (ent is File) {
              final ext = p.extension(ent.path).toLowerCase();
              if (_allowedExtensions.contains(ext) && ext != '.json' && ext != '.txt') {
                mediaCount++;
              }
            }
          }
          if (mediaCount > 0) {
            warnings.add('Se encontraron $mediaCount archivos de media en assets sin export.json; páginas no reconstruidas.');
          }
        }
      }
    } else {
      await _processExportJson(exportJsonFile, id: id, storyDir: finalDir.path, warnings: warnings);
    }

    // 6) Escribir manifest normalizado
    final manifestFile = File(p.join(finalDir.path, 'manifest.json'));
    // Normalizamos algunos campos de fechas si no están presentes
    manifest['title'] = title;
    manifest['updatedAt'] = (manifest['updatedAt'] as String?) ?? DateTime.now().toIso8601String();
    manifest['createdAt'] = (manifest['createdAt'] as String?) ?? DateTime.now().toIso8601String();
    await manifestFile.writeAsString(const JsonEncoder.withIndent('  ').convert(manifest), flush: true);

    // 7) Limpieza
    await _safeDelete(tempRoot);

    return ImportResult(storyId: id, title: title, warnings: warnings, success: true);
  }

  Future<void> _processExportJson(File exportJsonFile, {required String id, required String storyDir, required List<String> warnings}) async {
    try {
      final jsonStr = await exportJsonFile.readAsString();
      final story = Story.fromJson(jsonStr);
      // Normalizar id y mediaPath
      final normalized = _normalizeStory(story, id: id, storyDir: storyDir, warnings: warnings);
      await db.insertStory(normalized);
    } catch (e) {
      warnings.add('No se pudo importar el JSON de la historia: $e');
    }
  }

  Story _normalizeStory(Story story, {required String id, required String storyDir, required List<String> warnings}) {
    var updated = story.copyWith(id: id);
    final fixedPages = <PageModel>[];
    for (final pge in updated.pages) {
      final mp = pge.mediaPath;
      if (mp == null || mp.isEmpty) {
        fixedPages.add(pge);
        continue;
      }
      final base = p.basename(mp);
      final candidate = File(p.join(storyDir, 'assets', base));
      if (candidate.existsSync()) {
        fixedPages.add(pge.copyWith(mediaPath: candidate.path));
      } else {
        warnings.add('Asset faltante: $base (página conservada con ruta original)');
        fixedPages.add(pge);
      }
    }
    updated = updated.copyWith(pages: fixedPages);
    return updated;
  }

  Future<void> _copyDirectory(Directory src, Directory dst) async {
    if (!await dst.exists()) await dst.create(recursive: true);
    await for (final entity in src.list(recursive: true, followLinks: false)) {
      final rel = p.relative(entity.path, from: src.path);
      final newPath = p.join(dst.path, rel);
      if (entity is File) {
        await File(newPath).create(recursive: true);
        await File(newPath).writeAsBytes(await entity.readAsBytes(), flush: true);
      } else if (entity is Directory) {
        await Directory(newPath).create(recursive: true);
      }
    }
  }

  Future<void> _safeDelete(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
