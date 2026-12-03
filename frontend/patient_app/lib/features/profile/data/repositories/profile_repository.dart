import 'dart:convert';
import 'dart:typed_data';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/api_service.dart';
import '../models/profile_model.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final apiService = ref.watch(apiServiceProvider);
  return ProfileRepository(apiService);
});

class ProfileRepository {
  final ApiService _apiService;
  static const String _boxName = 'profile_cache';
  static const String _cacheKey = 'my_profile';

  ProfileRepository(this._apiService);

  Future<Box<String>> _getBox() async {
    if (!Hive.isBoxOpen(_boxName)) {
      return await Hive.openBox<String>(_boxName);
    }
    return Hive.box<String>(_boxName);
  }

  Future<ProfileModel> fetchProfile() async {
    final box = await _getBox();

    try {
      final response = await _apiService.get('/patients/me');
      final Map<String, dynamic> responseMap = Map<String, dynamic>.from(response as Map);
      
      // Merge local fhir_metadata cache if response fhir_metadata is empty/missing
      final cachedData = box.get(_cacheKey);
      if (cachedData != null) {
        try {
          final Map<String, dynamic> cachedMap = jsonDecode(cachedData) as Map<String, dynamic>;
          final cachedFhir = cachedMap['fhir_metadata'];
          final responseFhir = responseMap['fhir_metadata'];
          
          bool isResponseFhirEmpty = responseFhir == null || 
              (responseFhir is Map && (responseFhir.isEmpty || (responseFhir['resourceType'] == 'Patient' && responseFhir.length == 1)));
          
          if (cachedFhir != null && isResponseFhirEmpty) {
            responseMap['fhir_metadata'] = cachedFhir;
          }
        } catch (_) {
          // Ignore cache parsing errors and proceed
        }
      }
      
      // Save raw JSON to cache for offline access
      final jsonString = jsonEncode(responseMap);
      await box.put(_cacheKey, jsonString);

      return ProfileModel.fromJson(responseMap);
    } catch (e) {
      // If network fails, attempt to load from cache
      final cachedData = box.get(_cacheKey);
      if (cachedData != null) {
        final decoded = jsonDecode(cachedData);
        return ProfileModel.fromJson(decoded as Map<String, dynamic>);
      }
      
      // If no cache exists, rethrow the original error
      rethrow;
    }
  }

  static const String _syncQueueBox = 'profile_sync_queue';

  Future<Box<String>> _getSyncQueueBox() async {
    if (!Hive.isBoxOpen(_syncQueueBox)) {
      return await Hive.openBox<String>(_syncQueueBox);
    }
    return Hive.box<String>(_syncQueueBox);
  }

  static const List<String> _patientUpdateFields = [
    'first_name',
    'last_name',
    'middle_name',
    'date_of_birth',
    'gender',
    'blood_group',
    'marital_status',
    'phone',
    'email',
    'address',
    'emergency_contact_name',
    'emergency_contact_phone',
  ];

  /// Builds a payload containing only the fields allowed by backend
  /// `PATIENT_PROFILE_UPDATE_FIELDS` / `PatientUpdate` so updates do not fail
  /// with 403/422. `fhir_metadata` stays cached locally until backend supports it.
  Map<String, dynamic> _buildBackendUpdatePayload(
    Map<String, dynamic> mergedMap,
  ) {
    final out = <String, dynamic>{};
    for (final field in _patientUpdateFields) {
      out[field] = mergedMap[field];
    }
    return out;
  }

  Future<String?> fetchMedicalId() async {
    final response = await _apiService.get('/patients/medical-id');
    if (response is Map) {
      return response['medical_id']?.toString();
    }
    return null;
  }

  Future<Uint8List> fetchPatientQrBytes(String patientId) {
    final encodedId = Uri.encodeComponent(patientId);
    return _apiService.getBytes('/patients/$encodedId/qr');
  }

  Future<ProfileModel> updateProfile(Map<String, dynamic> payload) async {
    final box = await _getBox();
    
    // 1. Optimistic Update Locally
    final cachedData = box.get(_cacheKey);
    Map<String, dynamic> mergedMap = {};
    if (cachedData != null) {
      mergedMap = Map<String, dynamic>.from(jsonDecode(cachedData) as Map);
    }
    
    payload.forEach((key, value) {
      if (key == 'fhir_metadata' && mergedMap.containsKey('fhir_metadata')) {
        final Map<String, dynamic> mergedFhir = Map<String, dynamic>.from(mergedMap['fhir_metadata'] as Map);
        (value as Map<String, dynamic>).forEach((k, v) => mergedFhir[k] = v);
        mergedMap['fhir_metadata'] = mergedFhir;
      } else {
        mergedMap[key] = value;
      }
    });

    await box.put(_cacheKey, jsonEncode(mergedMap));
    final optimisticProfile = ProfileModel.fromJson(mergedMap);
    final networkPayload = _buildBackendUpdatePayload(mergedMap);

    // 2. Attempt Network Request
    try {
      final response = await _apiService.put('/patients/profile/me', networkPayload);
      final Map<String, dynamic> responseMap = Map<String, dynamic>.from(response as Map);
      
      if (!responseMap.containsKey('fhir_metadata') && mergedMap.containsKey('fhir_metadata')) {
        responseMap['fhir_metadata'] = mergedMap['fhir_metadata'];
      }
      
      await box.put(_cacheKey, jsonEncode(responseMap));
      return ProfileModel.fromJson(responseMap);
    } catch (e) {
      // 3. Queue for background sync on network failure
      final syncBox = await _getSyncQueueBox();
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      await syncBox.put(timestamp, jsonEncode(networkPayload));
      
      return optimisticProfile;
    }
  }

  Future<void> syncPendingUpdates() async {
    final syncBox = await _getSyncQueueBox();
    if (syncBox.isEmpty) return;

    final keys = syncBox.keys.toList();
    for (final key in keys) {
      final payloadStr = syncBox.get(key);
      if (payloadStr != null) {
        try {
          final payload = jsonDecode(payloadStr) as Map<String, dynamic>;
          await _apiService.put('/patients/profile/me', payload);
          await syncBox.delete(key);
        } catch (e) {
          // Abort sync on first failure (e.g. still offline)
          break;
        }
      }
    }
  }
}
