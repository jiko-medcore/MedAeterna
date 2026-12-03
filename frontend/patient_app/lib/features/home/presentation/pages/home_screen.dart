import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../widgets/vitals_card.dart';
import '../widgets/reminder_card.dart';
import '../widgets/prescription_card.dart';
import '../widgets/activity_item.dart';
import '../widgets/flow_vital_card.dart';
import '../../data/models/vital_model.dart';
import '../../data/models/prescription_model.dart';
import '../../data/models/user_summary_model.dart';

import '../providers/home_controller.dart';
import '../providers/home_data_provider.dart';
import '../../../profile/presentation/providers/profile_provider.dart';
import '../../../profile/data/models/profile_model.dart';

import '../../../allergies/presentation/pages/allergies_screen.dart';
import '../../../reminders/presentation/pages/add_reminder_screen.dart';
import '../../../reminders/presentation/pages/reminders_screen.dart';
import '../../../profile/presentation/pages/profile_screen.dart';
import '../../../history/presentation/pages/medical_history_screen.dart';
import '../../../history/presentation/pages/medical_records_screen.dart';
import '../../../upload/presentation/pages/new_upload_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Attempt to sync any offline updates
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(profileProvider.notifier).syncPendingUpdates();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Watch the provider to rebuild when index changes
    final currentIndex = ref.watch(homeIndexProvider);
    final vitalsAsync = ref.watch(vitalsProvider);
    final remindersAsync = ref.watch(remindersProvider);
    final activityAsync = ref.watch(recentActivityProvider);
    final prescriptionsAsync = ref.watch(prescriptionsProvider);
    final summaryAsync = ref.watch(userSummaryProvider);
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: currentIndex == 0
          ? AppBar(
              title: Row(
                children: [
                  // Avatar: use real API avatar if available from profile (with fallback if 60s signed URL expires)
                  profileAsync.when(
                    data: (profile) {
                      final url = profile.profileImageUrl;
                      return CircleAvatar(
                        backgroundColor: AppColors.primaryVariant,
                        child: url != null && url.isNotEmpty
                            ? ClipOval(
                                child: Image.network(
                                  url,
                                  width: 40,
                                  height: 40,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person,
                                    color: AppColors.primary,
                                  ),
                                ),
                              )
                            : const Icon(Icons.person, color: AppColors.primary),
                      );
                    },
                    loading: () => const CircleAvatar(
                      backgroundColor: Colors.grey,
                      child: Icon(Icons.person, color: Colors.white),
                    ),
                    error: (_, __) => const CircleAvatar(
                      child: Icon(Icons.person),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Name: use real name from profile
                  profileAsync.when(
                    data: (profile) => Text(
                      'Hello, ${profile.firstName}',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    loading: () => Text(
                      'Loading...',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    error: (_, __) => Text(
                      'Hello!',
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: Icon(
                    ref.watch(themeProvider) == ThemeMode.dark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                  tooltip: ref.watch(themeProvider) == ThemeMode.dark
                      ? 'Switch to light mode'
                      : 'Switch to dark mode',
                  onPressed: () {
                    final current = ref.read(themeProvider);
                    ref.read(themeProvider.notifier).setTheme(
                          current == ThemeMode.dark
                              ? ThemeMode.light
                              : ThemeMode.dark,
                        );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.notifications_outlined),
                  onPressed: () {},
                ),
                const SizedBox(width: 8),
              ],
            )
          : null,
      body: IndexedStack(
        index: currentIndex,
        children: [
          // Index 0: Home
          SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),
                  // Vitals Section
                  Text(
                    "My Vitals",
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Vitals: prefer offline-first profile cache, fall back to Hive/mock
                  profileAsync.when(
                    data: (profile) => _buildVitalsGrid(
                      profile,
                      profile.gender?.toLowerCase() == 'female',
                      vitalsAsync,
                    ),
                    loading: () => const SizedBox(
                      height: 200,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (e, _) => const Center(child: Text('Failed to load profile')),
                  ),

                  const SizedBox(height: 32),

                  // Reminders Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Reminders",
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const RemindersScreen(),
                            ),
                          );
                        },
                        child: Text(
                          "See All",
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  remindersAsync.when(
                    data: (reminders) {
                      if (reminders.isEmpty) {
                        return Container(
                          height: 140,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.notifications_off_outlined,
                                color: Colors.grey,
                                size: 40,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "No reminders set",
                                style: TextStyle(color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        );
                      }
                      return SizedBox(
                        height: 140,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: reminders.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(width: 16),
                          itemBuilder: (context, index) {
                            return ReminderCard(reminder: reminders[index]);
                          },
                        ),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, stack) => Text('Error: $err'),
                  ),
                  const SizedBox(height: 32),

                  // Prescriptions Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Ongoing Prescriptions",
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const MedicalRecordsScreen(
                                initialTab: "Prescriptions",
                              ),
                            ),
                          );
                        },
                        child: Text(
                          "Manage",
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Prescriptions: prefer live API data, fall back to local
                  summaryAsync.when(
                    data: (summary) => _buildApiPrescriptions(
                      summary.activePrescriptions,
                    ),
                    loading: () => prescriptionsAsync.when(
                      data: (list) => _buildLocalPrescriptions(list),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Text('Error: $e'),
                    ),
                    error: (_, __) => prescriptionsAsync.when(
                      data: (list) => _buildLocalPrescriptions(list),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Text('Error: $e'),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Recent Activity Section
                  Text(
                    "Recent Activity",
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  activityAsync.when(
                    data: (activities) {
                      if (activities.isEmpty) {
                        return Container(
                          padding: const EdgeInsets.all(32),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.history, color: Colors.grey, size: 48),
                              const SizedBox(height: 16),
                              Text(
                                "No activities yet",
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      return Column(
                        children: activities
                            .map(
                              (activity) => ActivityItem(
                                title: activity.title,
                                subtitle: activity.subtitle,
                                date: activity.date,
                                icon: activity.icon,
                                iconColor: activity.iconColor,
                                iconBackgroundColor:
                                    activity.iconBackgroundColor,
                              ),
                            )
                            .toList(),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, stack) => Text('Error: $err'),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
          // Index 1: History
          const MedicalHistoryScreen(),
          // Index 2: Add Record
          const NewUploadScreen(isTab: true),
          // Index 3: Profile
          const ProfileScreen(isTab: true),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: Colors.grey,
        showUnselectedLabels: true,
        currentIndex: currentIndex,
        onTap: (index) {
          // Update state using the provider
          ref.read(homeIndexProvider.notifier).setIndex(index);
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.grid_view), label: 'Home'),
          BottomNavigationBarItem(
            icon: Icon(Icons.folder_outlined),
            label: 'History',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_circle, size: 40),
            label: 'Add Record',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  // ── Private builder methods ───────────────────────────────────────────────

  /// Builds the vitals grid from the offline-first profile cache, using the
  /// menstrual cycle vital from the local provider to preserve flow-day logic.
  Widget _buildVitalsGrid(
    ProfileModel profile,
    bool isFemale,
    AsyncValue<List<VitalModel>> vitalsAsync,
  ) {
    // Build the list of VitalModel cards from the offline-first profile cache
    final apiVitals = <VitalModel>[
      VitalModel(
        title: profile.bloodGroup ?? '—',
        subtitle: 'Blood Group',
        icon: Icons.water_drop_outlined,
        iconColor: AppColors.primary,
        iconBackgroundColor: AppColors.primaryVariant,
        actionType: VitalActionType.openProfile,
      ),
      if (profile.genotype != null && profile.genotype!.trim().isNotEmpty)
        VitalModel(
          title: profile.genotype!,
          subtitle: 'Genotype',
          icon: Icons.fingerprint,
          iconColor: Colors.grey,
          iconBackgroundColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF2A2A2A)
              : const Color(0xFFF5F5F5),
        ),
      VitalModel(
        title: profile.chronicConditions.isNotEmpty
            ? profile.chronicConditions.first
            : profile.allergies.isNotEmpty
                ? profile.allergies.first
                : 'None',
        titlesList: [
          ...profile.chronicConditions,
          ...profile.allergies,
        ].isEmpty
            ? ['None']
            : [
                ...profile.chronicConditions,
                ...profile.allergies,
              ],
        subtitle: 'Medical Alerts',
        icon: Icons.warning_amber_rounded,
        iconColor: AppColors.redAccent,
        iconBackgroundColor: Colors.white,
        backgroundColor: AppColors.redBackground,
        showChevron: true,
        titleColor: AppColors.redAccent,
        actionType: VitalActionType.openAllergies,
      ),
      const VitalModel(
        title: 'Set',
        subtitle: 'Reminder',
        icon: Icons.medical_services_outlined,
        iconColor: Color(0xFF009688),
        iconBackgroundColor: Colors.white,
        backgroundColor: Color(0xFFE0F2F1),
        titleColor: Color(0xFF009688),
        actionType: VitalActionType.openReminder,
      ),
    ];

    // If female, try to inject the flow card from the local provider
    final displayVitals = isFemale
        ? vitalsAsync.maybeWhen(
            data: (localVitals) {
              final flowCard = localVitals.where((v) => v.isFlow).firstOrNull;
              if (flowCard != null) {
                return [apiVitals[0], flowCard, apiVitals[2], apiVitals[3]];
              }
              return apiVitals;
            },
            orElse: () => apiVitals,
          )
        : apiVitals;

    return _buildVitalsFromLocal(displayVitals);
  }

  Widget _buildVitalsFromLocal(List<VitalModel> vitals) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.1,
      children: vitals.map((vital) {
        if (vital.isFlow) return FlowVitalCard(vital: vital);
        return VitalsCard(
          title: vital.title,
          subtitle: vital.subtitle,
          icon: vital.icon,
          iconColor: vital.iconColor,
          iconBackgroundColor: vital.iconBackgroundColor,
          backgroundColor: vital.backgroundColor ?? Colors.white,
          showChevron: vital.showChevron,
          onTap: () => _handleVitalTap(vital.actionType),
          titleColor: vital.titleColor,
          secondaryTitle: vital.secondaryTitle,
          secondarySubtitle: vital.secondarySubtitle,
        );
      }).toList(),
    );
  }

  /// Routes to the appropriate screen based on the [VitalActionType].
  void _handleVitalTap(VitalActionType action) {
    switch (action) {
      case VitalActionType.openAllergies:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AllergiesScreen()),
        );
        break;
      case VitalActionType.openReminder:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddReminderScreen()),
        );
        break;
      case VitalActionType.openProfile:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProfileScreen()),
        );
        break;
      case VitalActionType.none:
        break;
    }
  }

  Widget _buildApiPrescriptions(List<ActivePrescriptionModel> prescriptions) {
    if (prescriptions.isEmpty) return _emptyPrescriptions();
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: prescriptions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final p = prescriptions[index];
        // Map to the existing PrescriptionModel widget shape
        final localModel = PrescriptionModel(
          id: p.id,
          title: p.drugName,
          subtitle: p.category ?? 'Medication',
          dosage: p.dosage ?? '—',
          schedule: p.schedule ?? '—',
          icon: Icons.medication_outlined,
        );
        return PrescriptionCard(
          prescription: localModel,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const MedicalRecordsScreen(
                initialTab: 'Prescriptions',
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLocalPrescriptions(List<PrescriptionModel> prescriptions) {
    if (prescriptions.isEmpty) return _emptyPrescriptions();
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: prescriptions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (context, index) => PrescriptionCard(
        prescription: prescriptions[index],
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const MedicalRecordsScreen(
              initialTab: 'Prescriptions',
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyPrescriptions() {
    return Container(
      padding: const EdgeInsets.all(32),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(Icons.medication_outlined, color: Colors.grey, size: 48),
          const SizedBox(height: 16),
          Text(
            'No active prescriptions',
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
