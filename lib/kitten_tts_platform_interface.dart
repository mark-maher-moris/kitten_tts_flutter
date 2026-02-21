import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'kitten_tts_method_channel.dart';

abstract class KittenTtsPlatform extends PlatformInterface {
  /// Constructs a KittenTtsPlatform.
  KittenTtsPlatform() : super(token: _token);

  static final Object _token = Object();

  static KittenTtsPlatform _instance = MethodChannelKittenTts();

  /// The default instance of [KittenTtsPlatform] to use.
  ///
  /// Defaults to [MethodChannelKittenTts].
  static KittenTtsPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [KittenTtsPlatform] when
  /// they register themselves.
  static set instance(KittenTtsPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<void> initialize({
    String modelAssetPath = 'packages/kitten_tts/assets/model/kitten_tts_nano_v0_8.onnx',
    String voicesAssetDir = 'packages/kitten_tts/assets/model/voices_bin',
  }) {
    throw UnimplementedError('initialize() has not been implemented.');
  }

  Future<String> synthesizeToFile({
    required String text,
    String voice = 'expr-voice-5-m',
    String language = 'en-US',
    double speed = 1.0,
    int sampleRate = 24000,
  }) {
    throw UnimplementedError('synthesizeToFile() has not been implemented.');
  }

  Future<List<String>> getVoices() {
    throw UnimplementedError('getVoices() has not been implemented.');
  }

  Future<List<String>> getSupportedLanguages() {
    throw UnimplementedError('getSupportedLanguages() has not been implemented.');
  }
}
