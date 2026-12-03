import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/allergy_model.dart';
import '../providers/allergy_provider.dart';
import '../pages/add_allergy_screen.dart';

class AllergyItem extends ConsumerWidget {
  final AllergyModel allergy;

  const AllergyItem({super.key, required this.allergy});

  Color _getSeverityColor(AllergySeverity severity) {
    switch (severity) {
      case AllergySeverity.anaphylactic:
        return const Color(0xFFD32F2F); // Red 700
      case AllergySeverity.severe:
        return const Color(0xFFE65100); // Orange 900
      case AllergySeverity.moderate:
        return const Color(0xFFF9A825); // Yellow 800
      case AllergySeverity.mild:
        return const Color(0xFF1565C0); // Blue 800
    }
  }

  Color _getBadgeBackgroundColor(AllergySeverity severity) {
    switch (severity) {
      case AllergySeverity.anaphylactic:
        return const Color(0xFFFFEBEE); // Red 50
      case AllergySeverity.severe:
        return const Color(0xFFFFF3E0); // Orange 50
      case AllergySeverity.moderate:
        return const Color(0xFFFFFDE7); // Yellow 50
      case AllergySeverity.mild:
        return const Color(0xFFE3F2FD); // Blue 50
    }
  }

  String _getSeverityLabel(AllergySeverity severity) {
    switch (severity) {
      case AllergySeverity.anaphylactic:
        return 'Anaphylactic';
      case AllergySeverity.severe:
        return 'Severe';
      case AllergySeverity.moderate:
        return 'Moderate';
      case AllergySeverity.mild:
        return 'Mild';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dismissible(
      key: Key(allergy.id),
      direction: DismissDirection.horizontal,
      background: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      secondaryBackground: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) {
        ref.read(allergyRepositoryProvider).deleteAllergy(allergy);
        ref.invalidate(allergiesProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${allergy.name} deleted'),
            duration: const Duration(seconds: 2),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            offset: const Offset(0, 4),
            blurRadius: 16,
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Left border strip for Critical/Anaphylactic/Severe logic if needed
            // The design shows a red strip for Peanuts and orange for Penicillin.
            if (allergy.isCritical)
              Container(
                width: 6,
                decoration: BoxDecoration(
                  color: _getSeverityColor(allergy.severity),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  ),
                ),
              ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Icon Box
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _getSeverityColor(
                          allergy.severity,
                        ).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        allergy.icon ?? Icons.warning,
                        color: _getSeverityColor(allergy.severity),
                      ),
                    ),
                    const SizedBox(width: 16),

                    // Content
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                allergy.name,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _getBadgeBackgroundColor(
                                    allergy.severity,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _getSeverityColor(
                                      allergy.severity,
                                    ).withOpacity(0.2),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  _getSeverityLabel(allergy.severity),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: _getSeverityColor(allergy.severity),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            allergy.symptoms,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[600],
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 8),
                    // Edit Icon
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => AddAllergyScreen(allergyToEdit: allergy),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 20,
                          color: Colors.grey[400],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
