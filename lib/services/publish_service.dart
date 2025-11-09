// filepath: lib/services/publish_service.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/story_repository_provider.dart';
import '../providers/sheet_service_provider.dart';
import '../providers/cloud_uploader_provider.dart';
import '../providers/user_identity_provider.dart';
import '../providers/stories_provider.dart';
// sheet_service se usa a través del provider

class PublishService {
  final Ref ref;
  PublishService(this.ref);

  static const _queueKey = 'publish.queue';

  Future<T> _retry<T>(Future<T> Function() fn, {int retries = 2, Duration delay = const Duration(milliseconds: 400)}) async {
    int attempt = 0;
    while (true) {
      try {
        return await fn();
      } catch (e) {
        if (attempt >= retries) rethrow;
        attempt++;
        await Future.delayed(delay * (attempt + 1));
      }
    }
  }

  Future<void> _enqueue(Map<String, dynamic> op) async {
    // Usar SharedPreferences para una cola mínima
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_queueKey);
    List<dynamic> arr = [];
    if (raw != null && raw.isNotEmpty) {
      try { arr = jsonDecode(raw) as List<dynamic>; } catch (_) {}
    }
    arr.add(op);
    await prefs.setString(_queueKey, jsonEncode(arr));
  }

  Future<void> flushQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_queueKey);
    if (raw == null || raw.isEmpty) return;
    List<dynamic> arr;
    try { arr = jsonDecode(raw) as List<dynamic>; } catch (_) { return; }
    final sheet = ref.read(sheetServiceProvider);
    final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();
    final remaining = <dynamic>[];
    for (final item in arr) {
      try {
        if (item is! Map) { continue; }
        final type = item['type'] as String?;
        if (type == 'upsert') {
          final tagsDyn = (item['tags'] as List?) ?? const [];
          final tags = tagsDyn.map((e) => e.toString()).toList();
          await sheet.upsertRowByStoryId(
            storyId: item['storyId'] as String,
            title: item['title'] as String,
            synopsis: item['synopsis'] as String,
            downloadUrl: item['downloadUrl'] as String,
            ownerId: identity.userId,
            version: (item['version'] as int?) ?? 1,
            genre: (item['genre'] as String?) ?? '',
            subGenre: (item['subGenre'] as String?) ?? '',
            tags: tags,
          );
        } else if (type == 'delete') {
          await sheet.deleteRowByStoryId(item['storyId'] as String, ownerId: identity.userId);
        }
      } catch (_) {
        remaining.add(item);
      }
    }
    await prefs.setString(_queueKey, jsonEncode(remaining));
  }

  String _sanitizeFileName(String name) {
    var s = name.trim();
    if (s.isEmpty) return 'story';
    s = s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.length > 64) s = s.substring(0, 64).trim();
    return s;
  }

  Future<File> _exportZip(String storyId, String title) async {
    // Escribir snapshot de BD
    final db = ref.read(dbServiceProvider);
    final jsonStr = await db.exportStoryJson(storyId);
    final repo = ref.read(storyRepositoryProvider);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      await repo.writeDbSnapshot(storyId, jsonStr);
    }
    // Exportar ZIP con nombre estable basado en storyId para versiones
    final fileName = _sanitizeFileName('${storyId}');
    final zip = await repo.exportAsZip(storyId, fileName: fileName);
    return zip;
  }

  Future<String> _uploadZip(File zip, {required String storyId, required int version}) async {
    final uploader = ref.read(cloudUploaderProvider);
    final name = _sanitizeFileName('${storyId}_v$version${p.extension(zip.path)}');
    final url = await uploader.upload(zip, name: name);
    return url;
  }

  // Publicación automática. Si ya existe fila y eres owner, sube nueva versión; si no existe, crea.
  // Devuelve la URL publicada.
  Future<String> publishAuto({
    required String storyId,
    required String title,
    required String synopsis,
  }) async {
    // Vaciar cola pendiente en segundo plano (best-effort)
    try { await flushQueue(); } catch (_) {}

    final sheet = ref.read(sheetServiceProvider);
    final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();

    // Obtener metadatos desde la DB
    String genre = '';
    String subGenre = '';
    List<String> tags = const [];
    try {
      final db = ref.read(dbServiceProvider);
      final story = await db.getStoryById(storyId);
      if (story != null) {
        genre = story.genre;
        subGenre = story.subGenre;
        tags = List<String>.from(story.tags);
      }
    } catch (_) {}

    final existing = await sheet.findRowByStoryId(storyId);
    int nextVersion = 1;
    if (existing != null) {
      final (_, row, idx) = existing;
      final iOwner = idx['ownerId'];
      final iVersion = idx['version'];
      final ownerInSheet = (iOwner != null && iOwner < row.length) ? (row[iOwner] as String? ?? '') : '';
      if (ownerInSheet.isNotEmpty && ownerInSheet != identity.userId) {
        throw StateError('No eres el propietario de esta publicación.');
      }
      final prev = (iVersion != null && iVersion < row.length) ? int.tryParse(row[iVersion] as String? ?? '') ?? 0 : 0;
      nextVersion = prev + 1;
    }

    // Exportar ZIP
    final zip = await _exportZip(storyId, title);

    // Subir con reintentos
    final url = await _retry(() => _uploadZip(zip, storyId: storyId, version: nextVersion));

    // Upsert en Sheet (incremento automático si ya había fila)
    try {
      final res = await _retry(() => sheet.upsertRowByStoryId(
        storyId: storyId,
        title: title,
        synopsis: synopsis,
        downloadUrl: url,
        ownerId: identity.userId,
        version: nextVersion,
        genre: genre,
        subGenre: subGenre,
        tags: tags,
      ));
      if ((res['status'] as String?) != 'SUCCESS') {
        throw StateError(res['message'] as String? ?? 'Fallo al actualizar Sheet');
      }
    } catch (e) {
      // Encolar para reintento offline
      await _enqueue({
        'type': 'upsert',
        'storyId': storyId,
        'title': title,
        'synopsis': synopsis,
        'downloadUrl': url,
        'version': nextVersion,
        'genre': genre,
        'subGenre': subGenre,
        'tags': tags,
      });
    }
    return url;
  }
}
