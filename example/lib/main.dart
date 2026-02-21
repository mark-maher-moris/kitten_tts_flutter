import 'package:flutter/material.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:kitten_tts/kitten_tts.dart';
import 'package:audioplayers/audioplayers.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String _status = 'Idle';
  String _audioFilePath = '';
  final _kittenTtsPlugin = KittenTts();
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    initPlatformState();
  }

  // Platform messages are asynchronous, so we initialize in an async method.
  Future<void> initPlatformState() async {
    print('Initializing TTS plugin...');
    setState(() {
      _status = 'Initializing...';
    });
    try {
      await _kittenTtsPlugin.initialize();
      print('TTS plugin initialized successfully.');
      setState(() {
        _isInitialized = true;
        _status = 'Initialized';
      });
    } on PlatformException catch (e) {
      print('Failed to initialize TTS plugin: ${e.message}');
      setState(() {
        _status = 'Failed to initialize.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Plugin example app'),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_status),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _isInitialized ? _synthesizeText : null,
                child: const Text('Synthesize Text'),
              ),
              if (_audioFilePath.isNotEmpty)
                ElevatedButton(
                  onPressed: _playAudio,
                  child: const Text('Play Audio'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _synthesizeText() async {
    print('Starting synthesis for text: Hello, this is a test of kitten TTS.');
    try {
      String filePath = await _kittenTtsPlugin.synthesizeToFile(text: 'Hello, this is a test of kitten TTS. Thank you very much.');
      print('Synthesis completed, file: $filePath');
      setState(() {
        _audioFilePath = filePath;
        _status = 'Synthesized to $filePath';
      });
    } on PlatformException catch (e) {
      print('Synthesis failed: ${e.message}');
      setState(() {
        _status = 'Failed to synthesize: ${e.message}';
      });
    }
  }

  Future<void> _playAudio() async {
    if (_audioFilePath.isNotEmpty) {
      print('Playing audio from: $_audioFilePath');
      try {
        await _audioPlayer.play(DeviceFileSource(_audioFilePath));
        print('Audio playback started successfully.');
        setState(() {
          _status = 'Playing audio';
        });
      } catch (e) {
        print('Audio playback failed: $e');
        setState(() {
          _status = 'Failed to play audio: $e';
        });
      }
    } else {
      print('No audio file to play.');
      setState(() {
        _status = 'No audio file available';
      });
    }
  }
}