import 'kitten_tts_platform_interface.dart';

class KittenTts {
  Future<void> initialize({
    String modelAssetPath = 'packages/kitten_tts/assets/model/kitten_tts_nano_v0_8.onnx',
    String voicesAssetDir = 'packages/kitten_tts/assets/model/voices_bin',
  }) {
    return KittenTtsPlatform.instance.initialize(
      modelAssetPath: modelAssetPath,
      voicesAssetDir: voicesAssetDir,
    );
  }

  Future<String> synthesizeToFile({
    required String text,
    String voice = 'expr-voice-5-m',
    String language = 'en-US',
    double speed = 1.0,
    int sampleRate = 24000,
  }) {
    return KittenTtsPlatform.instance.synthesizeToFile(
      text: text,
      voice: voice,
      language: language,
      speed: speed,
      sampleRate: sampleRate,
    );
  }

  Future<List<String>> getVoices() {
    return KittenTtsPlatform.instance.getVoices();
  }

  Future<List<String>> getSupportedLanguages() {
    return KittenTtsPlatform.instance.getSupportedLanguages();
  }
}
