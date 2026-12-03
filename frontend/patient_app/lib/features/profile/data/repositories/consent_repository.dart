import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/api_service.dart';
import '../models/consent_model.dart';

final consentRepositoryProvider = Provider<ConsentRepository>((ref) {
  return ConsentRepository(ref.watch(apiServiceProvider));
});

class ConsentRepository {
  final ApiService _apiService;

  ConsentRepository(this._apiService);

  Future<List<ConsentModel>> fetchMyConsents() async {
    final response = await _apiService.get('/consents/me');
    if (response is List) {
      return response
          .whereType<Map>()
          .map((e) => ConsentModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return [];
  }

  Future<ConsentModel> grantConsent({
    required String organizationId,
    String? practitionerId,
    required String consentType,
    required String accessLevel,
    String? purposeOfUse,
    required DateTime expiresAt,
  }) async {
    final payload = <String, dynamic>{
      'organization_id': organizationId,
      if (practitionerId != null && practitionerId.trim().isNotEmpty)
        'practitioner_id': practitionerId.trim(),
      'consent_type': consentType,
      'access_level': accessLevel,
      if (purposeOfUse != null && purposeOfUse.trim().isNotEmpty)
        'purpose_of_use': purposeOfUse.trim(),
      // Backend SPEC-05 rejects emergency_access != false and naive datetimes.
      'emergency_access': false,
      'effective_from': DateTime.now().toUtc().toIso8601String(),
      'expires_at': expiresAt.toUtc().toIso8601String(),
    };

    final response = await _apiService.post(
      '/consents/grant',
      payload,
      requiresAuth: true,
    );
    return ConsentModel.fromJson(Map<String, dynamic>.from(response as Map));
  }

  Future<void> revokeConsent({
    required String consentId,
    String? reason,
  }) async {
    await _apiService.post(
      '/consents/revoke',
      {
        'consent_id': consentId,
        if (reason != null && reason.trim().isNotEmpty)
          'revoked_reason': reason.trim(),
      },
      requiresAuth: true,
    );
  }
}
