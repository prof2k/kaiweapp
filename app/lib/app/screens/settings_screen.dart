import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../ai/inference/firebase_ai_client.dart';
import '../../ai/inference/inference_client.dart';
import '../../shared/kaiwe_assets.dart';
import '../../shared/widgets/kaiwe_collapsible_page.dart';
import '../kaiwe_services.dart';
import '../model_runtime/model_runtime_settings.dart';
import '../privacy/local_app_data_service.dart';
import '../theme/kaiwe_colors.dart';
import '../user/kaiwe_user_profile.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  KaiweUserProfile? _loadedProfile;
  bool _deletingLocalData = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncProfileFields(KaiweScope.of(context).userProfileRepository.profile);
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  void _syncProfileFields(KaiweUserProfile? profile) {
    if (profile == null || identical(profile, _loadedProfile)) {
      return;
    }
    _loadedProfile = profile;
    _firstNameController.text = profile.firstName;
    _lastNameController.text = profile.lastName;
  }

  Future<void> _saveProfile() async {
    final services = KaiweScope.of(context);
    final profile = services.userProfileRepository.profile;
    if (profile == null) {
      return;
    }

    final nextProfile = KaiweUserProfile(
      firstName: _firstNameController.text.trim(),
      lastName: _lastNameController.text.trim(),
      role: profile.role,
      avatarAsset: profile.avatarAsset,
    );
    await services.userProfileRepository.saveProfile(nextProfile);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
  }

  Future<void> _confirmRoleChange(KaiweUserRole nextRole) async {
    final services = KaiweScope.of(context);
    final profile = services.userProfileRepository.profile;
    if (profile == null || profile.role == nextRole) {
      return;
    }

    final shouldChange = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Switch to ${nextRole.label.toLowerCase()} mode?'),
          content: const Text(
            'This changes which side of Kaiwe opens by default. Your courses and saved name stay in the app.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: KaiweColors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('Switch mode'),
            ),
          ],
        );
      },
    );

    if (!(shouldChange ?? false)) {
      return;
    }

    await services.userProfileRepository.saveProfile(
      KaiweUserProfile(
        firstName: profile.firstName,
        lastName: profile.lastName,
        role: nextRole,
        avatarAsset: profile.avatarAsset,
      ),
    );

    if (!mounted) {
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _confirmDeleteLocalData() async {
    if (_deletingLocalData) return;
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete local app data?'),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This deletes courses stored inside Kaiwe, learning and Studio draft progress, course revision history, and AI preferences.',
              ),
              SizedBox(height: 14),
              Text(
                'Exported .learn or PDF files are not deleted. Kaiwe also cannot delete text or media already sent to a Firebase.',
              ),
              SizedBox(height: 14),
              Text(
                'Your profile and built-in sample courses stay on this device.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              key: const ValueKey('settings:confirm-delete-local-data'),
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: KaiweColors.red,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.delete_forever_outlined, size: 18),
              label: const Text('Delete data'),
            ),
          ],
        );
      },
    );
    if (!(shouldDelete ?? false) || !mounted) return;

    setState(() => _deletingLocalData = true);
    try {
      await KaiweScope.of(context).localAppDataService.deleteLocalAppData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Local app data deleted. Exported files and Firebase data were not changed.',
          ),
        ),
      );
    } on LocalAppDataDeletionException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Some local data could not be deleted: ${error.failedCategories.join(', ')}.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _deletingLocalData = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileRepository = KaiweScope.of(context).userProfileRepository;

    return KaiweCollapsiblePage(
      title: 'Settings',
      subtitle: '',
      body: AnimatedBuilder(
        animation: profileRepository,
        builder: (context, _) {
          final profile = profileRepository.profile;
          _syncProfileFields(profile);

          return LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 1040;
              final profilePanel = _ProfileSettingsPanel(
                profile: profile,
                firstNameController: _firstNameController,
                lastNameController: _lastNameController,
                onSave: _saveProfile,
                onRoleChange: _confirmRoleChange,
              );
              final modelPanel = const _ModelSettingsPanel();
              final localDataPanel = _LocalDataSettingsPanel(
                deleting: _deletingLocalData,
                onDelete: _confirmDeleteLocalData,
              );

              final primaryPanels = compact
                  ? Column(
                      children: [
                        profilePanel,
                        const SizedBox(height: 24),
                        modelPanel,
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: profilePanel),
                        const SizedBox(width: 24),
                        Expanded(flex: 3, child: modelPanel),
                      ],
                    );

              return Column(
                children: [
                  primaryPanels,
                  const SizedBox(height: 24),
                  localDataPanel,
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Profile panel
// ---------------------------------------------------------------------------

class _ProfileSettingsPanel extends StatelessWidget {
  const _ProfileSettingsPanel({
    required this.profile,
    required this.firstNameController,
    required this.lastNameController,
    required this.onSave,
    required this.onRoleChange,
  });

  final KaiweUserProfile? profile;
  final TextEditingController firstNameController;
  final TextEditingController lastNameController;
  final VoidCallback onSave;
  final ValueChanged<KaiweUserRole> onRoleChange;

  @override
  Widget build(BuildContext context) {
    final currentRole = profile?.role ?? KaiweUserRole.teacher;
    final avatarAsset = profile?.avatarAsset;

    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Section label ──────────────────────────────────────────────
            const _SectionLabel('Profile'),
            const SizedBox(height: 28),

            // ── Avatar + display name ──────────────────────────────────────
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: KaiweColors.field,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: avatarAsset == null
                      ? SvgPicture.asset(
                          KaiweAssets.family,
                          width: 44,
                          height: 44,
                        )
                      : SvgPicture.asset(avatarAsset, width: 44, height: 44),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Text(
                    profile?.displayName.isEmpty ?? true
                        ? 'Kaiwe user'
                        : profile!.displayName,
                    style: const TextStyle(fontSize: 20, height: 1.15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),

            // ── Name fields ───────────────────────────────────────────────
            _SettingsField(
              label: 'First name',
              controller: firstNameController,
            ),
            const SizedBox(height: 14),
            _SettingsField(label: 'Last name', controller: lastNameController),
            const SizedBox(height: 28),

            // ── Save button ────────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onSave,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Save profile'),
              ),
            ),

            // ── Divider ────────────────────────────────────────────────────
            const SizedBox(height: 36),
            const Divider(color: KaiweColors.line, height: 1),
            const SizedBox(height: 32),

            // ── Dashboard section ──────────────────────────────────────────
            const _SectionLabel('Dashboard'),
            const SizedBox(height: 12),
            const Text(
              'Choose which side of Kaiwe opens by default.',
              style: TextStyle(
                color: KaiweColors.mutedInk,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _RoleButton(
                    label: 'Teacher',
                    selected: currentRole == KaiweUserRole.teacher,
                    onTap: () => onRoleChange(KaiweUserRole.teacher),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _RoleButton(
                    label: 'Student',
                    selected: currentRole == KaiweUserRole.pupil,
                    onTap: () => onRoleChange(KaiweUserRole.pupil),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Local data panel
// ---------------------------------------------------------------------------

class _LocalDataSettingsPanel extends StatelessWidget {
  const _LocalDataSettingsPanel({
    required this.deleting,
    required this.onDelete,
  });

  final bool deleting;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 700;
            const description = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionLabel('Local app data'),
                SizedBox(height: 12),
                Text(
                  'Remove courses saved inside Kaiwe, learning and Studio draft progress, revision history, and model preferences from this device.',
                  style: TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Exported files and data already sent to Firebases are outside this control.',
                  style: TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            );
            final deleteButton = OutlinedButton.icon(
              key: const ValueKey('settings:delete-local-data'),
              onPressed: deleting ? null : onDelete,
              style: OutlinedButton.styleFrom(
                foregroundColor: KaiweColors.red,
                side: const BorderSide(color: KaiweColors.red),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 15,
                ),
              ),
              icon: deleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_forever_outlined, size: 18),
              label: Text(deleting ? 'Deleting' : 'Delete local app data'),
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  description,
                  const SizedBox(height: 22),
                  deleteButton,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Expanded(child: description),
                const SizedBox(width: 32),
                deleteButton,
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Model panel
// ---------------------------------------------------------------------------

class _ModelSettingsPanel extends StatefulWidget {
  const _ModelSettingsPanel();

  @override
  State<_ModelSettingsPanel> createState() => _ModelSettingsPanelState();
}

class _ModelSettingsPanelState extends State<_ModelSettingsPanel> {
  late Future<OnDeviceModelStatus> _status = firebaseOnDeviceModelStatus();
  bool _saving = false;

  Future<void> _setAllowCloud(bool value) async {
    final repository = KaiweScope.of(context).modelRuntimeSettingsRepository;
    setState(() => _saving = true);
    try {
      await repository.saveSettings(
        ModelRuntimeSettings(allowFirebaseCloudInference: value),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your Fyre settings. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = KaiweScope.of(context).modelRuntimeSettingsRepository;
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fyre', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text(
              'Short text requests prefer the on-device model. Course generation, media, and longer requests require Firebase cloud inference.',
            ),
            const SizedBox(height: 16),
            FutureBuilder<OnDeviceModelStatus>(
              future: _status,
              builder: (context, snapshot) {
                final status = snapshot.data;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    status?.available == true
                        ? Icons.check_circle_outline
                        : Icons.memory,
                  ),
                  title: Text(switch (status?.available) {
                    true => 'On-device model available',
                    false => 'On-device model unavailable',
                    null => 'Checking on-device model…',
                  }),
                  subtitle: status == null ? null : Text(status.detail),
                  trailing: IconButton(
                    tooltip: 'Refresh on-device status',
                    onPressed: () =>
                        setState(() => _status = firebaseOnDeviceModelStatus()),
                    icon: const Icon(Icons.refresh),
                  ),
                );
              },
            ),
            const Divider(),
            ListenableBuilder(
              listenable: repository,
              builder: (context, _) => SwitchListTile(
                key: const ValueKey('settings:allow-cloud'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow cloud fallback'),
                subtitle: const Text(
                  'Firebase receives the text and attachments needed to answer cloud requests.',
                ),
                value: repository.settings.allowFirebaseCloudInference,
                onChanged: _saving ? null : _setAllowCloud,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small all-caps spaced label — mirrors the design language seen in Course Home
/// (MATHEMATICS, SUBJECT, GRADE, etc.)
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        height: 1.2,
        letterSpacing: 2,
        color: KaiweColors.mutedInk,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _SettingsField extends StatelessWidget {
  const _SettingsField({required this.label, required this.controller});

  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: KaiweColors.mutedInk, fontSize: 14),
        filled: true,
        fillColor: KaiweColors.field,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: KaiweColors.ink, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
      ),
    );
  }
}

class _RoleButton extends StatelessWidget {
  const _RoleButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: selected ? null : onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? KaiweColors.ink : Colors.transparent,
        foregroundColor: selected ? Colors.white : KaiweColors.ink,
        disabledBackgroundColor: KaiweColors.ink,
        disabledForegroundColor: Colors.white,
        side: BorderSide(
          color: selected ? KaiweColors.ink : KaiweColors.line,
          width: 1.5,
        ),
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(selected ? Icons.check : Icons.swap_horiz, size: 16),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: KaiweColors.line, width: 1),
      ),
      child: child,
    );
  }
}
