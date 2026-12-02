import 'package:cloud_firestore/cloud_firestore.dart';

/// Мэдрэмжийн тэмдэглэлийг үүлэнд (NoSQL) хадгалах үйлчилгээ.
///
/// AppState зөвхөн энэ интерфэйсийг мэддэг тул тестэд хуурамч (fake)
/// хувилбар өгч болно. Бүх функц алдаа шидэхгүй: интернэтгүй эсвэл Firestore
/// идэвхжээгүй үед апп зөвхөн төхөөрөмж дээрх SQLite-аар үргэлжлүүлэн ажиллана.
abstract class CloudStore {
  const CloudStore();

  /// Хэрэглэгчийн бүх тэмдэглэл: огноо (`yyyy-MM-dd`) -> json.
  /// Татаж чадаагүй бол null.
  Future<Map<String, Map<String, dynamic>>?> fetchEntries(String uid);

  Future<void> upsertEntry(String uid, String date, Map<String, dynamic> json);

  Future<void> deleteEntry(String uid, String date);

  Future<void> deleteAllEntries(String uid);
}

/// Cloud Firestore (document database).
///
/// Бүтэц: `users/{uid}/entries/{yyyy-MM-dd}` — баримт бүр нэг өдрийн
/// тэмдэглэл: `{date, mood, note, tags, updated}`.
/// Аюулгүй байдлын дүрэм (`firestore.rules`) нь хэрэглэгч зөвхөн өөрийн
/// `uid`-ийн доорх баримтыг унших, бичих эрхтэй.
class FirestoreCloudStore extends CloudStore {
  const FirestoreCloudStore();

  CollectionReference<Map<String, dynamic>> _entries(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('entries');

  @override
  Future<Map<String, Map<String, dynamic>>?> fetchEntries(String uid) async {
    try {
      final snap = await _entries(uid).get();
      return {for (final doc in snap.docs) doc.id: doc.data()};
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> upsertEntry(
    String uid,
    String date,
    Map<String, dynamic> json,
  ) async {
    try {
      await _entries(uid).doc(date).set(json);
    } catch (_) {
      // Интернэтгүй үед Firestore өөрөө дараалалд хийж, холбогдмогц илгээнэ.
    }
  }

  @override
  Future<void> deleteEntry(String uid, String date) async {
    try {
      await _entries(uid).doc(date).delete();
    } catch (_) {
      // Дараагийн синкээр дахин оролдоно.
    }
  }

  @override
  Future<void> deleteAllEntries(String uid) async {
    try {
      final snap = await _entries(uid).get();
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (_) {
      // Дараагийн синкээр дахин оролдоно.
    }
  }
}
