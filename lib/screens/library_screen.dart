// filepath: lib/screens/library_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../providers/stories_provider.dart';
import '../providers/story_repository_provider.dart';
import '../providers/user_identity_provider.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _filter = 'all'; // all | in | done

  Future<bool> _isCreatedByUser(String storyId) async {
    try {
      final repo = ref.read(storyRepositoryProvider);
      final manifest = await repo.readManifest(storyId);
      final ownerLocal = (manifest != null ? (manifest['ownerId'] as String?) : null) ?? '';
      if (ownerLocal.isEmpty) return false; // sin owner => considerar importada
      final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();
      return ownerLocal == identity.userId;
    } catch (_) {
      return false;
    }
  }

  Future<List<({String id, int last, int total})>> _progressForStories(List stories) async {
    final db = ref.read(dbServiceProvider);
    final out = <({String id, int last, int total})>[];
    for (final s in stories) {
      final last = await db.getLastPageIndex(s.id);
      final total = s.pages.length;
      out.add((id: s.id, last: last, total: total));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final storiesAsync = ref.watch(storiesNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Mi biblioteca', style: GoogleFonts.inter()),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Filtrar',
            onSelected: (v) => setState(() => _filter = v),
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'all', child: Text('Todos')),
              PopupMenuItem(value: 'in', child: Text('En progreso')),
              PopupMenuItem(value: 'done', child: Text('Completadas')),
            ],
            icon: const Icon(Icons.filter_alt),
          ),
        ],
      ),
      body: storiesAsync.when(
        data: (stories) {
          if (stories.isEmpty) {
            return Center(child: Text('Aún no tienes historias. Explora para descargar.', style: GoogleFonts.inter()));
          }

          // Excluir historias creadas por el usuario actual
          return FutureBuilder<List<({String id, int last, int total})>>(
            future: () async {
              final filtered = <dynamic>[];
              for (final s in stories) {
                if (await _isCreatedByUser(s.id)) continue; // excluir
                filtered.add(s);
              }
              return await _progressForStories(filtered);
            }(),
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final progress = snap.data!; // lista de (id,last,total)
              // Mapear para lookup rápido
              final progById = {for (final e in progress) e.id: e};

              // Aplicar filtro de estado
              final items = stories.where((s) => progById.containsKey(s.id)).where((s) {
                final p = progById[s.id]!;
                final isDone = (p.total > 0) ? (p.last >= p.total - 1) : false;
                if (_filter == 'in') return !isDone;
                if (_filter == 'done') return isDone;
                return true;
              }).toList();

              if (items.isEmpty) {
                String msg = 'No hay historias';
                if (_filter == 'in') msg = 'No hay historias en progreso';
                if (_filter == 'done') msg = 'No hay historias completadas';
                return Center(child: Text(msg, style: GoogleFonts.inter()));
              }

              return ListView.separated(
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                padding: const EdgeInsets.all(12),
                itemBuilder: (context, index) {
                  final s = items[index];
                  final p = progById[s.id]!;
                  final total = p.total;
                  final last = p.last;
                  final isDone = (total > 0) ? (last >= total - 1) : false;
                  final percent = (total > 0) ? (((last + 1) / total) * 100).clamp(0, 100).round() : 0;

                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Agregada: ${s.createdAt.toLocal().toString().split('.').first}'),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Chip(
                                label: Text(total == 0 ? '0/0 (0%)' : '${last + 1}/$total ($percent%)'),
                                visualDensity: VisualDensity.compact,
                              ),
                              Chip(
                                label: Text(isDone ? 'Completada' : 'En progreso'),
                                // Evitar .withOpacity (deprecated): usar Color.fromRGBO con opacidad equivalente
                                backgroundColor: isDone ? const Color.fromRGBO(76, 175, 80, 0.15) : const Color.fromRGBO(255, 152, 0, 0.15),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                        ],
                      ),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          IconButton(
                            tooltip: 'Leer',
                            icon: const Icon(Icons.play_arrow),
                            onPressed: () => context.push('/read/${s.id}'),
                          ),
                          IconButton(
                            tooltip: 'Eliminar local',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Eliminar'),
                                  content: Text('¿Eliminar "${s.title}" de tu biblioteca?'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
                                    ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Eliminar')),
                                  ],
                                ),
                              );
                              if (ok == true) {
                                await ref.read(storiesNotifierProvider.notifier).deleteStory(s.id);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, st) => Center(child: Text('Error: $err')),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(12.0),
        child: FilledButton.icon(
          onPressed: () => context.push('/explore'),
          icon: const Icon(Icons.explore),
          label: const Text('Explorar catálogo'),
        ),
      ),
    );
  }
}
