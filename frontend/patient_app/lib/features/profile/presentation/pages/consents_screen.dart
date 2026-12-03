import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/consent_model.dart';
import '../../data/repositories/consent_repository.dart';
import '../providers/consent_provider.dart';

class ConsentsScreen extends ConsumerWidget {
  const ConsentsScreen({super.key});

  Future<void> _showGrantDialog(BuildContext context, WidgetRef ref) async {
    final orgController = TextEditingController();
    final practitionerController = TextEditingController();
    final purposeController = TextEditingController(text: 'Routine medical care');
    String accessLevel = 'read';
    String consentType = 'treatment';
    DateTime expiresAt = DateTime.now().add(const Duration(days: 30));

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Grant Access Consent'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: orgController,
                      decoration: const InputDecoration(
                        labelText: 'Organization ID *',
                        hintText: 'UUID of the clinic/hospital',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: practitionerController,
                      decoration: const InputDecoration(
                        labelText: 'Practitioner ID (optional)',
                        hintText: 'UUID of the clinician',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: consentType,
                      decoration: const InputDecoration(labelText: 'Consent Type'),
                      items: const [
                        DropdownMenuItem(value: 'treatment', child: Text('Treatment')),
                        DropdownMenuItem(value: 'research', child: Text('Research')),
                        DropdownMenuItem(value: 'general', child: Text('General')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => consentType = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: accessLevel,
                      decoration: const InputDecoration(labelText: 'Access Level'),
                      items: const [
                        DropdownMenuItem(value: 'read', child: Text('Read Only')),
                        DropdownMenuItem(value: 'read_write', child: Text('Read & Write')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => accessLevel = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: purposeController,
                      decoration: const InputDecoration(labelText: 'Purpose of Use'),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Expires On'),
                      subtitle: Text(DateFormat('dd MMM yyyy').format(expiresAt)),
                      trailing: const Icon(Icons.calendar_today, size: 18),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: expiresAt,
                          firstDate: DateTime.now().add(const Duration(days: 1)),
                          lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                        );
                        if (picked != null) {
                          setDialogState(() {
                            expiresAt = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              23,
                              59,
                            );
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final orgId = orgController.text.trim();
                    if (orgId.isEmpty) return;
                    try {
                      await ref.read(consentRepositoryProvider).grantConsent(
                            organizationId: orgId,
                            practitionerId: practitionerController.text,
                            consentType: consentType,
                            accessLevel: accessLevel,
                            purposeOfUse: purposeController.text,
                            expiresAt: expiresAt,
                          );
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop(true);
                      }
                    } catch (e) {
                      if (dialogContext.mounted) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(content: Text('Failed to grant consent: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('Grant'),
                ),
              ],
            );
          },
        );
      },
    );

    if (created == true) {
      ref.invalidate(consentsProvider);
    }
  }

  Future<void> _confirmRevoke(
    BuildContext context,
    WidgetRef ref,
    ConsentModel consent,
  ) async {
    final reasonController = TextEditingController();
    final revoked = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Revoke Consent'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Revoke access for ${consent.organizationName ?? consent.organizationId}?',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              try {
                await ref.read(consentRepositoryProvider).revokeConsent(
                      consentId: consent.id,
                      reason: reasonController.text,
                    );
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(true);
                }
              } catch (e) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(content: Text('Revoke failed: $e')),
                  );
                }
              }
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.redAccent),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );

    if (revoked == true) {
      ref.invalidate(consentsProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consentsAsync = ref.watch(consentsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Access Consents'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showGrantDialog(context, ref),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_moderator),
        label: const Text('Grant Access'),
      ),
      body: consentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Could not load consents: $err', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => ref.invalidate(consentsProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (consents) {
          if (consents.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No access consents recorded yet.\nTap "Grant Access" to share records with a provider.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(consentsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: consents.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final consent = consents[index];
                final title = consent.organizationName ?? consent.organizationId;
                final expiry = consent.expiresAt != null
                    ? DateFormat('dd MMM yyyy').format(consent.expiresAt!.toLocal())
                    : 'No expiry';

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.dividerColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          Chip(
                            label: Text(
                              consent.status.toUpperCase(),
                              style: const TextStyle(fontSize: 11),
                            ),
                            backgroundColor: consent.isActive
                                ? AppColors.primaryVariant
                                : Colors.grey.withValues(alpha: 0.2),
                          ),
                        ],
                      ),
                      if (consent.practitionerName != null) ...[
                        const SizedBox(height: 4),
                        Text('Practitioner: ${consent.practitionerName}'),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        '${consent.consentType} • ${consent.accessLevel} • Expires: $expiry',
                        style: TextStyle(color: Colors.grey[600], fontSize: 13),
                      ),
                      if (consent.isActive) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => _confirmRevoke(context, ref, consent),
                            icon: const Icon(
                              Icons.block,
                              size: 16,
                              color: AppColors.redAccent,
                            ),
                            label: const Text(
                              'Revoke',
                              style: TextStyle(color: AppColors.redAccent),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
