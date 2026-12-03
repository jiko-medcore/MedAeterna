import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import '../../../patient_history/data/models/medical_history_model.dart';
import '../../../patient_history/presentation/providers/patient_history_provider.dart';
import '../../../patient_search/data/models/patient_models.dart';
import '../../../patient_search/presentation/providers/selected_patient_provider.dart';

class PatientRecordsScreen extends ConsumerWidget {
  const PatientRecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedPatient = ref.watch(selectedPatientProvider);
    final summaryAsync = selectedPatient != null
        ? ref.watch(patientSummaryProvider(selectedPatient.id))
        : const AsyncData<Map<String, dynamic>>({});
    final summary = summaryAsync.asData?.value ?? const <String, dynamic>{};
    final timelineAsync = ref.watch(patientMedicalHistoryProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Patient Records',
          style: TextStyle(
            color: const Color(0xFF0F172A),
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
            fontFamily: 'Inter',
          ),
        ),
        centerTitle: true,
        actions: [
          Padding(
            padding: EdgeInsets.only(right: 24.w),
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFF059669),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color.fromRGBO(5, 150, 105, 0.3),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: IconButton(
                icon: const Icon(Icons.add, color: Colors.white, size: 24),
                onPressed: () {},
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(left: 24.w, right: 24.w, bottom: 24.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 24.h),
                  _buildPatientProfileHeader(context, selectedPatient),
                  SizedBox(height: 24.h),
                  _buildBloodAndGenotype(selectedPatient),
                  SizedBox(height: 24.h),
                  _buildQuickVitals(summary),
                  SizedBox(height: 24.h),
                  _buildAllergiesAlerts(selectedPatient, summary),
                  SizedBox(height: 24.h),
                  _buildClinicalSummary(summaryAsync, summary),
                  SizedBox(height: 32.h),
                  _buildActivePrescriptions(summary),
                  SizedBox(height: 32.h),
                  _buildActivityTimeline(context, timelineAsync),
                ],
              ),
            ),
          ),
          // Bottom button
          Container(
            padding: EdgeInsets.fromLTRB(24.w, 16.h, 24.w, 32.h),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 56.h,
              child: ElevatedButton(
                onPressed: () {
                  context.push('/add_clinical_note');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                child: Text(
                  'Begin Diagnosis',
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Inter',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatientProfileHeader(BuildContext context, Patient? patient) {
    final name = patient?.fullName ?? 'No Patient Selected';
    final age = patient?.age ?? 'N/A';
    final gender = patient?.gender ?? 'Unknown';
    final medId = patient?.medicalId ?? patient?.id ?? '—';
    final photoUrl = patient?.profileImageUrl;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF1F5F9), width: 3),
            color: const Color(0xFFECFDF5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: photoUrl != null && photoUrl.isNotEmpty
                ? Image.network(
                    photoUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.person,
                      size: 36,
                      color: Color(0xFF059669),
                    ),
                  )
                : const Icon(
                    Icons.person,
                    size: 36,
                    color: Color(0xFF059669),
                  ),
          ),
        ),
        SizedBox(width: 16.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  color: const Color(0xFF0F172A),
                  fontSize: 20.sp,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Inter',
                  letterSpacing: -0.5,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                '$age • $gender • ID: $medId',
                style: TextStyle(
                  color: const Color(0xFF64748B),
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w500,
                  fontFamily: 'Inter',
                ),
              ),
              SizedBox(height: 12.h),
              InkWell(
                onTap: () {
                  context.push('/patient_history');
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.w,
                    vertical: 8.h,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'View Full Medical History',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBloodAndGenotype(Patient? patient) {
    final bloodGroup = (patient?.bloodGroup != null &&
            patient!.bloodGroup!.trim().isNotEmpty)
        ? patient.bloodGroup!
        : '—';
    final genotype = patient?.fhirMetadata?['genotype']?.toString();

    return Row(
      children: [
        Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF8FAFC), width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BLOOD GROUP',
                  style: TextStyle(
                    color: const Color(0xFF94A3B8),
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    fontFamily: 'Inter',
                  ),
                ),
                SizedBox(height: 8.h),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      bloodGroup,
                      style: TextStyle(
                        color: const Color(0xFF0F172A),
                        fontSize: 20.sp,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Inter',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 16.w),
        Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF8FAFC), width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GENOTYPE',
                  style: TextStyle(
                    color: const Color(0xFF94A3B8),
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    fontFamily: 'Inter',
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  (genotype != null && genotype.trim().isNotEmpty)
                      ? genotype
                      : '—',
                  style: TextStyle(
                    color: const Color(0xFF0F172A),
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Inter',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickVitals(Map<String, dynamic> summary) {
    final vitals = summary['vitals'] is Map
        ? Map<String, dynamic>.from(summary['vitals'] as Map)
        : const <String, dynamic>{};
    final vitalName = vitals['name']?.toString() ?? 'Latest Vital';
    final vitalValue = vitals['value']?.toString() ?? '—';
    final vitalUnit = vitals['unit']?.toString() ?? '';

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 20.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF8FAFC), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'QUICK VITALS',
            style: TextStyle(
              color: const Color(0xFF94A3B8),
              fontSize: 11.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
              fontFamily: 'Inter',
            ),
          ),
          SizedBox(height: 20.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildVitalItem(
                vitalName,
                vitalUnit.isNotEmpty ? '$vitalValue $vitalUnit' : vitalValue,
                vitals.isEmpty ? 'No reading' : 'Recorded',
                const Color(0xFF10B981),
              ),
              _buildVerticalDivider(),
              _buildVitalItem(
                'Conditions',
                '${(summary['conditions'] as List?)?.length ?? 0}',
                'Tracked',
                const Color(0xFF10B981),
              ),
              _buildVerticalDivider(),
              _buildVitalItem(
                'Medications',
                '${(summary['medications'] as List?)?.length ?? 0}',
                'Active',
                const Color(0xFF10B981),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVitalItem(
    String title,
    String value,
    String status,
    Color statusColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          style: TextStyle(
            color: const Color(0xFF94A3B8),
            fontSize: 10.sp,
            fontWeight: FontWeight.w500,
            fontFamily: 'Inter',
          ),
        ),
        SizedBox(height: 6.h),
        Text(
          value,
          style: TextStyle(
            color: const Color(0xFF0F172A),
            fontSize: 16.sp,
            fontWeight: FontWeight.w700,
            fontFamily: 'Inter',
          ),
        ),
        SizedBox(height: 4.h),
        Text(
          status,
          style: TextStyle(
            color: statusColor,
            fontSize: 10.sp,
            fontWeight: FontWeight.w600,
            fontFamily: 'Inter',
          ),
        ),
      ],
    );
  }

  Widget _buildVerticalDivider() {
    return Container(height: 40, width: 1, color: const Color(0xFFF1F5F9));
  }

  Widget _buildAllergiesAlerts(Patient? patient, Map<String, dynamic> summary) {
    final rawAllergies = patient?.fhirMetadata?['allergies'];
    final allergies = rawAllergies is List
        ? rawAllergies.map((e) => e.toString()).toList()
        : const <String>[];
    final conditions = (summary['conditions'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        const <String>[];
    final chips = [...allergies, ...conditions];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20.w),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color.fromRGBO(239, 68, 68, 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Color(0xFFEF4444),
                size: 20,
              ),
              SizedBox(width: 8.w),
              Text(
                'CONDITIONS & ALERTS',
                style: TextStyle(
                  color: const Color(0xFFEF4444),
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  fontFamily: 'Inter',
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          if (chips.isEmpty)
            Text(
              'No allergies or active conditions reported.',
              style: TextStyle(
                color: const Color(0xFF64748B),
                fontSize: 13.sp,
                fontFamily: 'Inter',
              ),
            )
          else
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: chips.map(_buildAllergyChip).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildAllergyChip(String label) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: const Color(0xFFEF4444),
          fontSize: 12.sp,
          fontWeight: FontWeight.w600,
          fontFamily: 'Inter',
        ),
      ),
    );
  }

  Widget _buildClinicalSummary(
    AsyncValue<Map<String, dynamic>> summaryAsync,
    Map<String, dynamic> summary,
  ) {
    final conditions = (summary['conditions'] as List?)
            ?.map((e) => e.toString())
            .toList() ??
        const <String>[];
    final lastUpdated = summary['last_updated']?.toString();

    final summaryText = summaryAsync.isLoading
        ? 'Loading clinical summary...'
        : summaryAsync.hasError
            ? 'Unable to load summary right now.'
            : conditions.isNotEmpty
                ? 'Active conditions: ${conditions.join(', ')}.${lastUpdated != null ? ' Last updated: $lastUpdated' : ''}'
                : 'No clinical summary records recorded yet.';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF8FAFC), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CURRENT CLINICAL SUMMARY',
            style: TextStyle(
              color: const Color(0xFF94A3B8),
              fontSize: 11.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
              fontFamily: 'Inter',
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            summaryText,
            style: TextStyle(
              color: const Color(0xFF475569),
              fontSize: 14.sp,
              fontWeight: FontWeight.w400,
              height: 1.6,
              fontFamily: 'Inter',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivePrescriptions(Map<String, dynamic> summary) {
    final meds = (summary['medications'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'ACTIVE PRESCRIPTIONS',
              style: TextStyle(
                color: const Color(0xFF94A3B8),
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                fontFamily: 'Inter',
              ),
            ),
            Text(
              '${meds.length} Total',
              style: TextStyle(
                color: const Color(0xFF10B981),
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
                fontFamily: 'Inter',
              ),
            ),
          ],
        ),
        SizedBox(height: 16.h),
        if (meds.isEmpty)
          Text(
            'No active prescriptions recorded.',
            style: TextStyle(
              color: const Color(0xFF64748B),
              fontSize: 13.sp,
              fontFamily: 'Inter',
            ),
          )
        else
          SizedBox(
            height: 160.h,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: meds.length,
              separatorBuilder: (_, __) => SizedBox(width: 16.w),
              itemBuilder: (context, index) {
                final med = meds[index];
                return _buildPrescriptionCard(
                  title: med['name']?.toString() ?? 'Medication',
                  dosage: med['authored_on']?.toString() ?? 'Prescribed',
                  iconColor: const Color(0xFF10B981),
                  bgColor: const Color.fromRGBO(16, 185, 129, 0.1),
                  icon: Icons.medication,
                  progressColor: const Color(0xFF10B981),
                  progressText: '',
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildPrescriptionCard({
    required String title,
    required String dosage,
    required Color iconColor,
    required Color bgColor,
    required IconData icon,
    required Color progressColor,
    required String progressText, // e.g. "80%" width roughly
  }) {
    return Container(
      width: 180.w,
      padding: EdgeInsets.all(20.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const Spacer(),
          Text(
            title,
            style: TextStyle(
              color: const Color(0xFF0F172A),
              fontSize: 16.sp,
              fontWeight: FontWeight.w700,
              fontFamily: 'Inter',
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            dosage,
            style: TextStyle(
              color: const Color(0xFF94A3B8),
              fontSize: 12.sp,
              fontWeight: FontWeight.w500,
              fontFamily: 'Inter',
            ),
          ),
          SizedBox(height: 12.h),
          // Progress Bar
          Container(
            height: 4.h,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(2),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Container(
                    decoration: BoxDecoration(
                      color: progressColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Expanded(flex: 1, child: Container()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityTimeline(
    BuildContext context,
    AsyncValue<List<MedicalHistoryItem>> timelineAsync,
  ) {
    final items = (timelineAsync.asData?.value ?? const <MedicalHistoryItem>[])
        .take(3)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'ACTIVITY TIMELINE',
              style: TextStyle(
                color: const Color(0xFF94A3B8),
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                fontFamily: 'Inter',
              ),
            ),
            GestureDetector(
              onTap: () => context.push('/patient_history'),
              child: Text(
                'View all',
                style: TextStyle(
                  color: const Color(0xFF10B981),
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Inter',
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 24.h),
        if (timelineAsync.isLoading)
          const Center(child: CircularProgressIndicator())
        else if (items.isEmpty)
          Text(
            'No timeline events recorded yet.',
            style: TextStyle(
              color: const Color(0xFF64748B),
              fontSize: 13.sp,
              fontFamily: 'Inter',
            ),
          )
        else
          ...List.generate(items.length, (i) {
            final item = items[i];
            return _buildTimelineItem(
              title: item.title,
              subtitle: item.description.isNotEmpty
                  ? item.description
                  : item.subtitle,
              isFirst: i == 0,
              isLast: i == items.length - 1,
              isActive: i < 2,
              actionButton: item.actionText,
            );
          }),
      ],
    );
  }

  Widget _buildTimelineItem({
    required String title,
    required String subtitle,
    bool isFirst = false,
    bool isLast = false,
    bool isActive = true,
    String? actionButton,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Line & Dot
          SizedBox(
            width: 24.w,
            child: Column(
              children: [
                Container(
                  height: isFirst ? 0 : 20.h,
                  width: 2,
                  color: isFirst ? Colors.transparent : const Color(0xFFE2E8F0),
                ),
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isActive
                        ? const Color(0xFF10B981)
                        : const Color(0xFFCBD5E1),
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      if (isActive)
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.3),
                          blurRadius: 4,
                          spreadRadius: 2,
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLast
                        ? Colors.transparent
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 16.w),
          // Content
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: 32.h, top: isFirst ? 0 : 16.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: const Color(0xFF0F172A),
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'Inter',
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: const Color(0xFF94A3B8),
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w400,
                      fontFamily: 'Inter',
                    ),
                  ),
                  if (actionButton != null) ...[
                    SizedBox(height: 12.h),
                    InkWell(
                      onTap: () {},
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16.w,
                          vertical: 6.h,
                        ),
                        decoration: BoxDecoration(
                          color: const Color.fromRGBO(5, 150, 105, 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          actionButton,
                          style: TextStyle(
                            color: const Color(0xFF059669),
                            fontSize: 12.sp,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
