import 'dart:async';

import 'package:torch_light/torch_light.dart';

class FlashService {
  Future<void> enable() async {
    try {
      await TorchLight.enableTorch();
    } catch (_) {
      // ignore
    }
  }

  Future<void> disable() async {
    try {
      await TorchLight.disableTorch();
    } catch (_) {
      // ignore
    }
  }

  Future<void> flashFor(int milliseconds) async {
    try {
      await enable();
      await Future.delayed(Duration(milliseconds: milliseconds));
      await disable();
    } catch (_) {
      // ignore
    }
  }
}

