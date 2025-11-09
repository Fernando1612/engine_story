import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';
import 'create/create_screen_controller.dart';

import '../models/story_model.dart';
import '../models/page_model.dart';
import '../models/interaction.dart';
import 'page_editor_screen.dart';
import 'create/media_preview.dart';
import 'create/interactions/page_interactions_sheet.dart';

class CreateScreen extends ConsumerStatefulWidget {
  final String? storyId; // si se provee, abrimos en modo edición
  const CreateScreen({Key? key, this.storyId}) : super(key: key);

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends ConsumerState<CreateScreen> {
  final _formKey = GlobalKey<FormState>();

   String? _mediaPath;
   String? _mediaType; // 'image' | 'gif' | 'video'
   VideoPlayerController? _videoController;

  // interactions (for the currently selected media before adding as page)
  bool _vibrate = false;
  bool _flash = false;
  bool _playSound = false;
  String? _soundPath;

  // pages created in this story
  final List<PageModel> _pages = [];

  // Selección local para resaltar una miniatura
  int? _selectedPageIndex;

  bool _isEditing = false;
  Story? _editingStory;

  // Controlador de la pantalla (faltaba declarar)
  late final CreateScreenController _controller;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _controller = CreateScreenController(ref);
    // Si nos pasaron storyId, cargarla para editar
    if (widget.storyId != null && widget.storyId!.isNotEmpty) {
      _loadStoryForEdit(widget.storyId!);
    }
  }

  Future<void> _loadStoryForEdit(String id) async {
    final res = await _controller.loadStoryForEdit(id);
    if (res == null) return;
    setState(() {
      _isEditing = true;
      _editingStory = res.story;
       _pages
         ..clear()
         ..addAll(res.pages);
    });
  }

  Future<void> _pickMedia() async {
    final selection = await _controller.pickMultipleMedia(context);
    if (selection == null || selection.isEmpty) return;

    // Manejo UI del video para selección única
    _videoController?.dispose();
    _videoController = null;

    if (selection.length == 1) {
      final picked = selection.first;
      if (picked.type == 'video') {
        _videoController = VideoPlayerController.file(File(picked.path));
        await _videoController!.initialize();
        _videoController!.setLooping(true);
        _videoController!.play();
      }
      setState(() {
        _mediaPath = picked.path;
        _mediaType = picked.type;
      });
      return;
    }

    // Selección múltiple: crear páginas en lote
    final storyId = _editingStory?.id;
    final List<PageModel> newPages = [];
    for (final picked in selection) {
      final page = await _controller.buildPageFromSelection(
        mediaPath: picked.path,
        mediaType: picked.type,
        vibrate: _vibrate,
        flash: _flash,
        playSound: _playSound,
        soundPath: _soundPath,
        storyId: storyId,
      );
      newPages.add(page);
    }

    setState(() {
      _pages.addAll(newPages);
      _mediaPath = null;
      _mediaType = null;
      _vibrate = false;
      _flash = false;
      _playSound = false;
      _soundPath = null;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${newPages.length} páginas agregadas')));
    }
  }

  Future<void> _addPageFromSelectedMedia() async {
    if (_mediaPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selecciona media antes de agregar la página')));
      return;
    }
    final page = await _controller.buildPageFromSelection(
      mediaPath: _mediaPath!,
      mediaType: _mediaType ?? 'image',
      vibrate: _vibrate,
      flash: _flash,
      playSound: _playSound,
      soundPath: _soundPath,
      storyId: _editingStory?.id,
    );
    setState(() {
      _pages.add(page);
      _mediaPath = null;
      _mediaType = null;
      _videoController?.dispose();
      _videoController = null;
      _vibrate = false;
      _flash = false;
      _playSound = false;
      _soundPath = null;
    });
  }

  Future<void> _removePage(int index) async {
    setState(() {
      _pages.removeAt(index);
      // limpiar selección si corresponde
      if (_selectedPageIndex != null) {
        if (_selectedPageIndex == index) _selectedPageIndex = null;
        else if (_selectedPageIndex! > index) _selectedPageIndex = _selectedPageIndex! - 1;
      }
    });
  }

  Widget _buildPageThumbnail(PageModel page, int index) {
    final path = page.mediaPath;
    Widget thumb;
    // Thumbnails más grandes y con mejor aspecto
    const thumbWidth = 140.0;
    const thumbHeight = 100.0;
    if (path == null) {
      thumb = Container(width: thumbWidth, height: thumbHeight, color: Colors.grey.shade300, child: const Icon(Icons.image, size: 36));
    } else if (page.mediaType == 'video') {
      thumb = Stack(
        children: [
          Image.file(File(path), width: thumbWidth, height: thumbHeight, fit: BoxFit.cover),
          const Positioned(right: 6, top: 6, child: Icon(Icons.play_circle_fill, color: Colors.white)),
        ],
      );
    } else {
      thumb = Image.file(File(path), width: thumbWidth, height: thumbHeight, fit: BoxFit.cover);
    }

    final isSelected = _selectedPageIndex == index;
    return GestureDetector(
      onTap: () async {
        // marcar como seleccionado y abrir editor
        setState(() => _selectedPageIndex = index);
        final updated = await Navigator.of(context).push<PageModel?>(
          MaterialPageRoute(builder: (_) => PageEditorScreen(page: page)),
        );
        if (updated != null) {
          setState(() {
            _pages[index] = updated;
          });
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        child: SizedBox(
          width: thumbWidth + 20,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Container(
                    width: thumbWidth,
                    height: thumbHeight,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: isSelected ? Theme.of(context).colorScheme.primary : Colors.transparent, width: 2),
                      boxShadow: isSelected
                          ? [BoxShadow(color: Theme.of(context).colorScheme.primary.withAlpha((0.12 * 255).round()), blurRadius: 8, offset: const Offset(0, 4))]
                          : [const BoxShadow(color: Colors.black12, blurRadius: 2, offset: Offset(0, 1))],
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(12), child: thumb),
                  ),
                  // Drag handle visible arriba-izquierda para indicar "mantén pulsado y arrastra"
                  Positioned(
                    top: 6,
                    left: 6,
                    child: ReorderableDelayedDragStartListener(
                      index: index,
                      child: Container(
                        decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(6)),
                        padding: const EdgeInsets.all(4),
                        child: const Icon(Icons.drag_handle, size: 16, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Row de acciones: editar, interacciones, eliminar
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 20,
                    tooltip: 'Editar página',
                    onPressed: () async {
                      final updated = await Navigator.of(context).push<PageModel?>(
                        MaterialPageRoute(builder: (_) => PageEditorScreen(page: page)),
                      );
                      if (updated != null) {
                        setState(() => _pages[index] = updated);
                      }
                    },
                    icon: const Icon(Icons.edit, size: 20),
                  ),
                  IconButton(
                    iconSize: 20,
                    tooltip: 'Editar interacciones',
                    onPressed: () async {
                      final updated = await showPageInteractionsEditor(context, List<Interaction>.from(_pages[index].interactions));
                      if (updated != null) {
                        setState(() {
                          _pages[index] = _pages[index].copyWith(interactions: updated);
                        });
                      }
                    },
                    icon: const Icon(Icons.settings, size: 20),
                  ),
                  IconButton(
                    iconSize: 20,
                    tooltip: 'Eliminar página',
                    onPressed: () => _removePage(index),
                    icon: const Icon(Icons.delete, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Índice resaltado debajo de las acciones
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? Theme.of(context).colorScheme.primary : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text('${index + 1}', style: GoogleFonts.inter(color: isSelected ? Colors.white : Colors.black87)),
              ),
            ],
          ),
        ),
      ),
    );
  }


  Future<void> _exportAndShare() async {
    if (_exporting) return;
    if (!_isEditing || _editingStory == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Primero crea la historia en Detalles para obtener un ID')));
      }
      return;
    }
    setState(() => _exporting = true);
    try {
      // Guardar estado actual para que el snapshot incluya las páginas
      final res = await _controller.saveStoryFlow(
        isEditing: true,
        original: _editingStory,
        title: _editingStory!.title,
        pages: _pages,
        synopsis: null,
      );
      if (!res.ok) {
        if (mounted) {
          final msg = res.error ?? 'No se pudo guardar antes de exportar';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
        return;
      }
      // Exportar y compartir
      await _controller.exportAndShare(_editingStory!.id, _editingStory!.title);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Exportado y compartido')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al exportar: $e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Editar historia' : 'Agregar media', style: GoogleFonts.inter())),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sólo media: selección y preview
              ElevatedButton.icon(
                onPressed: _pickMedia,
                icon: const Icon(Icons.attach_file),
                label: Text(_mediaPath == null ? 'Seleccionar imágenes / videos' : 'Cambiar media', style: GoogleFonts.inter()),
              ),
              const SizedBox(height: 12),

              if (_mediaPath != null)
                Container(
                  height: 280,
                  color: Colors.black12,
                  child: Center(
                    child: MediaPreview(
                      mediaPath: _mediaPath,
                      mediaType: _mediaType,
                      videoController: _videoController,
                    ),
                  ),
                ),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(onPressed: _addPageFromSelectedMedia, icon: const Icon(Icons.add), label: const Text('Agregar página')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(onPressed: () {
                      setState(() {
                        _mediaPath = null;
                        _mediaType = null;
                        _videoController?.dispose();
                        _videoController = null;
                      });
                    }, icon: const Icon(Icons.clear), label: const Text('Cancelar selección')),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              if (_pages.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Área de miniaturas: tamaño aumentado para evitar overflow
                    SizedBox(
                      height: 220,
                      child: ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                        scrollDirection: Axis.horizontal,
                        itemCount: _pages.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            if (newIndex > oldIndex) newIndex -= 1;
                            final item = _pages.removeAt(oldIndex);
                            _pages.insert(newIndex, item);
                            // limpiar selección tras reordenar para evitar inconsistencias
                            _selectedPageIndex = null;
                          });
                        },
                        // Usar los drag handles por defecto (long-press) para permitir "mantén pulsado y arrastra"
                        buildDefaultDragHandles: true,
                        itemBuilder: (context, index) {
                          final page = _pages[index];
                          return Container(
                            key: ValueKey(page.id),
                            child: _buildPageThumbnail(page, index),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Mantén pulsado y arrastra para reordenar', style: GoogleFonts.inter(fontSize: 12,)),
                  ],
                ),

              const SizedBox(height: 18),


              // Guardado rápido: si se edita historia existente, actualiza; si es nueva, crea con título genérico
              ElevatedButton.icon(
                onPressed: () async {
                  final title = _editingStory?.title ?? 'Sin título';
                  final res = await _controller.saveStoryFlow(
                    isEditing: _isEditing,
                    original: _editingStory,
                    title: title,
                    pages: _pages,
                    synopsis: null,
                    // No tocar metadatos aquí: se capturan en StoryDetailsScreen
                  );
                  if (!mounted) return;
                  if (!res.ok) {
                    final msg = res.error ?? 'No se pudo guardar';
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                    return;
                  }
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/');
                  }
                },
                icon: const Icon(Icons.save),
                label: Text(_isEditing ? 'Actualizar' : 'Guardar', style: GoogleFonts.inter()),
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _exporting ? null : _exportAndShare,
                icon: _exporting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.archive),
                label: Text(_exporting ? 'Exportando…' : 'Exportar .zip y compartir', style: GoogleFonts.inter()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
