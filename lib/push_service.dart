import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart';
import 'detail_screen.dart' show DetailScreen;
import 'strings.dart';

/// पूरे ऐप का Navigator (push दबाने पर सीधे कमरे का पेज खोलने के लिए)
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

/// फोन पर असली (push) नोटिफिकेशन: ऐप बंद हो तब भी आता है।
/// यह फोन का टोकन और चुना हुआ शहर सर्वर में रखता है (सिर्फ register_device फ़ंक्शन से)।
/// कोई भी गड़बड़ हो तो ऐप चलता रहता है, बस push नहीं आएगा।
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _started = false;
  String? _token;
  String? _lastSent;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      await Firebase.initializeApp();
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      _token = await fm.getToken();
      fm.onTokenRefresh.listen((t) {
        _token = t;
        sync();
      });
      appState.addListener(sync);
      AppLang.notifier.addListener(sync);
      Supabase.instance.client.auth.onAuthStateChange.listen((_) => sync());
      // नोटिफिकेशन दबाने पर कमरे का पेज खोलो (ऐप बंद या बैकग्राउंड, दोनों में)
      FirebaseMessaging.onMessageOpenedApp.listen(_onTap);
      final first = await fm.getInitialMessage();
      if (first != null) _onTap(first);
      await sync();
    } catch (e) {
      debugPrint('Push start failed: $e');
    }
  }

  /// नए कमरे वाला नोटिफिकेशन (alert_match / new_room) दबाया गया -> उस कमरे का पेज खोलो
  void _onTap(RemoteMessage m) {
    final kind = m.data['kind']?.toString();
    if (kind != 'alert_match' && kind != 'new_room') return;
    final id = (m.data['room_id'] ?? m.data['listing_id'])?.toString() ?? '';
    if (id.isEmpty) return;
    _openRoom(id);
  }

  Listing? _find(String id) {
    for (final l in listingsStore.items) {
      if (l.id == id) return l;
    }
    return null;
  }

  Future<void> _openRoom(String id) async {
    try {
      // कमरों की लिस्ट अभी लोड हो रही हो तो थोड़ा रुको
      for (var i = 0; i < 20 && listingsStore.loading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      var l = _find(id);
      if (l == null) {
        await listingsStore.load();
        l = _find(id);
      }
      final nav = rootNavigatorKey.currentState;
      if (l == null || nav == null) return;
      final room = l;
      nav.push(
        MaterialPageRoute<void>(builder: (_) => DetailScreen(listing: room)),
      );
    } catch (e) {
      debugPrint('Open room from push failed: $e');
    }
  }

  /// टोकन + शहर + भाषा सर्वर पर भेजो (बदलने पर ही)
  Future<void> sync() async {
    try {
      final token = _token;
      final user = Supabase.instance.client.auth.currentUser;
      if (token == null || user == null) return;
      final lang = AppLang.isHindi ? 'hi' : 'en';
      final key = '${user.id}|$token|${appState.city}|$lang';
      if (key == _lastSent) return;
      await Supabase.instance.client.rpc('register_device', params: {
        'p_token': token,
        'p_city': appState.city,
        'p_lang': lang,
      });
      _lastSent = key;
    } catch (e) {
      debugPrint('Push sync failed: $e');
    }
  }

  /// लॉग-आउट पर: इस फोन का टोकन सर्वर से हटाओ ताकि पुराने अकाउंट के push न आएँ
  Future<void> unregister() async {
    try {
      final token = _token;
      if (token == null) return;
      await Supabase.instance.client
          .rpc('unregister_device', params: {'p_token': token});
      _lastSent = null;
    } catch (e) {
      debugPrint('Push unregister failed: $e');
    }
  }

  /// एडमिन के कमरा मंज़ूर करने पर: उस शहर के यूज़र्स को push भेजवाओ
  static Future<void> notifyNewRoom(String listingId) async {
    try {
      await Supabase.instance.client.functions
          .invoke('push-new-room', body: {'listing_id': listingId});
    } catch (e) {
      debugPrint('notifyNewRoom failed: $e');
    }
  }
}
