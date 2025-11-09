import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';

import '../providers/stories_provider.dart';
import '../models/story_model.dart';
import '../providers/import_service_provider.dart';
import '../services/import_service.dart';
import '../widgets/warnings_dialog.dart';
import '../providers/story_repository_provider.dart';
import '../widgets/publish_sheet.dart';
import '../providers/publish_service_provider.dart';
import '../providers/user_identity_provider.dart';
import '../providers/sheet_service_provider.dart';
import '../services/cloud_uploader.dart';
import '../providers/cloud_uploader_provider.dart';

class ReadScreen extends ConsumerWidget {
  const ReadScreen({Key? key}) : super(key: key);

  Future<void> _importZip(BuildContext context, WidgetRef ref) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.single.path;
      if (path == null) return;

      // Progreso
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
      ImportResult importRes;
      try {
        final svc = ref.read(importServiceProvider);
        importRes = await svc.importZip(path, strategy: ConflictStrategy.keepRename);
      } finally {
        if (context.mounted) Navigator.of(context).pop();
      }

      if (!context.mounted) return;
      if (importRes.success) {
        // Refrescar lista
        await ref.read(storiesNotifierProvider.notifier).load();
        final title = importRes.title ?? 'Historia importada';
        final warnings = importRes.warnings;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(warnings.isEmpty ? 'Importada: $title' : 'Importada: $title (con advertencias)')),
        );
        if (warnings.isNotEmpty) {
          await showWarningsDialog(context, warnings: warnings);
        }
      } else {
        final msg = importRes.warnings.isNotEmpty ? importRes.warnings.first : 'No se pudo importar el paquete';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al importar: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storiesAsync = ref.watch(storiesNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Leer historias', style: GoogleFonts.inter()),
        actions: [
          IconButton(
            tooltip: 'Importar .zip',
            icon: const Icon(Icons.file_open),
            onPressed: () => _importZip(context, ref),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: storiesAsync.when(
          data: (stories) {
            if (stories.isEmpty) {
              return Center(child: Text('No hay historias. Crea una nueva.', style: GoogleFonts.inter()));
            }
            return ListView.builder(
              itemCount: stories.length,
              itemBuilder: (context, index) {
                final Story s = stories[index];
                return Card(
                  child: ListTile(
                    title: Text(s.title, overflow: TextOverflow.ellipsis, maxLines: 1),
                    subtitle: Text('${s.pages.length} páginas — ${s.createdAt.toLocal().toString().split('.').first}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: FutureBuilder<(bool isLocalOwner, bool isSheetOwner, bool isPublished, bool canAuto)>(
                      future: () async {
                        final repo = ref.read(storyRepositoryProvider);
                        final sheet = ref.read(sheetServiceProvider);
                        final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();
                        // Owner local por manifest
                        bool isLocalOwner = true;
                        try {
                          final manifest = await repo.readManifest(s.id);
                          final ownerLocal = (manifest != null ? (manifest['ownerId'] as String?) : null) ?? '';
                          // Si no hay owner en manifest, permitir edición local; si hay y no coincide, bloquear
                          isLocalOwner = ownerLocal.isEmpty || ownerLocal == identity.userId;
                        } catch (_) {}
                        // Owner en sheet si está publicado
                        bool isPublished = false;
                        bool isSheetOwner = false;
                        try {
                          final found = await sheet.findRowByStoryId(s.id);
                          if (found != null) {
                            isPublished = true;
                            final (_, row, idx) = found;
                            final iOwner = idx['ownerId'];
                            final o = (iOwner != null && iOwner < row.length) ? (row[iOwner] as String? ?? '') : '';
                            isSheetOwner = o.isEmpty || o == identity.userId;
                          }
                        } catch (_) {}
                        final uploader = ref.read(cloudUploaderProvider);
                        final canAuto = uploader is! StubCloudUploader;
                        return (isLocalOwner, isSheetOwner, isPublished, canAuto);
                      }(),
                      builder: (context, snap) {
                        final data = snap.data ?? (true, false, false, false);
                        final isLocalOwner = data.$1;
                        final isSheetOwner = data.$2;
                        final isPublished = data.$3;
                        final canAuto = data.$4;
                        final items = <PopupMenuEntry<String>>[
                          const PopupMenuItem(value: 'read', child: ListTile(leading: Icon(Icons.play_arrow), title: Text('Leer'))),
                        ];
                        // Editar sólo si owner local
                        if (isLocalOwner) {
                          items.add(const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit), title: Text('Editar'))));
                        }
                        // Publicar manual sólo si owner local, y si ya está publicado además debe ser owner en sheet
                        if (isLocalOwner && (!isPublished || isSheetOwner)) {
                          items.add(const PopupMenuItem(value: 'publish', child: ListTile(leading: Icon(Icons.cloud_upload), title: Text('Publicar (URL manual)'))));
                        }
                        // Auto publish si hay uploader y cumple reglas de publish
                        if (canAuto && isLocalOwner && (!isPublished || isSheetOwner)) {
                          items.add(const PopupMenuItem(value: 'publish_auto', child: ListTile(leading: Icon(Icons.backup), title: Text('Subir nueva versión (auto)'))));
                        }
                        // Unpublish sólo si publicado y owner en sheet
                        if (isPublished && isSheetOwner) {
                          items.add(const PopupMenuItem(value: 'unpublish', child: ListTile(leading: Icon(Icons.cloud_off), title: Text('Eliminar publicación'))));
                        }
                        // Eliminar local siempre
                        items.add(const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete), title: Text('Eliminar local'))));

                        return PopupMenuButton<String>(
                          onSelected: (value) async {
                            if (value == 'read') {
                              context.push('/read/${s.id}');
                            } else if (value == 'edit') {
                              context.push('/details/${s.id}');
                            } else if (value == 'delete') {
                              // Si hay publicación y es owner sheet, ofrecer también eliminar del Sheet
                              bool alsoUnpublish = false;
                              if (isPublished && isSheetOwner) {
                                final choice = await showDialog<String>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Eliminar historia'),
                                    content: Text('¿Eliminar "${s.title}" localmente y también del catálogo online?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.of(ctx).pop('cancel'), child: const Text('Cancelar')),
                                      TextButton(onPressed: () => Navigator.of(ctx).pop('local'), child: const Text('Sólo local')),
                                      ElevatedButton(onPressed: () => Navigator.of(ctx).pop('both'), child: const Text('Local + Online')),
                                    ],
                                  ),
                                );
                                if (choice == 'cancel') return;
                                alsoUnpublish = choice == 'both';
                              } else {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Eliminar historia'),
                                    content: Text('¿Seguro que quieres eliminar "${s.title}"? Esta acción no se puede deshacer.'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
                                      ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Eliminar')),
                                    ],
                                  ),
                                );
                                if (ok != true) return;
                              }

                              try {
                                if (alsoUnpublish) {
                                  final sheet = ref.read(sheetServiceProvider);
                                  final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();
                                  await sheet.deleteRowByStoryId(s.id, ownerId: identity.userId);
                                }
                                await ref.read(storiesNotifierProvider.notifier).deleteStory(s.id);
                                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Historia eliminada')));
                              } catch (e) {
                                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al eliminar: $e')));
                              }
                            } else if (value == 'publish') {
                              try {
                                final repo = ref.read(storyRepositoryProvider);
                                final manifest = await repo.readManifest(s.id);
                                final synopsis = (manifest != null ? (manifest['synopsis'] as String?) : null) ?? '';
                                showModalBottomSheet( // usar publish sheet
                                  context: context,
                                  isScrollControlled: true,
                                  useSafeArea: true,
                                  showDragHandle: true,
                                  builder: (_) => Padding(
                                    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
                                    child: PublishSheet(storyId: s.id, title: s.title, synopsis: synopsis),
                                  ),
                                );
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo abrir publicar: $e')));
                                }
                              }
                            } else if (value == 'publish_auto') {
                              try {
                                final repo = ref.read(storyRepositoryProvider);
                                final manifest = await repo.readManifest(s.id);
                                final synopsis = (manifest != null ? (manifest['synopsis'] as String?) : null) ?? '';
                                showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
                                final url = await ref.read(publishServiceProvider).publishAuto(storyId: s.id, title: s.title, synopsis: synopsis);
                                if (!context.mounted) return;
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Publicado: $url')));
                              } catch (e) {
                                if (context.mounted) {
                                  Navigator.of(context).maybePop();
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al publicar: $e')));
                                }
                              }
                            } else if (value == 'unpublish') {
                              try {
                                final sheet = ref.read(sheetServiceProvider);
                                final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();
                                final found = await sheet.findRowByStoryId(s.id);
                                if (found == null) {
                                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No hay publicación para eliminar')));
                                  return;
                                }
                                final (_, row, idx) = found;
                                final iOwner = idx['ownerId'];
                                final ownerInSheet = (iOwner != null && iOwner < row.length) ? (row[iOwner] as String? ?? '') : '';
                                if (ownerInSheet.isNotEmpty && ownerInSheet != identity.userId) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No eres el propietario')));
                                  }
                                  return;
                                }
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Eliminar publicación'),
                                    content: Text('¿Seguro que quieres eliminar la publicación de "${s.title}" del catálogo?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
                                      ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Eliminar')),
                                    ],
                                  ),
                                );
                                if (ok != true) return;
                                final res = await sheet.deleteRowByStoryId(s.id, ownerId: identity.userId);
                                if ((res['status'] as String?) == 'SUCCESS') {
                                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Publicación eliminada')));
                                } else {
                                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo eliminar: ${res['message']}')));
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                                }
                              }
                            }
                          },
                          itemBuilder: (ctx) => items,
                        );
                      },
                    ),
                  ),
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, st) => Center(child: Text('Error: $err')),
        ),
      ),
    );
  }
}
