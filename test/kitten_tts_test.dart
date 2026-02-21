import 'package:flutter_test/flutter_test.dart';
import 'package:kitten_tts/kitten_tts.dart';
import 'package:kitten_tts/kitten_tts_platform_interface.dart';
import 'package:kitten_tts/kitten_tts_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockKittenTtsPlatform
    with MockPlatformInterfaceMixin
    implements KittenTtsPlatform {
  @override
  Future<void> initialize({
    String modelAssetPath = 'packages/kitten_tts/assets/model/kitten_tts_nano_v0_8.onnx',
    String voicesAssetDir = 'packages/kitten_tts/assets/model/voices_bin',
  }) async {}

  @override
  Future<String> synthesizeToFile({
    required String text,
    String voice = 'expr-voice-5-m',
    String language = 'en-US',
    double speed = 1.0,
    int sampleRate = 24000,
  }) async {
    return '/tmp/test.wav';
  }

  @override
  Future<List<String>> getVoices() async {
    return const ['expr-voice-5-m'];
  }

  @override
  Future<List<String>> getSupportedLanguages() async {
    return const ['en-US'];
  }
}

void main() {
  final KittenTtsPlatform initialPlatform = KittenTtsPlatform.instance;

  test('$MethodChannelKittenTts is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelKittenTts>());
  });

  test('synthesizeToFile', () async {
    KittenTts kittenTtsPlugin = KittenTts();
    MockKittenTtsPlatform fakePlatform = MockKittenTtsPlatform();
    KittenTtsPlatform.instance = fakePlatform;

    await kittenTtsPlugin.initialize();
    expect(await kittenTtsPlugin.synthesizeToFile(text: 'hello'), '/tmp/test.wav');
  });
}
