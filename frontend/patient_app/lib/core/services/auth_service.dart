import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/allergies/data/models/allergy_model.dart';
import '../../features/history/data/models/medical_history_model.dart';
import '../../features/home/data/models/prescription_model.dart';
import '../../features/home/data/models/reminder_model.dart';
import '../../features/profile/data/models/menstrual_cycle_model.dart';
import 'api_service.dart';

const _kTokenKey = 'medcore_access_token';
const _kUserIdKey = 'medcore_user_id';
const _kUserEmailKey = 'medcore_user_email';

class AuthService {
  // ── Singleton so ApiService and providers share one instance ─────────────
  static final AuthService instance = AuthService._();
  AuthService._();

  // ── SharedPreferences cache ───────────────────────────────────────────────
  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  // ── Token persistence ─────────────────────────────────────────────────────

  Future<void> saveSession({
    required String token,
    required String userId,
    required String email,
  }) async {
    final prefs = await _getPrefs();
    await prefs.setString(_kTokenKey, token);
    await prefs.setString(_kUserIdKey, userId);
    await prefs.setString(_kUserEmailKey, email);
  }

  Future<String?> getToken() async {
    final prefs = await _getPrefs();
    return prefs.getString(_kTokenKey);
  }

  Future<String?> getUserId() async {
    final prefs = await _getPrefs();
    return prefs.getString(_kUserIdKey);
  }

  Future<String?> getUserEmail() async {
    final prefs = await _getPrefs();
    return prefs.getString(_kUserEmailKey);
  }

  Future<void> Function()? onUnauthorized;
  Future<void>? _unauthorizedFuture;

  Future<void> handleUnauthorized() {
    _unauthorizedFuture ??= _performUnauthorizedCleanup().whenComplete(() {
      _unauthorizedFuture = null;
    });
    return _unauthorizedFuture!;
  }

  Future<void> _performUnauthorizedCleanup() async {
    await clearSession();
    await onUnauthorized?.call();
  }

  Future<void> _clearHiveBox<T>(String name) async {
    try {
      if (Hive.isBoxOpen(name)) {
        await Hive.box<T>(name).clear();
      } else {
        await Hive.deleteBoxFromDisk(name);
      }
    } catch (_) {
      // Ignore if Hive is uninitialized (e.g. unit tests) or box type differs.
    }
  }

  Future<void> _clearPatientHiveBoxes() async {
    await _clearHiveBox<PrescriptionModel>('prescriptions');
    await _clearHiveBox<AllergyModel>('local_allergies');
    await _clearHiveBox<MedicalHistoryItem>('local_history');
    await _clearHiveBox<ReminderModel>('reminders');
    await _clearHiveBox<String>('profile_sync_queue');
    await _clearHiveBox<String>('profile_cache');
    await _clearHiveBox<String>('history_cache');
    await _clearHiveBox<MenstrualCycleModel>('menstrual_cycles');
  }

  Future<void> clearSession() async {
    final prefs = await _getPrefs();
    await prefs.remove(_kTokenKey);
    await prefs.remove(_kUserIdKey);
    await prefs.remove(_kUserEmailKey);
    _prefs = null; // reset cache after logout
    await _clearPatientHiveBoxes();
  }

  Future<bool> hasSession() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  // ── API calls (uses a local ApiService instance to avoid circular dep) ────

  late final ApiService _api = ApiService(this);

  /// Returns `{'status': 'success', 'access_token': ..., 'user': {...}}`
  /// or `{'status': 'pending_verification', 'message': ...}`
  Future<Map<String, dynamic>> signup(String email, String password) async {
    final data = await _api.post('/auth/signup', {
      'email': email,
      'password': password,
    }, requiresAuth: false);
    return Map<String, dynamic>.from(data as Map);
  }

  /// Returns the access_token and user info, and persists the session.
  Future<Map<String, dynamic>> login(String email, String password) async {
    final data = await _api.postForm('/auth/login', {
      'username': email,
      'password': password,
    }, requiresAuth: false);

    final result = Map<String, dynamic>.from(data as Map);
    final token = result['access_token'] as String;
    final user = result['user'] as Map;

    await saveSession(
      token: token,
      userId: user['id'].toString(),
      email: user['email'].toString(),
    );

    return result;
  }
}
