import 'package:flutter/material.dart';

import 'alert_service.dart';
import 'data.dart';
import 'strings.dart';
import 'theme.dart';

/// मेरे अलर्ट: सेव किए अलर्ट की लिस्ट। हर अलर्ट चालू/बंद हो सकता है और हटाया जा सकता है।
class MyAlertsScreen extends StatefulWidget {
  const MyAlertsScreen({super.key});

  @override
  State<MyAlertsScreen> createState() => _MyAlertsScreenState();
}

class _MyAlertsScreenState extends State<MyAlertsScreen> {
  List<RoomAlert> _alerts = <RoomAlert>[];
  bool _loading = true;
  bool _error = false;
  final Set<String> _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!AlertService.signedIn) {
      setState(() {
        _loading = false;
        _error = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final list = await AlertService.list();
      if (!mounted) return;
      setState(() {
        _alerts = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  Future<void> _toggle(RoomAlert a, bool value) async {
    if (_busy.contains(a.id)) return;
    setState(() {
      _busy.add(a.id);
      a.isActive = value;
    });
    try {
      await AlertService.setActive(a.id, value);
    } catch (_) {
      if (mounted) {
        setState(() => a.isActive = !value);
        showMsg(context,
            t('बदलाव सेव नहीं हो सका, फिर कोशिश करें', 'Could not save, try again'));
      }
    }
    if (mounted) setState(() => _busy.remove(a.id));
  }

  Future<void> _delete(RoomAlert a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(t('अलर्ट हटाएँ?', 'Delete alert?')),
        content: Text(
          t('इसके बाद इस जगह नया कमरा आने पर नोटिफिकेशन नहीं आएगा।',
              'You will no longer be notified about new rooms for this alert.'),
          style: const TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t('रहने दें', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t('हटाएँ', 'Delete'),
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AlertService.delete(a.id);
      if (!mounted) return;
      setState(() => _alerts.removeWhere((x) => x.id == a.id));
    } catch (_) {
      if (mounted) {
        showMsg(context,
            t('अलर्ट हट नहीं सका, फिर कोशिश करें', 'Could not delete, try again'));
      }
    }
  }

  String _title(RoomAlert a) {
    final city = cityName(a.city);
    return a.area == null ? city : '$city · ${a.area}';
  }

  String _subtitle(RoomAlert a) {
    final rent = a.maxRent == null
        ? t('कोई भी किराया', 'Any rent')
        : t('₹${inr(a.maxRent!)} तक', 'Up to ₹${inr(a.maxRent!)}');
    final type = a.roomType == null
        ? t('कोई भी प्रकार', 'Any type')
        : categoryLabel(a.roomType!);
    return '$rent  •  $type';
  }

  Widget _card(RoomAlert a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: a.isActive ? AppColors.tint : AppColors.border,
              shape: BoxShape.circle,
            ),
            child: Icon(
              a.isActive
                  ? Icons.notifications_active
                  : Icons.notifications_off_outlined,
              size: 22,
              color: a.isActive ? AppColors.primary : AppColors.muted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title(a),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text),
                ),
                const SizedBox(height: 3),
                Text(
                  _subtitle(a),
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Switch(
            value: a.isActive,
            onChanged: _busy.contains(a.id) ? null : (v) => _toggle(a, v),
          ),
          IconButton(
            tooltip: t('हटाएँ', 'Delete'),
            onPressed: () => _delete(a),
            icon: Icon(Icons.delete_outline, color: AppColors.danger),
          ),
        ],
      ),
    );
  }

  Widget _message(IconData icon, String title, String sub, {Widget? action}) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(28, 70, 28, 28),
      children: [
        Icon(icon, size: 56, color: AppColors.primary),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.text),
        ),
        const SizedBox(height: 8),
        Text(
          sub,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.muted),
        ),
        if (action != null) ...[
          const SizedBox(height: 14),
          Center(child: action),
        ],
      ],
    );
  }

  Widget _body() {
    if (!AlertService.signedIn) {
      return _message(
        Icons.lock_outline,
        t('पहले लॉगिन करें', 'Please log in first'),
        t('अलर्ट देखने और लगाने के लिए Google से लॉगिन ज़रूरी है।',
            'You need to log in with Google to set and see alerts.'),
      );
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error) {
      return _message(
        Icons.wifi_off,
        t('अलर्ट लोड नहीं हो सके', 'Could not load alerts'),
        t('इंटरनेट जाँचकर फिर कोशिश करें।', 'Check your internet and try again.'),
        action: TextButton(
          onPressed: _load,
          child: Text(t('फिर कोशिश करें', 'Try again')),
        ),
      );
    }
    if (_alerts.isEmpty) {
      return _message(
        Icons.notifications_none,
        t('अभी कोई अलर्ट नहीं है', 'No alerts yet'),
        t('खोज (Search) में फ़िल्टर चुनकर "अलर्ट लगाओ" दबाएँ। नया कमरा आते ही आपको नोटिफिकेशन मिलेगा।',
            'In Search, pick your filters and tap "Set alert". You will be notified as soon as a matching room is live.'),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Text(
          t('जैसे ही इन जैसा कोई नया कमरा मंज़ूर होकर लाइव होगा, आपको नोटिफिकेशन मिलेगा।',
              'You will get a notification as soon as a matching new room goes live.'),
          style: TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        for (final a in _alerts) _card(a),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) => Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: Text(t('मेरे अलर्ट', 'My alerts')),
        ),
        body: RefreshIndicator(onRefresh: _load, child: _body()),
      ),
    );
  }
}
