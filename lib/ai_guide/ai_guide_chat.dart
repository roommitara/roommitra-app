import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../strings.dart';

/// चैट का एक संदेश
class AiMsg {
  final bool fromUser;
  final String text;
  final bool isError;
  const AiMsg(this.fromUser, this.text, {this.isError = false});
}

/// Mitra AI की चैट (सिर्फ फोन की मेमोरी में; ऐप बंद होते ही मिट जाती है)
class AiGuideChat extends ChangeNotifier {
  AiGuideChat._();
  static final AiGuideChat instance = AiGuideChat._();

  /// सर्वर भी यही सीमा लगाता है (supabase/functions/ai-guide MAX_MESSAGE)
  static const int maxChars = 500;

  final List<AiMsg> messages = <AiMsg>[];
  bool sending = false;

  /// चैट में एक छोटा नोट जोड़ो (जैसे "फोन में हिंदी आवाज़ नहीं है")। यह AI को नहीं भेजा जाता।
  void addNote(String text) {
    if (messages.isNotEmpty && messages.last.text == text) return;
    messages.add(AiMsg(false, text, isError: true));
    notifyListeners();
  }

  void clear() {
    if (sending) return;
    messages.clear();
    notifyListeners();
  }

  /// [screen] = अभी की स्क्रीन का नाम (जैसे 'AddListingScreen' या 'unknown')
  Future<void> send(String raw, String screen) async {
    var text = raw.trim();
    if (text.isEmpty || sending) return;
    if (text.length > maxChars) text = text.substring(0, maxChars);

    // पिछली बातचीत (जिस सवाल पर गड़बड़ी आई थी उसे छोड़कर)
    final history = <Map<String, String>>[];
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      if (m.isError) continue;
      if (m.fromUser && i + 1 < messages.length && messages[i + 1].isError) {
        continue;
      }
      history.add(<String, String>{
        'role': m.fromUser ? 'user' : 'assistant',
        'text': m.text,
      });
    }
    final recent =
        history.length > 12 ? history.sublist(history.length - 12) : history;

    messages.add(AiMsg(true, text));
    sending = true;
    notifyListeners();

    try {
      final res = await Supabase.instance.client.functions.invoke(
        'ai-guide',
        body: <String, dynamic>{
          'message': text,
          'history': recent,
          'screen': screen,
          'lang': AppLang.isHindi ? 'hi' : 'en',
        },
      ).timeout(const Duration(seconds: 30));
      final d = res.data;
      final reply = (d is Map) ? '${d['reply'] ?? ''}'.trim() : '';
      if (reply.isEmpty) {
        messages.add(AiMsg(false, _errorText(502), isError: true));
      } else {
        messages.add(AiMsg(false, reply));
      }
    } on FunctionException catch (e) {
      debugPrint('ai-guide failed: ${e.status}');
      messages.add(AiMsg(false, _errorText(e.status), isError: true));
    } on TimeoutException {
      messages.add(AiMsg(
          false,
          t('जवाब आने में बहुत देर लग गई। थोड़ी देर बाद फिर कोशिश करें।',
              'The reply took too long. Please try again in a moment.'),
          isError: true));
    } catch (e) {
      debugPrint('ai-guide failed: $e');
      messages.add(AiMsg(
          false,
          t('इंटरनेट चेक करें और फिर कोशिश करें।',
              'Please check your internet and try again.'),
          isError: true));
    }
    sending = false;
    notifyListeners();
  }

  static String _errorText(int status) {
    switch (status) {
      case 401:
        return t('Mitra AI इस्तेमाल करने के लिए दोबारा लॉगिन करें।',
            'Please log in again to use Mitra AI.');
      case 429:
        return t(
            'अभी बहुत सवाल हो गए हैं। थोड़ी देर बाद फिर पूछें।',
            'Too many questions right now. Please ask again after a while.');
      case 503:
      case 502:
        return t('Mitra AI अभी उपलब्ध नहीं है। थोड़ी देर बाद कोशिश करें, या Profile > Help देखें।',
            'Mitra AI is not available right now. Please try later, or see Profile > Help.');
      default:
        return t('कुछ गड़बड़ हो गई। फिर से कोशिश करें।',
            'Something went wrong. Please try again.');
    }
  }
}
