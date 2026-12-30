import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data.dart' show allCities, listingCategories, listingsStore;
import '../my_listings_screen.dart' show myRealListings;
import '../strings.dart';

/// AI कमरे पर कौन सा काम सुझा रहा है
enum AiAction { hide, extend, relist }

/// AI ने किसी कमरे पर काम का सुझाव दिया है; काम तभी होता है जब उपयोगकर्ता "हाँ" दबाए
enum AiProposalState { pending, working, done, cancelled, error }

/// "अपने शब्दों में खोज": AI ने फ़िल्टर बनाया; यूज़र "खोज दिखाओ" दबाए तभी खोज स्क्रीन पर लगता है
class AiSearch {
  final String? city;
  final String? kind;
  final int? minRent;
  final int? maxRent;
  final int? rooms;
  const AiSearch({this.city, this.kind, this.minRent, this.maxRent, this.rooms});

  /// सर्वर से आया हो तो भी ऐप अपनी तरफ से जाँचती है: सिर्फ ऐप के असली शहर/श्रेणी, फ़िल्टर के स्लाइडर की सीमा (1000-25000, 500 के कदम)
  static AiSearch? fromJson(Object? v) {
    if (v is! Map) return null;
    final city = '${v['city'] ?? ''}';
    final kind = '${v['kind'] ?? ''}';
    int? money(Object? x) {
      final n = x is num ? x.round() : int.tryParse('${x ?? ''}');
      if (n == null) return null;
      return ((n / 500).round() * 500).clamp(1000, 25000).toInt();
    }

    var lo = money(v['min_rent']);
    var hi = money(v['max_rent']);
    if (lo != null && hi != null && lo > hi) {
      final x = lo;
      lo = hi;
      hi = x;
    }
    final r = v['rooms'];
    final rooms = (r is num && r.toInt() >= 1 && r.toInt() <= 4) ? r.toInt() : null;
    final s = AiSearch(
      city: allCities.contains(city) ? city : null,
      kind: listingCategories.any((c) => c.code == kind) ? kind : null,
      minRent: (lo != null && lo > 1000) ? lo : null,
      maxRent: (hi != null && hi < 25000) ? hi : null,
      rooms: rooms,
    );
    final empty = s.city == null &&
        s.kind == null &&
        s.minRent == null &&
        s.maxRent == null &&
        s.rooms == null;
    return empty ? null : s;
  }
}

class AiProposal {
  final String listingId;
  final String title;
  final AiAction action;
  AiProposalState state = AiProposalState.pending;
  AiProposal(this.listingId, this.title, this.action);

  static AiAction actionFrom(Object? v) {
    switch ('$v') {
      case 'extend':
        return AiAction.extend;
      case 'relist':
        return AiAction.relist;
      default:
        return AiAction.hide;
    }
  }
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

  /// हो तो संदेश के नीचे "खोज दिखाओ" बटन दिखता है
  final AiSearch? search;

  /// हो तो संदेश के नीचे लिखा हुआ विवरण और "कॉपी करें" बटन दिखता है
  final String? description;
  const AiMsg(this.fromUser, this.text,
      {this.isError = false,
      this.audio,
      this.local = false,
      this.proposal,
      this.search,
      this.description});
}

/// Mitra AI की चैट (सिर्फ फोन की मेमोरी में; ऐप बंद होते ही मिट जाती है)
class AiGuideChat extends ChangeNotifier {
  AiGuideChat._();
  static final AiGuideChat instance = AiGuideChat._();

  /// सर्वर भी यही सीमा लगाता है (supabase/functions/ai-guide MAX_MESSAGE)
  static const int maxChars = 500;

  final List<AiMsg> messages = <AiMsg>[];
  bool sending = false;
  bool _busy = false; // कोई काम (छिपाना/बढ़ाना/फिर से लिस्ट) चल रहा है

  /// तय सवाल का रिकॉर्ड किया हुआ जवाब: सवाल और जवाब दोनों चैट में जुड़ते हैं, AI/इंटरनेट नहीं लगता
  void addLocalAnswer(String question, String answer, String audio) {
    if (sending || _busy) return;
    messages.add(AiMsg(true, question, local: true));
    messages.add(AiMsg(false, answer, audio: audio, local: true));
    notifyListeners();
  }

  void clear() {
    if (sending || _busy) return;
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
        // लिखा हुआ विवरण भी इतिहास में जाए, ताकि "इसे छोटा करो" जैसी बात AI समझे
        'text': m.description == null ? m.text : '${m.text}\n${m.description}',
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
        final search = (d is Map) ? AiSearch.fromJson(d['search']) : null;
        final desc = (d is Map) ? '${d['description'] ?? ''}'.trim() : '';
        final pr = (d is Map) ? d['proposal'] : null;
        final id = (pr is Map) ? '${pr['listing_id'] ?? ''}'.trim() : '';
        if (id.isNotEmpty) {
          messages.add(AiMsg(false, reply,
              proposal: AiProposal(id, '${(pr as Map)['title'] ?? ''}',
                  AiProposal.actionFrom((pr as Map)['action']))));
        } else {
          messages.add(AiMsg(false, reply,
              search: search, description: desc.isEmpty ? null : desc));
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

  /// उपयोगकर्ता ने "हाँ" दबाया: वही मौजूदा RPC चलते हैं जो Profile > मेरी लिस्टिंग के बटन चलाते हैं
  Future<void> confirmAction(AiProposal p) async {
    if (p.state != AiProposalState.pending || _busy) return;
    _busy = true;
    p.state = AiProposalState.working;
    notifyListeners();
    var ok = false;
    try {
      final c = Supabase.instance.client;
      switch (p.action) {
        case AiAction.hide:
          await c.rpc('set_listing_rental_status',
              params: <String, dynamic>{'p_listing': p.listingId, 'p_rented': true});
          break;
        case AiAction.relist:
          await c.rpc('set_listing_rental_status',
              params: <String, dynamic>{'p_listing': p.listingId, 'p_rented': false});
          break;
        case AiAction.extend:
          await c.rpc('confirm_listing_available',
              params: <String, dynamic>{'p_listing': p.listingId});
          break;
      }
      ok = true;
    } on PostgrestException catch (e) {
      debugPrint('ai action failed: ${e.code}');
    } catch (e) {
      debugPrint('ai action failed: $e');
    }
    if (ok) {
      p.state = AiProposalState.done;
      try {
        await myRealListings.load();
        await listingsStore.load();
      } catch (_) {}
      messages.add(AiMsg(false, _doneText(p.action), local: true));
    } else {
      p.state = AiProposalState.error;
      messages.add(AiMsg(false, _failText(p.action), isError: true, local: true));
    }
    _busy = false;
    notifyListeners();
  }

  /// "नहीं" दबाया: कुछ नहीं बदलता
  void cancelAction(AiProposal p) {
    if (p.state != AiProposalState.pending || _busy) return;
    p.state = AiProposalState.cancelled;
    messages.add(AiMsg(
        false,
        t('ठीक है, कमरा वैसा ही रहेगा।', 'Okay, the room stays as it is.'),
        local: true));
    notifyListeners();
  }

  static String _doneText(AiAction a) {
    switch (a) {
      case AiAction.extend:
        return t('हो गया। यह कमरा 15 दिन और सक्रिय रहेगा।',
            'Done. This room stays active for 15 more days.');
      case AiAction.relist:
        return t('हो गया। कमरा एडमिन की मंज़ूरी के लिए भेज दिया गया है। मंज़ूरी मिलने तक यह सबको नहीं दिखेगा।',
            'Done. The room was sent for admin approval. It will not show to everyone until it is approved.');
      case AiAction.hide:
        return t('हो गया। यह कमरा अब सबको नहीं दिखेगा। दोबारा दिखाने के लिए Profile > मेरी लिस्टिंग में "फिर से लिस्ट करें" दबाएँ (एडमिन की मंज़ूरी लगेगी)।',
            'Done. This room is no longer shown to everyone. To show it again, tap "List again" in Profile > My listings (admin approval is needed).');
    }
  }

  static String _failText(AiAction a) {
    switch (a) {
      case AiAction.extend:
        return t('कमरे की अवधि नहीं बढ़ सकी। इंटरनेट जाँचें और फिर कोशिश करें, या Profile > मेरी लिस्टिंग > "अभी खाली है (सक्रिय रखें)" दबाएँ।',
            'Could not extend the room. Check your internet and try again, or tap "Abhi Khali Hai (Keep Active)" in Profile > My listings.');
      case AiAction.relist:
        return t('कमरा फिर से लिस्ट नहीं हो सका। इंटरनेट जाँचें और फिर कोशिश करें, या Profile > मेरी लिस्टिंग > "फिर से लिस्ट करें" दबाएँ।',
            'Could not list the room again. Check your internet and try again, or tap "List again" in Profile > My listings.');
      case AiAction.hide:
        return t('कमरा छिपा नहीं सका। इंटरनेट जाँचें और फिर कोशिश करें, या Profile > मेरी लिस्टिंग > "किराये पर चढ़ गया" दबाएँ।',
            'Could not hide the room. Check your internet and try again, or tap "Rent pe Lag Gaya (Hide)" in Profile > My listings.');
    }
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
