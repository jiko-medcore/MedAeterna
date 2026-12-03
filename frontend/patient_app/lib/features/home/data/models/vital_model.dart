import 'package:flutter/material.dart';

/// Determines what happens when a vitals card is tapped.
enum VitalActionType {
  none,
  openAllergies,
  openReminder,
  openProfile,
}

class VitalModel {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBackgroundColor;
  final Color? backgroundColor;
  final Color? titleColor;
  final bool showChevron;
  final VitalActionType actionType;

  final bool isFlow;
  final int? flowDay;
  final int? flowTotalDays;
  final List<String>? titlesList;
  final String? secondaryTitle;
  final String? secondarySubtitle;

  const VitalModel({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconBackgroundColor,
    this.backgroundColor,
    this.titleColor,
    this.showChevron = false,
    this.actionType = VitalActionType.none,
    this.isFlow = false,
    this.flowDay,
    this.flowTotalDays,
    this.titlesList,
    this.secondaryTitle,
    this.secondarySubtitle,
  });
}
