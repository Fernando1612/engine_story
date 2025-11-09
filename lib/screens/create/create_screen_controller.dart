// filepath: lib/screens/create/create_screen_controller.dart
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/story_model.dart';
import '../../models/page_model.dart';
import '../../models/interaction.dart';
import '../../providers/stories_provider.dart';
import '../../providers/story_repository_provider.dart';
import '../../providers/user_identity_provider.dart';

class PickedMedia {
  final String path;
  final String type; // 'image' | 'gif' | 'video'
  const PickedMedia(this.path, this.type);
}

class CreateLoadResult {
  final Story story;
  final List<PageModel> pages;
  final String? synopsis;
  final String? coverAbsolutePath;
  const CreateLoadResult({required this.story, required this.pages, this.synopsis, this.coverAbsolutePath});
}

class SaveResult {
  final bool ok;
  final String? error;
  const SaveResult(this.ok, {this.error});
}

class CreateScreenController {
  final WidgetRef ref;
  const CreateScreenController(this.ref);

  Future<bool> ensureStoragePermission(BuildContext context) async {
    try {
      if (Platform.isAndroid) {
        var status = await Permission.storage.request();
        if (status.isGranted) return true;
        var photosStatus = await Permission.photos.request();
        if (photosStatus.isGranted) return true;
        if (status.isPermanentlyDenied || photosStatus.isPermanentlyDenied) {
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Permisos necesarios'),
              content: const Text('Necesitamos permiso para acceder a archivos. Abre la configuración para permitirlo.'),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
                ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Abrir ajustes')),
              ],
            ),
          );
          if (ok == true) await openAppSettings();
        }
        return false;
      } else if (Platform.isIOS) {
        final status = await Permission.photos.request();
        if (status.isGranted) return true;
        if (status.isPermanentlyDenied) {
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Permisos necesarios'),
              content: const Text('Necesitamos permiso para acceder a la fototeca. Abre la configuración para permitirlo.'),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
                ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Abrir ajustes')),
              ],
            ),
          );
          if (ok == true) await openAppSettings();
        }
        return false;
      }
    } catch (_) {}
    return true; // web u otros
  }

  Future<PickedMedia?> pickMedia(BuildContext context) async {
    final ok = await ensureStoragePermission(context);
    if (!ok) return null;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'gif', 'mp4', 'mov', 'webm'],
      );
      if (result == null || result.files.isEmpty) return null;
      final file = result.files.single;
      final path = file.path;
      if (path == null) return null;
      String type = 'image';
      final ext = path.split('.').last.toLowerCase();
      if (['mp4', 'mov', 'webm'].contains(ext)) type = 'video';
      if (ext == 'gif') type = 'gif';
      return PickedMedia(path, type);
    } on MissingPluginException catch (_) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Plugin no disponible'),
          content: const Text('El plugin de selección de archivos no está registrado. Para solucionarlo, detén la app y ejecuta: flutter pub get && flutter clean && flutter run'),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
        ),
      );
      return null;
    }
  }

  // Nuevo: selección múltiple de imágenes y videos
  Future<List<PickedMedia>?> pickMultipleMedia(BuildContext context) async {
    final ok = await ensureStoragePermission(context);
    if (!ok) return null;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'gif', 'mp4', 'mov', 'webm'],
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty) return null;
      final items = <PickedMedia>[];
      for (final f in result.files) {
        final path = f.path;
        if (path == null) continue;
        final ext = path.split('.').last.toLowerCase();
        String type = 'image';
        if (['mp4', 'mov', 'webm'].contains(ext)) type = 'video';
        if (ext == 'gif') type = 'gif';
        items.add(PickedMedia(path, type));
      }
      if (items.isEmpty) return null;
      return items;
    } on MissingPluginException catch (_) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Plugin no disponible'),
          content: const Text('El plugin de selección de archivos no está registrado. Para solucionarlo, detén la app y ejecuta: flutter pub get && flutter clean && flutter run'),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
        ),
      );
      return null;
    }
  }

  Future<String?> pickSound(BuildContext context) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'm4a', 'ogg'],
      );
      if (result == null || result.files.isEmpty) return null;
      return result.files.single.path;
    } on MissingPluginException catch (_) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Plugin no disponible'),
          content: const Text('El plugin de selección de archivos no está registrado. Detén la app y ejecuta: flutter pub get && flutter clean && flutter run'),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
        ),
      );
      return null;
    }
  }

  Future<String?> copyFileToAppDir(String srcPath) async {
    try {
      final doc = await getApplicationDocumentsDirectory();
      final baseName = p.basename(srcPath);
      final destPath = p.join(doc.path, '${DateTime.now().millisecondsSinceEpoch}_$baseName');
      final file = File(srcPath);
      final copied = await file.copy(destPath);
      return copied.path;
    } catch (_) {
      return null;
    }
  }

  String _sanitizeFileName(String name) {
    var s = name.trim();
    if (s.isEmpty) return 'story';
    // Reemplazar caracteres no válidos en nombres de archivo
    s = s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    // Colapsar espacios
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    // Limitar longitud razonable
    if (s.length > 64) s = s.substring(0, 64).trim();
    return s;
  }

  Future<String?> _copyFileIntoStoryAssets(String storyId, String srcPath) async {
    try {
      final repo = ref.read(storyRepositoryProvider);
      final dir = await repo.getStoryDir(storyId);
      final assetsDir = Directory(p.join(dir.path, 'assets'));
      await assetsDir.create(recursive: true);
      final baseName = p.basename(srcPath);
      final uniqueName = '${DateTime.now().millisecondsSinceEpoch}_$baseName';
      final destPath = p.join(assetsDir.path, uniqueName);
      final copied = await File(srcPath).copy(destPath);
      return copied.path;
    } catch (_) {
      return null;
    }
  }

  Future<PageModel> buildPageFromSelection({
     required String mediaPath,
     required String mediaType,
     required bool vibrate,
     required bool flash,
     required bool playSound,
     String? soundPath,
     String? storyId,
   }) async {
    String? savedMedia;
    if (storyId != null && storyId.isNotEmpty) {
      savedMedia = await _copyFileIntoStoryAssets(storyId, mediaPath);
    }
    savedMedia ??= await copyFileToAppDir(mediaPath);
    String? savedSound;
    if (playSound && soundPath != null) {
      if (storyId != null && storyId.isNotEmpty) {
        savedSound = await _copyFileIntoStoryAssets(storyId, soundPath);
      }
      savedSound ??= await copyFileToAppDir(soundPath);
    }

    final interactions = <Interaction>[];
    if (vibrate) {
      interactions.add(Interaction(
        type: 'vibrate',
        trigger: 'on_enter',
        action: 'vibrate',
        actionParams: {'duration': 200},
      ));
    }
    if (flash) {
      interactions.add(Interaction(
        type: 'flash',
        trigger: 'on_enter',
        action: 'flash',
        actionParams: {'duration': 200},
      ));
    }
    if (playSound) {
      interactions.add(Interaction(
        type: 'play_sound',
        trigger: 'on_enter',
        action: 'play_sound',
        actionParams: {'path': savedSound ?? ''},
      ));
    }

    return PageModel(
      mediaPath: savedMedia ?? mediaPath,
      mediaType: mediaType,
      text: '',
      interactions: interactions,
    );
  }

  Future<CreateLoadResult?> loadStoryForEdit(String id) async {
    try {
      final db = ref.read(dbServiceProvider);
      final story = await db.getStoryById(id);
      if (story == null) return null;

      // Manifest (sinopsis y portada)
      final repo = ref.read(storyRepositoryProvider);
      final manifest = await repo.readManifest(id);
      String? synopsis;
      String? coverAbs;
      if (manifest != null) {
        synopsis = manifest['synopsis'] as String?;
        final coverRel = manifest['cover'] as String?;
        if (coverRel != null && coverRel.isNotEmpty) {
          final dir = await repo.getStoryDir(id);
          coverAbs = p.join(dir.path, coverRel);
        }
      }

      return CreateLoadResult(
        story: story,
        pages: List<PageModel>.from(story.pages),
        synopsis: synopsis,
        coverAbsolutePath: coverAbs,
      );
    } catch (_) {
      return null;
    }
  }

  Future<String> startCreationFlow(String title) async {
    final repo = ref.read(storyRepositoryProvider);
    final id = await repo.createStory(title);
    // Asignar ownerId al manifest
    try {
      final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();
      await repo.setOwner(id, identity.userId);
    } catch (_) {}
    final story = Story(id: id, title: title, pages: const []);
    await ref.read(storiesNotifierProvider.notifier).addStory(story);
    return id;
  }

  Future<String?> pickAndSaveCover(BuildContext context, String storyId) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg'],
      );
      if (result == null || result.files.isEmpty) return null;
      final path = result.files.single.path;
      if (path == null) return null;
      final repo = ref.read(storyRepositoryProvider);
      final saved = await repo.updateCover(storyId, path);
      return saved;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveStoryEdits({
    required Story story,
    required String synopsis,
  }) async {
    final repo = ref.read(storyRepositoryProvider);
    await repo.ensureScaffold(id: story.id, title: story.title);
    await repo.updateSynopsis(story.id, synopsis);
    await ref.read(storiesNotifierProvider.notifier).updateStory(story);
  }

  Future<void> saveNewStory(Story story) async {
    final repo = ref.read(storyRepositoryProvider);
    await repo.ensureScaffold(id: story.id, title: story.title);
    await ref.read(storiesNotifierProvider.notifier).addStory(story);
  }

  Future<void> saveSynopsis(String id, String synopsis) async {
    final repo = ref.read(storyRepositoryProvider);
    await repo.updateSynopsis(id, synopsis);
  }

  Future<void> exportAndShare(String id, String title) async {
    final repo = ref.read(storyRepositoryProvider);
    // Exportar snapshot de BD a JSON y guardarlo en stories/<id>/db/export.json
    final db = ref.read(dbServiceProvider);
    final jsonStr = await db.exportStoryJson(id);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      await repo.writeDbSnapshot(id, jsonStr);
    }
    // Comprimir y compartir con nombre de archivo basado en el título
    final fileName = _sanitizeFileName(title);
    final zip = await repo.exportAsZip(id, fileName: fileName);
    await SharePlus.instance.share(ShareParams(files:[XFile(zip.path)], text: 'Historia: $title'));
  }

  Future<SaveResult> saveStoryFlow({
    required bool isEditing,
    Story? original,
    required String title,
    required List<PageModel> pages,
    String? synopsis,
    String genre = '',
    String subGenre = '',
    List<String> tags = const [],
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      return const SaveResult(false, error: 'Introduce un título');
    }
    if (pages.isEmpty) {
      return const SaveResult(false, error: 'Agrega al menos una página');
    }

    // Sanitizar tags
    final cleanTags = Story.sanitizeTags(tags);

    if (isEditing && original != null) {
      // Conservar metadatos si no se pasan (p. ej., llamadas que no incluyen filtros)
      final effectiveGenre = (genre.trim().isEmpty) ? original.genre : genre.trim();
      final effectiveSub = (subGenre.trim().isEmpty) ? original.subGenre : subGenre.trim();
      final effectiveTags = (cleanTags.isEmpty) ? List<String>.from(original.tags) : cleanTags;

      final updated = original.copyWith(
        title: trimmed,
        pages: List<PageModel>.from(pages),
        genre: effectiveGenre,
        subGenre: effectiveSub,
        tags: effectiveTags,
      );
      final repo = ref.read(storyRepositoryProvider);
      await repo.ensureScaffold(id: updated.id, title: updated.title);
      if (synopsis != null) {
        await repo.updateSynopsis(updated.id, synopsis.trim());
      }
      // Persistir metadatos en manifest
      await repo.updateMetadata(updated.id, genre: updated.genre, subGenre: updated.subGenre, tags: updated.tags);
      await ref.read(storiesNotifierProvider.notifier).updateStory(updated);
      return const SaveResult(true);
    } else {
      final story = Story(
        title: trimmed,
        pages: List<PageModel>.from(pages),
        genre: genre,
        subGenre: subGenre,
        tags: cleanTags,
      );
      final repo = ref.read(storyRepositoryProvider);
      await repo.ensureScaffold(id: story.id, title: story.title);
      // Persistir metadatos en manifest
      await repo.updateMetadata(story.id, genre: story.genre, subGenre: story.subGenre, tags: story.tags);
      await ref.read(storiesNotifierProvider.notifier).addStory(story);
      return const SaveResult(true);
    }
  }
}
