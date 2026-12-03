class ConsentModel {
  final String id;
  final String organizationId;
  final String? organizationName;
  final String? practitionerId;
  final String? practitionerName;
  final String consentType;
  final String accessLevel;
  final String? purposeOfUse;
  final String status;
  final DateTime? effectiveFrom;
  final DateTime? expiresAt;
  final DateTime? revokedAt;
  final String? revokedReason;

  const ConsentModel({
    required this.id,
    required this.organizationId,
    this.organizationName,
    this.practitionerId,
    this.practitionerName,
    required this.consentType,
    required this.accessLevel,
    this.purposeOfUse,
    required this.status,
    this.effectiveFrom,
    this.expiresAt,
    this.revokedAt,
    this.revokedReason,
  });

  bool get isActive => status.toLowerCase() == 'active';

  factory ConsentModel.fromJson(Map<String, dynamic> json) {
    final orgMap = json['organizations'] is Map
        ? Map<String, dynamic>.from(json['organizations'] as Map)
        : null;
    final practMap = json['practitioners'] is Map
        ? Map<String, dynamic>.from(json['practitioners'] as Map)
        : null;

    String? practName;
    if (practMap != null) {
      final full = [
        practMap['first_name']?.toString() ?? '',
        practMap['last_name']?.toString() ?? '',
      ].where((s) => s.trim().isNotEmpty).join(' ').trim();
      if (full.isNotEmpty) {
        practName = full;
      }
    }

    return ConsentModel(
      id: json['id']?.toString() ?? '',
      organizationId: json['organization_id']?.toString() ?? '',
      organizationName: orgMap?['name']?.toString(),
      practitionerId: json['practitioner_id']?.toString(),
      practitionerName: practName,
      consentType: json['consent_type']?.toString() ?? 'general',
      accessLevel: json['access_level']?.toString() ?? 'read',
      purposeOfUse: json['purpose_of_use']?.toString(),
      status: json['status']?.toString() ?? 'active',
      effectiveFrom: json['effective_from'] != null
          ? DateTime.tryParse(json['effective_from'].toString())
          : null,
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString())
          : null,
      revokedAt: json['revoked_at'] != null
          ? DateTime.tryParse(json['revoked_at'].toString())
          : null,
      revokedReason: json['revoked_reason']?.toString(),
    );
  }
}
