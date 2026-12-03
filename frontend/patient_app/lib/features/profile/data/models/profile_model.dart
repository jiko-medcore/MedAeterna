class ProfileModel {
  final String id;
  final String? medicalId;
  final String firstName;
  final String lastName;
  final String? middleName;
  final DateTime? dateOfBirth;
  final String? gender;
  final String? bloodGroup;
  final String? maritalStatus;
  final String? phone;
  final String? email;
  final String? address;
  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final String? profileImageUrl;
  final Map<String, dynamic> fhirMetadata;

  ProfileModel({
    required this.id,
    this.medicalId,
    required this.firstName,
    required this.lastName,
    this.middleName,
    this.dateOfBirth,
    this.gender,
    this.bloodGroup,
    this.maritalStatus,
    this.phone,
    this.email,
    this.address,
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.profileImageUrl,
    this.fhirMetadata = const {},
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id'] ?? '',
      medicalId: json['medical_id'],
      firstName: json['first_name'] ?? '',
      lastName: json['last_name'] ?? '',
      middleName: json['middle_name'],
      dateOfBirth: json['date_of_birth'] != null 
          ? DateTime.tryParse(json['date_of_birth']) 
          : null,
      gender: json['gender'],
      bloodGroup: json['blood_group'],
      maritalStatus: json['marital_status'],
      phone: json['phone'],
      email: json['email'],
      address: json['address'],
      emergencyContactName: json['emergency_contact_name'],
      emergencyContactPhone: json['emergency_contact_phone'],
      profileImageUrl: json['profile_image_url'],
      fhirMetadata: json['fhir_metadata'] is Map
          ? Map<String, dynamic>.from(json['fhir_metadata'] as Map)
          : <String, dynamic>{},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'first_name': firstName,
      'last_name': lastName,
      'middle_name': middleName,
      'date_of_birth': dateOfBirth?.toIso8601String().split('T').first,
      'gender': gender,
      'blood_group': bloodGroup,
      'marital_status': maritalStatus,
      'phone': phone,
      'email': email,
      'address': address,
      'emergency_contact_name': emergencyContactName,
      'emergency_contact_phone': emergencyContactPhone,
      'profile_image_url': profileImageUrl,
      'fhir_metadata': fhirMetadata,
    };
  }

  String get fullName {
    final parts = [
      firstName,
      if (middleName != null && middleName!.trim().isNotEmpty) middleName!,
      lastName,
    ].map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    return parts.join(' ');
  }

  double? _parseMetric(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  double? get height => _parseMetric(fhirMetadata['height']);
  double? get weight => _parseMetric(fhirMetadata['weight']);
  String? get genotype => fhirMetadata['genotype'];
  List<String> get allergies {
    final list = fhirMetadata['allergies'];
    if (list is List) {
      return list.map((e) => e.toString()).toList();
    }
    return [];
  }

  List<String> get chronicConditions {
    final list = fhirMetadata['chronic_conditions'];
    if (list is List) {
      return list.map((e) => e.toString()).toList();
    }
    return [];
  }
}
