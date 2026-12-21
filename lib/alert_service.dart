import 'package:supabase_flutter/supabase_flutter.dart';

/// "नया कमरा आते ही बताओ" वाला सेव किया हुआ सर्च (Supabase room_alerts)।
/// roomType में कमरे की श्रेणी का code आता है (single_room, shop... जैसा फ़िल्टर में चुना जाता है)।
class RoomAlert {
  final String id;
  final String city;
  final String? area;
  final int? maxRent;
  final String? roomType;
  bool isActive;

  RoomAlert({
    required this.id,
    required this.city,
    required this.area,
    required this.maxRent,
    required this.roomType,
    required this.isActive,
  });

  factory RoomAlert.fromRow(Map<String, dynamic> r) {
    final area = (r['area'] ?? '').toString().trim();
    final type = (r['room_type'] ?? '').toString().trim();
    final rent = r['max_rent'];
    return RoomAlert(
      id: r['id'].toString(),
      city: (r['city'] ?? '').toString(),
      area: area.isEmpty ? null : area,
      maxRent: rent is num ? rent.toInt() : null,
      roomType: type.isEmpty ? null : type,
      isActive: r['is_active'] != false,
    );
  }
}

enum AlertResult { created, duplicate, limit, notSignedIn, failed }

class AlertService {
  AlertService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static bool get signedIn => _db.auth.currentUser != null;

  /// नया अलर्ट सेव करो (हर यूज़र के ज़्यादा से ज़्यादा 10; एक जैसा दोबारा नहीं)
  static Future<AlertResult> create({
    required String city,
    String? area,
    int? maxRent,
    String? roomType,
  }) async {
    final user = _db.auth.currentUser;
    if (user == null) return AlertResult.notSignedIn;
    final a = (area ?? '').trim();
    final type = (roomType ?? '').trim();
    try {
      await _db.from('room_alerts').insert({
        'user_id': user.id,
        'city': city.trim(),
        'area': a.isEmpty ? null : a,
        'max_rent': maxRent,
        'room_type': type.isEmpty ? null : type,
      });
      return AlertResult.created;
    } on PostgrestException catch (e) {
      if (e.code == '23505') return AlertResult.duplicate;
      if (e.message.contains('Alert limit')) return AlertResult.limit;
      return AlertResult.failed;
    } catch (_) {
      return AlertResult.failed;
    }
  }

  /// मेरे सारे अलर्ट (RLS की वजह से सिर्फ अपने ही आते हैं)
  static Future<List<RoomAlert>> list() async {
    final rows = await _db
        .from('room_alerts')
        .select('id, city, area, max_rent, room_type, is_active, created_at')
        .order('created_at', ascending: false);
    return [
      for (final r in rows) RoomAlert.fromRow(Map<String, dynamic>.from(r)),
    ];
  }

  static Future<void> setActive(String id, bool active) async {
    await _db.from('room_alerts').update({'is_active': active}).eq('id', id);
  }

  static Future<void> delete(String id) async {
    await _db.from('room_alerts').delete().eq('id', id);
  }
}
