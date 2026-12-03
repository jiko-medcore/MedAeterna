import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../../core/network/api_client.dart';
import '../../../patient_search/presentation/providers/selected_patient_provider.dart';
import '../../data/models/medical_history_model.dart';
import '../../data/repositories/patient_history_repository.dart';

part 'patient_history_provider.g.dart';

@riverpod
PatientHistoryRepository patientHistoryRepository(Ref ref) {
  return PatientHistoryRepository.instance;
}

@riverpod
Future<List<MedicalHistoryItem>> patientMedicalHistory(Ref ref) async {
  final repo = ref.watch(patientHistoryRepositoryProvider);
  final apiClient = ref.watch(apiClientProvider);
  final selectedPatient = ref.watch(selectedPatientProvider);

  // Re-run this provider whenever the history ValueNotifier changes
  void listener() => ref.invalidateSelf();
  repo.history.addListener(listener);
  ref.onDispose(() => repo.history.removeListener(listener));

  return repo.getMedicalHistory(
    apiClient: apiClient,
    patientId: selectedPatient?.id,
  );
}
