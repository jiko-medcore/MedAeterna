import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class PractitionerProfile {
  final String id;
  final String firstName;
  final String lastName;
  final String? middleName;
  final String? email;
  final String? phone;
  final String? photo;
  final List<String> specialties;

  const PractitionerProfile({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.middleName,
    this.email,
    this.phone,
    this.photo,
    this.specialties = const [],
  });

  String get displayName {
    final name = [firstName, lastName]
        .where((s) => s.trim().isNotEmpty)
        .join(' ')
        .trim();
    return name.isNotEmpty ? 'Dr. $name' : 'Clinician';
  }

  String get primarySpecialty =>
      specialties.isNotEmpty ? specialties.first : 'Medical Practitioner';

  factory PractitionerProfile.fromJson(Map<String, dynamic> json) {
    final rawSpecialties = json['specialties'];
    final parsedSpecialties = <String>[];
    if (rawSpecialties is List) {
      for (final item in rawSpecialties) {
        if (item is Map) {
          final text = item['text'] ??
              item['display'] ??
              (item['coding'] is List && (item['coding'] as List).isNotEmpty
                  ? (item['coding'] as List).first['display']
                  : null);
          if (text != null && text.toString().trim().isNotEmpty) {
            parsedSpecialties.add(text.toString());
          }
        } else if (item != null && item.toString().trim().isNotEmpty) {
          parsedSpecialties.add(item.toString());
        }
      }
    }

    return PractitionerProfile(
      id: json['id']?.toString() ?? '',
      firstName: json['first_name']?.toString() ?? '',
      lastName: json['last_name']?.toString() ?? '',
      middleName: json['middle_name']?.toString(),
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      photo: json['photo']?.toString(),
      specialties: parsedSpecialties,
    );
  }
}

class PractitionerRepository {
  final ApiClient _apiClient;

  PractitionerRepository(this._apiClient);

  Future<PractitionerProfile?> fetchMyProfile() async {
    final response = await _apiClient.dio.get('/practitioners/me');
    final data = response.data;
    if (data is Map) {
      return PractitionerProfile.fromJson(Map<String, dynamic>.from(data));
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> fetchMyRoles() async {
    final response = await _apiClient.dio.get('/practitioner-roles/me');
    final data = response.data;
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> fetchAppointmentsForPractitioner(
    String practitionerId, {
    String? organizationId,
  }) async {
    final encodedId = Uri.encodeComponent(practitionerId);
    final response = await _apiClient.dio.get(
      '/appointments/practitioner/$encodedId',
      queryParameters: {
        if (organizationId != null && organizationId.isNotEmpty)
          'organization_id': organizationId,
      },
    );
    final data = response.data;
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (data is Map && data['data'] is List) {
      return (data['data'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }
}

final practitionerRepositoryProvider = Provider<PractitionerRepository>((ref) {
  return PractitionerRepository(ref.watch(apiClientProvider));
});

final practitionerProfileProvider = FutureProvider<PractitionerProfile?>((ref) {
  return ref.read(practitionerRepositoryProvider).fetchMyProfile();
});

final practitionerAppointmentsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final repo = ref.read(practitionerRepositoryProvider);
  final profile = await ref.watch(practitionerProfileProvider.future);
  if (profile == null || profile.id.isEmpty) {
    return [];
  }

  String? orgId;
  try {
    final roles = await repo.fetchMyRoles();
    if (roles.isNotEmpty) {
      orgId = roles.first['organization_id']?.toString();
    }
  } catch (_) {
    // Let backend resolve single-org practitioners when role list is omitted.
  }

  return repo.fetchAppointmentsForPractitioner(
    profile.id,
    organizationId: orgId,
  );
});
