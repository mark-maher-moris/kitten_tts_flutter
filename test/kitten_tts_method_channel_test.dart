import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitten_tts/kitten_tts_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MethodChannelKittenTts platform = MethodChannelKittenTts();
  const MethodChannel channel = MethodChannel('kitten_tts');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall methodCall) async {
        if (methodCall.method == 'synthesizeToFile') {
          return '/tmp/test.wav';
        }
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('synthesizeToFile', () async {
    expect(await platform.synthesizeToFile(text: 'hello'), '/tmp/test.wav');
  });
}
