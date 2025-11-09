import 'dart:async';
import 'dart:convert';

import '../models/page_model.dart';
import '../models/interaction.dart';
import 'audio_service.dart';
import 'tts_service.dart';

class StoryEngine {
  final AudioService audio;
  final TtsService? tts;
  final void Function(int index)? goToPage;
  final Future<void> Function(int duration)? vibrateCallback;
  final Future<void> Function(int duration)? flashCallback;
  final Future<void> Function(String action, Map<String, dynamic> params)? uiEffectCallback;

  // Variables del motor que pueden usarse en condiciones
  final Map<String, dynamic> vars = {};

  // Estado de bloqueo por página: si está true, se ignoran triggers de usuario (tap/long/swipe)
  bool isLocked = false;

  StoryEngine({required this.audio, this.tts, this.goToPage, this.vibrateCallback, this.flashCallback, this.uiEffectCallback});

  Future<void> handleTrigger({required String trigger, required PageModel page}) async {
    // Si está bloqueado, ignoramos triggers de interacción de usuario para esta página.
    const blockedWhenLocked = {'on_tap', 'on_long_press', 'on_swipe_left', 'on_swipe_right'};
    if (isLocked && blockedWhenLocked.contains(trigger)) return;

    // Exponer texto actual de la página para acciones que lo necesiten (p.ej. TTS auto)
    try {
      vars['page_text'] = page.text;
    } catch (_) {
      vars['page_text'] = '';
    }

    for (final it in page.interactions) {
      final interactionTrigger = (it.trigger.isNotEmpty && it.trigger != 'none') ? it.trigger : 'on_enter';
      if (interactionTrigger != trigger) continue;

      if (!_evalCondition(it.condition)) continue;

      await _executeInteraction(it);
    }
  }

  bool _evalCondition(String? cond) {
    if (cond == null) return true;
    final s = cond.trim();
    if (s.isEmpty) return true;

    // Simple parser without regex: supports "key OP value" where OP is ==, !=, >=, <=, >, <
    String? key;
    String? op;
    String? raw;
    final ops = ['==', '!=', '>=', '<=', '>', '<'];
    for (final o in ops) {
      final idx = s.indexOf(o);
      if (idx >= 0) {
        key = s.substring(0, idx).trim();
        op = o;
        raw = s.substring(idx + o.length).trim();
        break;
      }
    }

    if (key != null && op != null && raw != null) {
      final left = vars[key];
      dynamic right;
      if (raw == 'true' || raw == 'false') {
        right = raw == 'true';
      } else if (num.tryParse(raw) != null) {
        right = num.parse(raw);
      } else {
        // quitar comillas
        if (raw.length >= 2) {
          final firstCode = raw.codeUnitAt(0);
          final lastCode = raw.codeUnitAt(raw.length - 1);
          const int dq = 34; // '"'
          const int sq = 39; // '\''
          if ((firstCode == dq && lastCode == dq) || (firstCode == sq && lastCode == sq)) {
            right = raw.substring(1, raw.length - 1);
          } else if (firstCode == dq || firstCode == sq) {
            right = raw.substring(1);
          } else if (lastCode == dq || lastCode == sq) {
            right = raw.substring(0, raw.length - 1);
          } else {
            right = raw;
          }
        } else if (raw.length == 1) {
          final code = raw.codeUnitAt(0);
          if (code == 34 || code == 39) right = '';
          else right = raw;
        } else {
          right = raw;
        }
      }

      try {
        switch (op) {
          case '==':
            return left == right;
          case '!=':
            return left != right;
          case '>=':
            if (left is num && right is num) return left >= right;
            return false;
          case '<=':
            if (left is num && right is num) return left <= right;
            return false;
          case '>':
            if (left is num && right is num) return left > right;
            return false;
          case '<':
            if (left is num && right is num) return left < right;
            return false;
        }
      } catch (_) {
        return false;
      }
    }
    // end parsing

    // Fallback: check truthiness of a single variable name
    final v = vars[s];
    if (v == null) return false;
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v.isNotEmpty;
    return true;
  }

  Future<void> _executeInteraction(Interaction it) async {
    final action = (it.action.isNotEmpty && it.action != 'none') ? it.action : it.type;
    final params = it.actionParams.isNotEmpty ? it.actionParams : it.params;

    switch (action) {
      case 'tts':
        String text = (params['text'] as String?) ?? '';
        final lang = (params['language'] as String?) ?? (params['lang'] as String?) ?? '';
        final double? rate = _parseDoubleOpt(params['rate']);
        final double? pitch = _parseDoubleOpt(params['pitch']);
        final double? volume = _parseDoubleOpt(params['volume']);
        final usePageText = params['usePageText'] == true;
        final dly = _parseInt(params['delay'] ?? params['delayMs'], 0);
        final lockDuringTts = params.containsKey('lockDuringTts') ? params['lockDuringTts'] == true : true;
        if ((usePageText || text.trim().isEmpty)) {
          final pt = vars['page_text'];
          if (pt is String && pt.trim().isNotEmpty) {
            text = pt;
          }
        }
        if (tts != null && text.trim().isNotEmpty) {
          if (dly > 0) {
            await Future.delayed(Duration(milliseconds: dly));
          }
          bool lockedHere = false;
          if (lockDuringTts) {
            // incrementar contador de bloqueos por TTS
            final current = (vars['_lock_tts_count'] is int) ? (vars['_lock_tts_count'] as int) : 0;
            vars['_lock_tts_count'] = current + 1;
            // activar lock en UI si no estaba
            if (!isLocked) {
              isLocked = true;
              if (uiEffectCallback != null) {
                await uiEffectCallback!('lock_ui', {});
              }
            }
            lockedHere = true;
          }
          try {
            await tts!.enableBackgroundMixing();
          } catch (_) {}
          try {
            await tts!.speak(text, language: lang.isNotEmpty ? lang : null, rate: rate, pitch: pitch, volume: volume);
          } finally {
            if (lockedHere) {
              // decrementar y desbloquear si corresponde
              final current = (vars['_lock_tts_count'] is int) ? (vars['_lock_tts_count'] as int) : 1;
              final next = (current - 1).clamp(0, 1 << 20);
              vars['_lock_tts_count'] = next;
              if (next == 0) {
                isLocked = false;
                if (uiEffectCallback != null) {
                  await uiEffectCallback!('unlock_ui', {});
                }
              }
            }
          }
        }
        break;
      case 'text_to_speech':
        String text = (params['text'] as String?) ?? '';
        final lang = (params['language'] as String?) ?? (params['lang'] as String?) ?? '';
        final double? rate = _parseDoubleOpt(params['rate']);
        final double? pitch = _parseDoubleOpt(params['pitch']);
        final double? volume = _parseDoubleOpt(params['volume']);
        final usePageText = params['usePageText'] == true;
        final dly = _parseInt(params['delay'] ?? params['delayMs'], 0);
        final lockDuringTts = params.containsKey('lockDuringTts') ? params['lockDuringTts'] == true : true;
        if ((usePageText || text.trim().isEmpty)) {
          final pt = vars['page_text'];
          if (pt is String && pt.trim().isNotEmpty) {
            text = pt;
          }
        }
        if (tts != null && text.trim().isNotEmpty) {
          if (dly > 0) {
            await Future.delayed(Duration(milliseconds: dly));
          }
          bool lockedHere = false;
          if (lockDuringTts) {
            final current = (vars['_lock_tts_count'] is int) ? (vars['_lock_tts_count'] as int) : 0;
            vars['_lock_tts_count'] = current + 1;
            if (!isLocked) {
              isLocked = true;
              if (uiEffectCallback != null) {
                await uiEffectCallback!('lock_ui', {});
              }
            }
            lockedHere = true;
          }
          try {
            await tts!.enableBackgroundMixing();
          } catch (_) {}
          try {
            await tts!.speak(text, language: lang.isNotEmpty ? lang : null, rate: rate, pitch: pitch, volume: volume);
          } finally {
            if (lockedHere) {
              final current = (vars['_lock_tts_count'] is int) ? (vars['_lock_tts_count'] as int) : 1;
              final next = (current - 1).clamp(0, 1 << 20);
              vars['_lock_tts_count'] = next;
              if (next == 0) {
                isLocked = false;
                if (uiEffectCallback != null) {
                  await uiEffectCallback!('unlock_ui', {});
                }
              }
            }
          }
        }
        break;
      case 'tts_stop':
        if (tts != null) await tts!.stop();
        // Si el lock fue iniciado por TTS, liberar
        final current = (vars['_lock_tts_count'] is int) ? (vars['_lock_tts_count'] as int) : 0;
        if (current > 0) {
          vars['_lock_tts_count'] = 0;
          isLocked = false;
          if (uiEffectCallback != null) {
            await uiEffectCallback!('unlock_ui', {});
          }
        }
        break;
      case 'tts_pause':
        if (tts != null) await tts!.pause();
        break;
      // 'tts_resume' no disponible en esta versión de FlutterTts
      case 'tts_config':
        if (tts != null) {
          await tts!.configure(
            language: (params['language'] as String?) ?? (params['lang'] as String?),
            rate: _parseDoubleOpt(params['rate']),
            pitch: _parseDoubleOpt(params['pitch']),
            volume: _parseDoubleOpt(params['volume']),
          );
        }
        break;
      case 'media_zoom':
      case 'media_pan':
      case 'media_blur':
      case 'overlay_tint':
      case 'text_typing':
        if (uiEffectCallback != null) {
          await uiEffectCallback!(action, Map<String, dynamic>.from(params));
        }
        break;
      case 'play_sound_ext':
        final path = params['path'] as String? ?? '';
        final volume = _parseDouble(params['volume'], 1.0).clamp(0.0, 1.0);
        final loop = params['loop'] == true;
        final pitch = _parseDouble(params['pitch'], 1.0).clamp(0.5, 2.0);
        final pan = _parseDouble(params['pan'], 0.0).clamp(-1.0, 1.0);
        final startMs = _parseInt(params['startMs'], 0);
        final endMs = _parseInt(params['endMs'], 0);
        if (path.isNotEmpty) await audio.playExt(path: path, volume: volume, loop: loop, pitch: pitch, pan: pan, startMs: startMs, endMs: endMs);
        break;
      case 'fade_sound':
        final toVol = _parseDouble(params['toVolume'], 0.5).clamp(0.0, 1.0);
        final duration = _parseInt(params['duration'], 500);
        await audio.fadeVolume(toVolume: toVol, durationMs: duration);
        break;
      case 'duck_audio':
        final duckDb = _parseDouble(params['duckDb'], -12.0);
        final durationD = _parseInt(params['duration'], 300);
        await audio.duck(duckDb: duckDb, durationMs: durationD);
        break;
      case 'unduck_audio':
        final durationU = _parseInt(params['duration'], 300);
        await audio.unduck(durationMs: durationU);
        break;
      case 'playSound':
      case 'play_sound':
      case 'sound':
      case 'audio':
        final path = params['path'] as String? ?? params['file'] as String? ?? '';
        final volume = (params['volume'] is num) ? (params['volume'] as num).toDouble() : (params['volume'] is String ? double.tryParse(params['volume']) ?? 1.0 : 1.0);
        if (path.isNotEmpty) await audio.play(path, volume: volume);
        break;
      case 'go_to_page_animated':
        if (isLocked) break;
        final mode = (params['mode'] as String?) ?? (params.containsKey('relative') ? 'relative' : 'absolute');
        final duration = _parseInt(params['duration'], 300);
        final curve = (params['curve'] as String?) ?? 'easeOut';
        // pasar por uiEffectCallback para que la UI resuelva animación con PageController
        if (uiEffectCallback != null) {
          await uiEffectCallback!('go_to_page_animated', {
            'mode': mode,
            'index': _parseInt(params['index'], 0),
            'relative': _parseInt(params['relative'], 1),
            'duration': duration,
            'curve': curve,
          });
        } else {
          // fallback duro: calcula índice y usa goToPage (salto)
          int? target;
          if (mode == 'absolute') target = _parseInt(params['index'], 0);
          else target = null; // sin contexto de página actual aquí
          if (target != null && goToPage != null) goToPage!(target);
        }
        break;
      case 'ui_shake':
        if (uiEffectCallback != null) {
          final duration = _parseInt(params['duration'], 300);
          final intensity = _parseDouble(params['intensity'], 0.5).clamp(0.0, 1.0);
          await uiEffectCallback!('ui_shake', {'duration': duration, 'intensity': intensity});
        }
        break;
      case 'setVariable':
        final key = params['key'] as String?;
        if (key == null) return;
        final op = (params['op'] as String?) ?? 'set';
        final value = params['value'];
        if (op == 'add') {
          final current = vars[key];
          if (current is num && (value is num)) {
            vars[key] = current + value;
          } else if (current == null && value is num) {
            vars[key] = value;
          } else {
            // fallback to set
            vars[key] = value;
          }
        } else {
          // set
          vars[key] = value;
        }
        break;
      case 'goToPage':
      case 'goto':
        if (isLocked) break; // no navega mientras está bloqueado
        final idx = params['pageIndex'] as int? ?? (params['index'] as int?);
        if (idx != null && goToPage != null) goToPage!(idx);
        break;
      case 'vibrate':
      case 'vibration':
        final durationV = (params['duration'] as int?) ?? 200;
        if (vibrateCallback != null) await vibrateCallback!(durationV);
        break;
      case 'vibrate_pattern':
        // Aquí simplificamos: vibración continua con suma del patrón
        final List pattern = (params['pattern'] as List?) ?? const [];
        final total = pattern.fold<int>(0, (p, e) => p + (e is num ? e.toInt() : int.tryParse('$e') ?? 0));
        if (total > 0 && vibrateCallback != null) await vibrateCallback!(total);
        break;
      case 'flash':
        final durationF = (params['duration'] as int?) ?? 200;
        if (flashCallback != null) await flashCallback!(durationF);
        break;
      case 'flash_strobe':
        // Simplificación: onMs * times (sin intermitencias en UI). Para real, hacer loop de callbacks.
        final times = _parseInt(params['times'], 6);
        final onMs = _parseInt(params['onMs'], 40);
        if (flashCallback != null) await flashCallback!(times * onMs);
        break;
      case 'flash_sos':
        if (flashCallback != null) await flashCallback!(1200);
        break;
      case 'wait':
      case 'delay':
        final raw = params['duration'];
        int ms;
        if (raw is int) {
          ms = raw;
        } else if (raw is String) {
          ms = int.tryParse(raw) ?? 0;
        } else if (raw is num) {
          ms = raw.toInt();
        } else {
          ms = 0;
        }
        if (ms < 0) ms = 0;
        if (ms > 0) await Future.delayed(Duration(milliseconds: ms));
        break;
      case 'ui_fade_in':
      case 'ui_fade_out':
        if (uiEffectCallback != null) {
          await uiEffectCallback!(action, Map<String, dynamic>.from(params));
        }
        break;
      case 'lock':
      case 'lock_ui':
        isLocked = true;
        if (uiEffectCallback != null) {
          await uiEffectCallback!('lock_ui', Map<String, dynamic>.from(params));
        }
        break;
      case 'unlock':
      case 'unlock_ui':
        isLocked = false;
        if (uiEffectCallback != null) {
          await uiEffectCallback!('unlock_ui', Map<String, dynamic>.from(params));
        }
        break;
      case 'qr_payload':
        final shouldParse = params['parseJson'] == true || params['parse'] == true;
        final raw = vars['last_qr'];
        if (!shouldParse || raw == null) break;
        try {
          if (raw is String) {
            final obj = jsonDecode(raw);
            if (obj is Map<String, dynamic>) {
              final embeddedAction = (obj['action'] as String?)?.trim();
              if (embeddedAction != null && embeddedAction.isNotEmpty) {
                final Map<String, dynamic> embeddedParams = Map<String, dynamic>.from(obj);
                embeddedParams.remove('action');
                final Interaction derived = Interaction(
                  type: embeddedAction,
                  trigger: 'on_enter',
                  action: embeddedAction,
                  actionParams: embeddedParams,
                );
                await _executeInteraction(derived);
              }
            }
          }
        } catch (_) {
          // ignore parse errors
        }
        break;
      default:
        // acciones legacy no manejadas
        break;
    }
  }

  int _parseInt(dynamic v, int def) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? def;
    return def;
  }

  double _parseDouble(dynamic v, double def) {
    if (v == null) return def;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? def;
    return def;
  }

  double? _parseDoubleOpt(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}
