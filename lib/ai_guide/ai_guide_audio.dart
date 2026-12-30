import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

/// Mitra AI की रिकॉर्ड की हुई आवाज़ (ऐप के अंदर रखी mp3 फ़ाइलें) बजाता है।
/// यह फ़ोन की text-to-speech नहीं है; कोई परमिशन या इंटरनेट नहीं चाहिए।
/// (video_player पहले से ऐप में है; वही mp3 भी बजा देता है, इसलिए नया पैकेज नहीं जोड़ा।)
class AiAudio {
  AiAudio._();
  static final AiAudio instance = AiAudio._();

  /// चैट खुलते ही बजने वाली "नमस्ते, मैं Mitra हूँ" वाली आवाज़
  static const String greeting = 'assets/audio/mitra_greeting.mp3';

  /// सवाल "रूम कैसे अपलोड करूँ?" का रिकॉर्ड किया हुआ जवाब
  static const String qUpload = 'assets/audio/mitra_q_upload.mp3';

  /// सवाल "यह स्क्रीन क्या करती है?" का रिकॉर्ड किया हुआ जवाब
  static const String qScreen = 'assets/audio/mitra_q_screen.mp3';

  /// सवाल "रूम कैसे खोजूँ?" का रिकॉर्ड किया हुआ जवाब
  static const String qSearch = 'assets/audio/mitra_q_search.mp3';

  /// सवाल "कौन सी जानकारी ज़रूरी है?" (Add Room) का रिकॉर्ड किया हुआ जवाब
  static const String qInfo = 'assets/audio/mitra_q_info.mp3';

  /// सवाल "मालिक से कैसे बात करूँ?" (Room detail) का रिकॉर्ड किया हुआ जवाब
  static const String qOwner = 'assets/audio/mitra_q_owner.mp3';

  /// सवाल "इस रूम की शिकायत कैसे करूँ?" (Room detail) का रिकॉर्ड किया हुआ जवाब
  static const String qReport = 'assets/audio/mitra_q_report.mp3';

  /// सवाल "मेरा रूम किराये पर लग गया, क्या करूँ?" (Profile) का रिकॉर्ड किया हुआ जवाब
  static const String qRented = 'assets/audio/mitra_q_rented.mp3';

  /// सवाल "रूम का समय कैसे बढ़ाऊँ?" (Profile) का रिकॉर्ड किया हुआ जवाब
  static const String qExtend = 'assets/audio/mitra_q_extend.mp3';

  /// सवाल "रूममेट कैसे खोजूँ?" (Roommates) का रिकॉर्ड किया हुआ जवाब
  static const String qRoommate = 'assets/audio/mitra_q_roommate.mp3';

  /// अभी जो आवाज़ बज रही है उसका asset path (कुछ नहीं बज रहा तो null)
  final ValueNotifier<String?> playing = ValueNotifier<String?>(null);

  VideoPlayerController? _c;

  Future<void> play(String asset) async {
    await stop();
    try {
      final c = VideoPlayerController.asset(asset);
      _c = c;
      await c.initialize();
      if (!identical(_c, c)) {
        // इस बीच किसी ने stop() कर दिया
        await c.dispose();
        return;
      }
      c.addListener(() {
        // आवाज़ पूरी बज जाए तो बटन "फिर से सुनें" बन जाए
        if (identical(_c, c) && c.value.isCompleted && playing.value != null) {
          playing.value = null;
        }
      });
      playing.value = asset;
      await c.play();
    } catch (e) {
      debugPrint('mitra audio failed: $e');
      await stop();
    }
  }

  Future<void> stop() async {
    final c = _c;
    _c = null;
    playing.value = null;
    if (c == null) return;
    try {
      await c.pause();
    } catch (_) {}
    try {
      await c.dispose();
    } catch (_) {}
  }
}
