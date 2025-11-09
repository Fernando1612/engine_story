import 'package:uuid/uuid.dart';

import '../../../models/interaction.dart';

final _uuid = const Uuid();

class InteractionTemplate {
  final String id;
  final String name;
  final String description;
  final List<Interaction> Function() build;
  final String? category; // p.ej. Cinemática, Navegación, Feedback, Audio, Horror

  InteractionTemplate({
    String? id,
    required this.name,
    required this.description,
    required this.build,
    this.category,
  }) : id = id ?? _uuid.v4();
}

List<Interaction> _seq(List<Interaction> items) => List<Interaction>.from(items);

/// Helpers para crear interacciones rápidamente
Interaction _it({
  required String trigger,
  required String action,
  Map<String, dynamic>? params,
}) {
  return Interaction(
    type: action,
    trigger: trigger,
    action: action,
    actionParams: params ?? <String, dynamic>{},
  );
}

String summarizeTemplate(List<Interaction> list) {
  // Ejemplo: on_enter: overlay_tint, media_zoom • on_tap: ui_shake
  final Map<String, List<String>> byTrig = {};
  for (final it in list) {
    final trig = (it.trigger.isNotEmpty ? it.trigger : 'on_enter');
    final act = (it.action.isNotEmpty ? it.action : it.type);
    byTrig.putIfAbsent(trig, () => []).add(act);
  }
  return byTrig.entries
      .map((e) => '${e.key}: ${e.value.join(', ')}')
      .join(' • ');
}

/// Plantillas predefinidas usando acciones soportadas por StoryEngine actual
final List<InteractionTemplate> kInteractionTemplates = [
  InteractionTemplate(
    name: 'Inicio dramático (fundido + vibración + flash)',
    description: 'Bloquea la UI, pantalla negra instantánea, vibración y flash, luego funde a la escena y desbloquea.',
    category: 'Cinemática',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'lock_ui'),
      _it(trigger: 'on_enter', action: 'ui_fade_out', params: {'target': 'overlay', 'duration': 0, 'to': 1.0}),
      _it(trigger: 'on_enter', action: 'vibrate', params: {'duration': 220}),
      _it(trigger: 'on_enter', action: 'flash', params: {'duration': 120}),
      _it(trigger: 'on_enter', action: 'wait', params: {'duration': 150}),
      _it(trigger: 'on_enter', action: 'ui_fade_in', params: {'target': 'overlay', 'duration': 600, 'to': 0.0}),
      _it(trigger: 'on_enter', action: 'unlock_ui'),
    ]),
  ),
  InteractionTemplate(
    name: 'Susto breve (audio + vibración + flash)',
    description: 'Entra a la página y dispara un susto corto. Edita luego el audio para elegir archivo.',
    category: 'Horror',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'play_sound', params: {'path': '', 'volume': 1.0}),
      _it(trigger: 'on_enter', action: 'vibrate', params: {'duration': 300}),
      _it(trigger: 'on_enter', action: 'flash', params: {'duration': 80}),
    ]),
  ),
  InteractionTemplate(
    name: 'Entrada suave (fundido de media)',
    description: 'La media aparece con un fundido suave al entrar a la página.',
    category: 'Cinemática',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'ui_fade_in', params: {'target': 'media', 'duration': 600, 'to': 1.0}),
    ]),
  ),
  InteractionTemplate(
    name: 'Tap con feedback (vibrar + sonido)',
    description: 'Al tocar, vibra y reproduce un sonido (edítalo luego).',
    category: 'Feedback',
    build: () => _seq([
      _it(trigger: 'on_tap', action: 'vibrate', params: {'duration': 150}),
      _it(trigger: 'on_tap', action: 'play_sound', params: {'path': '', 'volume': 0.8}),
    ]),
  ),
  InteractionTemplate(
    name: 'Cortina rápida (oscurecer y volver)',
    description: 'Oscurece el overlay y vuelve a la normalidad, útil como transición.',
    category: 'Cinemática',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'ui_fade_out', params: {'target': 'overlay', 'duration': 200, 'to': 0.7}),
      _it(trigger: 'on_enter', action: 'wait', params: {'duration': 300}),
      _it(trigger: 'on_enter', action: 'ui_fade_in', params: {'target': 'overlay', 'duration': 200, 'to': 0.0}),
    ]),
  ),

  // Nuevas plantillas avanzadas
  InteractionTemplate(
    name: 'Ken Burns (zoom + pan + tinte sutil)',
    description: 'Entrada cinematográfica: leve zoom y pan con un tinte suave.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'media_zoom', params: {'toScale': 1.12, 'duration': 1500}),
      _it(trigger: 'on_enter', action: 'media_pan', params: {'dx': 18, 'dy': -12, 'duration': 1500}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.15, 'duration': 800}),
    ]),
  ),
  InteractionTemplate(
    name: 'Revelado con typing',
    description: 'Muestra el texto como máquina de escribir y suaviza la escena.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'text_typing', params: {'cps': 18, 'startFrom': 0.0}),
      _it(trigger: 'on_enter', action: 'ui_fade_in', params: {'target': 'text', 'duration': 300, 'to': 1.0}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.10, 'duration': 400}),
    ]),
  ),
  InteractionTemplate(
    name: 'Swipe para continuar (con feedback)',
    description: 'Desliza a la izquierda para avanzar; a la derecha hace un pequeño shake.',
    build: () => _seq([
      _it(trigger: 'on_swipe_left', action: 'go_to_page_animated', params: {'mode': 'relative', 'relative': 1, 'duration': 300, 'curve': 'easeOut'}),
      _it(trigger: 'on_swipe_right', action: 'ui_shake', params: {'duration': 300, 'intensity': 0.3}),
    ]),
  ),
  InteractionTemplate(
    name: 'Stinger cinematográfico (duck + sonido + unduck)',
    description: 'Baja el volumen global, reproduce stinger y restáuralo después.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'duck_audio', params: {'duckDb': -12.0, 'duration': 200}),
      _it(trigger: 'on_enter', action: 'play_sound_ext', params: {'path': '', 'volume': 1.0, 'loop': false, 'pitch': 1.0, 'pan': 0.0}),
      _it(trigger: 'on_enter', action: 'wait', params: {'duration': 1200}),
      _it(trigger: 'on_enter', action: 'unduck_audio', params: {'duration': 300}),
    ]),
  ),
  InteractionTemplate(
    name: 'Latido inquietante (vibración + shake + tinte)',
    description: 'Patrón de vibración tipo latido, leve shake y tinte oscuro.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'vibrate_pattern', params: {'pattern': [80,60,80,140,160,120], 'amplitude': 180}),
      _it(trigger: 'on_enter', action: 'ui_shake', params: {'duration': 500, 'intensity': 0.4}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.20, 'duration': 300}),
    ]),
  ),
  InteractionTemplate(
    name: 'Pausa y respirar (fade audio + overlay)',
    description: 'Reduce volumen ambiental, oscurece un poco y vuelve a la normalidad.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'fade_sound', params: {'toVolume': 0.35, 'duration': 600}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.25, 'duration': 500}),
      _it(trigger: 'on_enter', action: 'wait', params: {'duration': 800}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.0, 'duration': 500}),
    ]),
  ),
  InteractionTemplate(
    name: 'Tap para continuar (con cortina rápida)',
    description: 'Al tocar, oscurece brevemente y navega a la siguiente página.',
    build: () => _seq([
      _it(trigger: 'on_tap', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.4, 'duration': 160}),
      _it(trigger: 'on_tap', action: 'wait', params: {'duration': 160}),
      _it(trigger: 'on_tap', action: 'go_to_page_animated', params: {'mode': 'relative', 'relative': 1, 'duration': 220, 'curve': 'easeOut'}),
    ]),
  ),
  InteractionTemplate(
    name: 'Doble tap: flashback (tinte + blur)',
    description: 'Un doble tap aplica un tinte sepia y blur para efecto de flashback.',
    build: () => _seq([
      _it(trigger: 'on_double_tap', action: 'overlay_tint', params: {'color': '#704214', 'to': 0.35, 'duration': 250}),
      _it(trigger: 'on_double_tap', action: 'media_blur', params: {'toSigma': 2.5, 'duration': 300}),
    ]),
  ),
  InteractionTemplate(
    name: 'Long press: zoom de enfoque',
    description: 'Mantener pulsado hace un pequeño zoom y pan para enfatizar.',
    build: () => _seq([
      _it(trigger: 'on_long_press', action: 'media_zoom', params: {'toScale': 1.25, 'duration': 400}),
      _it(trigger: 'on_long_press', action: 'media_pan', params: {'dx': 12, 'dy': -8, 'duration': 400}),
    ]),
  ),
  InteractionTemplate(
    name: 'Ambiente de horror (loop + tinte prolongado)',
    description: 'Reproduce un loop ambiental (edítalo) y aplica tinte progresivo.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'play_sound_ext', params: {'path': '', 'volume': 0.7, 'loop': true, 'pitch': 1.0, 'pan': 0.0}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.30, 'duration': 1500}),
    ]),
  ),

  // Temáticas adicionales
  InteractionTemplate(
    name: 'Modo combate (impacto)',
    description: 'Feedback de impacto: shake + estrobo + vibración y sonido al tocar.',
    build: () => _seq([
      _it(trigger: 'on_tap', action: 'ui_shake', params: {'duration': 350, 'intensity': 0.6}),
      _it(trigger: 'on_tap', action: 'flash_strobe', params: {'times': 5, 'onMs': 35, 'offMs': 55}),
      _it(trigger: 'on_tap', action: 'vibrate_pattern', params: {'pattern': [40,50,40,120], 'amplitude': 200}),
      _it(trigger: 'on_tap', action: 'play_sound_ext', params: {'path': '', 'volume': 1.0, 'loop': false, 'pitch': 1.0, 'pan': 0.0}),
    ]),
  ),
  InteractionTemplate(
    name: 'Entrada de villano (stinger + tinte rojo)',
    description: 'Baja volumen, stinger oscuro, pan lento y tinte rojo; luego restablece.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'duck_audio', params: {'duckDb': -10.0, 'duration': 200}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#8B0000', 'to': 0.25, 'duration': 600}),
      _it(trigger: 'on_enter', action: 'media_pan', params: {'dx': -14, 'dy': 0, 'duration': 1200}),
      _it(trigger: 'on_enter', action: 'play_sound_ext', params: {'path': '', 'volume': 1.0, 'loop': false, 'pitch': 0.95, 'pan': -0.1}),
      _it(trigger: 'on_enter', action: 'ui_shake', params: {'duration': 400, 'intensity': 0.2}),
      _it(trigger: 'on_enter', action: 'wait', params: {'duration': 1000}),
      _it(trigger: 'on_enter', action: 'unduck_audio', params: {'duration': 400}),
    ]),
  ),
  InteractionTemplate(
    name: 'Cliffhanger (oscurecer y saltar)',
    description: 'Reduce audio, oscurece y navega a la siguiente página con tensión.',
    build: () => _seq([
      _it(trigger: 'on_tap', action: 'fade_sound', params: {'toVolume': 0.2, 'duration': 500}),
      _it(trigger: 'on_tap', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.60, 'duration': 400}),
      _it(trigger: 'on_tap', action: 'wait', params: {'duration': 300}),
      _it(trigger: 'on_tap', action: 'go_to_page_animated', params: {'mode': 'relative', 'relative': 1, 'duration': 300, 'curve': 'easeIn'}),
    ]),
  ),
  InteractionTemplate(
    name: 'Narración TTS (español)',
    description: 'Lee el texto en voz alta al entrar a la página (configurable).',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'tts', params: {'text': 'Esta es una narración de ejemplo.', 'language': 'es-ES', 'rate': 0.5, 'pitch': 1.0, 'volume': 1.0}),
    ]),
  ),
  InteractionTemplate(
    name: 'Narración TTS (español, delay 500ms)',
    description: 'Igual que la anterior pero empieza tras 0.5s.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'tts', params: {'text': 'Esta es una narración de ejemplo.', 'language': 'es-ES', 'rate': 0.5, 'pitch': 1.0, 'volume': 1.0, 'delay': 500}),
    ]),
  ),
  InteractionTemplate(
    name: 'Narración + Ken Burns',
    description: 'Narración TTS combinada con suave zoom/pan y tinte sutil.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'tts', params: {'usePageText': true, 'language': 'es-ES', 'rate': 0.5, 'pitch': 1.0, 'volume': 1.0}),
      _it(trigger: 'on_enter', action: 'media_zoom', params: {'toScale': 1.1, 'duration': 1600}),
      _it(trigger: 'on_enter', action: 'media_pan', params: {'dx': 12, 'dy': -8, 'duration': 1600}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.12, 'duration': 700}),
    ]),
  ),
  InteractionTemplate(
    name: 'Narración + Ken Burns (delay 300ms)',
    description: 'Comienza con un pequeño retardo para sincronizar con fade o entradas previas.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'tts', params: {'usePageText': true, 'language': 'es-ES', 'rate': 0.5, 'pitch': 1.0, 'volume': 1.0, 'delay': 300}),
      _it(trigger: 'on_enter', action: 'media_zoom', params: {'toScale': 1.1, 'duration': 1600}),
      _it(trigger: 'on_enter', action: 'media_pan', params: {'dx': 12, 'dy': -8, 'duration': 1600}),
      _it(trigger: 'on_enter', action: 'overlay_tint', params: {'color': '#000000', 'to': 0.12, 'duration': 700}),
    ]),
  ),
  InteractionTemplate(
    name: 'Narración TTS (usar texto de la página)',
    description: 'TTS automático del contenido de la página, sin pegar manualmente.',
    build: () => _seq([
      _it(trigger: 'on_enter', action: 'tts', params: {'usePageText': true, 'language': 'es-ES', 'rate': 0.5, 'pitch': 1.0, 'volume': 1.0}),
    ]),
  ),
];
