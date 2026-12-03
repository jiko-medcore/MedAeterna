import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/add_allergy_form.dart';
import '../providers/allergy_provider.dart';
import '../../data/models/allergy_model.dart';

class AddAllergyScreen extends ConsumerWidget {
  final AllergyModel? allergyToEdit;

  const AddAllergyScreen({super.key, this.allergyToEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(allergyToEdit != null ? 'Edit Allergen' : 'Add Allergen'), 
        centerTitle: false
      ),
      body: AddAllergyForm(
        initialAllergy: allergyToEdit,
        onSubmit: (name, reaction, severity) async {
          final isCritical = severity == AllergySeverity.severe || severity == AllergySeverity.anaphylactic;
          
          IconData icon;
          if (name.toLowerCase().contains('food') || name.toLowerCase().contains('peanut') || name.toLowerCase().contains('nut')) {
            icon = Icons.no_food;
          } else if (name.toLowerCase().contains('med') || name.toLowerCase().contains('penicillin') || name.toLowerCase().contains('drug')) {
            icon = Icons.medication;
          } else {
            icon = isCritical ? Icons.warning_amber_rounded : Icons.info_outline;
          }

          final newAllergy = AllergyModel(
            id: allergyToEdit?.id ?? 'local_${DateTime.now().millisecondsSinceEpoch}',
            name: name,
            symptoms: reaction,
            severity: severity,
            isCritical: isCritical,
            icon: icon,
          );

          try {
            await ref.read(allergyRepositoryProvider).saveAllergy(newAllergy);
            
            // Refresh list
            ref.invalidate(allergiesProvider);
            if (!context.mounted) return;

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(allergyToEdit != null ? 'Successfully updated allergy' : 'Successfully added allergy'),
                duration: const Duration(seconds: 2),
              ),
            );
            Navigator.of(context).pop();
          } catch (e) {
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Failed to save allergy: $e'),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        },
      ),
    );
  }
}
