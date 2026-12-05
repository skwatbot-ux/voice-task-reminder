import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Speech recognition and text-to-speech in one place.
class Voice {
  final _stt = SpeechToText();
  final _tts = FlutterTts();
  bool _ready = false;

  Future<bool> _init() async {
    if (_ready) return true;
    _ready = await _stt.initialize(onError: (_) {});
    await _tts.awaitSpeakCompletion(true);
    return _ready;
  }

  bool get isListening => _stt.isListening;

  /// Listens once and returns what was heard ('' if nothing).
  ///
  /// [onPartial] receives the text while the person is still speaking.
  Future<String> listen({
    required String localeId,
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 3),
    void Function(String text)? onPartial,
  }) async {
    if (!await _init()) return '';
    final done = Completer<String>();
    var last = '';
    await _stt.listen(
      onResult: (r) {
        last = r.recognizedWords;
        onPartial?.call(last);
        if (r.finalResult && !done.isCompleted) done.complete(last);
      },
      listenOptions: SpeechListenOptions(
        localeId: localeId.replaceAll('-', '_'),
        listenFor: listenFor,
        pauseFor: pauseFor,
        partialResults: true,
        cancelOnError: true,
      ),
    );
    // Safety net in case no final result arrives.
    return done.future.timeout(listenFor + const Duration(seconds: 2),
        onTimeout: () => last);
  }

  Future<void> stopListening() => _stt.stop();

  Future<void> speak(String text, {required String localeId}) async {
    await _init();
    await _tts.setLanguage(localeId);
    await _tts.setSpeechRate(0.45);
    await _tts.speak(text);
  }

  Future<void> stopSpeaking() => _tts.stop();
}
