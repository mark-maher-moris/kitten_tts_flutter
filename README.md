# kitten_tts

A Flutter plugin for text-to-speech synthesis using the open source [KittenTTS](https://github.com/KittenML/KittenTTS) model.

## Features

- **High-quality TTS**: Uses the KittenTTS model for natural-sounding speech synthesis
- **Multiple Voices**: Supports various voices including expressive voices
- **Language Support**: Supports multiple languages (English by default)
- **Customizable**: Adjust speech speed and sample rate
- **Cross-platform**: Works on Android and iOS

## Installation

Add `kitten_tts` to your `pubspec.yaml`:

```yaml
dependencies:
  kitten_tts: ^0.0.1
```

Then run:

```bash
flutter pub get
```

## Usage

### Import the package

```dart
import 'package:kitten_tts/kitten_tts.dart';
```

### Initialize the TTS engine

Before using the TTS functionality, initialize the plugin:

```dart
final kittenTts = KittenTts();

await kittenTts.initialize();
```

### Synthesize text to speech

Convert text to an audio file:

```dart
String filePath = await kittenTts.synthesizeToFile(
  text: 'Hello, world!',
  voice: 'expr-voice-5-m',  // Optional: default voice
  language: 'en-US',         // Optional: default language
  speed: 1.0,                // Optional: speech speed (1.0 = normal)
  sampleRate: 24000,         // Optional: sample rate in Hz
);
```

### Play the synthesized audio

Use a package like `audioplayers` to play the generated audio file:

```dart
import 'package:audioplayers/audioplayers.dart';

final audioPlayer = AudioPlayer();
await audioPlayer.play(DeviceFileSource(filePath));
```

### Get available voices

```dart
List<String> voices = await kittenTts.getVoices();
```

### Get supported languages

```dart
List<String> languages = await kittenTts.getSupportedLanguages();
```

## API Reference

### KittenTts

#### initialize({String modelAssetPath, String voicesAssetDir})

Initializes the TTS engine.

- `modelAssetPath`: Path to the ONNX model asset (default: built-in KittenTTS model)
- `voicesAssetDir`: Directory containing voice assets (default: built-in voices)

#### synthesizeToFile({required String text, String voice, String language, double speed, int sampleRate})

Synthesizes text to an audio file.

- `text`: The text to synthesize
- `voice`: Voice to use (default: 'expr-voice-5-m')
- `language`: Language code (default: 'en-US')
- `speed`: Speech speed multiplier (default: 1.0)
- `sampleRate`: Output sample rate in Hz (default: 24000)

Returns: `Future<String>` - Path to the generated audio file

#### getVoices()

Returns a list of available voice names.

#### getSupportedLanguages()

Returns a list of supported language codes.

## Example

See the `example/` directory for a complete Flutter app demonstrating the usage.

## Supported Platforms

- **Android**: API 21+
- **iOS**: 12.0+

## Contributing

Contributions are welcome! Please see the [KittenTTS repository](https://github.com/KittenML/KittenTTS) for more information about the underlying model.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

