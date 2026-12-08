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

  /// AI чатын сүүлийн [limit] мессеж, хуучнаас нь шинэ рүү эрэмбэлсэн.
  /// Татаж чадаагүй бол null.
  Future<List<Map<String, dynamic>>?> fetchChat(String uid, {required int limit});

  /// Чатын нэг мессеж нэмнэ: `{role, text, createdAt}`.
  Future<void> addChatMessage(String uid, Map<String, dynamic> json);

  /// Чатын бүх түүхийг устгана.
  Future<void> clearChat(String uid);
}

/// Cloud Firestore (document database).
///
/// Бүтэц: `users/{uid}/entries/{yyyy-MM-dd}` — баримт бүр нэг өдрийн
/// тэмдэглэл: `{date, mood, note, tags, updated}`.
/// `users/{uid}/chat/{autoId}` — AI чатын мессеж бүр: `{role, text, createdAt}`.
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
      await _deleteAll(_entries(uid));
    } catch (_) {
      // Дараагийн синкээр дахин оролдоно.
    }
  }

  CollectionReference<Map<String, dynamic>> _chat(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection('chat');

  @override
  Future<List<Map<String, dynamic>>?> fetchChat(String uid, {required int limit}) async {
    try {
      final snap = await _chat(uid)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .get();
      return [for (final doc in snap.docs.reversed) doc.data()];
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> addChatMessage(String uid, Map<String, dynamic> json) async {
    try {
      await _chat(uid).add(json);
    } catch (_) {
      // Интернэтгүй үед Firestore өөрөө дараалалд хийж, холбогдмогц илгээнэ.
    }
  }

  @override
  Future<void> clearChat(String uid) async {
    try {
      await _deleteAll(_chat(uid));
    } catch (_) {
      // Дараа дахин устгаж болно.
    }
  }

  /// Цуглуулгыг 400-гаар нь batch-аар устгана (Firestore-ийн нэг batch ≤ 500).
  Future<void> _deleteAll(CollectionReference<Map<String, dynamic>> ref) async {
    while (true) {
      final snap = await ref.limit(400).get();
      if (snap.docs.isEmpty) return;
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      if (snap.docs.length < 400) return;
    }
  }
}
