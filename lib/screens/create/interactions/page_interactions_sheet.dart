import 'package:flutter/material.dart';

import '../../../models/interaction.dart';
import '../../../models/page_model.dart';
import '../../../services/audio_service.dart';
import '../../../services/story_engine.dart';
import '../../../services/tts_service.dart';
import 'interaction_editor.dart';
import 'interaction_templates.dart';

/// Muestra un editor de lista de interacciones para una página y devuelve
/// la lista actualizada (o null si el usuario cancela).
Future<List<Interaction>?> showPageInteractionsEditor(BuildContext context, List<Interaction> current) async {
  final result = await showModalBottomSheet<List<Interaction>>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _PageInteractionsSheet(initial: current),
  );
  return result;
}

class _PageInteractionsSheet extends StatefulWidget {
  final List<Interaction> initial;
  const _PageInteractionsSheet({Key? key, required this.initial}) : super(key: key);

  @override
  State<_PageInteractionsSheet> createState() => _PageInteractionsSheetState();
}

class _PageInteractionsSheetState extends State<_PageInteractionsSheet> {
  late List<Interaction> _interactions;

  @override
  void initState() {
    super.initState();
    _interactions = List<Interaction>.from(widget.initial);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Interacciones', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  TextButton.icon(
                    onPressed: () async {
                      final it = await showInteractionEditor(context);
                      if (it != null) setState(() => _interactions.add(it));
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar'),
                  )
                ],
              ),
            ),
            // Botón de plantillas
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () async {
                    final added = await showDialog<List<Interaction>>(
                      context: context,
                      builder: (ctx) => _TemplatesDialog(),
                    );
                    if (added != null && added.isNotEmpty) {
                      setState(() => _interactions.addAll(added));
                    }
                  },
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Plantillas'),
                ),
              ),
            ),
            const Divider(height: 1),
            // Lista reordenable con drag & drop
            Flexible(
              child: ReorderableListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                buildDefaultDragHandles: false,
                itemCount: _interactions.length,
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    if (newIndex > oldIndex) newIndex -= 1;
                    final item = _interactions.removeAt(oldIndex);
                    _interactions.insert(newIndex, item);
                  });
                },
                itemBuilder: (context, idx) {
                  final it = _interactions[idx];
                  final title = '${it.trigger} → ${it.action.isNotEmpty && it.action != 'none' ? it.action : it.type}';
                  return ListTile(
                    key: ValueKey(it.id),
                    dense: true,
                    leading: ReorderableDragStartListener(
                      index: idx,
                      child: const Icon(Icons.drag_handle),
                    ),
                    title: Text(title),
                    subtitle: Text(
                      it.actionParams.isNotEmpty ? it.actionParams.toString() : it.params.toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Probar',
                          icon: const Icon(Icons.play_arrow),
                          onPressed: () async {
                            final engine = StoryEngine(
                              audio: AudioService(),
                              tts: TtsService(),
                              goToPage: (i) {},
                              vibrateCallback: (d) async {},
                              flashCallback: (d) async {},
                            );
                            final tempPage = PageModel(mediaPath: null, mediaType: null, text: 'Texto de ejemplo para TTS', interactions: [it]);
                            try {
                              await engine.handleTrigger(
                                trigger: it.trigger.isNotEmpty && it.trigger != 'none' ? it.trigger : 'on_enter',
                                page: tempPage,
                              );
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Interacción probada')));
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                              }
                            }
                          },
                        ),
                        IconButton(
                          tooltip: 'Editar',
                          icon: const Icon(Icons.edit),
                          onPressed: () async {
                            final updated = await showInteractionEditor(context, existing: it);
                            if (updated != null) setState(() => _interactions[idx] = updated);
                          },
                        ),
                        IconButton(
                          tooltip: 'Eliminar',
                          icon: const Icon(Icons.delete),
                          onPressed: () => setState(() => _interactions.removeAt(idx)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop<List<Interaction>>(),
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop<List<Interaction>>(_interactions),
                  child: const Text('Listo'),
                ),
              ]),
            )
          ],
        ),
      ),
    );
  }
}

class _TemplatesDialog extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final double dlgW = (mq.size.width * 0.95).clamp(360.0, 720.0);
    final double dlgH = (mq.size.height * 0.8).clamp(360.0, 640.0);
    return AlertDialog(
      title: const Text('Plantillas de interacciones'),
      content: SizedBox(
        width: dlgW,
        height: dlgH,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          itemCount: kInteractionTemplates.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (ctx, idx) {
            final t = kInteractionTemplates[idx];
            final preview = summarizeTemplate(t.build());
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              title: Text(
                t.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (t.category != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6.0),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Chip(label: Text(t.category!, style: const TextStyle(fontSize: 11))),
                        ],
                      ),
                    ),
                  Text(t.description),
                  const SizedBox(height: 6),
                  Text(preview, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ],
              ),
              isThreeLine: true,
              trailing: FittedBox(
                fit: BoxFit.scaleDown,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop<List<Interaction>>(t.build());
                  },
                  child: const Text('Usar'),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
      ],
    );
  }
}
