import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../data/models/patient_models.dart';

class SelectedPatientNotifier extends Notifier<Patient?> {
  @override
  Patient? build() => null;

  void select(Patient patient) {
    state = patient;
  }

  void clear() {
    state = null;
  }
}

final selectedPatientProvider =
    NotifierProvider<SelectedPatientNotifier, Patient?>(
  SelectedPatientNotifier.new,
);

/// Fetches `GET /patients/{patient_id}/summary` for the currently selected patient.
final patientSummaryProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, patientId) async {
  final dio = ref.read(apiClientProvider).dio;
  final encodedId = Uri.encodeComponent(patientId);
  final response = await dio.get('/patients/$encodedId/summary');
  return Map<String, dynamic>.from(response.data as Map);
});
