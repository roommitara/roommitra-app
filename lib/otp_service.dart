import 'package:supabase_flutter/supabase_flutter.dart';

const String supabaseUrl = 'https://ckaycemogddeyfpfeqes.supabase.co';
// यह पब्लिक key है, ऐप में रखना सुरक्षित है।
const String supabaseAnonKey =
    'sb_publishable_xZWpXsR0WJHxK-3LOFO9Wg_66EXeEeq';

/// फोन OTP लॉगिन हटा दिया गया है (SMS में पैसे लगते हैं)। लॉगिन अब सिर्फ Google से होता है।
/// यह फ़ाइल Supabase का URL/key और signOut के लिए वैसी ही रखी गई है,
/// ताकि main.dart और profile_screen.dart में कुछ बदलना न पड़े।
class OtpService {
  static SupabaseClient get _client => Supabase.instance.client;

  static Future<void> signOut() => _client.auth.signOut();
}
