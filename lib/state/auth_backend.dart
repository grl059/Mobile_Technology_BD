import 'package:firebase_auth/firebase_auth.dart';

/// Нэвтрэлтийн үйлдлийн үр дүн. Амжилттай бол [uid], алдаатай бол [error]
/// (l10n түлхүүр, жишээ нь `err.emailTaken`).
class AuthResult {
  const AuthResult.ok(this.uid, {this.displayName}) : error = null;
  const AuthResult.fail(this.error)
      : uid = null,
        displayName = null;

  final String? uid;
  final String? displayName;
  final String? error;
}

/// Бүртгэл, нэвтрэлт, нууц үг сэргээх үйлчилгээ. AppState зөвхөн энэ
/// интерфэйсийг мэддэг тул тестэд хуурамч (fake) хувилбар өгч болно.
abstract class AuthBackend {
  const AuthBackend();

  Future<AuthResult> register({
    required String email,
    required String password,
    required String displayName,
  });

  Future<AuthResult> signIn({required String email, required String password});

  /// Нууц үг шинэчлэх холбоосыг и-мэйлээр илгээнэ. Амжилттай бол null.
  Future<String?> sendPasswordReset(String email, {String? languageCode});

  /// Одоогийн нууц үгээр баталгаажуулаад шинэ нууц үг тохируулна.
  Future<String?> changePassword({
    required String email,
    required String current,
    required String next,
  });

  Future<void> signOut();

  /// Одоо нэвтэрсэн Firebase хэрэглэгчийн uid (нэвтрээгүй бол null).
  /// Cloud Firestore дахь тэмдэглэлийн зам `users/{uid}/...`-д хэрэглэнэ.
  String? get currentUid;
}

/// Firebase Authentication (и-мэйл + нууц үг).
class FirebaseAuthBackend extends AuthBackend {
  const FirebaseAuthBackend();

  FirebaseAuth get _auth => FirebaseAuth.instance;

  @override
  String? get currentUid {
    try {
      return _auth.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AuthResult> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;
      await user.updateDisplayName(displayName);
      return AuthResult.ok(user.uid, displayName: displayName);
    } on FirebaseAuthException catch (e) {
      return AuthResult.fail(errorKey(e.code));
    } catch (_) {
      return const AuthResult.fail('err.unknown');
    }
  }

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;
      return AuthResult.ok(user.uid, displayName: user.displayName);
    } on FirebaseAuthException catch (e) {
      return AuthResult.fail(errorKey(e.code));
    } catch (_) {
      return const AuthResult.fail('err.unknown');
    }
  }

  @override
  Future<String?> sendPasswordReset(String email, {String? languageCode}) async {
    try {
      if (languageCode != null) await _auth.setLanguageCode(languageCode);
      await _auth.sendPasswordResetEmail(email: email);
      return null;
    } on FirebaseAuthException catch (e) {
      return errorKey(e.code);
    } catch (_) {
      return 'err.unknown';
    }
  }

  @override
  Future<String?> changePassword({
    required String email,
    required String current,
    required String next,
  }) async {
    try {
      var user = _auth.currentUser;
      if (user == null) {
        // Апп нээгдэхэд Firebase-ийн сесс дууссан байж болно: дахин нэвтэрнэ.
        final cred = await _auth.signInWithEmailAndPassword(
          email: email,
          password: current,
        );
        user = cred.user!;
      } else {
        await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: email, password: current),
        );
      }
      await user.updatePassword(next);
      return null;
    } on FirebaseAuthException catch (e) {
      return errorKey(e.code);
    } catch (_) {
      return 'err.unknown';
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // Гарах үед алдаа гарсан ч апп доторх сесс хаагдсан хэвээр байна.
    }
  }

  /// Firebase-ийн алдааны кодыг апп доторх l10n түлхүүр болгоно.
  static String errorKey(String code) => switch (code) {
        'email-already-in-use' => 'err.emailTaken',
        'invalid-email' => 'err.emailInvalid',
        'weak-password' => 'err.passwordShort',
        'user-not-found' => 'err.noAccount',
        'wrong-password' => 'err.wrongPassword',
        'invalid-credential' || 'invalid-login-credentials' => 'err.invalidCredential',
        'user-disabled' => 'err.userDisabled',
        'too-many-requests' => 'err.tooMany',
        'network-request-failed' => 'err.network',
        'operation-not-allowed' => 'err.notEnabled',
        _ => 'err.unknown',
      };
}
