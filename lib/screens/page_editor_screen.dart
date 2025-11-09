import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';

import '../models/page_model.dart';
import '../models/interaction.dart';

class PageEditorScreen extends StatefulWidget {
  final PageModel page;
  const PageEditorScreen({Key? key, required this.page}) : super(key: key);

  @override
  State<PageEditorScreen> createState() => _PageEditorScreenState();
}

class _PageEditorScreenState extends State<PageEditorScreen> {
  late PageModel _page;
  VideoPlayerController? _videoController;

  @override
  void initState() {
    super.initState();
    _page = widget.page;
    if (_page.mediaType == 'video' && _page.mediaPath != null) {
      try {
        _videoController = VideoPlayerController.file(File(_page.mediaPath!))
          ..initialize().then((_) {
            _videoController!.setLooping(true);
            _videoController!.play();
            setState(() {});
          });
      } catch (_) {
        _videoController = null;
      }
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  void _addBubbleAt(Offset localPos, Size mediaSize) async {
    final relX = localPos.dx / mediaSize.width;
    final relY = localPos.dy / mediaSize.height;
    final text = await _askForText();
    if (text == null || text.trim().isEmpty) return;
    final bubble = Bubble(text: text.trim(), x: relX.clamp(0.0, 1.0), y: relY.clamp(0.0, 1.0));
    setState(() {
      _page = _page.copyWith(bubbles: List.from(_page.bubbles)..add(bubble));
    });
  }

  Future<String?> _askForText({String initial = ''}) async {
    final ctrl = TextEditingController(text: initial);
    final res = await showDialog<String?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Texto de la burbuja'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text), child: const Text('OK')),
        ],
      ),
    );
    return res;
  }

  void _editBubble(int index) async {
    final b = _page.bubbles[index];
    final newText = await _askForText(initial: b.text);
    if (newText == null) return;
    final newBubble = Bubble(id: b.id, text: newText, x: b.x, y: b.y);
    setState(() {
      final copy = List<Bubble>.from(_page.bubbles);
      copy[index] = newBubble;
      _page = _page.copyWith(bubbles: copy);
    });
  }

  void _removeBubble(int index) {
    setState(() {
      final copy = List<Bubble>.from(_page.bubbles);
      copy.removeAt(index);
      _page = _page.copyWith(bubbles: copy);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Editar página', style: GoogleFonts.inter()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_page),
            child: Text('Guardar', style: GoogleFonts.inter(color: Colors.white)),
          )
        ],
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        final mediaWidth = constraints.maxWidth;
        final mediaHeight = constraints.maxHeight - 120; // leave space
        final mediaSize = Size(mediaWidth, mediaHeight);

        Widget mediaWidget;
        if (_page.mediaType == 'video' && _videoController != null && _videoController!.value.isInitialized) {
          mediaWidget = AspectRatio(aspectRatio: _videoController!.value.aspectRatio, child: VideoPlayer(_videoController!));
        } else if (_page.mediaPath != null) {
          mediaWidget = Image.file(File(_page.mediaPath!), fit: BoxFit.contain);
        } else {
          mediaWidget = const SizedBox.shrink();
        }

        return Column(
          children: [
            GestureDetector(
              onTapUp: (ev) {
                // translate coordinates relative to media box; for simplicity we use full container
                final local = ev.localPosition;
                _addBubbleAt(local, mediaSize);
              },
              child: Container(
                width: mediaSize.width,
                height: mediaSize.height,
                color: Colors.black,
                child: Stack(
                  children: [
                    Center(child: mediaWidget),
                    ..._page.bubbles.asMap().entries.map((e) {
                      final idx = e.key;
                      final b = e.value;
                      return Positioned(
                        left: (b.x * mediaSize.width) - 40,
                        top: (b.y * mediaSize.height) - 20,
                        child: GestureDetector(
                          onTap: () => _editBubble(idx),
                          onLongPress: () => _removeBubble(idx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(8)),
                            child: Text(b.text, style: GoogleFonts.inter()),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text('Tap en la imagen para añadir burbuja. Toca para editar, mantén presionado para eliminar.', style: GoogleFonts.inter(fontSize: 12)),
            const SizedBox(height: 8),
            Expanded(child: Container()),
          ],
        );
      }),
    );
  }
}

