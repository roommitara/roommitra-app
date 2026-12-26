import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'area_picker.dart';
import 'data.dart';
import 'roommate_service.dart';
import 'roommate_widgets.dart';
import 'strings.dart';
import 'theme.dart';

/// रूममेट प्रोफाइल बनाना / बदलना। existing देने पर बदलने का फॉर्म खुलता है।
/// सेव सफल होने पर true के साथ वापस जाता है।
class RoommateFormScreen extends StatefulWidget {
  final RoommateProfile? existing;
  const RoommateFormScreen({super.key, this.existing});

  @override
  State<RoommateFormScreen> createState() => _RoommateFormScreenState();
}

class _RoommateFormScreenState extends State<RoommateFormScreen> {
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _occupation = TextEditingController();
  final _budget = TextEditingController();
  final _about = TextEditingController();
  final _phone = TextEditingController();
  final _wa = TextEditingController();

  String? _sharing;
  String? _gender;
  String _prefGender = 'any';
  final Set<String> _prefs = <String>{};
  String _city = 'Nahan';
  String _area = '';
  DateTime _moveIn = _today().add(const Duration(days: 7));

  // फोटो: पुरानी (सर्वर पर) या नई चुनी हुई
  String _photoPath = '';
  String _photoUrl = '';
  XFile? _newPhoto;
  Uint8List? _newPhotoBytes;

  bool _submitting = false;
  bool _submitted = false;

  bool get _editing => widget.existing != null;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = e.fullName;
      _age.text = e.age.toString();
      _occupation.text = e.occupation;
      _budget.text = e.budget.toString();
      _about.text = e.about;
      _sharing = e.sharingType;
      _gender = e.gender;
      _prefGender = e.prefGender;
      _prefs.addAll(e.preferences);
      _city = e.city;
      _area = e.area;
      _moveIn = e.moveIn;
      _photoPath = e.photoPath;
      _photoUrl = e.photoUrl;
      _loadContact(e.id);
    } else {
      _prefill();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _occupation.dispose();
    _budget.dispose();
    _about.dispose();
    _phone.dispose();
    _wa.dispose();
    super.dispose();
  }

  Future<void> _loadContact(String profileId) async {
    try {
      final c = await RoommateService.myContact(profileId);
      if (c == null || !mounted) return;
      setState(() {
        _phone.text = c.phone;
        _wa.text = c.whatsapp;
      });
    } catch (_) {}
  }

  /// नई प्रोफाइल में नाम और (अगर पहले कमरा डाला हो तो) नंबर पहले से भर दो
  Future<void> _prefill() async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    try {
      final row = await db
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();
      var n = (row?['full_name'] ?? '').toString().trim();
      if (n.isEmpty) {
        n = (user.userMetadata?['full_name'] ??
                user.userMetadata?['name'] ??
                '')
            .toString()
            .trim();
      }
      if (mounted && n.isNotEmpty && _name.text.isEmpty) {
        setState(() => _name.text = n);
      }
    } catch (_) {}
    try {
      final rows = await db
          .from('room_listing_private')
          .select('owner_contact_phone, owner_whatsapp')
          .eq('owner_id', user.id)
          .limit(1);
      if (rows.isNotEmpty && mounted) {
        final p = roommateLast10((rows.first['owner_contact_phone'] ?? '').toString());
        final w = roommateLast10((rows.first['owner_whatsapp'] ?? '').toString());
        setState(() {
          if (_phone.text.isEmpty) _phone.text = p;
          if (_wa.text.isEmpty) _wa.text = w;
        });
      }
    } catch (_) {}
  }

  // ----------------------------------------------------------- जाँच

  int? get _ageVal => int.tryParse(_age.text.trim());
  int? get _budgetVal => int.tryParse(_budget.text.trim());
  bool get _phoneOk =>
      RegExp(r'^[6-9][0-9]{9}$').hasMatch(roommateLast10(_phone.text));
  bool get _waOk =>
      _wa.text.trim().isEmpty ||
      RegExp(r'^[6-9][0-9]{9}$').hasMatch(roommateLast10(_wa.text));

  String? _errSharing() => _sharing == null
      ? t('ज़रूरी: कोई एक चुनें', 'Required: choose one')
      : null;
  String? _errName() {
    final n = _name.text.trim().length;
    return (n < 2 || n > 60)
        ? t('नाम 2 से 60 अक्षर का लिखें', 'Enter a name (2 to 60 characters)')
        : null;
  }

  String? _errAge() {
    final a = _ageVal;
    return (a == null || a < 18 || a > 80)
        ? t('उम्र 18 से 80 के बीच लिखें', 'Enter an age between 18 and 80')
        : null;
  }

  String? _errGender() =>
      _gender == null ? t('ज़रूरी: कोई एक चुनें', 'Required: choose one') : null;
  String? _errOccupation() {
    final n = _occupation.text.trim().length;
    return (n < 2 || n > 60)
        ? t('काम / पेशा लिखें (जैसे विद्यार्थी)', 'Enter your occupation (e.g. Student)')
        : null;
  }

  String? _errBudget() {
    final b = _budgetVal;
    return (b == null || b < 500 || b > 100000)
        ? t('बजट ₹500 से ₹1,00,000 के बीच लिखें',
            'Enter a budget between ₹500 and ₹1,00,000')
        : null;
  }

  String? _errMoveIn() {
    final today = _today();
    final d = DateTime(_moveIn.year, _moveIn.month, _moveIn.day);
    if (d.isBefore(today) || d.isAfter(today.add(const Duration(days: 365)))) {
      return t('तारीख आज से अगले 1 साल के बीच की चुनें',
          'Choose a date between today and one year from now');
    }
    return null;
  }

  String? _errPhone() => _phoneOk
      ? null
      : t('10 अंकों का सही मोबाइल नंबर लिखें',
          'Enter a valid 10-digit mobile number');
  String? _errWa() => _waOk
      ? null
      : t('WhatsApp नंबर 10 अंकों का सही लिखें',
          'Enter a valid 10-digit WhatsApp number');

  bool get _hasErrors =>
      _errSharing() != null ||
      _errName() != null ||
      _errAge() != null ||
      _errGender() != null ||
      _errOccupation() != null ||
      _errBudget() != null ||
      _errMoveIn() != null ||
      _errPhone() != null ||
      _errWa() != null;

  // ----------------------------------------------------------- काम

  Future<void> _pickPhoto() async {
    final hasPhoto = _newPhoto != null || (_photoPath.isNotEmpty && _photoUrl.isNotEmpty);
    final choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.photo_library, color: AppColors.primary),
              title: Text(t('गैलरी से चुनें', 'Choose from gallery')),
              onTap: () => Navigator.of(ctx).pop('gallery'),
            ),
            ListTile(
              leading: Icon(Icons.photo_camera, color: AppColors.primary),
              title: Text(t('कैमरे से खींचें', 'Take a photo')),
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
            if (hasPhoto)
              ListTile(
                leading: Icon(Icons.delete_outline, color: AppColors.danger),
                title: Text(t('फोटो हटाएँ', 'Remove photo'),
                    style: TextStyle(color: AppColors.danger)),
                onTap: () => Navigator.of(ctx).pop('remove'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') {
      setState(() {
        _newPhoto = null;
        _newPhotoBytes = null;
        _photoPath = '';
        _photoUrl = '';
      });
      return;
    }
    try {
      final file = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _newPhoto = file;
        _newPhotoBytes = bytes;
      });
    } catch (_) {
      if (mounted) {
        showMsg(context,
            t('फोटो नहीं मिल सकी, फिर कोशिश करें', 'Could not get the photo, try again'));
      }
    }
  }

  Future<void> _pickDate() async {
    final today = _today();
    final first = today;
    final last = today.add(const Duration(days: 365));
    var initial = DateTime(_moveIn.year, _moveIn.month, _moveIn.day);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (d != null && mounted) setState(() => _moveIn = d);
  }

  Future<void> _pickArea() async {
    final a = await showAreaPicker(context, _city);
    if (a != null && mounted) setState(() => _area = a);
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    if (_hasErrors) {
      showMsg(context,
          t('लाल निशान वाली जानकारी ठीक करें', 'Please fix the fields marked in red'));
      return;
    }
    setState(() => _submitting = true);
    String? uploaded;
    try {
      String? finalPath = _photoPath.isEmpty ? null : _photoPath;
      if (_newPhoto != null) {
        uploaded = await RoommateService.uploadPhoto(_newPhoto!);
        finalPath = uploaded;
      }
      await RoommateService.save(
        fullName: _name.text.trim(),
        photoPath: finalPath,
        age: _ageVal!,
        gender: _gender!,
        occupation: _occupation.text.trim(),
        city: _city,
        area: _area,
        budget: _budgetVal!,
        sharingType: _sharing!,
        prefGender: _prefGender,
        preferences: _prefs.toList(),
        about: _about.text.trim(),
        moveIn: _moveIn,
        phone: roommateLast10(_phone.text),
        whatsapp: roommateLast10(_wa.text),
      );
      final old = widget.existing?.photoPath ?? '';
      if (old.isNotEmpty && old != finalPath) {
        await RoommateService.removePhoto(old);
      }
      if (!mounted) return;
      showMsg(
          context,
          _editing
              ? t('बदलाव सेव हो गए', 'Changes saved')
              : t('आपकी रूममेट प्रोफाइल लाइव हो गई', 'Your roommate profile is live'));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (uploaded != null) await RoommateService.removePhoto(uploaded);
      if (!mounted) return;
      setState(() => _submitting = false);
      showMsg(context, roommateErrorText(e));
    }
  }

  // ----------------------------------------------------------- छोटे विजेट

  Widget _label(String text, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: text,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text),
            ),
            if (required)
              TextSpan(
                text: ' *',
                style: TextStyle(color: AppColors.danger, fontSize: 14),
              ),
          ],
        ),
      ),
    );
  }

  Widget _error(String? msg) {
    if (!_submitted || msg == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(msg,
          style: TextStyle(fontSize: 12.5, color: AppColors.danger)),
    );
  }

  InputDecoration _deco(String hint, {IconData? icon, String? error}) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c),
        );
    return InputDecoration(
      hintText: hint,
      errorText: (_submitted && error != null) ? error : null,
      hintStyle: TextStyle(fontSize: 14, color: AppColors.muted),
      prefixIcon:
          icon == null ? null : Icon(icon, color: AppColors.primary, size: 22),
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      enabledBorder: b(AppColors.border),
      focusedBorder: b(AppColors.primary),
      errorBorder: b(AppColors.danger),
      focusedErrorBorder: b(AppColors.danger),
      border: b(AppColors.border),
    );
  }

  Widget _field(
    TextEditingController c, {
    String hint = '',
    IconData? icon,
    TextInputType? keyboard,
    int? maxLength,
    int maxLines = 1,
    bool digitsOnly = false,
    String? error,
  }) {
    return TextField(
      controller: c,
      keyboardType: keyboard,
      maxLength: maxLength,
      maxLines: maxLines,
      inputFormatters:
          digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
      onChanged: (_) => setState(() {}),
      style: TextStyle(fontSize: 15, color: AppColors.text),
      decoration: _deco(hint, icon: icon, error: error),
    );
  }

  Widget _chip(String label, bool sel, VoidCallback onTap, {IconData? icon}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: sel ? AppColors.primary : AppColors.tint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: sel ? Colors.white : AppColors.primary),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: sel ? Colors.white : AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoPicker() {
    final Widget face;
    if (_newPhotoBytes != null) {
      face = ClipOval(
        child: Image.memory(_newPhotoBytes!,
            width: 96, height: 96, fit: BoxFit.cover),
      );
    } else {
      face = RoommateAvatar(url: _photoUrl, name: _name.text, size: 96);
    }
    return Center(
      child: GestureDetector(
        onTap: _pickPhoto,
        child: Stack(
          children: [
            face,
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child:
                    const Icon(Icons.photo_camera, size: 16, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sharingCard(RoommateOption o) {
    final sel = _sharing == o.code;
    return GestureDetector(
      onTap: () => setState(() => _sharing = o.code),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: sel ? AppColors.tint : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: sel ? AppColors.primary : AppColors.border,
              width: sel ? 2 : 1),
        ),
        child: Row(
          children: [
            Icon(o.icon,
                size: 24, color: sel ? AppColors.primary : AppColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                o.label,
                style: TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                    color: AppColors.text),
              ),
            ),
            if (sel) Icon(Icons.check_circle, color: AppColors.primary),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final occQuick = <List<String>>[
      ['विद्यार्थी', 'Student'],
      ['नौकरी', 'Job'],
      ['व्यापार', 'Business'],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        _photoPicker(),
        const SizedBox(height: 4),
        Center(
          child: Text(
            t('प्रोफाइल फोटो (वैकल्पिक)', 'Profile photo (optional)'),
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ),

        _label(t('आपको क्या चाहिए?', 'What are you looking for?'),
            required: true),
        for (final o in roommateSharingTypes) _sharingCard(o),
        _error(_errSharing()),

        _label(t('आपका नाम', 'Your name'), required: true),
        _field(_name,
            hint: t('जैसे - राहुल शर्मा', 'e.g. Rahul Sharma'),
            icon: Icons.person_outline,
            maxLength: 60,
            error: _errName()),

        _label(t('उम्र', 'Age'), required: true),
        _field(_age,
            hint: t('जैसे - 22', 'e.g. 22'),
            icon: Icons.cake_outlined,
            keyboard: TextInputType.number,
            maxLength: 2,
            digitsOnly: true,
            error: _errAge()),

        _label(t('जेंडर', 'Gender'), required: true),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final g in roommateGenders)
              _chip(g.label, _gender == g.code,
                  () => setState(() => _gender = g.code),
                  icon: g.icon),
          ],
        ),
        _error(_errGender()),

        _label(t('आप क्या करते/करती हैं?', 'What do you do?'), required: true),
        _field(_occupation,
            hint: t('जैसे - विद्यार्थी (BCA)', 'e.g. Student (BCA)'),
            icon: Icons.work_outline,
            maxLength: 60,
            error: _errOccupation()),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in occQuick)
              _chip(t(q[0], q[1]), false,
                  () => setState(() => _occupation.text = t(q[0], q[1]))),
          ],
        ),

        _label(t('पसंदीदा शहर', 'Preferred city'), required: true),
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: allCities.contains(_city) ? _city : null,
              isExpanded: true,
              hint: Text(cityName(_city)),
              icon: Icon(Icons.keyboard_arrow_down, color: AppColors.text),
              items: [
                for (final c in allCities)
                  DropdownMenuItem<String>(value: c, child: Text(cityName(c))),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  if (v != _city) _area = '';
                  _city = v;
                });
              },
            ),
          ),
        ),
        _label(t('इलाका (वैकल्पिक)', 'Area (optional)')),
        GestureDetector(
          onTap: _pickArea,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Icon(Icons.place_outlined, size: 22, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _area.isEmpty ? t('इलाका चुनें', 'Choose area') : _area,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        color: _area.isEmpty ? AppColors.muted : AppColors.text),
                  ),
                ),
                if (_area.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() => _area = ''),
                    child: Icon(Icons.close, size: 20, color: AppColors.muted),
                  ),
              ],
            ),
          ),
        ),

        _label(t('मासिक बजट (अपने हिस्से का, ₹ में)', 'Monthly budget (your share, in ₹)'),
            required: true),
        _field(_budget,
            hint: t('जैसे - 3000', 'e.g. 3000'),
            icon: Icons.currency_rupee,
            keyboard: TextInputType.number,
            maxLength: 6,
            digitsOnly: true,
            error: _errBudget()),

        _label(t('कैसा रूममेट चाहिए?', 'Roommate you prefer')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final g in roommatePrefGenders)
              _chip(g.label, _prefGender == g.code,
                  () => setState(() => _prefGender = g.code)),
          ],
        ),

        _label(t('आदतें और पसंद (वैकल्पिक)', 'Habits and preferences (optional)')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in roommatePreferences)
              _chip(p.label, _prefs.contains(p.code), () {
                setState(() {
                  if (!_prefs.remove(p.code)) _prefs.add(p.code);
                });
              }, icon: p.icon),
          ],
        ),

        _label(t('कब से रहना शुरू करना है?', 'Preferred move-in date'),
            required: true),
        GestureDetector(
          onTap: _pickDate,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: (_submitted && _errMoveIn() != null)
                      ? AppColors.danger
                      : AppColors.border),
            ),
            child: Row(
              children: [
                Icon(Icons.event_outlined, size: 22, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    roommateDate(_moveIn),
                    style: TextStyle(fontSize: 15, color: AppColors.text),
                  ),
                ),
                Icon(Icons.edit_calendar_outlined,
                    size: 20, color: AppColors.muted),
              ],
            ),
          ),
        ),
        _error(_errMoveIn()),

        _label(t('अपने बारे में छोटा सा लिखें (वैकल्पिक)',
            'A short description about yourself (optional)')),
        _field(_about,
            hint: t('जैसे - मैं शांत स्वभाव का हूँ, पढ़ाई के लिए नाहन आया हूँ...',
                'e.g. I am a calm person, moving to Nahan for studies...'),
            keyboard: TextInputType.multiline,
            maxLength: 500,
            maxLines: 4),

        _label(t('मोबाइल नंबर', 'Mobile number'), required: true),
        _field(_phone,
            hint: t('10 अंकों का नंबर', '10-digit number'),
            icon: Icons.phone_outlined,
            keyboard: TextInputType.phone,
            maxLength: 13,
            error: _errPhone()),
        _label(t('WhatsApp नंबर (वैकल्पिक)', 'WhatsApp number (optional)')),
        _field(_wa,
            hint: t('खाली छोड़ें तो ऊपर वाले नंबर पर WhatsApp होगा',
                'Leave empty to use the number above'),
            icon: Icons.chat_outlined,
            keyboard: TextInputType.phone,
            maxLength: 13,
            error: _errWa()),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.tintLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.shield_outlined, size: 20, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t('आपका नंबर सिर्फ लॉगिन किए हुए लोगों को "संपर्क करें" दबाने पर मिलता है, लिस्ट में नहीं दिखता। प्रोफाइल फोटो सबको दिख सकती है। प्रोफाइल 30 दिन चालू रहती है; आप कभी भी रोक या हटा सकते हैं।',
                      'Your number is only given to logged-in people who tap "Contact"; it is not shown in the list. The profile photo can be seen by others. A profile stays live for 30 days; you can pause or delete it anytime.'),
                  style: TextStyle(
                      fontSize: 12.5, height: 1.4, color: AppColors.text),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _bottomBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2)),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white),
                )
              : Icon(_editing ? Icons.check : Icons.send, size: 20),
          label: Text(_submitting
              ? t('सेव हो रहा है...', 'Saving...')
              : (_editing
                  ? t('बदलाव सेव करें', 'Save changes')
                  : t('प्रोफाइल पोस्ट करें', 'Post profile'))),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppColors.primary,
            disabledForegroundColor: Colors.white70,
            textStyle:
                const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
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
          title: Text(_editing
              ? t('रूममेट प्रोफाइल बदलें', 'Edit roommate profile')
              : t('रूममेट प्रोफाइल बनाएँ', 'Create roommate profile')),
        ),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: _body(),
              ),
            ),
            _bottomBar(),
          ],
        ),
      ),
    );
  }
}
