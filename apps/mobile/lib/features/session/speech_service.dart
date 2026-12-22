import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../data/models/models.dart';

/// Text-to-speech seam (on-device engines only; nothing leaves the phone).
abstract interface class SpeechService {
  ValueListenable<bool> get speaking;

  /// Returns false when no voice exists for [language] on this device.
  Future<bool> speak(String text, {required AvaLanguage language, required double rate});
  Future<void> stop();
  void dispose();
}

class TtsSpeechService implements SpeechService {
  TtsSpeechService() {
    _tts.setStartHandler(() => _speaking.value = true);
    _tts.setCompletionHandler(() => _speaking.value = false);
    _tts.setCancelHandler(() => _speaking.value = false);
    _tts.setErrorHandler((_) => _speaking.value = false);
  }

  final FlutterTts _tts = FlutterTts();
  final ValueNotifier<bool> _speaking = ValueNotifier(false);

  @override
  ValueListenable<bool> get speaking => _speaking;

  @override
  Future<bool> speak(String text, {required AvaLanguage language, required double rate}) async {
    final tag = language == AvaLanguage.ar ? 'ar-SA' : 'en-US';
    try {
      final available = await _tts.isLanguageAvailable(tag);
      if (available == false) return false;
      await _tts.setLanguage(tag);
      // flutter_tts: 0.5 is the platform's normal rate on Android and iOS.
      await _tts.setSpeechRate((0.5 * rate).clamp(0.1, 1.0));
      _speaking.value = true;
      await _tts.speak(text);
      return true;
    } on Object {
      _speaking.value = false;
      return false;
    }
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
    _speaking.value = false;
  }

  @override
  void dispose() {
    _tts.stop();
    _speaking.dispose();
  }
}

final speechServiceProvider = Provider<SpeechService>((ref) {
  final s = TtsSpeechService();
  ref.onDispose(s.dispose);
  return s;
});

/// Which piece of content the current utterance belongs to (so only its
/// Listen button turns into Stop).
class SpeakingKey extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? key) => state = key;
}

final speakingKeyProvider = NotifierProvider<SpeakingKey, String?>(SpeakingKey.new);

/// Starts reading [text] aloud for [key], or stops if [key] is speaking.
/// Returns false when no voice exists for [language].
Future<bool> toggleSpeech(
  WidgetRef ref, {
  required String key,
  required String text,
  required AvaLanguage language,
  required double rate,
}) async {
  final speech = ref.read(speechServiceProvider);
  final current = ref.read(speakingKeyProvider);
  if (speech.speaking.value) {
    await speech.stop();
    ref.read(speakingKeyProvider.notifier).set(null);
    if (current == key) return true;
  }
  ref.read(speakingKeyProvider.notifier).set(key);
  final ok = await speech.speak(text, language: language, rate: rate);
  if (!ok) ref.read(speakingKeyProvider.notifier).set(null);
  return ok;
}
