import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data.dart' show listingsStore;
import '../my_listings_screen.dart' show myRealListings;
import '../strings.dart';

/// AI ने किसी कमरे को छिपाने का सुझाव दिया है; कमरा तभी छिपता है जब उपयोगकर्ता "हाँ" दबाए
enum AiProposalState { pending, working, done, cancelled, error }

class AiProposal {
  final String listingId;
  final String title;
  AiProposalState state = AiProposalState.pending;
  AiProposal(this.listingId, this.title);
}

/// चैट का एक संदेश
class AiMsg {
  final bool fromUser;
  final String text;
  final bool isError;

  /// रिकॉर्ड की हुई आवाज़ का asset (हो तो संदेश के नीचे सुनने/रोकने का बटन दिखता है)
  final String? audio;

  /// true = यह संदेश फोन में ही बना (रिकॉर्ड किया हुआ जवाब); AI को नहीं भेजा जाता
  final bool local;

  /// हो तो संदेश के नीचे "हाँ, छिपाओ / नहीं" वाला कार्ड दिखता है
  final AiProposal? proposal;
  const AiMsg(this.fromUser, this.text,
      {this.isError = false, this.audio, this.local = false, this.proposal});
}

/// Mitra AI की चैट (सिर्फ फोन की मेमोरी में; ऐप बंद होते ही मिट जाती है)
class AiGuideChat extends ChangeNotifier {
  AiGuideChat._();
  static final AiGuideChat instance = AiGuideChat._();

  /// सर्वर भी यही सीमा लगाता है (supabase/functions/ai-guide MAX_MESSAGE)
  static const int maxChars = 500;

  final List<AiMsg> messages = <AiMsg>[];
  bool sending = false;
  bool _hiding = false;

  /// तय सवाल का रिकॉर्ड किया हुआ जवाब: सवाल और जवाब दोनों चैट में जुड़ते हैं, AI/इंटरनेट नहीं लगता
  void addLocalAnswer(String question, String answer, String audio) {
    if (sending || _hiding) return;
    messages.add(AiMsg(true, question, local: true));
    messages.add(AiMsg(false, answer, audio: audio, local: true));
    notifyListeners();
  }

  void clear() {
    if (sending || _hiding) return;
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
      if (m.isError || m.local) continue;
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
        final pr = (d is Map) ? d['proposal'] : null;
        final id = (pr is Map) ? '${pr['listing_id'] ?? ''}'.trim() : '';
        if (id.isNotEmpty) {
          messages.add(AiMsg(false, reply,
              proposal: AiProposal(id, '${(pr as Map)['title'] ?? ''}')));
        } else {
          messages.add(AiMsg(false, reply));
        }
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

  /// उपयोगकर्ता ने "हाँ, छिपाओ" दबाया: मौजूदा RPC (Profile > मेरी लिस्टिंग वाला ही) से कमरा छिपाओ
  Future<void> confirmHide(AiProposal p) async {
    if (p.state != AiProposalState.pending || _hiding) return;
    _hiding = true;
    p.state = AiProposalState.working;
    notifyListeners();
    var ok = false;
    try {
      await Supabase.instance.client.rpc(
        'set_listing_rental_status',
        params: <String, dynamic>{'p_listing': p.listingId, 'p_rented': true},
      );
      ok = true;
    } on PostgrestException catch (e) {
      debugPrint('ai hide failed: ${e.code}');
    } catch (e) {
      debugPrint('ai hide failed: $e');
    }
    if (ok) {
      p.state = AiProposalState.done;
      try {
        await myRealListings.load();
        await listingsStore.load();
      } catch (_) {}
      messages.add(AiMsg(
          false,
          t('हो गया। यह कमरा अब सबको नहीं दिखेगा। दोबारा दिखाने के लिए Profile > मेरी लिस्टिंग में "फिर से लिस्ट करें" दबाएँ (एडमिन की मंज़ूरी लगेगी)।',
              'Done. This room is no longer shown to everyone. To show it again, tap "List again" in Profile > My listings (admin approval is needed).'),
          local: true));
    } else {
      p.state = AiProposalState.error;
      messages.add(AiMsg(
          false,
          t('कमरा छिपा नहीं सका। इंटरनेट जाँचें और फिर कोशिश करें, या Profile > मेरी लिस्टिंग > "किराये पर चढ़ गया" दबाएँ।',
              'Could not hide the room. Check your internet and try again, or tap "Rent pe Lag Gaya (Hide)" in Profile > My listings.'),
          isError: true,
          local: true));
    }
    _hiding = false;
    notifyListeners();
  }

  /// "नहीं" दबाया: कुछ नहीं बदलता
  void cancelHide(AiProposal p) {
    if (p.state != AiProposalState.pending || _hiding) return;
    p.state = AiProposalState.cancelled;
    messages.add(AiMsg(
        false,
        t('ठीक है, कमरा वैसा ही रहेगा।', 'Okay, the room stays as it is.'),
        local: true));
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
