import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'kitten_tts_platform_interface.dart';

/// An implementation of [KittenTtsPlatform] that uses method channels.
class MethodChannelKittenTts extends KittenTtsPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('kitten_tts');

  @override
  Future<void> initialize({
    String modelAssetPath = 'assets/model/kitten_tts_nano_v0_8.onnx',
    String voicesAssetDir = 'assets/model/voices_bin',
  }) async {
    await methodChannel.invokeMethod<void>('initialize', {
      'modelAssetPath': modelAssetPath,
      'voicesAssetDir': voicesAssetDir,
    });
  }

  @override
  Future<String> synthesizeToFile({
    required String text,
    String voice = 'expr-voice-5-m',
    String language = 'en-US',
    double speed = 1.0,
    int sampleRate = 24000,
  }) async {
    final path = await methodChannel.invokeMethod<String>('synthesizeToFile', {
      'text': text,
      'voice': voice,
      'language': language,
      'speed': speed,
      'sampleRate': sampleRate,
    });

    if (path == null || path.isEmpty) {
      throw PlatformException(
        code: 'KITTTEN_TTS_EMPTY_PATH',
        message: 'Native synthesis returned an empty file path.',
      );
    }

    return path;
  }

  @override
  Future<List<String>> getVoices() async {
    final voices = await methodChannel.invokeMethod<List<dynamic>>('getVoices');
    return (voices ?? const <dynamic>[]).cast<String>();
  }

  @override
  Future<List<String>> getSupportedLanguages() async {
    final langs = await methodChannel.invokeMethod<List<dynamic>>('getSupportedLanguages');
    return (langs ?? const <dynamic>[]).cast<String>();
  }
}
