// filepath: lib/screens/projects_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';

import '../providers/stories_provider.dart';
import '../providers/story_repository_provider.dart';
import '../providers/user_identity_provider.dart';
import '../models/story_model.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  Future<bool> _isLocalOwner(WidgetRef ref, Story s) async {
    try {
      final repo = ref.read(storyRepositoryProvider);
      final manifest = await repo.readManifest(s.id);
      final ownerLocal = (manifest != null ? (manifest['ownerId'] as String?) : null) ?? '';
      final identity = await ref.read(userIdentityServiceProvider).getOrCreateIdentity();
      return ownerLocal.isEmpty || ownerLocal == identity.userId;
    } catch (_) {
      return true; // compat: si no hay manifest, permitir
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storiesAsync = ref.watch(storiesNotifierProvider);

    return Scaffold(
      appBar: AppBar(title: Text('Mis proyectos', style: GoogleFonts.inter())),
      body: storiesAsync.when(
        data: (stories) {
          if (stories.isEmpty) {
            return Center(child: Text('Aún no tienes proyectos. Crea una historia nueva.', style: GoogleFonts.inter()));
          }
          return FutureBuilder<List<Story>>(
            future: () async {
              final out = <Story>[];
              for (final s in stories) {
                if (await _isLocalOwner(ref, s)) out.add(s);
              }
              return out;
            }(),
            builder: (context, snap) {
              final list = snap.data ?? const <Story>[];
              if (list.isEmpty) {
                return Center(child: Text('No hay proyectos creados por ti en este dispositivo.', style: GoogleFonts.inter()));
              }
              return ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                padding: const EdgeInsets.all(12),
                itemBuilder: (context, index) {
                  final s = list[index];
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.menu_book),
                      title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('Creada: ${s.createdAt.toLocal().toString().split('.').first}'),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          IconButton(
                            tooltip: 'Editar',
                            icon: const Icon(Icons.edit),
                            onPressed: () => context.push('/edit/${s.id}'),
                          ),
                          IconButton(
                            tooltip: 'Leer',
                            icon: const Icon(Icons.play_arrow),
                            onPressed: () => context.push('/read/${s.id}'),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/create'),
        icon: const Icon(Icons.add),
        label: const Text('Nueva historia'),
      ),
    );
  }
}
