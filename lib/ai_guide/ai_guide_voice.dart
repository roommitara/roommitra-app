import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../strings.dart';

/// Mitra AI के जवाब बोलकर सुनाना (फोन की अपनी text-to-speech सेवा से)।
/// कोई परमिशन नहीं चाहिए; जवाब का टेक्स्ट फोन से बाहर कहीं अलग नहीं भेजा जाता।
class AiVoice {
  AiVoice._();
  static final AiVoice instance = AiVoice._();

  static const String _prefKey = 'ai_voice_auto';

  /// जवाब आते ही अपने-आप बोलना चालू है या नहीं (यूज़र ऊपर के स्पीकर से बदलता है)
  final ValueNotifier<bool> auto = ValueNotifier<bool>(true);

  /// अभी जिस जवाब का टेक्स्ट बोला जा रहा है (कुछ नहीं बोल रहा तो null)
  final ValueNotifier<String?> speaking = ValueNotifier<String?>(null);

  FlutterTts? _tts;
  bool _loaded = false;

  /// पिछली चुनी हुई सेटिंग (चालू/बंद) वापस लाओ
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getBool(_prefKey);
      if (v != null && v != auto.value) auto.value = v;
    } catch (_) {}
  }

  Future<void> setAuto(bool on) async {
    auto.value = on;
    if (!on) await stop();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefKey, on);
    } catch (_) {}
  }

  FlutterTts? _engine() {
    final old = _tts;
    if (old != null) return old;
    try {
      final e = FlutterTts();
      e.setCompletionHandler(() => speaking.value = null);
      e.setErrorHandler((dynamic _) => speaking.value = null);
      _tts = e;
      return e;
    } catch (_) {
      return null;
    }
  }

  static String _unavailable() => t(
      'इस फोन पर आवाज़ में सुनाना अभी नहीं चल पा रहा।',
      'Voice reply is not working on this phone right now.');

  static bool _yes(dynamic v) => v == true || v == 1;

  /// [raw] जवाब बोलकर सुनाओ। सब ठीक हो तो null, नहीं तो यूज़र को दिखाने लायक वजह।
  Future<String?> speak(String raw) async {
    final text = _forSpeech(raw);
    if (text.isEmpty) return null;
    final e = _engine();
    if (e == null) return _unavailable();
    try {
      await e.stop();
      final hindi = RegExp(r'[\u0900-\u097F]').hasMatch(text);
      if (hindi) {
        if (!_yes(await e.isLanguageAvailable('hi-IN'))) {
          speaking.value = null;
          return t(
              'आपके फोन में हिंदी आवाज़ नहीं मिली। फोन की Settings → Text-to-speech में जाकर Google की हिंदी आवाज़ इंस्टॉल करें।',
              'Your phone has no Hindi voice. Install the Google Hindi voice in the phone Settings → Text-to-speech.');
        }
        await e.setLanguage('hi-IN');
      } else if (_yes(await e.isLanguageAvailable('en-IN'))) {
        await e.setLanguage('en-IN');
      } else if (_yes(await e.isLanguageAvailable('en-US'))) {
        await e.setLanguage('en-US');
      } else {
        speaking.value = null;
        return _unavailable();
      }
      await e.setSpeechRate(0.5);
      await e.setPitch(1.0);
      await e.setVolume(1.0);
      speaking.value = raw;
      final r = await e.speak(text);
      if (r == 0) {
        speaking.value = null;
        return _unavailable();
      }
      return null;
    } catch (err) {
      debugPrint('tts failed: $err');
      speaking.value = null;
      return _unavailable();
    }
  }

  Future<void> stop() async {
    speaking.value = null;
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  /// बोलने से पहले टेक्स्ट साफ़ करो: लिंक, इमोजी, चिह्न (* # _ >) हटाओ, पंक्तियों के बीच ठहराव दो
  static String _forSpeech(String s) {
    var x = s;
    x = x.replaceAll(RegExp(r'https?://\S+'), '');
    x = x.replaceAll(
        RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}]',
            unicode: true),
        '');
    x = x.replaceAll(RegExp(r'[*_#~|]'), '');
    x = x.replaceAll('`', '');
    x = x.replaceAll(RegExp(r'^[ \t]*[-•]+[ \t]*', multiLine: true), '');
    x = x.replaceAll('>', ', ');
    x = x.replaceAllMapped(RegExp(r'([।.?!:])?[ \t]*\n+[ \t]*'),
        (m) => m[1] != null ? '${m[1]} ' : '. ');
    x = x.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
    return x;
  }
}
