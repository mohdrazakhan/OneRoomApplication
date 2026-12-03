import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class SoundEffectService {
  SoundEffectService._();
  static final SoundEffectService instance = SoundEffectService._();

  final AudioPlayer _player = AudioPlayer()
    ..setReleaseMode(ReleaseMode.stop);

  Future<void> playExpenseAdded() => _playAsset('sounds/expense_add.wav');

  Future<void> playExpenseUpdated() => _playAsset('sounds/expense_update.wav');

  Future<void> playExpenseDeleted() => _playAsset('sounds/expense_delete.wav');

  Future<void> _playAsset(String assetPath) async {
    try {
      await _player.stop();
      await _player.play(AssetSource(assetPath));
    } catch (e) {
      debugPrint('SoundEffectService error ($assetPath): $e');
    }
  }
}
