import 'package:flutter/material.dart';

import '../../../models/interaction.dart';
import '../../../models/page_model.dart';
import '../../../services/audio_service.dart';
import '../../../services/story_engine.dart';
import '../../../services/tts_service.dart';
import 'action_params_editors.dart';

/// Muestra un editor para una sola interacción, devolviendo la interacción creada/actualizada
/// o null si se cancela.
Future<Interaction?> showInteractionEditor(BuildContext context, {Interaction? existing}) async {
  final res = await showModalBottomSheet<Interaction>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _InteractionEditor(existing: existing),
    ),
  );
  return res;
}

class _InteractionEditor extends StatefulWidget {
  final Interaction? existing;
  const _InteractionEditor({Key? key, this.existing}) : super(key: key);

  @override
  State<_InteractionEditor> createState() => _InteractionEditorState();
}

class _InteractionEditorState extends State<_InteractionEditor> {
  late String trigger;
  late String action;
  late Map<String, dynamic> actionParams;
  String? condition;

  @override
  void initState() {
    super.initState();
    trigger = widget.existing?.trigger ?? 'on_enter';
    action = widget.existing?.action ?? widget.existing?.type ?? 'play_sound';
    actionParams = Map<String, dynamic>.from(widget.existing?.actionParams.isNotEmpty == true ? widget.existing!.actionParams : (widget.existing?.params ?? {}));
    condition = widget.existing?.condition;
  }

  @override
  Widget build(BuildContext context) {
    final triggers = const [
      DropdownMenuItem(value: 'on_enter', child: Text('on_enter')),
      DropdownMenuItem(value: 'on_tap', child: Text('on_tap')),
      DropdownMenuItem(value: 'on_double_tap', child: Text('on_double_tap')),
      DropdownMenuItem(value: 'on_long_press', child: Text('on_long_press')),
      DropdownMenuItem(value: 'on_swipe_left', child: Text('on_swipe_left')),
      DropdownMenuItem(value: 'on_swipe_right', child: Text('on_swipe_right')),
      DropdownMenuItem(value: 'on_swipe_up', child: Text('on_swipe_up')),
      DropdownMenuItem(value: 'on_swipe_down', child: Text('on_swipe_down')),
      DropdownMenuItem(value: 'on_timer', child: Text('on_timer')),
      DropdownMenuItem(value: 'on_qr', child: Text('on_qr')),
    ];

    // Lista canónica de acciones soportadas por el editor y el motor
    const actionKeys = <String>[
      'play_sound',
      'play_sound_ext',
      'fade_sound',
      'duck_audio',
      'unduck_audio',
      'setVariable',
      'goToPage',
      'go_to_page_animated',
      'vibrate',
      'vibrate_pattern',
      'flash',
      'flash_strobe',
      'flash_sos',
      'showText',
      'qr_payload',
      'wait',
      'ui_fade_in',
      'ui_fade_out',
      'ui_shake',
      'text_typing',
      'media_zoom',
      'media_pan',
      'media_blur',
      'overlay_tint',
      'lock_ui',
      'unlock_ui',
      'tts',
      'tts_pause',
      'tts_config',
      'tts_stop',
      'custom',
    ];
    final actions = actionKeys.map((k) => DropdownMenuItem<String>(value: k, child: Text(k))).toList(growable: false);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: FractionallySizedBox(
          widthFactor: 1.0,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.existing == null ? 'Nueva interacción' : 'Editar interacción', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Column(children: [
              SizedBox(
                width: double.infinity,
                child: DropdownButtonFormField<String>(
                  initialValue: trigger,
                  items: triggers,
                  onChanged: (v) => setState(() => trigger = v ?? 'on_enter'),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Trigger'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: DropdownButtonFormField<String>(
                  initialValue: action,
                  items: actions,
                  onChanged: (v) => setState(() => action = v ?? 'play_sound'),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Action'),
                ),
              ),
            ]),

            const SizedBox(height: 12),
            StatefulBuilder(builder: (ctx, setSt) {
              return ActionParamsEditorsRegistry.build(ctx, action, actionParams, setSt);
            }),

            const SizedBox(height: 12),
            TextFormField(
              initialValue: condition ?? '',
              decoration: const InputDecoration(labelText: 'Condición (opcional, ej. last_qr == "PROMO" )'),
              onChanged: (v) => setState(() => condition = v),
            ),

            const SizedBox(height: 12),
            Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
              TextButton(onPressed: () => Navigator.of(context).pop<Interaction>(), child: const Text('Cancelar')),
              TextButton(
                onPressed: () async {
                  // Probar interacción
                  final tempIt = Interaction(type: action, trigger: trigger, action: action, actionParams: Map<String, dynamic>.from(actionParams), condition: condition);
                  final engine = StoryEngine(audio: AudioService(), tts: TtsService(), goToPage: (idx) {}, vibrateCallback: (d) async {}, flashCallback: (d) async {});
                  final tempPage = PageModel(mediaPath: null, mediaType: null, text: '', interactions: [tempIt]);
                  try {
                    await engine.handleTrigger(trigger: trigger, page: tempPage);
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Interacción probada')));
                  } catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al probar: $e')));
                  }
                },
                child: const Text('Probar'),
              ),
              ElevatedButton(
                onPressed: () {
                  final newIt = Interaction(
                    type: action,
                    trigger: trigger,
                    action: action,
                    actionParams: Map<String, dynamic>.from(actionParams),
                    condition: condition,
                  );
                  Navigator.of(context).pop<Interaction>(newIt);
                },
                child: const Text('Guardar'),
              ),
            ])
          ]),
        ),
      ),
    );
  }
}
