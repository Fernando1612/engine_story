import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../services/tts_service.dart';

// Tipo de builder para renderizar el editor de params
typedef ActionParamsEditorBuilder = Widget Function(BuildContext context, String action, Map<String, dynamic> actionParams, void Function(void Function()) setSt);

class ActionParamsEditorsRegistry {
  static final Map<String, ActionParamsEditorBuilder> _map = {
    'play_sound': _buildPlaySound,
    'playSound': _buildPlaySound,
    'audio': _buildPlaySound,
    'play_sound_ext': _buildPlaySoundExt,
    'fade_sound': _buildFadeSound,
    'duck_audio': _buildDuckAudio,
    'unduck_audio': _buildNoParams,
    'setVariable': _buildSetVariable,
    'goToPage': _buildGoToPage,
    'goto': _buildGoToPage,
    'go_to_page_animated': _buildGoToPageAnimated,
    'vibrate': _buildDuration,
    'vibration': _buildDuration,
    'vibrate_pattern': _buildVibratePattern,
    'flash': _buildDuration,
    'flash_strobe': _buildFlashStrobe,
    'flash_sos': _buildNoParams,
    'showText': _buildShowText,
    'qr_payload': _buildQrPayload,
    'wait': _buildWait,
    'delay': _buildWait,
    'ui_fade_in': _buildUiFade,
    'ui_fade_out': _buildUiFade,
    'ui_shake': _buildUiShake,
    'text_typing': _buildTextTyping,
    'media_zoom': _buildMediaZoom,
    'media_pan': _buildMediaPan,
    'media_blur': _buildMediaBlur,
    'overlay_tint': _buildOverlayTint,
    // Nuevas acciones de bloqueo/desbloqueo (sin parámetros)
    'lock': _buildNoParams,
    'lock_ui': _buildNoParams,
    'unlock': _buildNoParams,
    'unlock_ui': _buildNoParams,
    'tts': _buildTts,
    'text_to_speech': _buildTts,
    'tts_stop': _buildNoParams,
    'tts_pause': _buildNoParams,
    'tts_resume': _buildNoParams,
    'tts_config': _buildTtsConfig,
  };

  static Widget build(BuildContext context, String action, Map<String, dynamic> actionParams, void Function(void Function()) setSt) {
    final b = _map[action];
    if (b != null) return b(context, action, actionParams, setSt);
    return _buildGeneric(context, action, actionParams, setSt);
  }

  // --- Helpers ---
  static double _getDouble(Map<String, dynamic> params, String key, double def) {
    final v = params[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? def;
    return def;
  }

  static int _getInt(Map<String, dynamic> params, String key, int def) {
    final v = params[key];
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? def;
    return def;
  }

  // --- Implementaciones ---

  static Widget _buildPlaySound(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final path = params['path'] as String? ?? '';
    final volume = (params['volume'] is num)
        ? (params['volume'] as num).toDouble()
        : (params['volume'] is String ? double.tryParse(params['volume']?.toString() ?? '') ?? 1.0 : 1.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Archivo de audio', style: TextStyle(fontWeight: FontWeight.w600)),
      Row(children: [
        Expanded(child: Text(path.isEmpty ? 'Sin archivo seleccionado' : path, overflow: TextOverflow.ellipsis)),
        TextButton(
          onPressed: () async {
            final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['mp3','wav','m4a','ogg']);
            if (res != null && res.files.isNotEmpty && res.files.single.path != null) {
              setSt(() => params['path'] = res.files.single.path);
            }
          },
          child: const Text('Seleccionar'),
        ),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        const Text('Volumen'),
        const SizedBox(width: 12),
        Expanded(
          child: Slider(min: 0.0, max: 1.0, value: volume, onChanged: (v) => setSt(() => params['volume'] = v)),
        ),
      ])
    ]);
  }

  static Widget _buildPlaySoundExt(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final path = params['path'] as String? ?? '';
    final volume = _getDouble(params, 'volume', 1.0).clamp(0.0, 1.0);
    final loop = params['loop'] == true;
    final pitch = _getDouble(params, 'pitch', 1.0).clamp(0.5, 2.0);
    final pan = _getDouble(params, 'pan', 0.0).clamp(-1.0, 1.0);
    final startMs = _getInt(params, 'startMs', 0);
    final endMs = _getInt(params, 'endMs', 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Audio avanzado', style: TextStyle(fontWeight: FontWeight.w600)),
      Row(children: [
        Expanded(child: Text(path.isEmpty ? 'Sin archivo seleccionado' : path, overflow: TextOverflow.ellipsis)),
        TextButton(
          onPressed: () async {
            final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['mp3','wav','m4a','ogg']);
            if (res != null && res.files.isNotEmpty && res.files.single.path != null) {
              setSt(() => params['path'] = res.files.single.path);
            }
          },
          child: const Text('Seleccionar'),
        ),
      ]),
      const SizedBox(height: 8),
      Row(children: [const Text('Volumen'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: volume, onChanged: (v) => setSt(() => params['volume'] = v)))]),
      Row(children: [const Text('Loop'), const SizedBox(width: 12), Switch(value: loop, onChanged: (v) => setSt(() => params['loop'] = v))]),
      Row(children: [const Text('Pitch'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.5, max: 2.0, value: pitch, onChanged: (v) => setSt(() => params['pitch'] = double.parse(v.toStringAsFixed(2)))))]),
      Row(children: [const Text('Pan'), const SizedBox(width: 12), Expanded(child: Slider(min: -1.0, max: 1.0, value: pan, onChanged: (v) => setSt(() => params['pan'] = double.parse(v.toStringAsFixed(2)))))]),
      Row(children: [
        Expanded(child: TextFormField(initialValue: startMs.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Inicio (ms)'), onChanged: (v) => setSt(() => params['startMs'] = int.tryParse(v) ?? 0))),
        const SizedBox(width: 8),
        Expanded(child: TextFormField(initialValue: endMs.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Fin (ms, 0=no)'), onChanged: (v) => setSt(() => params['endMs'] = int.tryParse(v) ?? 0))),
      ])
    ]);
  }

  static Widget _buildFadeSound(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final toVol = _getDouble(params, 'toVolume', 0.5).clamp(0.0, 1.0);
    final duration = _getInt(params, 'duration', 500);
    return Column(children: [
      Row(children: [const Text('Volumen objetivo'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: toVol, onChanged: (v) => setSt(() => params['toVolume'] = v)))]),
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 500)),
    ]);
  }

  static Widget _buildDuckAudio(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final duckDb = _getDouble(params, 'duckDb', -12.0);
    final duration = _getInt(params, 'duration', 300);
    return Column(children: [
      TextFormField(initialValue: duckDb.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duck (dB, negativo)'), onChanged: (v) => setSt(() => params['duckDb'] = double.tryParse(v) ?? -12.0)),
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 300)),
    ]);
  }

  static Widget _buildSetVariable(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    return Column(children: [
      TextFormField(
        initialValue: params['key'] as String? ?? '',
        decoration: const InputDecoration(labelText: 'Clave (ej. coins)'),
        onChanged: (v) => setSt(() => params['key'] = v),
      ),
      DropdownButtonFormField<String>(
        initialValue: params['op'] as String? ?? 'set',
        items: const [DropdownMenuItem(value: 'set', child: Text('set')), DropdownMenuItem(value: 'add', child: Text('add'))],
        onChanged: (v) => setSt(() => params['op'] = v),
        decoration: const InputDecoration(labelText: 'Operación'),
      ),
      TextFormField(
        initialValue: (params['value'] ?? '').toString(),
        decoration: const InputDecoration(labelText: 'Valor'),
        onChanged: (v) {
          final n = num.tryParse(v);
          setSt(() => params['value'] = n ?? v);
        },
      ),
    ]);
  }

  static Widget _buildGoToPage(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    return TextFormField(
      initialValue: (params['pageIndex'] ?? params['index'] ?? '').toString(),
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'Índice de página (0-based)'),
      onChanged: (v) => setSt(() => params['pageIndex'] = int.tryParse(v)),
    );
  }

  static Widget _buildGoToPageAnimated(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final modes = const ['absolute','relative'];
    final mode = (params['mode'] as String?) ?? (params.containsKey('relative') ? 'relative' : 'absolute');
    final duration = _getInt(params, 'duration', 300);
    final curves = const ['linear','ease','easeIn','easeOut','easeInOut'];
    final curve = (params['curve'] as String?) ?? 'easeOut';
    return Column(children: [
      DropdownButtonFormField<String>(initialValue: mode, items: modes.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(), onChanged: (v) => setSt(() => params['mode'] = v), decoration: const InputDecoration(labelText: 'Modo')),
      if ((params['mode'] ?? mode) == 'absolute')
        TextFormField(initialValue: (params['index'] ?? '').toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Índice destino'), onChanged: (v) => setSt(() => params['index'] = int.tryParse(v) ?? 0))
      else
        TextFormField(initialValue: (params['relative'] ?? 1).toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Desplazamiento relativo (+/-)'), onChanged: (v) => setSt(() => params['relative'] = int.tryParse(v) ?? 1)),
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 300)),
      DropdownButtonFormField<String>(initialValue: curve, items: curves.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(), onChanged: (v) => setSt(() => params['curve'] = v), decoration: const InputDecoration(labelText: 'Curva')),
    ]);
  }

  static Widget _buildDuration(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    return TextFormField(
      initialValue: (params['duration'] ?? 200).toString(),
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'Duración (ms)'),
      onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 200),
    );
  }

  static Widget _buildVibratePattern(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final pattern = (params['pattern'] is List)
        ? List<int>.from((params['pattern'] as List).map((e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0))
        : <int>[];
    final amplitude = _getInt(params, 'amplitude', 128).clamp(0, 255);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Patrón (ms)', style: TextStyle(fontWeight: FontWeight.w600)),
      Wrap(spacing: 6, runSpacing: 6, children: [
        ...pattern.asMap().entries.map((e) => Chip(label: Text(e.value.toString()), onDeleted: () {
              setSt(() {
                final p = List<int>.from(pattern);
                p.removeAt(e.key);
                params['pattern'] = p;
              });
            })),
        ActionChip(
          avatar: const Icon(Icons.add, size: 18),
          label: const Text('Agregar valor'),
          onPressed: () async {
            final v = await showDialog<int>(
              context: context,
              builder: (ctx) {
                final ctrl = TextEditingController();
                return AlertDialog(
                  title: const Text('Valor en ms'),
                  content: TextField(controller: ctrl, autofocus: true, keyboardType: TextInputType.number),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
                    ElevatedButton(onPressed: () => Navigator.of(ctx).pop(int.tryParse(ctrl.text.trim()) ?? 0), child: const Text('Agregar')),
                  ],
                );
              },
            );
            if (v != null) {
              setSt(() {
                final p = List<int>.from(pattern)..add(v);
                params['pattern'] = p;
              });
            }
          },
        ),
      ]),
      const SizedBox(height: 8),
      TextFormField(initialValue: amplitude.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amplitud (0-255)'), onChanged: (v) => setSt(() => params['amplitude'] = int.tryParse(v) ?? 128)),
    ]);
  }

  static Widget _buildFlashStrobe(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final times = _getInt(params, 'times', 6);
    final onMs = _getInt(params, 'onMs', 40);
    final offMs = _getInt(params, 'offMs', 60);
    return Column(children: [
      TextFormField(initialValue: times.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Repeticiones'), onChanged: (v) => setSt(() => params['times'] = int.tryParse(v) ?? 6)),
      TextFormField(initialValue: onMs.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Encendido (ms)'), onChanged: (v) => setSt(() => params['onMs'] = int.tryParse(v) ?? 40)),
      TextFormField(initialValue: offMs.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Apagado (ms)'), onChanged: (v) => setSt(() => params['offMs'] = int.tryParse(v) ?? 60)),
    ]);
  }

  static Widget _buildShowText(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    return TextFormField(
      initialValue: params['text'] as String? ?? '',
      decoration: const InputDecoration(labelText: 'Texto a mostrar'),
      onChanged: (v) => setSt(() => params['text'] = v),
    );
  }

  static Widget _buildQrPayload(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final parse = (params['parseJson'] == true) || (params['parse'] == true);
    return SwitchListTile(
      title: const Text('Parsear JSON del QR (qr_payload)'),
      value: parse,
      onChanged: (v) => setSt(() => params['parseJson'] = v),
    );
  }

  static Widget _buildWait(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    return TextFormField(
      initialValue: (params['duration'] ?? 200).toString(),
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'Esperar (ms)'),
      onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 0),
    );
  }

  static Widget _buildUiFade(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    const targets = ['media','text','overlay'];
    final initialTarget = (params['target'] as String?)?.toLowerCase();
    final targetVal = targets.contains(initialTarget) ? initialTarget! : 'media';
    final durationVal = params['duration'] is int
        ? params['duration'] as int
        : (params['duration'] is String ? int.tryParse(params['duration']) ?? 300 : 300);
    double toVal;
    final rawTo = params['to'];
    if (rawTo is num) {
      toVal = rawTo.toDouble().clamp(0.0, 1.0);
    } else if (rawTo is String) {
      toVal = (double.tryParse(rawTo) ?? (action == 'ui_fade_in' ? 1.0 : 0.0)).clamp(0.0, 1.0);
    } else {
      toVal = action == 'ui_fade_in' ? 1.0 : 0.0;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<String>(
        initialValue: targetVal,
        items: targets.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
        onChanged: (v) => setSt(() => params['target'] = v),
        decoration: const InputDecoration(labelText: 'Target'),
      ),
      TextFormField(
        initialValue: durationVal.toString(),
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Duración (ms)'),
        onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 300),
      ),
      const SizedBox(height: 8),
      Row(children: [
        const Text('Opacidad (to)'),
        const SizedBox(width: 12),
        Expanded(
          child: Slider(
            min: 0.0,
            max: 1.0,
            divisions: 20,
            value: toVal,
            onChanged: (v) => setSt(() => params['to'] = double.parse(v.toStringAsFixed(2))),
          ),
        ),
        Text(toVal.toStringAsFixed(2)),
      ])
    ]);
  }

  static Widget _buildUiShake(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final duration = _getInt(params, 'duration', 300);
    final intensity = _getDouble(params, 'intensity', 0.5).clamp(0.0, 1.0);
    return Column(children: [
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 300)),
      Row(children: [const Text('Intensidad'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: intensity, onChanged: (v) => setSt(() => params['intensity'] = double.parse(v.toStringAsFixed(2)))))]),
    ]);
  }

  static Widget _buildTextTyping(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final cps = _getDouble(params, 'cps', 18.0).clamp(1.0, 60.0);
    final startFrom = _getDouble(params, 'startFrom', 0.0).clamp(0.0, 1.0);
    return Column(children: [
      Row(children: [const Text('Chars/seg'), const SizedBox(width: 12), Expanded(child: Slider(min: 1.0, max: 60.0, divisions: 59, value: cps, onChanged: (v) => setSt(() => params['cps'] = double.parse(v.toStringAsFixed(0)))))]),
      Row(children: [const Text('Comenzar desde'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, divisions: 20, value: startFrom, onChanged: (v) => setSt(() => params['startFrom'] = double.parse(v.toStringAsFixed(2))))), Text(startFrom.toStringAsFixed(2))]),
    ]);
  }

  static Widget _buildMediaZoom(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final toScale = _getDouble(params, 'toScale', 1.5);
    final duration = _getInt(params, 'duration', 800);
    final curves = const ['linear','ease','easeIn','easeOut','easeInOut'];
    final curve = (params['curve'] as String?) ?? 'easeInOut';
    return Column(children: [
      TextFormField(initialValue: toScale.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Escala destino'), onChanged: (v) => setSt(() => params['toScale'] = double.tryParse(v) ?? 1.5)),
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 800)),
      DropdownButtonFormField<String>(initialValue: curve, items: curves.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(), onChanged: (v) => setSt(() => params['curve'] = v), decoration: const InputDecoration(labelText: 'Curva')),
    ]);
  }

  static Widget _buildMediaPan(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final dx = _getDouble(params, 'dx', 0.0);
    final dy = _getDouble(params, 'dy', 0.0);
    final duration = _getInt(params, 'duration', 800);
    final curves = const ['linear','ease','easeIn','easeOut','easeInOut'];
    final curve = (params['curve'] as String?) ?? 'easeInOut';
    return Column(children: [
      TextFormField(initialValue: dx.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Desplazamiento X (px o 0-1)'), onChanged: (v) => setSt(() => params['dx'] = double.tryParse(v) ?? 0.0)),
      TextFormField(initialValue: dy.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Desplazamiento Y (px o 0-1)'), onChanged: (v) => setSt(() => params['dy'] = double.tryParse(v) ?? 0.0)),
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 800)),
      DropdownButtonFormField<String>(initialValue: curve, items: curves.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(), onChanged: (v) => setSt(() => params['curve'] = v), decoration: const InputDecoration(labelText: 'Curva')),
    ]);
  }

  static Widget _buildMediaBlur(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final toSigma = _getDouble(params, 'toSigma', 2.0);
    final duration = _getInt(params, 'duration', 500);
    return Column(children: [
      TextFormField(initialValue: toSigma.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Sigma destino'), onChanged: (v) => setSt(() => params['toSigma'] = double.tryParse(v) ?? 2.0)),
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 500)),
    ]);
  }

  static Widget _buildOverlayTint(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final color = (params['color'] as String?) ?? '#000000';
    final to = _getDouble(params, 'to', 0.5).clamp(0.0, 1.0);
    final duration = _getInt(params, 'duration', 300);
    return Column(children: [
      TextFormField(initialValue: color, decoration: const InputDecoration(labelText: 'Color (#RRGGBB o #AARRGGBB)'), onChanged: (v) => setSt(() => params['color'] = v.trim())),
      Row(children: [const Text('Opacidad'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: to, onChanged: (v) => setSt(() => params['to'] = double.parse(v.toStringAsFixed(2))))), Text(to.toStringAsFixed(2))]),
      TextFormField(initialValue: duration.toString(), keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duración (ms)'), onChanged: (v) => setSt(() => params['duration'] = int.tryParse(v) ?? 300)),
    ]);
  }

  static Widget _buildNoParams(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8.0),
      child: Text('Esta acción no requiere parámetros.'),
    );
  }

  static Widget _buildGeneric(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    return TextFormField(
      initialValue: params.isNotEmpty ? jsonEncode(params) : '{}',
      decoration: const InputDecoration(labelText: 'actionParams (JSON)'),
      maxLines: 3,
      onChanged: (v) {
        try {
          final m = jsonDecode(v) as Map<String,dynamic>;
          setSt(() => params
            ..clear()
            ..addAll(m));
        } catch (_) {}
      },
    );
  }

  static Widget _buildTts(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final text = (params['text'] as String?) ?? '';
    final language = (params['language'] as String?) ?? (params['lang'] as String?) ?? '';
    final rate = _getDouble(params, 'rate', 0.5).clamp(0.0, 1.0);
    final pitch = _getDouble(params, 'pitch', 1.0).clamp(0.5, 2.0);
    final volume = _getDouble(params, 'volume', 1.0).clamp(0.0, 1.0);
    final usePageText = params['usePageText'] == true;
    final delay = _getInt(params, 'delay', _getInt(params, 'delayMs', 0)).clamp(0, 120000);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SwitchListTile(
        title: const Text('Usar texto de la página'),
        value: usePageText,
        onChanged: (v) => setSt(() => params['usePageText'] = v),
        subtitle: const Text('Si está activo, ignorará el campo de texto y narrará el contenido de la página.'),
      ),
      TextFormField(
        initialValue: text,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'Texto a narrar'),
        onChanged: (v) => setSt(() => params['text'] = v),
      ),
      TextFormField(
        initialValue: language,
        decoration: const InputDecoration(labelText: 'Idioma (ej: es-ES, en-US)'),
        onChanged: (v) => setSt(() {
          params['language'] = v.trim();
        }),
      ),
      TextFormField(
        initialValue: delay.toString(),
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Delay inicio (ms)'),
        onChanged: (v) => setSt(() {
          final n = int.tryParse(v) ?? 0;
          params['delay'] = n;
        }),
      ),
      const SizedBox(height: 8),
      Row(children: [const Text('Velocidad'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: rate, onChanged: (v) => setSt(() => params['rate'] = double.parse(v.toStringAsFixed(2)))))]),
      Row(children: [const Text('Pitch'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.5, max: 2.0, value: pitch, onChanged: (v) => setSt(() => params['pitch'] = double.parse(v.toStringAsFixed(2)))))]),
      Row(children: [const Text('Volumen'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: volume, onChanged: (v) => setSt(() => params['volume'] = double.parse(v.toStringAsFixed(2)))))]),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.volume_up),
          label: const Text('Probar TTS'),
          onPressed: () async {
            final tts = TtsService();
            try {
              if (delay > 0) await Future.delayed(Duration(milliseconds: delay));
              String speakText = text;
              if (usePageText && speakText.trim().isEmpty) {
                speakText = 'Texto de ejemplo para TTS';
              }
              if (speakText.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No hay texto para narrar')));
                return;
              }
              await tts.speak(speakText, language: (language.isNotEmpty ? language : null), rate: rate, pitch: pitch, volume: volume);
            } catch (e) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error TTS: $e')));
            }
          },
        ),
      )
    ]);
  }

  static Widget _buildTtsConfig(BuildContext context, String action, Map<String, dynamic> params, void Function(void Function()) setSt) {
    final language = (params['language'] as String?) ?? (params['lang'] as String?) ?? '';
    final rate = _getDouble(params, 'rate', 0.5).clamp(0.0, 1.0);
    final pitch = _getDouble(params, 'pitch', 1.0).clamp(0.5, 2.0);
    final volume = _getDouble(params, 'volume', 1.0).clamp(0.0, 1.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(
        initialValue: language,
        decoration: const InputDecoration(labelText: 'Idioma (ej: es-ES, en-US)'),
        onChanged: (v) => setSt(() => params['language'] = v.trim()),
      ),
      const SizedBox(height: 8),
      Row(children: [const Text('Velocidad'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: rate, onChanged: (v) => setSt(() => params['rate'] = double.parse(v.toStringAsFixed(2)))))]),
      Row(children: [const Text('Pitch'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.5, max: 2.0, value: pitch, onChanged: (v) => setSt(() => params['pitch'] = double.parse(v.toStringAsFixed(2)))))]),
      Row(children: [const Text('Volumen'), const SizedBox(width: 12), Expanded(child: Slider(min: 0.0, max: 1.0, value: volume, onChanged: (v) => setSt(() => params['volume'] = double.parse(v.toStringAsFixed(2)))))]),
    ]);
  }
}
