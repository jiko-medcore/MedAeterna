import 'package:flutter/foundation.dart';
import '../../../../core/network/api_client.dart';
import '../models/medical_history_model.dart';

class PatientHistoryRepository {
  PatientHistoryRepository._();
  static final PatientHistoryRepository instance = PatientHistoryRepository._();

  // Offline / preview fallback items when no patient is selected or API fails.
  final ValueNotifier<List<MedicalHistoryItem>> history = ValueNotifier([
    MedicalHistoryItem(
      date: DateTime(2023, 10, 24),
      title: "St. Mary's General",
      subtitle: "Dr. Tunde Femi",
      description:
          "Diagnosis: Acute Bronchitis. Prescribed antibiotics and rest for 5 days.",
      actionText: "VIEW LAB RESULTS",
      type: "diagnosis",
    ),
    MedicalHistoryItem(
      date: DateTime(2023, 10, 10),
      title: "Igwe Pharmacy",
      subtitle: "Refill #24930",
      description: "Amoxicillin 500mg",
      actionText: "VIEW PRESCRIPTION",
      type: "pharmacy",
    ),
    MedicalHistoryItem(
      date: DateTime(2023, 8, 12),
      title: "City Orthopedics",
      subtitle: "Dr. Fatima Aba",
      description:
          "Diagnosis: Sprained Ankle (Grade 2). X-Ray negative for fracture.",
      actionText: "VIEW X-RAY",
      type: "diagnosis",
    ),
  ]);

  Future<List<MedicalHistoryItem>> getMedicalHistory({
    ApiClient? apiClient,
    String? patientId,
  }) async {
    if (apiClient != null && patientId != null && patientId.isNotEmpty) {
      try {
        final encodedId = Uri.encodeComponent(patientId);
        final response = await apiClient.dio.get('/patients/$encodedId/timeline');
        final data = response.data;
        final List<dynamic> events = data is Map && data['events'] is List
            ? data['events'] as List<dynamic>
            : (data is List ? data : const []);

        return events
            .whereType<Map>()
            .map((raw) => _mapBackendEvent(Map<String, dynamic>.from(raw)))
            .toList();
      } catch (e) {
        debugPrint('Timeline fetch fallback for $patientId: $e');
      }
    }

    return history.value;
  }

  MedicalHistoryItem _mapBackendEvent(Map<String, dynamic> event) {
    final rawType = (event['type'] ?? '').toString().toLowerCase();
    final String uiType;
    final String? actionText;
    if (rawType.contains('medication') || rawType.contains('pharmacy')) {
      uiType = 'pharmacy';
      actionText = 'VIEW PRESCRIPTION';
    } else if (rawType.contains('observation') || rawType.contains('lab')) {
      uiType = 'lab';
      actionText = 'VIEW LAB RESULTS';
    } else {
      uiType = 'diagnosis';
      actionText = null;
    }

    final title = event['title']?.toString() ?? 'Clinical Event';
    final status = event['status']?.toString();
    final value = event['value'];
    final unit = event['unit']?.toString();
    final description = value != null
        ? '$title: $value${unit != null ? ' $unit' : ''}'
        : (status != null ? '$title ($status)' : title);

    return MedicalHistoryItem(
      date: DateTime.tryParse(event['date']?.toString() ?? '') ?? DateTime.now(),
      title: title,
      subtitle: status ?? rawType.toUpperCase(),
      description: description,
      actionText: actionText,
      type: uiType,
    );
  }

  void addItem(MedicalHistoryItem item) {
    // Add to the beginning of the list to show as most recent
    history.value = [item, ...history.value];
  }
}
