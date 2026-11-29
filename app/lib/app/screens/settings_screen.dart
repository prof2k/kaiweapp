import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../shared/kaiwe_assets.dart';
import '../../shared/widgets/kaiwe_collapsible_page.dart';
import '../kaiwe_services.dart';
import '../model_runtime/kaiwe_model_catalog.dart';
import '../model_runtime/model_download_manager.dart';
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
                'This deletes courses stored inside Kaiwe, learning and Studio draft progress, course revision history, and model preferences, including saved cloud API keys.',
              ),
              SizedBox(height: 14),
              Text(
                'Exported .learn or PDF files are not deleted. Kaiwe also cannot delete text or media already sent to a model provider.',
              ),
              SizedBox(height: 14),
              Text(
                'Your profile, downloaded model files, and built-in sample courses stay on this device.',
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
            'Local app data deleted. Exported files and provider data were not changed.',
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
                  'Exported files and data already sent to model providers are outside this control.',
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
  late final Future<_DeviceCapability> _deviceCapability;
  final _openRouterApiKeyController = TextEditingController();
  final _cerebrasApiKeyController = TextEditingController();
  bool _loadedStoredKeys = false;

  @override
  void initState() {
    super.initState();
    _deviceCapability = _DeviceCapability.detect();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadedStoredKeys) return;
    final settings = KaiweScope.of(
      context,
    ).modelRuntimeSettingsRepository.settings;
    _openRouterApiKeyController.text = settings.openRouterApiKey;
    _cerebrasApiKeyController.text = settings.cerebrasApiKey;
    _loadedStoredKeys = true;
  }

  @override
  void dispose() {
    _openRouterApiKeyController.dispose();
    _cerebrasApiKeyController.dispose();
    super.dispose();
  }

  Future<void> _download(DownloadableModel model) async {
    final manager = KaiweScope.of(context).modelDownloadManager;
    await manager.download(model);
    final snapshot = manager.snapshotFor(model);
    if (snapshot.status == ModelDownloadStatus.downloaded) {
      await _mountLocalModel(model, snapshot);
    }
  }

  Future<void> _mountLocalModel(
    DownloadableModel model,
    ModelDownloadSnapshot snapshot,
  ) async {
    final status = await KaiweScope.of(
      context,
    ).liteRtModelMounter.mountDownloadedModel(model: model, snapshot: snapshot);
    if (!mounted) return;
    if (status == LiteRtRuntimeStatus.ready) {
      final services = KaiweScope.of(context);
      final repository = services.modelRuntimeSettingsRepository;
      final audience = _audienceFor(
        services.userProfileRepository.profile?.role,
      );
      await repository.saveSettings(
        _settingsWithActiveModel(
          repository.settings,
          audience,
          'local:${model.id}',
        ).copyWith(provider: ModelProvider.liteRtLm),
      );
      if (!mounted) return;
    }
    if (status == LiteRtRuntimeStatus.failed ||
        status == LiteRtRuntimeStatus.unsupported ||
        status == LiteRtRuntimeStatus.modelMissing) {
      final message = KaiweScope.of(
        context,
      ).modelRuntimeSettingsRepository.settings.liteRtStatusMessage;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _setAllowNonLocalModels(bool value) async {
    final repository = KaiweScope.of(context).modelRuntimeSettingsRepository;
    await repository.saveSettings(
      repository.settings.copyWith(allowNonLocalModels: value),
    );
  }

  Future<void> _selectCloudProvider(CloudModelProvider provider) async {
    final services = KaiweScope.of(context);
    final repository = services.modelRuntimeSettingsRepository;
    final audience = _audienceFor(services.userProfileRepository.profile?.role);
    final current = repository.settings;
    final next = _settingsWithActiveModel(
      current.copyWith(
        allowNonLocalModels: true,
        cloudProvider: provider,
        provider: provider == CloudModelProvider.cerebras
            ? ModelProvider.cerebras
            : ModelProvider.openRouter,
      ),
      audience,
      _onlineModelId(provider, audience),
    );
    await repository.saveSettings(next);
  }

  Future<void> _selectActiveModel(String modelId) async {
    final services = KaiweScope.of(context);
    final repository = services.modelRuntimeSettingsRepository;
    final audience = _audienceFor(services.userProfileRepository.profile?.role);
    if (KaiweModelIds.isLocal(modelId)) {
      final localId = KaiweModelIds.providerModelId(modelId);
      final model = _availableModels.firstWhere((item) => item.id == localId);
      final snapshot = services.modelDownloadManager.snapshotFor(model);
      if (snapshot.status != ModelDownloadStatus.downloaded) return;
      await _mountLocalModel(model, snapshot);
      return;
    }

    final provider = modelId.startsWith('cerebras:')
        ? CloudModelProvider.cerebras
        : CloudModelProvider.openRouter;
    final next =
        _settingsWithActiveModel(
          repository.settings,
          audience,
          modelId,
        ).copyWith(
          provider: provider == CloudModelProvider.cerebras
              ? ModelProvider.cerebras
              : ModelProvider.openRouter,
          cloudProvider: provider,
        );
    await repository.saveSettings(next);
  }

  Future<void> _setSessionApiKey(CloudModelProvider provider, String value) {
    final services = KaiweScope.of(context);
    return services.modelRuntimeSettingsRepository.setSessionCloudApiKey(
      provider: provider,
      audience: _audienceFor(services.userProfileRepository.profile?.role),
      apiKey: value,
    );
  }

  Future<void> _openLocation(DownloadableModel model) async {
    try {
      await KaiweScope.of(context).modelDownloadManager.openLocation(model);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open model folder: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = KaiweScope.of(context);
    final repository = services.modelRuntimeSettingsRepository;
    if (kIsWeb && services.usesFirebaseAI) {
      return _Panel(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionLabel('Firebase AI Logic'),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: repository,
                builder: (context, _) => SwitchListTile(
                  key: const ValueKey('settings:firebase-cloud-fallback'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow cloud inference'),
                  subtitle: const Text(
                    'Playground prefers the Chrome on-device model. '
                    'Allow Google Gemini to handle fallback, longer Studio '
                    'tasks, and media. With this off, lesson content stays '
                    'on the device and only local text requests are available.',
                  ),
                  value: repository.settings.allowFirebaseCloudInference,
                  onChanged: (allowCloud) => repository.saveSettings(
                    repository.settings.copyWith(
                      allowFirebaseCloudInference: allowCloud,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final manager = services.modelDownloadManager;
    final mounter = services.liteRtModelMounter;
    final role = services.userProfileRepository.profile?.role;
    final audience = _audienceFor(role);
    return AnimatedBuilder(
      animation: Listenable.merge([repository, manager, mounter]),
      builder: (context, _) {
        final settings = repository.settings;
        return FutureBuilder<_DeviceCapability>(
          future: _deviceCapability,
          builder: (context, snapshot) {
            final capability =
                snapshot.data ?? const _DeviceCapability.unknown();
            final recommendedId = _recommendedModelId(capability, role);
            final activeModelId = _effectiveActiveModelId(
              services.usesFirebaseAI
                  ? settings.copyWith(allowNonLocalModels: false)
                  : settings,
              audience,
            );
            final onlineModelId = _onlineModelId(
              settings.cloudProvider,
              audience,
            );
            return _Panel(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionLabel('Models'),
                    const SizedBox(height: 12),
                    if (services.useNativeFirebase)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Kaiwe prefers Apple Intelligence for supported requests '
                          'and can also use a downloaded Gemma model on this device.',
                        ),
                      ),
                    if (services.usesFirebaseAI)
                      SwitchListTile(
                        key: const ValueKey('settings:firebase-cloud-fallback'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Firebase AI Logic'),
                        subtitle: Text(
                          services.firebaseCloudConfigured
                              ? 'Allow cloud fallback to Google Gemini when a '
                                    'request cannot run on this device.'
                              : 'Cloud fallback is unavailable. Kaiwe uses on-device models.',
                        ),
                        value:
                            services.firebaseCloudConfigured &&
                            settings.allowFirebaseCloudInference,
                        onChanged: services.firebaseCloudConfigured
                            ? (allowCloud) => repository.saveSettings(
                                repository.settings.copyWith(
                                  allowFirebaseCloudInference: allowCloud,
                                ),
                              )
                            : null,
                      )
                    else
                      _NonLocalModelControls(
                        allowNonLocalModels: settings.allowNonLocalModels,
                        cloudProvider: settings.cloudProvider,
                        onAllowChanged: _setAllowNonLocalModels,
                        onProviderChanged: _selectCloudProvider,
                      ),
                    if (!services.usesFirebaseAI &&
                        settings.allowNonLocalModels) ...[
                      const SizedBox(height: 18),
                      if (settings.cloudProvider ==
                          CloudModelProvider.openRouter)
                        _CloudKeySettings(
                          providerLabel: 'OpenRouter',
                          keyHint: 'sk-or-...',
                          fieldKey: const ValueKey(
                            'settings:openrouter-api-key',
                          ),
                          controller: _openRouterApiKeyController,
                          hasSessionKey: settings.openRouterApiKey
                              .trim()
                              .isNotEmpty,
                          onChanged: (value) => unawaited(
                            _setSessionApiKey(
                              CloudModelProvider.openRouter,
                              value,
                            ),
                          ),
                        )
                      else
                        _CloudKeySettings(
                          providerLabel: 'Cerebras',
                          keyHint: 'csk-...',
                          fieldKey: const ValueKey('settings:cerebras-api-key'),
                          controller: _cerebrasApiKeyController,
                          hasSessionKey: settings.cerebrasApiKey
                              .trim()
                              .isNotEmpty,
                          onChanged: (value) => unawaited(
                            _setSessionApiKey(
                              CloudModelProvider.cerebras,
                              value,
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 24),
                    _ActiveModelSelector(
                      audience: audience,
                      isDownloadFallback: services.useNativeFirebase,
                      activeModelId: activeModelId,
                      allowNonLocalModels:
                          !services.usesFirebaseAI &&
                          settings.allowNonLocalModels,
                      onlineModelId: onlineModelId,
                      localModels: _availableModels,
                      localSnapshots: {
                        for (final model in _availableModels)
                          model.id: manager.snapshotFor(model),
                      },
                      onSelected: _selectActiveModel,
                    ),
                    const SizedBox(height: 24),
                    _InferencePrivacyDisclosure(
                      usesFirebaseAI: services.usesFirebaseAI,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      capability.summary,
                      style: const TextStyle(
                        color: KaiweColors.mutedInk,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    for (final model in _availableModels) ...[
                      if (model != _availableModels.first)
                        const Divider(height: 1, color: KaiweColors.line),
                      _ModelTile(
                        model: model,
                        snapshot: manager.snapshotFor(model),
                        capability: capability,
                        role: role,
                        recommended: model.id == recommendedId,
                        selected:
                            activeModelId == 'local:${model.id}' &&
                            settings.selectedModelId == model.id,
                        selectedViaCloud: false,
                        runtimeStatus: settings.selectedModelId == model.id
                            ? settings.liteRtStatus
                            : null,
                        runtimeMessage: settings.selectedModelId == model.id
                            ? settings.liteRtStatusMessage
                            : '',
                        onDownload: () => _download(model),
                        onUseLocal: (snapshot) =>
                            _mountLocalModel(model, snapshot),
                        onUseCloud: null,
                        onOpenLocation: () => _openLocation(model),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _recommendedModelId(
    _DeviceCapability capability,
    KaiweUserRole? role,
  ) {
    final runnable = _availableModels
        .where((model) => model.canRunLocally(capability))
        .toList();
    if (role == KaiweUserRole.teacher &&
        capability.known &&
        capability.ramGb >= 35) {
      return 'gemma-4-e4b';
    }
    if (role == KaiweUserRole.pupil) {
      return runnable.any((model) => model.id == 'gemma-4-e4b')
          ? 'gemma-4-e4b'
          : 'gemma-4-e2b';
    }
    if (runnable.isNotEmpty) {
      return runnable.last.id;
    }
    return 'gemma-4-e2b';
  }

  KaiweModelAudience _audienceFor(KaiweUserRole? role) {
    return role == KaiweUserRole.pupil
        ? KaiweModelAudience.playground
        : KaiweModelAudience.studio;
  }

  String _effectiveActiveModelId(
    ModelRuntimeSettings settings,
    KaiweModelAudience audience,
  ) {
    final active = settings.activeModelIdFor(audience);
    if (settings.allowNonLocalModels || !KaiweModelIds.isOnline(active)) {
      return active;
    }
    final selectedLocal = settings.selectedModelId.trim();
    if (selectedLocal.isNotEmpty) return 'local:$selectedLocal';
    return audience == KaiweModelAudience.playground
        ? KaiweModelIds.localGemmaE2b
        : KaiweModelIds.localGemmaE4b;
  }

  String _onlineModelId(
    CloudModelProvider provider,
    KaiweModelAudience audience,
  ) {
    if (provider == CloudModelProvider.cerebras) {
      return KaiweModelIds.cerebrasGemma4;
    }
    return audience == KaiweModelAudience.studio
        ? KaiweModelIds.openRouterStudio
        : KaiweModelIds.openRouterPlayground;
  }

  ModelRuntimeSettings _settingsWithActiveModel(
    ModelRuntimeSettings settings,
    KaiweModelAudience audience,
    String modelId,
  ) {
    return audience == KaiweModelAudience.studio
        ? settings.copyWith(studioActiveModelId: modelId)
        : settings.copyWith(playgroundActiveModelId: modelId);
  }
}

class _NonLocalModelControls extends StatelessWidget {
  const _NonLocalModelControls({
    required this.allowNonLocalModels,
    required this.cloudProvider,
    required this.onAllowChanged,
    required this.onProviderChanged,
  });

  final bool allowNonLocalModels;
  final CloudModelProvider cloudProvider;
  final ValueChanged<bool> onAllowChanged;
  final ValueChanged<CloudModelProvider> onProviderChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KaiweColors.field,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: KaiweColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const ValueKey('settings:allow-non-local-models'),
            onTap: () => onAllowChanged(!allowNonLocalModels),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Checkbox(
                    value: allowNonLocalModels,
                    onChanged: (value) => onAllowChanged(value ?? false),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Allow non-local models',
                          style: TextStyle(fontSize: 14),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Permit Kaiwe to send lesson content and submitted media to a cloud model provider.',
                          style: TextStyle(
                            color: KaiweColors.mutedInk,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (allowNonLocalModels) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, color: KaiweColors.line),
            const SizedBox(height: 14),
            const _SectionLabel('Cloud provider'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final provider in CloudModelProvider.values)
                  _SettingsRadioOption(
                    key: ValueKey(
                      'settings:cloud-provider-${provider.storageValue}',
                    ),
                    label: provider.label,
                    selected: cloudProvider == provider,
                    onTap: () => onProviderChanged(provider),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ActiveModelSelector extends StatelessWidget {
  const _ActiveModelSelector({
    required this.audience,
    required this.isDownloadFallback,
    required this.activeModelId,
    required this.allowNonLocalModels,
    required this.onlineModelId,
    required this.localModels,
    required this.localSnapshots,
    required this.onSelected,
  });

  final KaiweModelAudience audience;
  final bool isDownloadFallback;
  final String activeModelId;
  final bool allowNonLocalModels;
  final String onlineModelId;
  final List<DownloadableModel> localModels;
  final Map<String, ModelDownloadSnapshot> localSnapshots;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          isDownloadFallback ? 'Downloaded fallback' : 'Active model',
        ),
        if (!isDownloadFallback) ...[
          const SizedBox(height: 6),
          Text(
            audience == KaiweModelAudience.studio
                ? 'Only Studio models are shown.'
                : 'Only Playground models are shown.',
            style: const TextStyle(color: KaiweColors.mutedInk, fontSize: 12),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Local',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        for (final model in localModels) ...[
          _ActiveModelOption(
            key: ValueKey('settings:active-local-${model.id}'),
            label: 'Flutter Gemma · ${model.name}',
            detail: _localDetail(model),
            selected: activeModelId == 'local:${model.id}',
            enabled:
                localSnapshots[model.id]?.status ==
                ModelDownloadStatus.downloaded,
            onTap: () => onSelected('local:${model.id}'),
          ),
          if (model != localModels.last) const SizedBox(height: 8),
        ],
        if (allowNonLocalModels) ...[
          const SizedBox(height: 20),
          const Text(
            'Online',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _ActiveModelOption(
            key: ValueKey(
              'settings:active-online-${onlineModelId.replaceAll('/', '-')}',
            ),
            label: _onlineLabel(onlineModelId),
            detail: audience == KaiweModelAudience.studio
                ? 'Teacher planning, generation, and editing'
                : 'Student tutoring and assessment',
            selected: activeModelId == onlineModelId,
            enabled: true,
            onTap: () => onSelected(onlineModelId),
          ),
        ],
      ],
    );
  }

  String _localDetail(DownloadableModel model) {
    final snapshot = localSnapshots[model.id];
    if (snapshot?.status == ModelDownloadStatus.downloaded) {
      return 'Ready on this device';
    }
    return 'Download below before selecting';
  }

  String _onlineLabel(String id) {
    return switch (id) {
      KaiweModelIds.openRouterStudio => 'OpenRouter · GPT-5.6 Sol',
      KaiweModelIds.openRouterPlayground => 'OpenRouter · GPT-5.6 Luna',
      KaiweModelIds.cerebrasGemma4 => 'Cerebras · Gemma 4 31B',
      _ => KaiweModelIds.providerModelId(id),
    };
  }
}

class _ActiveModelOption extends StatelessWidget {
  const _ActiveModelOption({
    required this.label,
    required this.detail,
    required this.selected,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final String label;
  final String detail;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: selected,
      enabled: enabled,
      inMutuallyExclusiveGroup: true,
      child: Opacity(
        opacity: enabled ? 1 : .52,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selected ? Colors.white : KaiweColors.field,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? KaiweColors.ink : KaiweColors.line,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 19,
                  color: enabled ? KaiweColors.ink : KaiweColors.mutedInk,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 3),
                      Text(
                        detail,
                        style: const TextStyle(
                          color: KaiweColors.mutedInk,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsRadioOption extends StatelessWidget {
  const _SettingsRadioOption({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? KaiweColors.ink : KaiweColors.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
              ),
              const SizedBox(width: 7),
              Text(label, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CloudKeySettings extends StatefulWidget {
  const _CloudKeySettings({
    required this.providerLabel,
    required this.keyHint,
    required this.fieldKey,
    required this.controller,
    required this.hasSessionKey,
    required this.onChanged,
  });

  final String providerLabel;
  final String keyHint;
  final Key fieldKey;
  final TextEditingController controller;
  final bool hasSessionKey;
  final ValueChanged<String> onChanged;

  @override
  State<_CloudKeySettings> createState() => _CloudKeySettingsState();
}

class _CloudKeySettingsState extends State<_CloudKeySettings> {
  bool _obscureKey = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: KaiweColors.field,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: KaiweColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.providerLabel} API key',
                  style: const TextStyle(fontSize: 15, height: 1.25),
                ),
              ),
              _ModelBadge(widget.hasSessionKey ? 'Saved locally' : 'Not saved'),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Saved automatically in Kaiwe local preferences on this Mac.',
            style: TextStyle(
              color: KaiweColors.mutedInk,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: widget.fieldKey,
            controller: widget.controller,
            onChanged: (value) {
              widget.onChanged(value);
              setState(() {});
            },
            obscureText: _obscureKey,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: widget.keyHint,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.controller.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear key',
                      onPressed: () {
                        widget.controller.clear();
                        widget.onChanged('');
                        setState(() {});
                      },
                      icon: const Icon(Icons.close),
                    ),
                  IconButton(
                    tooltip: _obscureKey ? 'Show key' : 'Hide key',
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                    icon: Icon(
                      _obscureKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ],
              ),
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
                borderSide: const BorderSide(
                  color: KaiweColors.ink,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InferencePrivacyDisclosure extends StatelessWidget {
  const _InferencePrivacyDisclosure({required this.usesFirebaseAI});

  final bool usesFirebaseAI;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('Inference privacy'),
        const SizedBox(height: 14),
        _PrivacyDisclosureRow(
          icon: Icons.cloud_outlined,
          title: 'Cloud inference',
          description: usesFirebaseAI
              ? 'When Firebase cloud inference is allowed, Kaiwe sends submitted text and supported media to Google Gemini. Google’s terms and data policies apply.'
              : 'When non-local models are allowed, Kaiwe sends submitted teacher or learner text and supported media to the selected OpenRouter or Cerebras model. Provider terms and data policies apply.',
        ),
        const SizedBox(height: 16),
        _PrivacyDisclosureRow(
          icon: Icons.devices_outlined,
          title: 'Local inference',
          description:
              'When a local model is active, inference runs on this device. Submitted text and attached media are not sent to a cloud model provider.',
        ),
      ],
    );
  }
}

class _PrivacyDisclosureRow extends StatelessWidget {
  const _PrivacyDisclosureRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: KaiweColors.mutedInk),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 14, height: 1.3)),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  color: KaiweColors.mutedInk,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeviceCapability {
  const _DeviceCapability({
    required this.ramGb,
    required this.known,
    required this.lowRam,
    required this.label,
    this.localGemmaSupported = true,
    this.localGemmaSupportMessage = '',
  });

  const _DeviceCapability.unknown()
    : ramGb = 0,
      known = false,
      lowRam = false,
      label = 'Device RAM unknown',
      localGemmaSupported = true,
      localGemmaSupportMessage = '';

  final double ramGb;
  final bool known;
  final bool lowRam;
  final String label;
  final bool localGemmaSupported;
  final String localGemmaSupportMessage;

  String get summary {
    if (!localGemmaSupported) return localGemmaSupportMessage;
    if (!known) {
      return 'Choose a model to download. Kaiwe could not read device RAM here, so unavailable models are kept cautious.';
    }
    final ram = ramGb.toStringAsFixed(ramGb >= 10 ? 0 : 1);
    return '$label · ${ram}GB RAM detected. Kaiwe recommends the largest model that fits this device.';
  }

  static Future<_DeviceCapability> detect() async {
    try {
      final deviceInfo = DeviceInfoPlugin();
      if (kIsWeb) {
        final info = await deviceInfo.webBrowserInfo;
        return _fromData(
          info.data,
          labelFallback: info.browserName.name,
          memoryUnit: _MemoryUnit.gigabytes,
        );
      }
      if (Platform.isAndroid) {
        final info = await deviceInfo.androidInfo;
        return _fromMegabytes(
          info.physicalRamSize,
          label: info.model,
          lowRam: info.isLowRamDevice,
          fallbackData: info.data,
        );
      }
      if (Platform.isIOS) {
        final info = await deviceInfo.iosInfo;
        return _fromMegabytes(
          info.physicalRamSize,
          label: info.utsname.machine,
          fallbackData: info.data,
        );
      }
      if (Platform.isMacOS) {
        final info = await deviceInfo.macOsInfo;
        final localGemmaSupported =
            info.arch == 'arm64' && info.majorVersion >= 15;
        return _fromBytes(
          info.memorySize,
          label: info.modelName.isEmpty ? info.model : info.modelName,
          fallbackData: info.data,
          localGemmaSupported: localGemmaSupported,
          localGemmaSupportMessage: localGemmaSupported
              ? ''
              : 'Local Gemma requires Apple silicon and macOS 15 or later. OpenRouter remains available.',
        );
      }
      if (Platform.isWindows) {
        final info = await deviceInfo.windowsInfo;
        return _fromMegabytes(
          info.systemMemoryInMegabytes,
          label: info.computerName,
          fallbackData: info.data,
        );
      }
      if (Platform.isLinux) {
        final info = await deviceInfo.linuxInfo;
        final meminfoRam = _readLinuxRamGb();
        if (meminfoRam != null) {
          return _DeviceCapability(
            ramGb: meminfoRam,
            known: true,
            lowRam: meminfoRam < 4,
            label: info.prettyName,
          );
        }
        return _fromData(info.data, labelFallback: info.prettyName);
      }
      final info = await deviceInfo.deviceInfo;
      return _fromData(info.data);
    } catch (error) {
      debugPrint('Could not read device RAM through device_info_plus: $error');
      return const _DeviceCapability.unknown();
    }
  }

  static _DeviceCapability _fromMegabytes(
    int megabytes, {
    required String label,
    bool lowRam = false,
    Map<String, dynamic>? fallbackData,
  }) {
    if (megabytes > 0) {
      return _DeviceCapability(
        ramGb: megabytes / 1024,
        known: true,
        lowRam: lowRam || megabytes < 4096,
        label: label.isEmpty ? 'This device' : label,
      );
    }
    return _fromData(fallbackData ?? const {}, labelFallback: label);
  }

  static _DeviceCapability _fromBytes(
    int bytes, {
    required String label,
    Map<String, dynamic>? fallbackData,
    bool localGemmaSupported = true,
    String localGemmaSupportMessage = '',
  }) {
    if (bytes > 0) {
      final ramGb = bytes / (1024 * 1024 * 1024);
      return _DeviceCapability(
        ramGb: ramGb,
        known: true,
        lowRam: ramGb < 4,
        label: label.isEmpty ? 'This device' : label,
        localGemmaSupported: localGemmaSupported,
        localGemmaSupportMessage: localGemmaSupportMessage,
      );
    }
    return _fromData(fallbackData ?? const {}, labelFallback: label);
  }

  static _DeviceCapability _fromData(
    Map<String, dynamic> data, {
    String labelFallback = 'This device',
    _MemoryUnit memoryUnit = _MemoryUnit.auto,
  }) {
    final label =
        _stringValue(data['modelName']) ??
        _stringValue(data['model']) ??
        _stringValue(data['computerName']) ??
        _stringValue(data['prettyName']) ??
        _stringValue(data['name']) ??
        labelFallback;
    final rawRam =
        _numValue(data['physicalRamSize']) ??
        _numValue(data['systemMemoryInMegabytes']) ??
        _numValue(data['memorySize']) ??
        _numValue(data['deviceMemory']);
    if (rawRam == null || rawRam <= 0) {
      return const _DeviceCapability.unknown();
    }
    final ramGb = switch (memoryUnit) {
      _MemoryUnit.gigabytes => rawRam.toDouble(),
      _MemoryUnit.megabytes => rawRam / 1024,
      _MemoryUnit.bytes => rawRam / (1024 * 1024 * 1024),
      _MemoryUnit.auto =>
        rawRam > 1000000 ? rawRam / (1024 * 1024 * 1024) : rawRam / 1024,
    };
    return _DeviceCapability(
      ramGb: ramGb,
      known: true,
      lowRam: data['isLowRamDevice'] == true || ramGb < 4,
      label: label,
    );
  }

  static double? _readLinuxRamGb() {
    try {
      final meminfo = File('/proc/meminfo');
      if (!meminfo.existsSync()) return null;
      final firstLine = meminfo.readAsLinesSync().firstWhere(
        (line) => line.startsWith('MemTotal:'),
        orElse: () => '',
      );
      final match = RegExp(r'(\d+)').firstMatch(firstLine);
      if (match == null) return null;
      final kilobytes = double.parse(match.group(1)!);
      return kilobytes / (1024 * 1024);
    } catch (_) {
      return null;
    }
  }

  static num? _numValue(Object? value) {
    if (value is num) return value;
    if (value is String) return num.tryParse(value);
    return null;
  }

  static String? _stringValue(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }
}

enum _MemoryUnit { auto, bytes, megabytes, gigabytes }

// ---------------------------------------------------------------------------
// Shared sub-widgets
// ---------------------------------------------------------------------------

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

class _ModelTile extends StatelessWidget {
  const _ModelTile({
    required this.model,
    required this.snapshot,
    required this.capability,
    required this.role,
    required this.recommended,
    required this.selected,
    required this.selectedViaCloud,
    required this.runtimeStatus,
    required this.runtimeMessage,
    required this.onDownload,
    required this.onUseLocal,
    required this.onUseCloud,
    required this.onOpenLocation,
  });

  final DownloadableModel model;
  final ModelDownloadSnapshot snapshot;
  final _DeviceCapability capability;
  final KaiweUserRole? role;
  final bool recommended;
  final bool selected;
  final bool selectedViaCloud;
  final LiteRtRuntimeStatus? runtimeStatus;
  final String runtimeMessage;
  final VoidCallback onDownload;
  final ValueChanged<ModelDownloadSnapshot> onUseLocal;
  final VoidCallback? onUseCloud;
  final VoidCallback onOpenLocation;

  @override
  Widget build(BuildContext context) {
    final ramUnknown = !capability.known;
    final canRun = ramUnknown || model.canRunLocally(capability);
    final blockedByRam = capability.known && !canRun;
    final blockedByPlatform = !capability.localGemmaSupported;
    final downloading = snapshot.status == ModelDownloadStatus.downloading;
    final downloaded = snapshot.status == ModelDownloadStatus.downloaded;
    final failed = snapshot.status == ModelDownloadStatus.failed;
    final selectedLocally = selected && !selectedViaCloud;
    final selectedCloud = selected && selectedViaCloud;
    final mounting = runtimeStatus == LiteRtRuntimeStatus.loading;
    final mounted = runtimeStatus == LiteRtRuntimeStatus.ready;
    final mountFailed =
        (runtimeStatus == LiteRtRuntimeStatus.failed ||
        runtimeStatus == LiteRtRuntimeStatus.unsupported ||
        runtimeStatus == LiteRtRuntimeStatus.modelMissing);
    final statusLabel = _statusLabel();
    final statusColor = _statusColor();
    final helperText = blockedByPlatform
        ? capability.localGemmaSupportMessage
        : runtimeMessage.trim().isNotEmpty && selectedLocally
        ? runtimeMessage.trim()
        : blockedByRam
        ? model.cloudAvailable
              ? 'This device does not have enough RAM. Access this one through cloud.'
              : 'This device does not have enough RAM for this model.'
        : ramUnknown
        ? 'RAM could not be read here. Download only if this device has enough memory.'
        : model.recommendationFor(role);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Model icon
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: model.uiColor.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.memory_outlined, color: model.uiColor, size: 22),
          ),
          const SizedBox(width: 16),

          // Model info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      model.name,
                      style: const TextStyle(fontSize: 15, height: 1.2),
                    ),
                    if (recommended) const _ModelBadge('Recommended'),
                    _ModelBadge(statusLabel, color: statusColor),
                    if (selectedLocally || selectedCloud)
                      const _ModelBadge('Selected'),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${model.sizeLabel}  ·  ${model.memoryLabel}  ·  ${model.capabilityLabel}',
                  style: const TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  model.description,
                  style: const TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  failed && !mountFailed ? snapshot.progressLabel : helperText,
                  style: TextStyle(
                    color:
                        failed ||
                            mountFailed ||
                            blockedByRam ||
                            blockedByPlatform
                        ? KaiweColors.red
                        : KaiweColors.green,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                if (downloading) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: snapshot.totalBytes > 0 ? snapshot.progress : null,
                      minHeight: 6,
                      backgroundColor: KaiweColors.field,
                      color: KaiweColors.green,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      snapshot.progressLabel,
                      if (snapshot.speedLabel.isNotEmpty) snapshot.speedLabel,
                      if (snapshot.etaLabel.isNotEmpty) snapshot.etaLabel,
                    ].join(' · '),
                    style: const TextStyle(
                      color: KaiweColors.mutedInk,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),

          ConstrainedBox(
            constraints: const BoxConstraints.tightFor(width: 150),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (downloaded) ...[
                  OutlinedButton.icon(
                    onPressed:
                        blockedByPlatform ||
                            mounting ||
                            (selectedLocally && mounted)
                        ? null
                        : () => onUseLocal(snapshot),
                    icon: mounting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            selectedLocally && mounted
                                ? Icons.check
                                : mountFailed
                                ? Icons.refresh
                                : Icons.bolt,
                          ),
                    label: Text(
                      mounting
                          ? 'Mounting'
                          : (selectedLocally && mounted)
                          ? 'Selected'
                          : mountFailed
                          ? 'Use'
                          : 'Use',
                    ),
                    style: _modelButtonStyle(),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onOpenLocation,
                    icon: const Icon(Icons.folder_open_outlined),
                    label: const Text('Open location'),
                    style: _modelButtonStyle(),
                  ),
                ] else if (downloading) ...[
                  OutlinedButton.icon(
                    onPressed: null,
                    icon: const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    label: const Text('Downloading'),
                    style: _modelButtonStyle(),
                  ),
                ] else if (model.cloudAvailable) ...[
                  OutlinedButton.icon(
                    onPressed: onUseCloud,
                    icon: Icon(selectedCloud ? Icons.check : Icons.cloud_queue),
                    label: Text(selectedCloud ? 'Selected' : 'Use cloud'),
                    style: _modelButtonStyle(),
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    onPressed:
                        blockedByPlatform || blockedByRam || !model.canDownload
                        ? null
                        : onDownload,
                    icon: Icon(failed ? Icons.refresh : Icons.download),
                    label: Text(failed ? 'Retry' : 'Download'),
                    style: _modelButtonStyle(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _statusLabel() {
    if (runtimeStatus == null || !selected || selectedViaCloud) {
      return snapshot.status.label;
    }
    return switch (runtimeStatus!) {
      LiteRtRuntimeStatus.ready => 'Ready',
      LiteRtRuntimeStatus.loading => 'Mounting',
      LiteRtRuntimeStatus.failed => 'Failed',
      LiteRtRuntimeStatus.unsupported => 'Unsupported',
      LiteRtRuntimeStatus.modelMissing => 'Model missing',
      LiteRtRuntimeStatus.notLoaded =>
        model.runtime == DownloadableModelRuntime.liteRtLmPackage
            ? 'Selected'
            : snapshot.status.label,
      LiteRtRuntimeStatus.notConfigured => snapshot.status.label,
    };
  }

  Color _statusColor() {
    if (runtimeStatus != null && selected && !selectedViaCloud) {
      return switch (runtimeStatus!) {
        LiteRtRuntimeStatus.ready => KaiweColors.green,
        LiteRtRuntimeStatus.loading => KaiweColors.blue,
        LiteRtRuntimeStatus.failed ||
        LiteRtRuntimeStatus.unsupported ||
        LiteRtRuntimeStatus.modelMissing => KaiweColors.red,
        LiteRtRuntimeStatus.notLoaded =>
          model.runtime == DownloadableModelRuntime.liteRtLmPackage
              ? KaiweColors.green
              : KaiweColors.mutedInk,
        LiteRtRuntimeStatus.notConfigured => KaiweColors.mutedInk,
      };
    }
    return switch (snapshot.status) {
      ModelDownloadStatus.downloaded => KaiweColors.green,
      ModelDownloadStatus.downloading => KaiweColors.blue,
      ModelDownloadStatus.failed => KaiweColors.red,
      ModelDownloadStatus.notDownloaded => KaiweColors.mutedInk,
    };
  }

  ButtonStyle _modelButtonStyle() {
    return OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      side: const BorderSide(color: KaiweColors.line),
      disabledForegroundColor: KaiweColors.mutedInk,
    );
  }
}

class _ModelBadge extends StatelessWidget {
  const _ModelBadge(this.label, {this.color = KaiweColors.mutedInk});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: KaiweColors.field,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 10, letterSpacing: 0.4),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Panel shell
// ---------------------------------------------------------------------------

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

extension _DownloadableModelSettings on DownloadableModel {
  bool canRunLocally(_DeviceCapability capability) {
    if (!capability.localGemmaSupported) return false;
    if (!capability.known) return true;
    if (capability.lowRam) return false;
    return capability.ramGb >= minimumRamGb;
  }

  String recommendationFor(KaiweUserRole? role) {
    if (role == KaiweUserRole.teacher && id == 'gemma-4-31b') {
      return 'Best for teacher planning and heavier reasoning when RAM allows.';
    }
    if (role == KaiweUserRole.pupil && id == 'gemma-4-e4b') {
      return 'Best student default when this device has room for it.';
    }
    if (id == 'gemma-4-e2b') {
      return 'Fastest local option for lower-memory student devices.';
    }
    return 'Available on this device.';
  }

  String get memoryLabel => switch (id) {
    'gemma-4-e2b' => '6+ GB RAM',
    'gemma-4-e4b' => '10+ GB RAM',
    'gemma-4-31b' => '35+ GB RAM',
    _ => '${minimumRamGb.toStringAsFixed(0)}+ GB RAM',
  };

  Color get uiColor => switch (id) {
    'gemma-4-e2b' => KaiweColors.green,
    'gemma-4-e4b' => KaiweColors.blue,
    'gemma-4-31b' => KaiweColors.red,
    _ => KaiweColors.ink,
  };
}

// ---------------------------------------------------------------------------
// Model data
// ---------------------------------------------------------------------------

final _availableModels = KaiweModelCatalog.availableLocalModels;
