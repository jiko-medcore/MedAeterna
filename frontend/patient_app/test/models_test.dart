import 'package:flutter_test/flutter_test.dart';
import 'package:medcore/features/history/data/models/medical_history_model.dart';
import 'package:medcore/features/home/data/models/user_summary_model.dart';
import 'package:medcore/features/profile/data/models/consent_model.dart';
import 'package:medcore/features/profile/data/models/profile_model.dart';

void main() {
  group('ProfileModel.fromJson', () {
    test('parses valid payload, trims fullName, and converts metrics', () {
      final profile = ProfileModel.fromJson({
        'id': 'p1',
        'first_name': ' Ada ',
        'middle_name': ' Lovelace ',
        'last_name': ' Byron ',
        'blood_group': 'O+',
        'fhir_metadata': <dynamic, dynamic>{
          'height': 168,
          'weight': '62.5',
          'genotype': 'AA',
          'allergies': ['Penicillin'],
          'chronic_conditions': ['Asthma'],
        },
      });

      expect(profile.id, 'p1');
      expect(profile.fullName, 'Ada Lovelace Byron');
      expect(profile.height, 168.0);
      expect(profile.weight, 62.5);
      expect(profile.genotype, 'AA');
      expect(profile.allergies, ['Penicillin']);
      expect(profile.chronicConditions, ['Asthma']);
    });

    test('handles null or non-map fhir_metadata and bad numeric values safely', () {
      final profile = ProfileModel.fromJson({
        'first_name': 'John',
        'last_name': 'Doe',
        'fhir_metadata': {
          'height': 'invalid',
          'weight': null,
        },
      });

      expect(profile.fullName, 'John Doe');
      expect(profile.height, isNull);
      expect(profile.weight, isNull);
      expect(profile.allergies, isEmpty);
    });
  });

  group('UserSummaryModel.fromJson', () {
    test('parses user summary, vitals, prescriptions, and reminders', () {
      final summary = UserSummaryModel.fromJson({
        'user': {
          'fullName': 'Micah Chu',
          'avatarUrl': 'https://example.com/avatar.png',
        },
        'vitals': {
          'bloodGroup': 'A+',
          'genotype': 'AS',
          'allergies': ['Peanuts', 'Dust'],
        },
        'activePrescriptions': [
          {
            'id': 42,
            'drug_name': 'Amoxicillin',
            'dosage': '500mg',
          },
        ],
        'upcomingReminders': [],
      });

      expect(summary.fullName, 'Micah Chu');
      expect(summary.vitals.bloodGroup, 'A+');
      expect(summary.vitals.genotype, 'AS');
      expect(summary.vitals.allergies, ['Peanuts', 'Dust']);
      expect(summary.activePrescriptions, hasLength(1));
      expect(summary.activePrescriptions.first.id, '42');
      expect(summary.activePrescriptions.first.drugName, 'Amoxicillin');
      expect(summary.upcomingReminders, isEmpty);
    });
  });

  group('MedicalHistoryItem.fromJson', () {
    test('resolves lab event type and actionText correctly', () {
      final item = MedicalHistoryItem.fromJson({
        'id': 'hist_1',
        'eventDate': '2026-03-10T09:30:00Z',
        'eventType': 'Lab Result',
        'facilityName': 'MedCore Diagnostics',
        'providerName': 'Dr. Patel',
        'description': 'Complete Blood Count',
        'relatedLabId': 'lab_99',
      });

      expect(item.id, 'hist_1');
      expect(item.type, 'lab');
      expect(item.actionText, 'VIEW LAB RESULT');
      expect(item.title, 'MedCore Diagnostics');
      expect(item.subtitle, 'Dr. Patel');
      expect(item.relatedLabId, 'lab_99');
    });
  });

  group('ConsentModel.fromJson', () {
    test('parses nested organization and practitioner info', () {
      final consent = ConsentModel.fromJson({
        'id': 'c1',
        'organization_id': 'org_1',
        'consent_type': 'treatment',
        'access_level': 'read',
        'status': 'active',
        'expires_at': '2026-12-31T23:59:00Z',
        'organizations': {'id': 'org_1', 'name': 'General Hospital'},
        'practitioners': {'first_name': 'Jane', 'last_name': 'Doe'},
      });

      expect(consent.id, 'c1');
      expect(consent.isActive, isTrue);
      expect(consent.organizationName, 'General Hospital');
      expect(consent.practitionerName, 'Jane Doe');
      expect(consent.expiresAt, isNotNull);
    });
  });
}
