import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/reminder_model.dart';
import '../../../reminders/presentation/pages/add_reminder_screen.dart';

/// Maps a [ReminderModel.tagType] string to a display color and icon.
/// Keeping this mapping in the presentation layer means the model stays
/// free of Flutter UI types.
({Color color, IconData icon}) _resolveType(String tagType) {
  switch (tagType) {
    case 'appointment':
      return (color: AppColors.primary, icon: Icons.calendar_today_outlined);
    case 'lab':
      return (color: AppColors.blueAccent, icon: Icons.health_and_safety_outlined);
    case 'general':
      return (color: Colors.orange, icon: Icons.note_alt_outlined);
    case 'medication':
    default:
      return (color: const Color(0xFF009688), icon: Icons.medication_outlined);
  }
}

class ReminderCard extends StatelessWidget {
  final ReminderModel reminder;

  const ReminderCard({super.key, required this.reminder});

  @override
  Widget build(BuildContext context) {
    final resolved = _resolveType(reminder.tagType);

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AddReminderScreen(reminder: reminder),
          ),
        );
      },
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.grey.withOpacity(0.05)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            if (reminder.imageUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  reminder.imageUrl!,
                  width: 50,
                  height: 50,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: resolved.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(resolved.icon, color: resolved.color, size: 28),
              ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: reminder.isCompleted
                          ? Colors.green.withOpacity(0.1)
                          : resolved.color.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      reminder.isCompleted ? "Completed" : reminder.tagText,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: reminder.isCompleted
                            ? Colors.green
                            : resolved.color,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    reminder.title,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    reminder.subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
