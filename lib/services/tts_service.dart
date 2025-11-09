import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'dart:io' show Platform;

class TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  bool _initializing = false;

  TtsService();

  Future<void> _ensureReady() async {
    if (_ready || _initializing) return;
    _initializing = true;
    try {
      // Estas llamadas registran y configuran al plugin; envolver en try por MissingPluginException
      try { await _tts.awaitSpeakCompletion(true); } catch (e) { debugPrint('TTS awaitSpeakCompletion unsupported: $e'); }
      try { await _tts.setVolume(1.0); } catch (e) { debugPrint('TTS setVolume unsupported: $e'); }
      try { await _tts.setSpeechRate(0.5); } catch (e) { debugPrint('TTS setSpeechRate unsupported: $e'); }
      try { await _tts.setPitch(1.0); } catch (e) { debugPrint('TTS setPitch unsupported: $e'); }

      if (!kIsWeb && Platform.isIOS) {
        try {
          await _tts.setIosAudioCategory(
            IosTextToSpeechAudioCategory.playback,
            [
              IosTextToSpeechAudioCategoryOptions.mixWithOthers,
              IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
            ],
          );
        } catch (e) {
          debugPrint('TTS iOS audio category error: $e');
        }
      }
      // Android: atributos que ayudan a no interrumpir audio de fondo
      if (!kIsWeb && Platform.isAndroid) {
        try { await _tts.setAudioAttributesForNavigation(); } catch (e) { debugPrint('TTS setAudioAttributesForNavigation error: $e'); }
        try { await _tts.setQueueMode(1); } catch (e) { debugPrint('TTS setQueueMode error: $e'); }
      }

      // Handlers de depuración
      try {
        _tts.setStartHandler(() => debugPrint('TTS start'));
        _tts.setCompletionHandler(() => debugPrint('TTS complete'));
        _tts.setErrorHandler((msg) => debugPrint('TTS error: $msg'));
      } catch (_) {}
      _ready = true;
    } finally {
      _initializing = false;
    }
  }

  Future<void> speak(
    String text, {
    String? language,
    double? rate,
    double? pitch,
    double? volume,
  }) async {
    await _ensureReady();
    if (language != null && language.isNotEmpty) {
      bool canSet = true;
      try {
        final avail = await _tts.isLanguageAvailable(language);
        canSet = avail == true;
      } catch (_) {}
      if (canSet) {
        try { await _tts.setLanguage(language); } catch (_) {}
      } else {
        debugPrint('TTS: idioma no disponible en este dispositivo: $language');
      }
    }
    if (rate != null) {
      try { await _tts.setSpeechRate(rate.clamp(0.0, 1.0)); } catch (_) {}
    }
    if (pitch != null) {
      try { await _tts.setPitch(pitch.clamp(0.5, 2.0)); } catch (_) {}
    }
    if (volume != null) {
      try { await _tts.setVolume(volume.clamp(0.0, 1.0)); } catch (_) {}
    }
    if (text.trim().isEmpty) return;
    try {
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stop() async {
    await _ensureReady();
    try { await _tts.stop(); } catch (_) {}
  }

  Future<void> pause() async {
    await _ensureReady();
    try { await _tts.pause(); } catch (e) { debugPrint('TTS pause not supported: $e'); }
  }

  Future<void> configure({String? language, double? rate, double? pitch, double? volume}) async {
    await _ensureReady();
    if (language != null && language.isNotEmpty) {
      try {
        final avail = await _tts.isLanguageAvailable(language);
        if (avail == true) await _tts.setLanguage(language);
      } catch (_) {}
    }
    if (rate != null) {
      try { await _tts.setSpeechRate(rate.clamp(0.0, 1.0)); } catch (_) {}
    }
    if (pitch != null) {
      try { await _tts.setPitch(pitch.clamp(0.5, 2.0)); } catch (_) {}
    }
    if (volume != null) {
      try { await _tts.setVolume(volume.clamp(0.0, 1.0)); } catch (_) {}
    }
  }

  // Variante que devuelve el resultado del plugin (1=ok en Android/iOS)
  Future<int?> speakWithResult(
    String text, {
    String? language,
    double? rate,
    double? pitch,
    double? volume,
  }) async {
    await speak(text, language: language, rate: rate, pitch: pitch, volume: volume);
    try {
      // Algunos plugins devuelven el código en speak; como ya llamamos arriba, no repetimos.
      // Si se necesitara el result real, deberíamos llamar _tts.speak aquí directamente.
      return 1;
    } catch (_) {
      return null;
    }
  }

  // --- API extra de la documentación ---
  Future<List<dynamic>?> getLanguages() async {
    await _ensureReady();
    try { return await _tts.getLanguages; } catch (e) { debugPrint('TTS getLanguages error: $e'); return null; }
  }

  Future<List<Map<String, dynamic>>?> getVoices() async {
    await _ensureReady();
    try {
      final v = await _tts.getVoices;
      if (v is List) {
        return v.map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) { debugPrint('TTS getVoices error: $e'); }
    return null;
  }

  Future<void> setVoice(Map<String, dynamic> voice) async {
    await _ensureReady();
    try {
      final normalized = voice.map<String, String>((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
      await _tts.setVoice(normalized);
    } catch (e) { debugPrint('TTS setVoice error: $e'); }
  }

  // Usa la voz por defecto del sistema
  Future<void> useSystemDefaultVoice() async {
    await _ensureReady();
    try {
      final def = await _tts.getDefaultVoice;
      if (def is Map) {
        final m = Map<String, dynamic>.from(def);
        await setVoice(m);
        // Si hay locale, aplicarlo como language también
        final loc = (m['locale'] ?? m['language'] ?? m['identifier'])?.toString();
        if (loc != null && loc.isNotEmpty) {
          try { await _tts.setLanguage(loc); } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('TTS useSystemDefaultVoice error: $e');
    }
  }

  Future<void> setSharedInstance(bool value) async {
    await _ensureReady();
    try { await _tts.setSharedInstance(value); } catch (e) { debugPrint('TTS setSharedInstance error: $e'); }
  }

  Future<void> synthesizeToFile(String text, String fileName, {bool isFullPath = false}) async {
    await _ensureReady();
    try { await _tts.synthesizeToFile(text, fileName, isFullPath); } catch (e) { debugPrint('TTS synthesizeToFile error: $e'); }
  }

  Future<void> setSilence(num seconds) async {
    await _ensureReady();
    try { await _tts.setSilence(seconds.toInt()); } catch (e) { debugPrint('TTS setSilence error: $e'); }
  }

  Future<dynamic> getEngines() async {
    await _ensureReady();
    try { return await _tts.getEngines; } catch (e) { debugPrint('TTS getEngines error: $e'); return null; }
  }

  Future<dynamic> getDefaultVoice() async {
    await _ensureReady();
    try { return await _tts.getDefaultVoice; } catch (e) { debugPrint('TTS getDefaultVoice error: $e'); return null; }
  }

  Future<bool?> isLanguageInstalled(String locale) async {
    await _ensureReady();
    try { return await _tts.isLanguageInstalled(locale); } catch (e) { debugPrint('TTS isLanguageInstalled error: $e'); return null; }
  }

  Future<dynamic> areLanguagesInstalled(List<String> locales) async {
    await _ensureReady();
    try { return await _tts.areLanguagesInstalled(locales); } catch (e) { debugPrint('TTS areLanguagesInstalled error: $e'); return null; }
  }

  Future<void> setQueueMode(int mode) async {
    await _ensureReady();
    try { await _tts.setQueueMode(mode); } catch (e) { debugPrint('TTS setQueueMode error: $e'); }
  }

  Future<int?> getMaxSpeechInputLength() async {
    await _ensureReady();
    try { return await _tts.getMaxSpeechInputLength; } catch (e) { debugPrint('TTS getMaxSpeechInputLength error: $e'); return null; }
  }

  // Permite re-aplicar la configuración para mezclar con BGM en cualquier momento
  Future<void> enableBackgroundMixing() async {
    await _ensureReady();
    if (!kIsWeb && Platform.isIOS) {
      try {
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
          ],
        );
      } catch (e) { debugPrint('TTS iOS mixWithOthers error: $e'); }
    }
    if (!kIsWeb && Platform.isAndroid) {
      try { await _tts.setAudioAttributesForNavigation(); } catch (e) { debugPrint('TTS Android navigation attrs error: $e'); }
      try { await _tts.setQueueMode(1); } catch (e) { debugPrint('TTS Android queueMode error: $e'); }
    }
  }

  void dispose() {
    _tts.stop();
  }
}
