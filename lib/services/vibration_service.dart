import 'package:vibration/vibration.dart';

class VibrationService {
  Future<void> vibrate({int duration = 200}) async {
    try {
      final hasVib = await Vibration.hasVibrator() ?? false;
      if (hasVib) {
        await Vibration.vibrate(duration: duration);
      }
    } catch (_) {
      // ignore
    }
  }
}

