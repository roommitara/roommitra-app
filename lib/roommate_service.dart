import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data.dart';
import 'strings.dart';

/// रूममेट खोजें: Supabase की roommate_profiles (सबको दिखने वाली जानकारी),
/// roommate_contacts (फोन/WhatsApp, सिर्फ फ़ंक्शन से) और roommate_reports टेबल।
/// लिखना सिर्फ save_roommate_profile / set_roommate_active फ़ंक्शन से होता है।

// ------------------------------------------------------------------ विकल्प

class RoommateOption {
  final String code;
  final String _hi;
  final String _en;
  final String _shortHi;
  final String _shortEn;
  final IconData icon;
  const RoommateOption(
      this.code, this._hi, this._en, this._shortHi, this._shortEn, this.icon);

  String get label => t(_hi, _en);
  String get shortLabel => t(_shortHi, _shortEn);
}

/// रूम शेयरिंग के 3 तरीके (sharing_type)
const List<RoommateOption> roommateSharingTypes = [
  RoommateOption(
      'have_room',
      'मेरे पास कमरा है, शेयर करने के लिए रूममेट चाहिए',
      'I have a room and need a roommate to share it',
      'कमरा है, रूममेट चाहिए',
      'Has a room',
      Icons.meeting_room_outlined),
  RoommateOption(
      'need_room',
      'मुझे कमरा चाहिए, ऐसा रूममेट जिसके पास पहले से कमरा है',
      'I need a room — looking for someone who already has one',
      'कमरा चाहिए',
      'Needs a room',
      Icons.search),
  RoommateOption(
      'find_together',
      'मिलकर नया कमरा ढूँढने के लिए साथी चाहिए',
      'Looking for a person to find a room together',
      'साथ में कमरा ढूँढें',
      'Find a room together',
      Icons.group_add_outlined),
];

const List<RoommateOption> roommateGenders = [
  RoommateOption('male', 'पुरुष', 'Male', 'पुरुष', 'Male', Icons.male),
  RoommateOption('female', 'महिला', 'Female', 'महिला', 'Female', Icons.female),
  RoommateOption('other', 'अन्य', 'Other', 'अन्य', 'Other', Icons.person),
];

/// कैसा रूममेट चाहिए (pref_gender)
const List<RoommateOption> roommatePrefGenders = [
  RoommateOption('any', 'कोई भी', 'Anyone', 'कोई भी', 'Anyone', Icons.groups),
  RoommateOption(
      'male', 'सिर्फ पुरुष', 'Male only', 'पुरुष', 'Male', Icons.male),
  RoommateOption(
      'female', 'सिर्फ महिला', 'Female only', 'महिला', 'Female', Icons.female),
];

/// आदतें / पसंद (preferences); code वही हैं जो डेटाबेस की जाँच (CHECK) में हैं
const List<RoommateOption> roommatePreferences = [
  RoommateOption('veg', 'शाकाहारी', 'Vegetarian', 'शाकाहारी', 'Vegetarian',
      Icons.eco_outlined),
  RoommateOption('non_smoker', 'धूम्रपान नहीं', 'Non-smoker', 'धूम्रपान नहीं',
      'Non-smoker', Icons.smoke_free),
  RoommateOption('no_alcohol', 'शराब नहीं', 'No alcohol', 'शराब नहीं',
      'No alcohol', Icons.no_drinks_outlined),
  RoommateOption('early_riser', 'सुबह जल्दी उठता/उठती हूँ', 'Early riser',
      'जल्दी उठने वाला', 'Early riser', Icons.wb_sunny_outlined),
  RoommateOption('night_owl', 'देर रात तक जागता/जागती हूँ', 'Night owl',
      'देर रात जागने वाला', 'Night owl', Icons.nights_stay_outlined),
  RoommateOption('clean', 'साफ-सफाई पसंद', 'Keeps things clean',
      'साफ-सफाई पसंद', 'Keeps clean', Icons.cleaning_services_outlined),
  RoommateOption('quiet', 'शांत स्वभाव', 'Quiet nature', 'शांत स्वभाव', 'Quiet',
      Icons.volume_mute_outlined),
  RoommateOption('pet_ok', 'पालतू जानवर ठीक हैं', 'Pets are fine',
      'पालतू ठीक', 'Pets OK', Icons.pets_outlined),
];

RoommateOption? _find(List<RoommateOption> l, String code) {
  for (final o in l) {
    if (o.code == code) return o;
  }
  return null;
}

String sharingLabel(String c) => _find(roommateSharingTypes, c)?.label ?? c;
String sharingShort(String c) =>
    _find(roommateSharingTypes, c)?.shortLabel ?? c;
String roommateGenderLabel(String c) => _find(roommateGenders, c)?.label ?? c;
String roommatePrefGenderLabel(String c) =>
    _find(roommatePrefGenders, c)?.label ?? c;
String roommatePrefLabel(String c) => _find(roommatePreferences, c)?.label ?? c;

const List<String> _monHi = [
  'जन', 'फ़र', 'मार्च', 'अप्रै', 'मई', 'जून', 'जुला', 'अग', 'सित', 'अक्टू',
  'नव', 'दिस'
];
const List<String> _monEn = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov',
  'Dec'
];

/// 5 जन 2027
String roommateDate(DateTime d) =>
    '${d.day} ${t(_monHi[d.month - 1], _monEn[d.month - 1])} ${d.year}';

/// ₹3,000/माह
String roommateBudget(int b) => t('₹${inr(b)}/माह', '₹${inr(b)}/month');

// ------------------------------------------------------------------ मॉडल

class RoommateProfile {
  final String id;
  final String userId;
  final String fullName;
  final String photoPath;
  final String photoUrl;
  final int age;
  final String gender;
  final String occupation;
  final String city;
  final String area;
  final int budget;
  final String sharingType;
  final String prefGender;
  final List<String> preferences;
  final String about;
  final DateTime moveIn;
  final bool isActive;
  final bool moderationHidden;
  final DateTime expiresAt;

  const RoommateProfile({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.photoPath,
    required this.photoUrl,
    required this.age,
    required this.gender,
    required this.occupation,
    required this.city,
    required this.area,
    required this.budget,
    required this.sharingType,
    required this.prefGender,
    required this.preferences,
    required this.about,
    required this.moveIn,
    required this.isActive,
    required this.moderationHidden,
    required this.expiresAt,
  });

  factory RoommateProfile.fromRow(Map<String, dynamic> r) {
    final path = (r['photo_path'] ?? '').toString();
    final prefs = <String>[];
    final rawPrefs = r['preferences'];
    if (rawPrefs is List) {
      for (final p in rawPrefs) {
        if (p != null) prefs.add(p.toString());
      }
    }
    final age = r['age'];
    final budget = r['budget'];
    return RoommateProfile(
      id: r['id'].toString(),
      userId: (r['user_id'] ?? '').toString(),
      fullName: (r['full_name'] ?? '').toString(),
      photoPath: path,
      photoUrl: path.isEmpty
          ? ''
          : Supabase.instance.client.storage
              .from('room-photos')
              .getPublicUrl(path),
      age: age is num ? age.toInt() : 0,
      gender: (r['gender'] ?? '').toString(),
      occupation: (r['occupation'] ?? '').toString(),
      city: (r['city'] ?? '').toString(),
      area: (r['area'] ?? '').toString(),
      budget: budget is num ? budget.toInt() : 0,
      sharingType: (r['sharing_type'] ?? '').toString(),
      prefGender: (r['pref_gender'] ?? 'any').toString(),
      preferences: prefs,
      about: (r['about'] ?? '').toString(),
      moveIn: DateTime.tryParse((r['move_in_date'] ?? '').toString()) ??
          DateTime.now(),
      isActive: r['is_active'] != false,
      moderationHidden: r['moderation_hidden'] == true,
      expiresAt:
          (DateTime.tryParse((r['expires_at'] ?? '').toString()) ?? DateTime.now())
              .toLocal(),
    );
  }

  bool get isMine => userId.isNotEmpty && userId == RoommateService.myId;

  /// दूसरों को दिख रही है या नहीं
  bool get isLive =>
      isActive && !moderationHidden && expiresAt.isAfter(DateTime.now());

  bool get isExpired => !expiresAt.isAfter(DateTime.now());

  /// "नाहन · मॉल रोड"
  String get place {
    final c = cityName(city);
    return area.isEmpty ? c : '$c · $area';
  }
}

/// लिस्ट के फ़िल्टर। null = "सब"
class RoommateFilters {
  String? city;
  String? area;
  String? gender;
  String? sharing;
  int? minBudget;
  int? maxBudget;

  RoommateFilters({
    this.city,
    this.area,
    this.gender,
    this.sharing,
    this.minBudget,
    this.maxBudget,
  });

  RoommateFilters copy() => RoommateFilters(
        city: city,
        area: area,
        gender: gender,
        sharing: sharing,
        minBudget: minBudget,
        maxBudget: maxBudget,
      );

  int get activeCount {
    var n = 0;
    if (city != null) n++;
    if (area != null) n++;
    if (gender != null) n++;
    if (sharing != null) n++;
    if (minBudget != null || maxBudget != null) n++;
    return n;
  }
}

/// code: login | network | failed | upload | invalid_* | no_profile ...
class RoommateException implements Exception {
  final String code;
  const RoommateException(this.code);
  @override
  String toString() => 'RoommateException($code)';
}

/// गड़बड़ के code से यूज़र को दिखने वाला संदेश
String roommateErrorText(Object e) {
  final code = e is RoommateException ? e.code : 'failed';
  switch (code) {
    case 'login':
    case 'not_signed_in':
      return t('पहले लॉगिन करें', 'Please log in first');
    case 'network':
      return t('इंटरनेट जाँचकर फिर कोशिश करें',
          'Check your internet and try again');
    case 'upload':
      return t('फोटो अपलोड नहीं हो सकी, फिर कोशिश करें',
          'Could not upload the photo, please try again');
    case 'invalid_name':
      return t('नाम 2 से 60 अक्षर का होना चाहिए',
          'Name must be 2 to 60 characters');
    case 'invalid_age':
      return t('उम्र 18 से 80 के बीच होनी चाहिए',
          'Age must be between 18 and 80');
    case 'invalid_occupation':
      return t('काम / पेशा 2 से 60 अक्षर में लिखें',
          'Write your occupation in 2 to 60 characters');
    case 'invalid_budget':
      return t('बजट ₹500 से ₹1,00,000 के बीच होना चाहिए',
          'Budget must be between ₹500 and ₹1,00,000');
    case 'invalid_move_in':
      return t('आने की तारीख आज से अगले 1 साल के बीच चुनें',
          'Choose a move-in date between today and one year from now');
    case 'invalid_phone':
      return t('10 अंकों का सही मोबाइल नंबर डालें',
          'Enter a valid 10-digit mobile number');
    case 'invalid_whatsapp':
      return t('WhatsApp नंबर 10 अंकों का सही होना चाहिए',
          'WhatsApp number must be a valid 10-digit number');
    case 'invalid_about':
      return t('अपने बारे में 500 अक्षर तक ही लिखें',
          'Keep the description within 500 characters');
    case 'hidden_by_moderation':
      return t(
          'रिपोर्ट मिलने के कारण यह प्रोफाइल छिपा दी गई है। मदद के लिए roommitara@gmail.com पर लिखें',
          'This profile was hidden after reports. Write to roommitara@gmail.com for help');
    case 'no_profile':
      return t('प्रोफाइल नहीं मिली', 'Profile not found');
    default:
      return t('सेव नहीं हो सका, फिर कोशिश करें',
          'Could not save, please try again');
  }
}

/// दो प्रोफाइल कितनी मेल खाती हैं। 0 = मेल नहीं खातीं।
/// me की ज़रूरत other पूरी कर सकता है या नहीं, और दोनों की जेंडर-पसंद एक-दूसरे से मिलती है या नहीं।
/// कमरा है <-> कमरा चाहिए, और "साथ में ढूँढें" <-> "साथ में ढूँढें"; शहर वही होना चाहिए।
int roommateMatchScore(RoommateProfile me, RoommateProfile other) {
  if (other.id == me.id || other.userId == me.userId) return 0;
  final typeOk =
      (me.sharingType == 'have_room' && other.sharingType == 'need_room') ||
          (me.sharingType == 'need_room' && other.sharingType == 'have_room') ||
          (me.sharingType == 'find_together' &&
              other.sharingType == 'find_together');
  if (!typeOk) return 0;
  if (me.city != other.city) return 0;
  if (me.prefGender != 'any' && me.prefGender != other.gender) return 0;
  if (other.prefGender != 'any' && other.prefGender != me.gender) return 0;
  var score = 50;
  if (me.area.isNotEmpty && me.area == other.area) score += 20;
  final hi = me.budget > other.budget ? me.budget : other.budget;
  final ratio = hi == 0 ? 1.0 : (me.budget - other.budget).abs() / hi;
  if (ratio <= 0.2) {
    score += 20;
  } else if (ratio <= 0.4) {
    score += 10;
  }
  if (me.moveIn.difference(other.moveIn).inDays.abs() <= 30) score += 10;
  var shared = 0;
  for (final p in me.preferences) {
    if (other.preferences.contains(p)) shared++;
  }
  score += shared * 2 > 10 ? 10 : shared * 2;
  return score;
}

enum ReportResult { sent, duplicate, failed }

// ------------------------------------------------------------------ सर्विस

class RoommateService {
  RoommateService._();

  static SupabaseClient get _db => Supabase.instance.client;
  static const String _bucket = 'room-photos';
  static const String _cols =
      'id, user_id, full_name, photo_path, age, gender, occupation, city, area, '
      'budget, sharing_type, pref_gender, preferences, about, move_in_date, '
      'is_active, moderation_hidden, expires_at';

  static String? get myId => _db.auth.currentUser?.id;
  static bool get signedIn => myId != null;

  static RoommateException _err(Object e) {
    if (e is RoommateException) return e;
    if (e is PostgrestException) {
      final m = e.message.trim();
      if (RegExp(r'^[a-z_]+$').hasMatch(m)) return RoommateException(m);
      return const RoommateException('failed');
    }
    if (e is StorageException) return const RoommateException('upload');
    final s = e.toString();
    if (s.contains('SocketException') ||
        s.contains('ClientException') ||
        s.contains('TimeoutException')) {
      return const RoommateException('network');
    }
    return const RoommateException('failed');
  }

  /// सबको दिखने वाली (active, समय सीमा के अंदर, छिपाई न गई) प्रोफाइल, नई पहले
  static Future<List<RoommateProfile>> list(RoommateFilters f) async {
    if (!signedIn) throw const RoommateException('login');
    try {
      var q = _db
          .from('roommate_profiles')
          .select(_cols)
          .eq('is_active', true)
          .eq('moderation_hidden', false)
          .gt('expires_at', DateTime.now().toUtc().toIso8601String());
      if (f.city != null) q = q.eq('city', f.city!);
      if (f.area != null) q = q.eq('area', f.area!);
      if (f.gender != null) q = q.eq('gender', f.gender!);
      if (f.sharing != null) q = q.eq('sharing_type', f.sharing!);
      if (f.minBudget != null) q = q.gte('budget', f.minBudget!);
      if (f.maxBudget != null) q = q.lte('budget', f.maxBudget!);
      final rows = await q.order('created_at', ascending: false).limit(100);
      return [
        for (final r in rows) RoommateProfile.fromRow(Map<String, dynamic>.from(r))
      ];
    } catch (e) {
      throw _err(e);
    }
  }

  /// मेरी अपनी प्रोफाइल (रुकी या पुरानी हुई भी); न हो तो null
  static Future<RoommateProfile?> mine() async {
    final uid = myId;
    if (uid == null) throw const RoommateException('login');
    try {
      final row = await _db
          .from('roommate_profiles')
          .select(_cols)
          .eq('user_id', uid)
          .maybeSingle();
      return row == null
          ? null
          : RoommateProfile.fromRow(Map<String, dynamic>.from(row));
    } catch (e) {
      throw _err(e);
    }
  }

  /// मेरी प्रोफाइल का फोन / WhatsApp (सिर्फ मालिक को, RLS से)
  static Future<({String phone, String whatsapp})?> myContact(
      String profileId) async {
    try {
      final row = await _db
          .from('roommate_contacts')
          .select('phone, whatsapp')
          .eq('profile_id', profileId)
          .maybeSingle();
      if (row == null) return null;
      return (
        phone: (row['phone'] ?? '').toString(),
        whatsapp: (row['whatsapp'] ?? '').toString()
      );
    } catch (e) {
      throw _err(e);
    }
  }

  /// किसी की प्रोफाइल का फोन / WhatsApp: सर्वर सिर्फ लॉगिन यूज़र को और सिर्फ
  /// चालू प्रोफाइल का देता है
  static Future<({String name, String phone, String whatsapp})?> contactOf(
      String profileId) async {
    if (!signedIn) throw const RoommateException('login');
    try {
      final res =
          await _db.rpc('get_roommate_contact', params: {'p_profile': profileId});
      Map<String, dynamic>? row;
      if (res is List && res.isNotEmpty) {
        row = Map<String, dynamic>.from(res.first as Map);
      } else if (res is Map) {
        row = Map<String, dynamic>.from(res);
      }
      if (row == null) return null;
      return (
        name: (row['full_name'] ?? '').toString(),
        phone: (row['phone'] ?? '').toString(),
        whatsapp: (row['whatsapp'] ?? '').toString()
      );
    } catch (e) {
      throw _err(e);
    }
  }

  /// फोटो अपलोड: room-photos/<मेरी user id>/roommate_<समय>.jpg ; path लौटाता है
  static Future<String> uploadPhoto(XFile file) async {
    final uid = myId;
    if (uid == null) throw const RoommateException('login');
    try {
      final isPng = file.name.toLowerCase().endsWith('.png');
      final ext = isPng ? 'png' : 'jpg';
      final path =
          '$uid/roommate_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final bytes = await file.readAsBytes();
      await _db.storage.from(_bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: isPng ? 'image/png' : 'image/jpeg',
              upsert: false,
            ),
          );
      return path;
    } catch (_) {
      throw const RoommateException('upload');
    }
  }

  /// पुरानी / बेकार फोटो हटाना (गड़बड़ हो तो चुपचाप छोड़ दो)
  static Future<void> removePhoto(String path) async {
    if (path.isEmpty) return;
    try {
      await _db.storage.from(_bucket).remove([path]);
    } catch (_) {}
  }

  /// नई प्रोफाइल बनाना या अपनी मौजूदा बदलना (हर यूज़र की एक ही प्रोफाइल)
  static Future<void> save({
    required String fullName,
    required String? photoPath,
    required int age,
    required String gender,
    required String occupation,
    required String city,
    required String area,
    required int budget,
    required String sharingType,
    required String prefGender,
    required List<String> preferences,
    required String about,
    required DateTime moveIn,
    required String phone,
    required String whatsapp,
  }) async {
    if (!signedIn) throw const RoommateException('login');
    String two(int n) => n.toString().padLeft(2, '0');
    try {
      await _db.rpc('save_roommate_profile', params: {
        'p_full_name': fullName,
        'p_photo_path': photoPath,
        'p_age': age,
        'p_gender': gender,
        'p_occupation': occupation,
        'p_city': city,
        'p_area': area.isEmpty ? null : area,
        'p_budget': budget,
        'p_sharing_type': sharingType,
        'p_pref_gender': prefGender,
        'p_preferences': preferences,
        'p_about': about.isEmpty ? null : about,
        'p_move_in': '${moveIn.year}-${two(moveIn.month)}-${two(moveIn.day)}',
        'p_phone': phone,
        'p_whatsapp': whatsapp.isEmpty ? null : whatsapp,
      });
    } catch (e) {
      throw _err(e);
    }
  }

  /// रोकना (false) या फिर चालू करना / 30 दिन बढ़ाना (true)
  static Future<void> setActive(bool active) async {
    if (!signedIn) throw const RoommateException('login');
    try {
      await _db.rpc('set_roommate_active', params: {'p_active': active});
    } catch (e) {
      throw _err(e);
    }
  }

  /// अपनी प्रोफाइल हमेशा के लिए हटाओ (फोन, रिपोर्ट सब साथ हट जाते हैं) और फोटो भी
  static Future<void> deleteMine(RoommateProfile p) async {
    final uid = myId;
    if (uid == null) throw const RoommateException('login');
    try {
      final gone = await _db
          .from('roommate_profiles')
          .delete()
          .eq('user_id', uid)
          .select('id');
      if (gone.isEmpty) throw const RoommateException('no_profile');
    } catch (e) {
      throw _err(e);
    }
    await removePhoto(p.photoPath);
  }

  static Future<ReportResult> report(
      String profileId, String reason, String details) async {
    if (!signedIn) return ReportResult.failed;
    try {
      await _db.from('roommate_reports').insert({
        'profile_id': profileId,
        'reason': reason,
        'details': details.trim().isEmpty ? null : details.trim(),
      });
      return ReportResult.sent;
    } on PostgrestException catch (e) {
      if (e.code == '23505') return ReportResult.duplicate;
      return ReportResult.failed;
    } catch (_) {
      return ReportResult.failed;
    }
  }
}

/// सिर्फ अंक रखो और आख़िरी 10 लो (+91 या 0 लगा हो तो हट जाए)
String roommateLast10(String v) {
  final d = v.replaceAll(RegExp(r'[^0-9]'), '');
  return d.length > 10 ? d.substring(d.length - 10) : d;
}
