import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

class AudioService {
  final AudioPlayer _player = AudioPlayer();

  double _currentVolume = 1.0;
  double _baselineVolume = 1.0; // para duck/unduck
  Timer? _fadeTimer;
  Timer? _endTimer;

  // Permite pasar volumen opcional (0.0 .. 1.0)
  Future<void> play(String path, {double volume = 1.0}) async {
    try {
      if (path.isEmpty) return;
      await _player.stop();
      _currentVolume = volume.clamp(0.0, 1.0);
      _baselineVolume = _currentVolume;
      try {
        await _player.setVolume(_currentVolume);
      } catch (_) {}
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.play(DeviceFileSource(path));
    } catch (_) {
      // ignore errors for now
    }
  }

  Future<void> playExt({
    required String path,
    double volume = 1.0,
    bool loop = false,
    double pitch = 1.0,
    double pan = 0.0,
    int startMs = 0,
    int endMs = 0,
  }) async {
    try {
      if (path.isEmpty) return;
      await _player.stop();
      _endTimer?.cancel();
      _currentVolume = volume.clamp(0.0, 1.0);
      _baselineVolume = _currentVolume;
      try {
        await _player.setVolume(_currentVolume);
      } catch (_) {}
      try {
        await _player.setPlaybackRate(pitch.clamp(0.5, 2.0));
      } catch (_) {}
      try {
        await _player.setBalance(pan.clamp(-1.0, 1.0));
      } catch (_) {}
      await _player.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.stop);
      await _player.setSource(DeviceFileSource(path));
      if (startMs > 0) {
        await _player.seek(Duration(milliseconds: startMs));
      }
      await _player.resume();
      if (endMs > 0 && endMs > startMs) {
        final remain = endMs - startMs;
        _endTimer = Timer(Duration(milliseconds: remain), () async {
          try {
            await _player.stop();
          } catch (_) {}
        });
      }
    } catch (_) {}
  }

  Future<void> fadeVolume({required double toVolume, int durationMs = 500, int steps = 20}) async {
    _fadeTimer?.cancel();
    final start = _currentVolume;
    final end = toVolume.clamp(0.0, 1.0);
    if (durationMs <= 0 || steps <= 0) {
      await _player.setVolume(end);
      _currentVolume = end;
      return;
    }
    int tick = 0;
    final stepDur = (durationMs / steps).round();
    _fadeTimer = Timer.periodic(Duration(milliseconds: stepDur), (t) async {
      tick++;
      final frac = (tick / steps).clamp(0.0, 1.0);
      final v = start + (end - start) * frac;
      try {
        await _player.setVolume(v);
        _currentVolume = v;
      } catch (_) {}
      if (tick >= steps) {
        t.cancel();
      }
    });
  }

  Future<void> duck({double duckDb = -12.0, int durationMs = 300}) async {
    // db -> linear factor
    final factor = MathUtils.dbToLinear(duckDb);
    final target = (_baselineVolume * factor).clamp(0.0, 1.0);
    await fadeVolume(toVolume: target, durationMs: durationMs);
  }

  Future<void> unduck({int durationMs = 300}) async {
    await fadeVolume(toVolume: _baselineVolume, durationMs: durationMs);
  }

  Future<void> stop() async {
    try {
      _fadeTimer?.cancel();
      _endTimer?.cancel();
      await _player.stop();
    } catch (_) {}
  }

  void dispose() {
    _fadeTimer?.cancel();
    _endTimer?.cancel();
    _player.dispose();
  }
}

class MathUtils {
  static double dbToLinear(double db) {
    // factor = 10^(db/20)
    return MathUtils.pow10(db / 20.0);
  }

  static double pow10(double x) {
    // 10^x = e^(x * ln 10)
    return (x * 2.302585092994046).exp();
  }
}

extension _DoubleExp on double {
  double exp() => _exp(this);
}

double _exp(double x) {
  // Simple approximation delegating to dart:math exp if available
  // But keep this to avoid importing math in this small file
  return double.parse((x).toString()).exp();
}
