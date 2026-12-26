import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart';
import 'roommate_form_screen.dart';
import 'roommate_service.dart';
import 'roommate_widgets.dart';
import 'strings.dart';
import 'theme.dart';

/// किसी की (या अपनी) रूममेट प्रोफाइल का पूरा ब्योरा।
/// दूसरों की प्रोफाइल पर: WhatsApp / कॉल और रिपोर्ट। अपनी पर: बदलना, रोकना, बढ़ाना, हटाना।
class RoommateDetailScreen extends StatefulWidget {
  final RoommateProfile profile;
  const RoommateDetailScreen({super.key, required this.profile});

  @override
  State<RoommateDetailScreen> createState() => _RoommateDetailScreenState();
}

class _RoommateDetailScreenState extends State<RoommateDetailScreen> {
  late RoommateProfile _p;
  ({String phone, String whatsapp})? _myContact;
  bool _busy = false;

  bool get _mine => _p.isMine;

  @override
  void initState() {
    super.initState();
    _p = widget.profile;
    if (_mine) _loadMine();
  }

  Future<void> _loadMine() async {
    try {
      final fresh = await RoommateService.mine();
      final c = fresh == null ? null : await RoommateService.myContact(fresh.id);
      if (!mounted) return;
      setState(() {
        if (fresh != null) _p = fresh;
        _myContact = c;
      });
    } catch (_) {}
  }

  // ----------------------------------------------------------- संपर्क

  Future<void> _contact({required bool whatsapp}) async {
    if (_busy) return;
    setState(() => _busy = true);
    ({String name, String phone, String whatsapp})? c;
    try {
      c = await RoommateService.contactOf(_p.id);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showMsg(
            context,
            t('नंबर नहीं मिल सका। इंटरनेट जाँचकर फिर कोशिश करें',
                'Could not get the number. Check your internet and try again'));
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (c == null) {
      showMsg(
          context,
          t('यह प्रोफाइल अभी चालू नहीं है या संपर्क जानकारी नहीं मिली',
              'This profile is not active right now or contact details were not found'));
      return;
    }
    final phone = roommateLast10(c.phone);
    final wa = roommateLast10(c.whatsapp);
    final number = whatsapp ? (wa.isNotEmpty ? wa : phone) : phone;
    if (number.length != 10) {
      showMsg(context,
          t('इन्होंने अभी नंबर नहीं दिया है', 'No number has been provided yet'));
      return;
    }
    final name = c.name.isEmpty ? _p.fullName : c.name;
    final Uri uri;
    if (whatsapp) {
      final text = Uri.encodeComponent(t(
          'नमस्ते $name, मैंने RoomMitra पर आपकी रूममेट प्रोफाइल देखी है। क्या आप अभी भी रूममेट ढूँढ रहे हैं?',
          'Hello $name, I saw your roommate profile on RoomMitra. Are you still looking for a roommate?'));
      uri = Uri.parse('https://wa.me/91$number?text=$text');
    } else {
      uri = Uri.parse('tel:+91$number');
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) _openFailed(whatsapp);
    } catch (_) {
      if (mounted) _openFailed(whatsapp);
    }
  }

  void _openFailed(bool whatsapp) {
    showMsg(
        context,
        whatsapp
            ? t('WhatsApp नहीं खुल सका', 'Could not open WhatsApp')
            : t('फोन ऐप नहीं खुल सका', 'Could not open the phone app'));
  }

  // ----------------------------------------------------------- रिपोर्ट

  static const List<List<String>> _reasons = [
    ['fake_profile', 'फर्जी / नकली प्रोफाइल', 'Fake profile'],
    ['inappropriate', 'आपत्तिजनक फोटो या बातें', 'Inappropriate content'],
    ['scam', 'पैसे माँग रहा है / धोखाधड़ी', 'Scam / asking for money'],
    ['harassment', 'परेशान कर रहा है', 'Harassment'],
    ['other', 'कुछ और', 'Something else'],
  ];

  Future<void> _report() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(t('रिपोर्ट का कारण चुनें', 'Why are you reporting?'),
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text)),
              ),
            ),
            for (final r in _reasons)
              ListTile(
                leading: Icon(Icons.flag_outlined, color: AppColors.danger),
                title: Text(t(r[1], r[2])),
                onTap: () => Navigator.of(ctx).pop(r[0]),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    final res = await RoommateService.report(_p.id, reason, '');
    if (!mounted) return;
    switch (res) {
      case ReportResult.sent:
        showMsg(
            context,
            t('रिपोर्ट मिल गई। धन्यवाद, हम जाँच करेंगे',
                'Report received. Thank you, we will review it'));
        break;
      case ReportResult.duplicate:
        showMsg(context,
            t('आप इसे पहले रिपोर्ट कर चुके हैं', 'You have already reported this'));
        break;
      case ReportResult.failed:
        showMsg(context,
            t('रिपोर्ट नहीं जा सकी, फिर कोशिश करें', 'Could not send, try again'));
        break;
    }
  }

  // ----------------------------------------------------------- अपनी प्रोफाइल

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
          builder: (_) => RoommateFormScreen(existing: _p)),
    );
    if (saved == true) await _loadMine();
  }

  Future<void> _setActive(bool active) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await RoommateService.setActive(active);
      await _loadMine();
      if (!mounted) return;
      showMsg(
          context,
          active
              ? t('प्रोफाइल चालू है, 30 दिन के लिए बढ़ गई',
                  'Profile is live, extended for 30 days')
              : t('प्रोफाइल रोक दी गई, अब दूसरों को नहीं दिखेगी',
                  'Profile paused, others cannot see it now'));
    } catch (e) {
      if (mounted) showMsg(context, roommateErrorText(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(t('प्रोफाइल हटाएँ?', 'Delete profile?')),
        content: Text(
          t('आपकी रूममेट प्रोफाइल, फोटो और संपर्क नंबर हमेशा के लिए हट जाएँगे।',
              'Your roommate profile, photo and contact numbers will be deleted permanently.'),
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
    setState(() => _busy = true);
    try {
      await RoommateService.deleteMine(_p);
      if (!mounted) return;
      showMsg(context, t('प्रोफाइल हटा दी गई', 'Profile deleted'));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMsg(
          context,
          t('प्रोफाइल हट नहीं सकी, फिर कोशिश करें',
              'Could not delete, please try again'));
    }
  }

  // ----------------------------------------------------------- हिस्से

  Widget _row(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 1),
                Text(value,
                    style: TextStyle(
                        fontSize: 14.5,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  Widget _statusCard() {
    String status;
    IconData icon;
    Color color;
    if (_p.moderationHidden) {
      status = t('रिपोर्ट के कारण आपकी प्रोफाइल छिपा दी गई है। मदद के लिए roommitara@gmail.com पर लिखें।',
          'Your profile was hidden after reports. Write to roommitara@gmail.com for help.');
      icon = Icons.visibility_off_outlined;
      color = AppColors.danger;
    } else if (_p.isExpired) {
      status = t('अवधि पूरी हो गई, इसलिए दूसरों को नहीं दिख रही। फिर चालू करें।',
          'Expired, so others cannot see it. Renew it to show again.');
      icon = Icons.history;
      color = AppColors.danger;
    } else if (!_p.isActive) {
      status = t('रुकी हुई है, दूसरों को नहीं दिख रही।',
          'Paused, others cannot see it.');
      icon = Icons.pause_circle_outline;
      color = AppColors.muted;
    } else {
      status = t('चालू है, ${roommateDate(_p.expiresAt)} तक सबको दिखेगी।',
          'Live, visible to everyone until ${roommateDate(_p.expiresAt)}.');
      icon = Icons.check_circle_outline;
      color = AppColors.primary;
    }
    final live = _p.isLive;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.tint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(status,
                    style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: color)),
              ),
            ],
          ),
          if (!_p.moderationHidden) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (live)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _setActive(false),
                    icon: const Icon(Icons.pause, size: 18),
                    label: Text(t('रोकें', 'Pause')),
                  ),
                ElevatedButton.icon(
                  onPressed: _busy ? null : () => _setActive(true),
                  icon: Icon(live ? Icons.update : Icons.play_arrow, size: 18),
                  label: Text(live
                      ? t('30 दिन बढ़ाएँ', 'Extend 30 days')
                      : t('फिर चालू करें', 'Resume')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _header() {
    return Column(
      children: [
        RoommateAvatar(url: _p.photoUrl, name: _p.fullName, size: 104),
        const SizedBox(height: 10),
        Text(
          '${_p.fullName}, ${_p.age}',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: AppColors.text),
        ),
        const SizedBox(height: 2),
        Text(_p.occupation,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppColors.muted)),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            RoommateTag(sharingShort(_p.sharingType), strong: true),
            RoommateTag(roommateGenderLabel(_p.gender)),
            RoommateTag(roommateBudget(_p.budget)),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _bottomBar() {
    final pad = EdgeInsets.fromLTRB(
        16, 10, 16, 10 + MediaQuery.of(context).padding.bottom);
    const shadow = BoxDecoration(
      color: Colors.white,
      boxShadow: [
        BoxShadow(
            color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2)),
      ],
    );
    if (_mine) {
      return Container(
        padding: pad,
        decoration: shadow,
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _delete,
                  icon: Icon(Icons.delete_outline, color: AppColors.danger),
                  label: Text(t('हटाएँ', 'Delete'),
                      style: TextStyle(color: AppColors.danger)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.danger),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _busy ? null : _edit,
                  icon: const Icon(Icons.edit, size: 20),
                  label: Text(t('प्रोफाइल बदलें', 'Edit profile')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: pad,
      decoration: shadow,
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _contact(whatsapp: false),
                icon: Icon(Icons.call, color: AppColors.primary, size: 20),
                label: Text(t('कॉल करें', 'Call'),
                    style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _busy ? null : () => _contact(whatsapp: true),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : const Icon(Icons.chat, size: 20),
                label: Text(t('WhatsApp पर संपर्क करें', 'Contact on WhatsApp')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1FA855),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFF1FA855),
                  disabledForegroundColor: Colors.white70,
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _p.preferences;
    return ValueListenableBuilder<String>(
      valueListenable: AppLang.notifier,
      builder: (context, lang, _) => Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: Text(_mine
              ? t('मेरी रूममेट प्रोफाइल', 'My roommate profile')
              : t('रूममेट प्रोफाइल', 'Roommate profile')),
          actions: [
            if (!_mine)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'report') _report();
                },
                itemBuilder: (_) => [
                  PopupMenuItem<String>(
                    value: 'report',
                    child: Text(t('रिपोर्ट करें', 'Report this profile')),
                  ),
                ],
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          children: [
            _header(),
            if (_mine) _statusCard(),
            _box(Column(
              children: [
                _row(Icons.groups_outlined, t('क्या चाहिए', 'Looking for'),
                    sharingLabel(_p.sharingType)),
                _row(Icons.place_outlined, t('पसंदीदा जगह', 'Preferred location'),
                    _p.place),
                _row(Icons.currency_rupee, t('मासिक बजट', 'Monthly budget'),
                    roommateBudget(_p.budget)),
                _row(Icons.event_outlined, t('आने की तारीख', 'Move-in date'),
                    roommateDate(_p.moveIn)),
                _row(Icons.wc, t('कैसा रूममेट चाहिए', 'Prefers roommate'),
                    roommatePrefGenderLabel(_p.prefGender)),
              ],
            )),
            if (_p.about.isNotEmpty)
              _box(Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('अपने बारे में', 'About'),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark)),
                    const SizedBox(height: 6),
                    Text(_p.about,
                        style: TextStyle(
                            fontSize: 14.5,
                            height: 1.5,
                            color: AppColors.text)),
                  ],
                ),
              )),
            if (prefs.isNotEmpty)
              _box(Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('आदतें और पसंद', 'Habits and preferences'),
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in prefs) RoommateTag(roommatePrefLabel(c)),
                      ],
                    ),
                  ],
                ),
              )),
            if (_mine && _myContact != null)
              _box(Column(
                children: [
                  _row(Icons.phone_outlined, t('आपका मोबाइल नंबर', 'Your mobile number'),
                      _myContact!.phone),
                  _row(
                      Icons.chat_outlined,
                      t('आपका WhatsApp नंबर', 'Your WhatsApp number'),
                      _myContact!.whatsapp.isEmpty
                          ? t('वही जो मोबाइल नंबर है', 'Same as mobile number')
                          : _myContact!.whatsapp),
                ],
              )),
            if (!_mine)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  t('सावधानी: मिलने से पहले फोन पर बात कर लें, और किसी को एडवांस पैसे न भेजें।',
                      'Safety: talk on the phone before meeting, and never send advance money to anyone.'),
                  style: TextStyle(
                      fontSize: 12.5, height: 1.4, color: AppColors.muted),
                ),
              ),
          ],
        ),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }
}
