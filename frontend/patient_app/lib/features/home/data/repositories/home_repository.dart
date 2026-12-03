import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/vital_model.dart';
import '../models/reminder_model.dart';
import '../models/prescription_model.dart';
import '../../../history/data/models/medical_history_model.dart';

class HomeRepository {
  Future<List<PrescriptionModel>> getPrescriptions() async {
    final box = Hive.box<PrescriptionModel>('prescriptions');
    return box.values.toList();
  }

  Future<void> addPrescription(PrescriptionModel prescription) async {
    final box = Hive.box<PrescriptionModel>('prescriptions');
    await box.put(prescription.id, prescription);
  }

  /// Returns [VitalModel] entries that require local/calculated data.
  /// Currently that is only the menstrual-flow card (female users only).
  /// All other vitals (blood group, genotype, medical alerts) are derived
  /// from [ProfileModel] in the presentation layer.
  Future<List<VitalModel>> getVitals({bool isFemale = false}) async {
    if (!isFemale) return [];

    return const [
      VitalModel(
        title: 'Flow',
        subtitle: 'Flow',
        icon: Icons.water_drop,
        iconColor: Colors.red,
        iconBackgroundColor: Colors.red,
        isFlow: true,
      ),
    ];
  }

  Future<List<ReminderModel>> getReminders() async {
    final box = Hive.box<ReminderModel>('reminders');
    return box.values.toList();
  }

  Future<void> addReminder(ReminderModel reminder) async {
    final box = Hive.box<ReminderModel>('reminders');
    await box.add(reminder);
  }

  // ── In-Memory Medical History (retained for future development) ─────────────
  final List<MedicalHistoryItem> _medicalHistory = [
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
  ];

  Future<List<MedicalHistoryItem>> getMedicalHistory() async {
    return _medicalHistory;
  }

  Future<void> addMedicalHistory(MedicalHistoryItem item) async {
    _medicalHistory.insert(0, item);
  }
}
