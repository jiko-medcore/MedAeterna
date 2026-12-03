import 'package:hive/hive.dart';

class ReminderModel extends HiveObject {
  @HiveField(0)
  String title;
  @HiveField(1)
  String subtitle;
  @HiveField(2)
  String tagText;
  @HiveField(3)
  String tagType; // 'medication' | 'appointment' | 'lab' | 'general'
  @HiveField(4)
  String time;
  @HiveField(5)
  String? imageUrl;
  @HiveField(6)
  bool isCompleted;
  @HiveField(7)
  bool isMissed;
  @HiveField(8)
  bool isUrgent;

  ReminderModel({
    required this.title,
    required this.subtitle,
    required this.tagText,
    required this.tagType,
    required this.time,
    this.imageUrl,
    this.isCompleted = false,
    this.isMissed = false,
    this.isUrgent = false,
  });
}
