import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;

import '../providers/story_repository_provider.dart';
import '../providers/stories_provider.dart';
import '../models/story_model.dart';
import 'create/create_screen_controller.dart';

class StoryDetailsScreen extends ConsumerStatefulWidget {
  final String? storyId;
  const StoryDetailsScreen({Key? key, this.storyId}) : super(key: key);

  @override
  ConsumerState<StoryDetailsScreen> createState() => _StoryDetailsScreenState();
}

class _StoryDetailsScreenState extends ConsumerState<StoryDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _synopsisCtrl = TextEditingController();

  bool _saving = false;
  String? _coverPath; // ruta absoluta temporal seleccionada
  bool _isEditing = false;
  String? _editingId;

  // Clasificación
  String _genre = '';
  String _subGenre = '';
  final List<String> _tags = [];

  // Catálogos base
  static const List<String> _genres = [
    '', 'Terror', 'Ciencia Ficción', 'Fantasía', 'Misterio', 'Thriller', 'Drama', 'Aventura', 'Romance', 'Crimen', 'Histórico', 'Comedia', 'Otros'
  ];
  static const Map<String, List<String>> _subGenresByGenre = {
    'Terror': ['','Terror psicológico','Sobrenatural','Slasher','Gótico','Cósmico','Folk Horror','Doméstico','Tecnológico','Body Horror','Found Footage'],
    'Ciencia Ficción': ['','Distopía','Cyberpunk','Space Opera','Hard Sci-Fi','Time Travel','Post-apocalíptico'],
    'Fantasía': ['','Épica','Urbana','Oscura','Alta fantasía','Baja fantasía'],
    'Misterio': ['','Whodunit','Noir','Policial','Psicológico'],
    'Thriller': ['','Suspenso','Político','Tecnológico','Psicológico'],
    'Drama': ['','Familiar','Histórico','Psicológico'],
    'Aventura': ['','Exploración','Supervivencia'],
    'Romance': ['','Contemporáneo','Histórico','Paranormal'],
    'Crimen': ['','Mafia','Heist','True Crime'],
    'Histórico': ['','Bélico','Biográfico','Épocas'],
    'Comedia': ['','Satírica','Romántica','Negra'],
    'Otros': [''],
  };

  late final CreateScreenController _controller;

  @override
  void initState() {
    super.initState();
    _controller = CreateScreenController(ref);
    // Si viene storyId, cargar para edición
    if (widget.storyId != null && widget.storyId!.isNotEmpty) {
      _loadForEdit(widget.storyId!);
    }
  }

  Future<void> _loadForEdit(String id) async {
    try {
      final db = ref.read(dbServiceProvider);
      final story = await db.getStoryById(id);
      final repo = ref.read(storyRepositoryProvider);
      final manifest = await repo.readManifest(id);
      if (story == null) return;
      // Precomputar cover absoluto (evitar await dentro de setState)
      String? coverAbs;
      final coverRel = manifest != null ? (manifest['cover'] as String?) : null;
      if (coverRel != null && coverRel.isNotEmpty) {
        final dir = await repo.getStoryDir(id);
        coverAbs = p.join(dir.path, coverRel);
      }
      setState(() {
        _isEditing = true;
        _editingId = id;
        _titleCtrl.text = story.title;
        _synopsisCtrl.text = (manifest != null ? (manifest['synopsis'] as String?) : null) ?? '';
        _genre = story.genre;
        _subGenre = story.subGenre;
        _tags
          ..clear()
          ..addAll(story.tags);
        // Asignar cover si se encontró
        _coverPath = coverAbs;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _synopsisCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final ok = await _controller.ensureStoragePermission(context);
    if (!ok) return;
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg'],
      );
      if (res == null || res.files.isEmpty) return;
      final path = res.files.single.path;
      if (path == null) return;
      setState(() => _coverPath = path);
    } catch (_) {}
  }

  Future<void> _saveAndContinue() async {
    if (_saving) return;
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    setState(() => _saving = true);
    try {
      final title = _titleCtrl.text.trim();
      final synopsis = _synopsisCtrl.text.trim();
      String id = _editingId ?? await _controller.startCreationFlow(title);
      if (_isEditing && _editingId != null) {
        // Si edita, asegurar scaffold con título actualizado
        final repo = ref.read(storyRepositoryProvider);
        await repo.ensureScaffold(id: id, title: title);
        // Actualizar en estado
        final db = ref.read(dbServiceProvider);
        final story = await db.getStoryById(id);
        if (story != null) {
          final cleanTags = Story.sanitizeTags(_tags);
          await ref.read(storiesNotifierProvider.notifier).updateStory(
            story.copyWith(title: title, genre: _genre, subGenre: _subGenre, tags: cleanTags),
          );
        }
      }

      // 2) Guardar sinopsis si aplica
      if (synopsis.isNotEmpty) {
        final repo = ref.read(storyRepositoryProvider);
        await repo.updateSynopsis(id, synopsis);
      }

      // 3) Guardar portada si aplica
      if (_coverPath != null && _coverPath!.isNotEmpty && File(_coverPath!).existsSync()) {
        final repo = ref.read(storyRepositoryProvider);
        await repo.updateCover(id, _coverPath!);
      }

      // 4) Guardar clasificación (género/subgénero)
      if (_genre.isNotEmpty || _subGenre.isNotEmpty || _tags.isNotEmpty) {
        final repo = ref.read(storyRepositoryProvider);
        final cleanTags = Story.sanitizeTags(_tags);
        await repo.updateMetadata(id, genre: _genre, subGenre: _subGenre, tags: cleanTags);
      }

      if (!mounted) return;
      context.push('/edit/$id');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo crear la historia: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAndExport() async {
    if (_saving) return;
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    setState(() => _saving = true);
    try {
      final title = _titleCtrl.text.trim();
      final synopsis = _synopsisCtrl.text.trim();
      String id = _editingId ?? await _controller.startCreationFlow(title);
      if (_isEditing && _editingId != null) {
        final repo = ref.read(storyRepositoryProvider);
        await repo.ensureScaffold(id: id, title: title);
        // Actualizar DB con metadatos para coherencia
        final db = ref.read(dbServiceProvider);
        final story = await db.getStoryById(id);
        if (story != null) {
          final cleanTags = Story.sanitizeTags(_tags);
          await ref.read(storiesNotifierProvider.notifier).updateStory(
            story.copyWith(title: title, genre: _genre, subGenre: _subGenre, tags: cleanTags),
          );
        }
      }

      // 2) Guardar sinopsis si aplica
      if (synopsis.isNotEmpty) {
        final repo = ref.read(storyRepositoryProvider);
        await repo.updateSynopsis(id, synopsis);
      }

      // 3) Guardar portada si aplica
      if (_coverPath != null && _coverPath!.isNotEmpty && File(_coverPath!).existsSync()) {
        final repo = ref.read(storyRepositoryProvider);
        await repo.updateCover(id, _coverPath!);
      }

      // 4) Guardar clasificación (género/subgénero)
      if (_genre.isNotEmpty || _subGenre.isNotEmpty || _tags.isNotEmpty) {
        final repo = ref.read(storyRepositoryProvider);
        final cleanTags = Story.sanitizeTags(_tags);
        await repo.updateMetadata(id, genre: _genre, subGenre: _subGenre, tags: cleanTags);
      }

      // 5) Exportar y compartir .zip
      await _controller.exportAndShare(id, title);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Exportación completada')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo exportar: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subList = _subGenresByGenre[_genre.isEmpty ? 'Otros' : _genre] ?? const [''];
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Editar historia' : 'Nueva historia', style: GoogleFonts.inter())),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre de la historia*'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'El nombre es obligatorio' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _synopsisCtrl,
                  decoration: const InputDecoration(labelText: 'Sinopsis (opcional)'),
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                Text('Clasificación', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _genre.isEmpty ? null : _genre,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Género'),
                  items: _genres.map((g) => DropdownMenuItem(value: g.isEmpty ? '' : g, child: Text(g.isEmpty ? '—' : g))).toList(),
                  onChanged: (v) {
                    setState(() {
                      _genre = (v ?? '').trim();
                      final allowed = _subGenresByGenre[_genre.isEmpty ? 'Otros' : _genre] ?? const [''];
                      if (!allowed.contains(_subGenre)) _subGenre = '';
                    });
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _subGenre.isEmpty ? null : _subGenre,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Subgénero'),
                  items: subList.map((s) => DropdownMenuItem(value: s.isEmpty ? '' : s, child: Text(s.isEmpty ? '—' : s))).toList(),
                  onChanged: (v) => setState(() => _subGenre = (v ?? '').trim()),
                ),
                const SizedBox(height: 8),
                Text('Tags (máx. 5)', style: GoogleFonts.inter()),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ..._tags.map((t) => Chip(label: Text(t), onDeleted: () => setState(() => _tags.remove(t)))).toList(),
                    if (_tags.length < 5)
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 18),
                        label: const Text('Agregar tag'),
                        onPressed: () async {
                          final tag = await showDialog<String>(
                            context: context,
                            builder: (ctx) {
                              final ctrl = TextEditingController();
                              return AlertDialog(
                                title: const Text('Agregar tag'),
                                content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: 'Escribe un tag')),
                                actions: [
                                  TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
                                  ElevatedButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()), child: const Text('Agregar')),
                                ],
                              );
                            },
                          );
                          if (tag != null) {
                            final t = tag.trim();
                            if (t.isNotEmpty) {
                              final lowerSet = _tags.map((e) => e.toLowerCase()).toSet();
                              if (!lowerSet.contains(t.toLowerCase())) {
                                setState(() => _tags.add(t));
                              }
                            }
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickCover,
                      icon: const Icon(Icons.image),
                      label: const Text('Seleccionar portada (opcional)'),
                    ),
                    if (_coverPath != null)
                      TextButton.icon(
                        onPressed: () => setState(() => _coverPath = null),
                        icon: const Icon(Icons.close),
                        label: const Text('Quitar'),
                      ),
                  ],
                ),
                if (_coverPath != null) ...[
                  const SizedBox(height: 8),
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(_coverPath!),
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          alignment: Alignment.center,
                          child: const Text('No se pudo previsualizar la portada'),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _saving ? null : _saveAndContinue,
                  icon: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.arrow_forward),
                  label: Text(_saving ? 'Guardando…' : (_isEditing ? 'Guardar cambios' : 'Guardar y continuar'), style: GoogleFonts.inter()),
                ),
                /*const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _saveAndExport,
                  icon: const Icon(Icons.archive),
                  label: const Text('Guardar y exportar .zip'),
                ),*/
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/');
                          }
                        },
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
