import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/profile_model.dart';
import '../providers/profile_provider.dart';
import '../../../home/presentation/providers/home_data_provider.dart';
import '../../../home/presentation/providers/home_controller.dart';
import '../../../../features/allergies/presentation/pages/allergies_screen.dart';

class ProfileSetupForm extends ConsumerStatefulWidget {
  final ProfileModel profile;
  const ProfileSetupForm({super.key, required this.profile});

  @override
  ConsumerState<ProfileSetupForm> createState() => _ProfileSetupFormState();
}

class _ProfileSetupFormState extends ConsumerState<ProfileSetupForm> {
  final _formKey = GlobalKey<FormState>();
  
  late final TextEditingController _firstNameController;
  late final TextEditingController _middleNameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _addressController;
  late final TextEditingController _emergencyContactNameController;
  late final TextEditingController _emergencyContactPhoneController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  late final TextEditingController _conditionInputController;
  
  DateTime? _selectedDate;
  String? _selectedGender;
  String? _selectedBloodGroup;
  String? _selectedGenotype;
  String? _selectedMaritalStatus;
  
  final List<String> _conditions = [];
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _firstNameController = TextEditingController(text: widget.profile.firstName);
    _middleNameController = TextEditingController(text: widget.profile.middleName);
    _lastNameController = TextEditingController(text: widget.profile.lastName);
    _phoneController = TextEditingController(text: widget.profile.phone);
    _emailController = TextEditingController(text: widget.profile.email);
    _addressController = TextEditingController(text: widget.profile.address);
    _emergencyContactNameController = TextEditingController(text: widget.profile.emergencyContactName);
    _emergencyContactPhoneController = TextEditingController(text: widget.profile.emergencyContactPhone);
    _heightController = TextEditingController(
      text: widget.profile.height != null ? widget.profile.height!.toStringAsFixed(0) : '',
    );
    _weightController = TextEditingController(
      text: widget.profile.weight != null ? widget.profile.weight!.toStringAsFixed(0) : '',
    );
    _conditionInputController = TextEditingController();
    
    _selectedDate = widget.profile.dateOfBirth;
    _selectedGender = widget.profile.gender;
    if (_selectedGender == null) {
      final isFemale = ref.read(genderProvider);
      _selectedGender = isFemale ? 'female' : 'male';
    }
    _selectedBloodGroup = widget.profile.bloodGroup;
    _selectedMaritalStatus = widget.profile.maritalStatus;
    
    // Prefill genotype and allergies if already present in fhir_metadata
    _selectedGenotype = widget.profile.genotype;
    _conditions.addAll(widget.profile.chronicConditions);
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _emergencyContactNameController.dispose();
    _emergencyContactPhoneController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _conditionInputController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime(2000, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  void _addCondition() {
    final condition = _conditionInputController.text.trim();
    if (condition.isNotEmpty && !_conditions.contains(condition)) {
      setState(() {
        _conditions.add(condition);
        _conditionInputController.clear();
      });
    }
  }

  void _removeCondition(String condition) {
    setState(() {
      _conditions.remove(condition);
    });
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your Date of Birth')),
      );
      return;
    }
    if (_selectedGender == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your Gender')),
      );
      return;
    }
    if (_selectedBloodGroup == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your Blood Group')),
      );
      return;
    }
    if (_selectedGenotype == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your Genotype')),
      );
      return;
    }
    if (_selectedMaritalStatus == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your Marital Status')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final double height = double.parse(_heightController.text.trim());
      final double weight = double.parse(_weightController.text.trim());

      final payload = {
        'first_name': _firstNameController.text.trim(),
        'middle_name': _middleNameController.text.trim().isEmpty ? null : _middleNameController.text.trim(),
        'last_name': _lastNameController.text.trim(),
        'gender': _selectedGender,
        'blood_group': _selectedBloodGroup,
        'date_of_birth': _selectedDate!.toIso8601String().split('T').first,
        'marital_status': _selectedMaritalStatus,
        'phone': _phoneController.text.trim(),
        'email': _emailController.text.trim(),
        'address': _addressController.text.trim(),
        'emergency_contact_name': _emergencyContactNameController.text.trim(),
        'emergency_contact_phone': _emergencyContactPhoneController.text.trim(),
        'fhir_metadata': {
          'resourceType': 'Patient',
          'height': height,
          'weight': weight,
          'genotype': _selectedGenotype,
          'allergies': widget.profile.allergies,
          'chronic_conditions': _conditions,
        }
      };

      // Call profile update provider
      await ref.read(profileProvider.notifier).updateProfile(payload);
      
      // Invalidate dashboard and summary providers to reload widgets
      ref.invalidate(userSummaryProvider);
      ref.invalidate(vitalsProvider);
      ref.invalidate(profileProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile setup completed successfully!'),
            backgroundColor: AppColors.primary,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update profile: $e'),
            backgroundColor: AppColors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Complete Your Profile",
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Fill in your personal and primary clinical information to set up your account and vitals board.",
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
                height: 1.4,
              ),
            ),
            const SizedBox(height: 32),

            // --- SECTION: Personal Info ---
            _buildSectionHeader("Personal Details"),
            const SizedBox(height: 16),
            
            _buildTextField(
              controller: _firstNameController,
              label: "First Name",
              hintText: "e.g., Kehinde",
              validator: (value) =>
                  value == null || value.trim().isEmpty ? "First name is required" : null,
            ),
            const SizedBox(height: 16),
            
            _buildTextField(
              controller: _middleNameController,
              label: "Middle Name (Optional)",
              hintText: "e.g., O",
            ),
            const SizedBox(height: 16),
            
            _buildTextField(
              controller: _lastNameController,
              label: "Last Name",
              hintText: "e.g., Oladele",
              validator: (value) =>
                  value == null || value.trim().isEmpty ? "Last name is required" : null,
            ),
            const SizedBox(height: 16),

            // Date of Birth Field
            const Text(
              "Date of Birth",
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _selectDate(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).dividerColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _selectedDate == null
                          ? "Select Date"
                          : DateFormat('dd MMM, yyyy').format(_selectedDate!),
                      style: TextStyle(
                        fontSize: 16,
                        color: _selectedDate == null
                            ? Colors.grey[500]
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const Icon(Icons.calendar_today, color: AppColors.primary, size: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Gender Field
            _buildDropdownField<String>(
              label: "Gender",
              value: _selectedGender,
              items: const [
                DropdownMenuItem(value: "female", child: Text("Female")),
                DropdownMenuItem(value: "male", child: Text("Male")),
              ],
              onChanged: (val) => setState(() => _selectedGender = val),
            ),
            const SizedBox(height: 16),

            // Marital Status Field
            _buildDropdownField<String>(
              label: "Marital Status",
              value: _selectedMaritalStatus,
              items: const [
                DropdownMenuItem(value: "single", child: Text("Single")),
                DropdownMenuItem(value: "married", child: Text("Married")),
                DropdownMenuItem(value: "divorced", child: Text("Divorced")),
                DropdownMenuItem(value: "widowed", child: Text("Widowed")),
                DropdownMenuItem(value: "other", child: Text("Other")),
              ],
              onChanged: (val) => setState(() => _selectedMaritalStatus = val),
            ),
            const SizedBox(height: 32),

            // --- SECTION: Contact Information ---
            _buildSectionHeader("Contact Information"),
            const SizedBox(height: 16),
            
            _buildTextField(
              controller: _phoneController,
              label: "Phone Number",
              hintText: "e.g., +1234567890",
              keyboardType: TextInputType.phone,
              validator: (value) =>
                  value == null || value.trim().isEmpty ? "Phone number is required" : null,
            ),
            const SizedBox(height: 16),

            _buildTextField(
              controller: _emailController,
              label: "Email Address",
              hintText: "e.g., you@example.com",
              keyboardType: TextInputType.emailAddress,
              validator: (value) =>
                  value == null || value.trim().isEmpty ? "Email is required" : null,
            ),
            const SizedBox(height: 16),

            _buildTextField(
              controller: _addressController,
              label: "Home Address",
              hintText: "e.g., 123 Main St, City",
              validator: (value) =>
                  value == null || value.trim().isEmpty ? "Address is required" : null,
            ),
            const SizedBox(height: 32),

            // --- SECTION: Emergency Contact ---
            _buildSectionHeader("Emergency Contact"),
            const SizedBox(height: 16),

            _buildTextField(
              controller: _emergencyContactNameController,
              label: "Emergency Contact Name",
              hintText: "e.g., Jane Doe",
              validator: (value) =>
                  value == null || value.trim().isEmpty ? "Emergency contact name is required" : null,
            ),
            const SizedBox(height: 16),

            _buildTextField(
              controller: _emergencyContactPhoneController,
              label: "Emergency Contact Phone",
              hintText: "e.g., +0987654321",
              keyboardType: TextInputType.phone,
              validator: (value) =>
                  value == null || value.trim().isEmpty ? "Emergency contact phone is required" : null,
            ),
            const SizedBox(height: 32),

            // --- SECTION: Medical Vitals ---
            _buildSectionHeader("Medical Vitals"),
            const SizedBox(height: 16),

            // Blood Group Field
            _buildDropdownField<String>(
              label: "Blood Group",
              value: _selectedBloodGroup,
              items: const [
                DropdownMenuItem(value: "A+", child: Text("A+")),
                DropdownMenuItem(value: "A-", child: Text("A-")),
                DropdownMenuItem(value: "B+", child: Text("B+")),
                DropdownMenuItem(value: "B-", child: Text("B-")),
                DropdownMenuItem(value: "AB+", child: Text("AB+")),
                DropdownMenuItem(value: "AB-", child: Text("AB-")),
                DropdownMenuItem(value: "O+", child: Text("O+")),
                DropdownMenuItem(value: "O-", child: Text("O-")),
              ],
              onChanged: (val) => setState(() => _selectedBloodGroup = val),
            ),
            const SizedBox(height: 16),

            // Genotype Field
            _buildDropdownField<String>(
              label: "Genotype",
              value: _selectedGenotype,
              items: const [
                DropdownMenuItem(value: "AA", child: Text("AA")),
                DropdownMenuItem(value: "AS", child: Text("AS")),
                DropdownMenuItem(value: "SS", child: Text("SS")),
                DropdownMenuItem(value: "AC", child: Text("AC")),
              ],
              onChanged: (val) => setState(() => _selectedGenotype = val),
            ),
            const SizedBox(height: 16),

            // Height (cm) Field
            _buildTextField(
              controller: _heightController,
              label: "Height (cm)",
              hintText: "e.g., 175",
              keyboardType: TextInputType.number,
              validator: (value) {
                if (value == null || value.trim().isEmpty) return "Height is required";
                final height = double.tryParse(value);
                if (height == null || height < 30 || height > 280) {
                  return "Please enter a valid height (30-280 cm)";
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Weight (kg) Field
            _buildTextField(
              controller: _weightController,
              label: "Weight (kg)",
              hintText: "e.g., 72",
              keyboardType: TextInputType.number,
              validator: (value) {
                if (value == null || value.trim().isEmpty) return "Weight is required";
                final weight = double.tryParse(value);
                if (weight == null || weight < 2 || weight > 500) {
                  return "Please enter a valid weight (2-500 kg)";
                }
                return null;
              },
            ),
            const SizedBox(height: 32),

            // --- SECTION: Allergies ---
            _buildSectionHeader("Allergies"),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.withOpacity(0.2)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.redAccent),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Manage Allergies", style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(
                          "Update your detailed allergies, including severity and reactions.",
                          style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AllergiesScreen()),
                      );
                    },
                    child: const Text("Manage"),
                  )
                ],
              ),
            ),
            const SizedBox(height: 16),

            // --- SECTION: Chronic Conditions ---
            _buildSectionHeader("Chronic Conditions"),
            const SizedBox(height: 8),
            Text(
              "Add any existing or chronic medical conditions (e.g., Hypertension, Asthma).",
              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _buildTextField(
                    controller: _conditionInputController,
                    label: "",
                    hintText: "e.g., Diabetes",
                    onFieldSubmitted: (_) => _addCondition(),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: _addCondition,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryVariant,
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_conditions.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _conditions.map((condition) {
                  return Chip(
                    label: Text(condition),
                    backgroundColor: AppColors.blueBackground,
                    labelStyle: const TextStyle(
                      color: AppColors.blueAccent,
                      fontWeight: FontWeight.w600,
                    ),
                    deleteIcon: const Icon(Icons.close, size: 16, color: AppColors.blueAccent),
                    onDeleted: () => _removeCondition(condition),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: AppColors.blueAccent.withOpacity(0.1)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
            ],

            const SizedBox(height: 48),

            // Save / Submit Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitForm,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.primary.withOpacity(0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                  elevation: 0,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Text(
                        "Save and Continue",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 40,
          height: 3,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hintText,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    void Function(String)? onFieldSubmitted,
  }) {
    final borderColor = Theme.of(context).dividerColor.withValues(alpha: 0.3);
    final fillColor = Theme.of(context).colorScheme.surface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
        ],
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          onFieldSubmitted: onFieldSubmitted,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(color: Colors.grey[500]),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.redAccent, width: 1.0),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.redAccent, width: 1.5),
            ),
            filled: true,
            fillColor: fillColor,
          ),
        ),
      ],
    );
  }

  Widget _buildDropdownField<T>({
    required String label,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
  }) {
    final borderColor = Theme.of(context).dividerColor.withValues(alpha: 0.3);
    final fillColor = Theme.of(context).colorScheme.surface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          validator: (val) => val == null ? "Please select a value" : null,
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
            ),
            filled: true,
            fillColor: fillColor,
          ),
        ),
      ],
    );
  }
}
