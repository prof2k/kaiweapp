import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/kaiwe_services.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../app/user/kaiwe_user_profile.dart';
import '../../shared/kaiwe_assets.dart';
import '../../shared/widgets/kaiwe_buttons.dart';
import '../../shared/widgets/kaiwe_grid_background.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final firstNameController = TextEditingController();
  final lastNameController = TextEditingController();
  final scrollController = ScrollController();
  KaiweUserRole? selectedRole;
  String? selectedAvatarAsset;
  Timer? messageTimer;
  String? overlayMessage;
  bool choosingAvatar = false;
  bool heroCollapsed = false;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    messageTimer?.cancel();
    scrollController.removeListener(_handleScroll);
    scrollController.dispose();
    firstNameController.dispose();
    lastNameController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!choosingAvatar) return;
    if (!scrollController.hasClients) return;

    final offset = scrollController.offset;
    final shouldCollapse = heroCollapsed ? offset > 4 : offset > 72;
    if (shouldCollapse == heroCollapsed) return;
    setState(() => heroCollapsed = shouldCollapse);
  }

  void _showSnackBar(String message) {
    messageTimer?.cancel();
    setState(() => overlayMessage = message);
    messageTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => overlayMessage = null);
      }
    });
  }

  void _goToAvatarStep() {
    final firstName = firstNameController.text.trim();
    final lastName = lastNameController.text.trim();
    if (firstName.isEmpty || lastName.isEmpty) {
      _showSnackBar('Enter your first and last name to continue.');
      return;
    }

    if (selectedRole == null) {
      _showSnackBar('Choose student or teacher to continue.');
      return;
    }

    setState(() {
      choosingAvatar = true;
      heroCollapsed = false;
      selectedAvatarAsset = null;
    });
    _resetScroll();
  }

  Future<void> _finish() async {
    final avatarAsset = selectedAvatarAsset;
    if (avatarAsset == null) {
      _showSnackBar('Choose an avatar to continue.');
      return;
    }

    setState(() => saving = true);
    final profile = KaiweUserProfile(
      firstName: firstNameController.text.trim(),
      lastName: lastNameController.text.trim(),
      role: selectedRole!,
      avatarAsset: avatarAsset,
    );
    await KaiweScope.of(context).userProfileRepository.saveProfile(profile);

    if (mounted) {
      setState(() => saving = false);
    }
  }

  void _goBackToDetails() {
    setState(() {
      choosingAvatar = false;
      heroCollapsed = false;
      selectedAvatarAsset = null;
    });
    _resetScroll();
  }

  void _resetScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scrollController.hasClients) return;
      scrollController.jumpTo(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final compactHero = choosingAvatar && heroCollapsed;

    return Scaffold(
      backgroundColor: KaiweColors.paper,
      body: SizedBox.expand(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: compactHero ? 1 : 0),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) {
                final heroHeight = _lerp(
                  _heroExpandedHeight,
                  _heroCollapsedHeight,
                  progress,
                );
                final heroGap = _lerp(18, 8, progress);
                final stepSize = choosingAvatar ? _lerp(20, 14, progress) : 0.0;
                final heroTitleSize = choosingAvatar
                    ? _lerp(48, 20, progress)
                    : 48.0;
                final bodyTopPadding = _lerp(46, 0, progress);

                return Column(
                  children: [
                    SizedBox(
                      height: heroHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          KaiweGridBackground(
                            color: KaiweColors.yellow,
                            height: heroHeight,
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final contentLeft =
                                    (constraints.maxWidth -
                                        _avatarContentWidth) /
                                    2;
                                final backLeft =
                                    contentLeft -
                                    _backButtonSize -
                                    _backButtonGap;
                                final canPlaceBackByHeading = backLeft >= 16;

                                return Stack(
                                  children: [
                                    Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: _avatarContentWidth,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            if (choosingAvatar) ...[
                                              Text(
                                                'Step 2',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: _heroTextColor,
                                                  fontSize: stepSize,
                                                  height: 1,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              SizedBox(height: heroGap),
                                            ],
                                            Text(
                                              choosingAvatar
                                                  ? 'Choose your avatar'
                                                  : 'Welcome to Kaìwé',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: _heroTextColor,
                                                fontSize: heroTitleSize,
                                                height: 1,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (choosingAvatar)
                                      Positioned(
                                        left: canPlaceBackByHeading
                                            ? backLeft
                                            : 16,
                                        top: (heroHeight - _backButtonSize) / 2,
                                        child: _BackButton(
                                          onTap: _goBackToDetails,
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                          const Positioned(
                            left: 0,
                            right: 0,
                            top: 0,
                            height: 2,
                            child: ColoredBox(color: KaiweColors.yellow),
                          ),
                          const Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: 2,
                            child: ColoredBox(color: KaiweColors.yellow),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ColoredBox(
                        color: KaiweColors.paper,
                        child: SafeArea(
                          top: false,
                          child: SingleChildScrollView(
                            controller: scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.only(
                              top: bodyTopPadding,
                              bottom: choosingAvatar ? 88 : 56,
                            ),
                            child: choosingAvatar
                                ? _AvatarStep(
                                    selectedRole: selectedRole!,
                                    selectedAvatarAsset: selectedAvatarAsset,
                                    onAvatarSelected: (asset) => setState(
                                      () => selectedAvatarAsset = asset,
                                    ),
                                  )
                                : Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 28,
                                    ),
                                    child: _DetailsStep(
                                      firstNameController: firstNameController,
                                      lastNameController: lastNameController,
                                      selectedRole: selectedRole,
                                      saving: saving,
                                      onRoleSelected: (role) =>
                                          setState(() => selectedRole = role),
                                      onNext: _goToAvatarStep,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (choosingAvatar)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: const BoxDecoration(
                    color: KaiweColors.paper,
                    border: Border(
                      top: BorderSide(color: KaiweColors.line, width: 1),
                    ),
                  ),
                  padding: EdgeInsets.only(
                    left: 24,
                    right: 24,
                    top: 14,
                    bottom: MediaQuery.paddingOf(context).bottom + 14,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _avatarContentWidth,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: Material(
                          color: selectedAvatarAsset != null
                              ? KaiweColors.yellowBright
                              : const Color(0xFFE9E8E2),
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: saving ? null : _finish,
                            borderRadius: BorderRadius.circular(16),
                            child: Center(
                              child: saving
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                        color: KaiweColors.ink,
                                      ),
                                    )
                                  : Text(
                                      'Get Started',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w400,
                                        height: 1,
                                        color: selectedAvatarAsset != null
                                            ? KaiweColors.ink
                                            : const Color(0xFF888782),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 24,
              right: 24,
              top: MediaQuery.paddingOf(context).top + 18,
              child: IgnorePointer(
                ignoring: overlayMessage == null,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: overlayMessage == null ? 0 : 1,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Material(
                        color: const Color(0xFFB52533),
                        borderRadius: BorderRadius.circular(18),
                        elevation: 10,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Expanded(
                                child: Text(
                                  overlayMessage ?? '',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              InkWell(
                                onTap: () {
                                  messageTimer?.cancel();
                                  setState(() => overlayMessage = null);
                                },
                                customBorder: const CircleBorder(),
                                child: const Icon(
                                  Icons.close,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

double _lerp(double begin, double end, double progress) {
  return begin + (end - begin) * progress;
}

const _heroTextColor = Color(0xFF2D240F);
const _heroExpandedHeight = 317.0;
const _heroCollapsedHeight = 118.0;
const _avatarTileSize = 82.0;
const _avatarGridGap = 14.0;
const _avatarContentWidth = _avatarTileSize * 5 + _avatarGridGap * 4;
const _backButtonSize = 38.0;
const _backButtonGap = 12.0;

class _DetailsStep extends StatelessWidget {
  const _DetailsStep({
    required this.firstNameController,
    required this.lastNameController,
    required this.selectedRole,
    required this.saving,
    required this.onRoleSelected,
    required this.onNext,
  });

  final TextEditingController firstNameController;
  final TextEditingController lastNameController;
  final KaiweUserRole? selectedRole;
  final bool saving;
  final ValueChanged<KaiweUserRole> onRoleSelected;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 458),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'What’s your name?',
              style: TextStyle(fontSize: 16, height: 1.2),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _OnboardingField(
                    controller: firstNameController,
                    hint: 'Firstname',
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _OnboardingField(
                    controller: lastNameController,
                    hint: 'Lastname',
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onNext(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 48),
            const Text(
              'Are you a student or teacher?',
              style: TextStyle(fontSize: 16, height: 1.2),
            ),
            const SizedBox(height: 34),
            Row(
              children: [
                Expanded(
                  child: _RoleCard(
                    label: 'Student',
                    destination: 'Playground',
                    selected: selectedRole == KaiweUserRole.pupil,
                    onTap: () => onRoleSelected(KaiweUserRole.pupil),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _RoleCard(
                    label: 'Teacher',
                    destination: 'Studio',
                    selected: selectedRole == KaiweUserRole.teacher,
                    onTap: () => onRoleSelected(KaiweUserRole.teacher),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 46),
            Align(
              alignment: Alignment.centerRight,
              child: _OnboardingActionButton(onTap: saving ? null : onNext),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarStep extends StatelessWidget {
  const _AvatarStep({
    required this.selectedRole,
    required this.selectedAvatarAsset,
    required this.onAvatarSelected,
  });

  final KaiweUserRole selectedRole;
  final String? selectedAvatarAsset;
  final ValueChanged<String> onAvatarSelected;

  @override
  Widget build(BuildContext context) {
    final groups = selectedRole == KaiweUserRole.teacher
        ? _studioAvatarGroups
        : _playgroundAvatarGroups;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _avatarContentWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          for (final group in groups) ...[
            _AvatarGroupHeading(group.label),
            const SizedBox(height: 22),
            _AvatarGrid(
              assets: group.assets,
              selectedAvatarAsset: selectedAvatarAsset,
              onAvatarSelected: onAvatarSelected,
            ),
            const SizedBox(height: 44),
          ],
        ],
      ),
    );

    return Center(child: content);
  }
}

class _AvatarGrid extends StatelessWidget {
  const _AvatarGrid({
    required this.assets,
    required this.selectedAvatarAsset,
    required this.onAvatarSelected,
  });

  final List<String> assets;
  final String? selectedAvatarAsset;
  final ValueChanged<String> onAvatarSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: _avatarGridGap,
      runSpacing: _avatarGridGap,
      children: [
        for (final asset in assets)
          _AvatarTile(
            asset: asset,
            selected: selectedAvatarAsset == asset,
            onTap: () => onAvatarSelected(asset),
          ),
      ],
    );
  }
}

class _AvatarTile extends StatelessWidget {
  const _AvatarTile({
    required this.asset,
    required this.selected,
    required this.onTap,
  });

  final String asset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: ValueKey('avatar:$asset'),
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: _avatarTileSize,
          height: _avatarTileSize,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            border: selected
                ? Border.all(color: KaiweColors.warmBrown, width: 2)
                : null,
            borderRadius: BorderRadius.circular(22),
          ),
          child: SvgPicture.asset(asset),
        ),
      ),
    );
  }
}

class _AvatarGroupHeading extends StatelessWidget {
  const _AvatarGroupHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14,
        letterSpacing: 6,
        height: 1,
        color: KaiweColors.ink,
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return KaiweRoundIconButton(
      onTap: onTap,
      icon: Icons.arrow_back,
      size: _backButtonSize,
      background: _heroTextColor,
      foreground: KaiweColors.yellow,
    );
  }
}

class _OnboardingActionButton extends StatelessWidget {
  const _OnboardingActionButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final active = onTap != null;
    return Material(
      key: const ValueKey('onboarding-next-button'),
      color: active ? KaiweColors.yellowBright : const Color(0xFFE9E8E2),
      borderRadius: BorderRadius.circular(19),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: active ? onTap : null,
        borderRadius: BorderRadius.circular(19),
        child: SizedBox(
          width: 64,
          height: 64,
          child: Icon(
            Icons.arrow_forward,
            size: 31,
            color: active ? KaiweColors.ink : const Color(0xFF888782),
          ),
        ),
      ),
    );
  }
}

class _OnboardingField extends StatelessWidget {
  const _OnboardingField({
    required this.controller,
    required this.hint,
    required this.textInputAction,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 74,
      child: TextField(
        controller: controller,
        textInputAction: textInputAction,
        textCapitalization: TextCapitalization.words,
        onSubmitted: onSubmitted,
        style: const TextStyle(
          color: KaiweColors.ink,
          fontSize: 14,
          height: 1.2,
        ),
        cursorColor: KaiweColors.projectStone,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Color(0xFF888782)),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.all(24),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(
              color: KaiweColors.projectStone,
              width: 1.5,
            ),
          ),
          hoverColor: Colors.white,
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.label,
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Container(
          height: 200,
          padding: const EdgeInsets.fromLTRB(25, 25, 25, 24),
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? KaiweColors.warmBrown : Colors.transparent,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: selected
                          ? KaiweColors.projectOchre
                          : KaiweColors.line,
                      shape: BoxShape.circle,
                    ),
                    child: selected ? const Icon(Icons.check, size: 14) : null,
                  ),
                  const SizedBox(width: 20),
                  Text(label, style: const TextStyle(fontSize: 14, height: 1)),
                ],
              ),
              const Spacer(),
              const Text('Enter', style: TextStyle(fontSize: 13, height: 1)),
              const SizedBox(height: 8),
              SizedBox(
                height: destination == 'Playground' ? 31 : 32,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    child: SvgPicture.asset(
                      destination == 'Playground'
                          ? KaiweAssets.playgroundWordmark
                          : KaiweAssets.studioWordmark,
                      colorFilter: const ColorFilter.mode(
                        KaiweColors.ink,
                        BlendMode.srcIn,
                      ),
                    ),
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

class _AvatarGroup {
  const _AvatarGroup(this.label, this.assets);

  final String label;
  final List<String> assets;
}

const _studioAvatarGroups = [
  _AvatarGroup('Male', [
    'assets/avatars/studio/male/003-man.svg',
    'assets/avatars/studio/male/005-man.svg',
    'assets/avatars/studio/male/007-man.svg',
    'assets/avatars/studio/male/011-man.svg',
    'assets/avatars/studio/male/014-man.svg',
    'assets/avatars/studio/male/018-man.svg',
    'assets/avatars/studio/male/020-man.svg',
    'assets/avatars/studio/male/022-man.svg',
    'assets/avatars/studio/male/023-man.svg',
    'assets/avatars/studio/male/027-man.svg',
    'assets/avatars/studio/male/031-man.svg',
    'assets/avatars/studio/male/033-man.svg',
    'assets/avatars/studio/male/038-man.svg',
    'assets/avatars/studio/male/040-man.svg',
    'assets/avatars/studio/male/045-man.svg',
  ]),
  _AvatarGroup('Female', [
    'assets/avatars/studio/female/002-woman.svg',
    'assets/avatars/studio/female/006-woman.svg',
    'assets/avatars/studio/female/010-woman.svg',
    'assets/avatars/studio/female/015-woman.svg',
    'assets/avatars/studio/female/017-woman.svg',
    'assets/avatars/studio/female/019-woman.svg',
    'assets/avatars/studio/female/021-woman.svg',
    'assets/avatars/studio/female/026-woman.svg',
    'assets/avatars/studio/female/028-woman.svg',
    'assets/avatars/studio/female/035-woman.svg',
    'assets/avatars/studio/female/037-woman.svg',
    'assets/avatars/studio/female/039-woman.svg',
    'assets/avatars/studio/female/041-woman.svg',
    'assets/avatars/studio/female/043-woman.svg',
    'assets/avatars/studio/female/048-woman.svg',
  ]),
];

const _playgroundAvatarGroups = [
  _AvatarGroup('Animals', [
    'assets/avatars/playground/animals/001-dog.svg',
    'assets/avatars/playground/animals/002-cat.svg',
    'assets/avatars/playground/animals/003-bear.svg',
    'assets/avatars/playground/animals/004-panda bear.svg',
    'assets/avatars/playground/animals/005-polar bear.svg',
    'assets/avatars/playground/animals/006-wolf.svg',
    'assets/avatars/playground/animals/007-fox.svg',
    'assets/avatars/playground/animals/015-tiger.svg',
    'assets/avatars/playground/animals/018-elephant.svg',
    'assets/avatars/playground/animals/021-giraffe.svg',
    'assets/avatars/playground/animals/025-axolotl.svg',
    'assets/avatars/playground/animals/026-koala.svg',
    'assets/avatars/playground/animals/029-alpaca.svg',
    'assets/avatars/playground/animals/044-rabbit.svg',
    'assets/avatars/playground/animals/046-owl.svg',
  ]),
  _AvatarGroup('Birds', [
    'assets/avatars/playground/birds/002-peacock.svg',
    'assets/avatars/playground/birds/004-parrot.svg',
    'assets/avatars/playground/birds/005-owl.svg',
    'assets/avatars/playground/birds/007-toucan.svg',
    'assets/avatars/playground/birds/009-eagle.svg',
    'assets/avatars/playground/birds/012-swan.svg',
    'assets/avatars/playground/birds/014-flamingo.svg',
    'assets/avatars/playground/birds/015-kingfisher.svg',
    'assets/avatars/playground/birds/021-hummingbird.svg',
    'assets/avatars/playground/birds/027-falcon.svg',
    'assets/avatars/playground/birds/028-blue jay.svg',
    'assets/avatars/playground/birds/033-robin.svg',
    'assets/avatars/playground/birds/035-macaw.svg',
    'assets/avatars/playground/birds/041-kiwi.svg',
    'assets/avatars/playground/birds/047-duck.svg',
  ]),
  _AvatarGroup('Dinosaurs', [
    'assets/avatars/playground/dinosaurs/002-brachiosaurus.svg',
    'assets/avatars/playground/dinosaurs/003-brontosaurus.svg',
    'assets/avatars/playground/dinosaurs/010-tyrannosaurus rex.svg',
    'assets/avatars/playground/dinosaurs/012-pterodactyl.svg',
    'assets/avatars/playground/dinosaurs/013-stegosaurus.svg',
    'assets/avatars/playground/dinosaurs/014-plesiosaurus.svg',
    'assets/avatars/playground/dinosaurs/016-velociraptor.svg',
    'assets/avatars/playground/dinosaurs/019-triceratops.svg',
    'assets/avatars/playground/dinosaurs/020-mosasaurus.svg',
    'assets/avatars/playground/dinosaurs/022-allosaurus.svg',
    'assets/avatars/playground/dinosaurs/023-spinosaurus.svg',
    'assets/avatars/playground/dinosaurs/028-iguanodon.svg',
    'assets/avatars/playground/dinosaurs/029-carnotaurus.svg',
    'assets/avatars/playground/dinosaurs/033-parasaurolophus.svg',
    'assets/avatars/playground/dinosaurs/034-ankilosaurus.svg',
  ]),
  _AvatarGroup('Origami', [
    'assets/avatars/playground/origami/001-bird.svg',
    'assets/avatars/playground/origami/004-fish.svg',
    'assets/avatars/playground/origami/008-star.svg',
    'assets/avatars/playground/origami/009-moon.svg',
    'assets/avatars/playground/origami/011-sun.svg',
    'assets/avatars/playground/origami/013-star.svg',
    'assets/avatars/playground/origami/015-whale.svg',
    'assets/avatars/playground/origami/016-fox.svg',
    'assets/avatars/playground/origami/017-swan.svg',
    'assets/avatars/playground/origami/019-sunflower.svg',
    'assets/avatars/playground/origami/021-tulip.svg',
    'assets/avatars/playground/origami/026-cube.svg',
    'assets/avatars/playground/origami/042-space ship.svg',
    'assets/avatars/playground/origami/043-frog.svg',
    'assets/avatars/playground/origami/049-plane.svg',
  ]),
  _AvatarGroup('Prehistoric', [
    'assets/avatars/playground/prehistoric/008-dinosaur.svg',
    'assets/avatars/playground/prehistoric/012-fossil.svg',
    'assets/avatars/playground/prehistoric/015-nautilus.svg',
    'assets/avatars/playground/prehistoric/025-wheel.svg',
    'assets/avatars/playground/prehistoric/027-mammoth.svg',
    'assets/avatars/playground/prehistoric/036-tyrannosaurus rex.svg',
    'assets/avatars/playground/prehistoric/037-horseshoe crab.svg',
    'assets/avatars/playground/prehistoric/038-brontosaurus.svg',
    'assets/avatars/playground/prehistoric/040-pterosaurus.svg',
    'assets/avatars/playground/prehistoric/045-tree.svg',
  ]),
  _AvatarGroup('Sealife', [
    'assets/avatars/playground/sealife/001-clownfish.svg',
    'assets/avatars/playground/sealife/002-tuna.svg',
    'assets/avatars/playground/sealife/005-blue tang fish.svg',
    'assets/avatars/playground/sealife/011-yellow tang.svg',
    'assets/avatars/playground/sealife/018-puffer fish.svg',
    'assets/avatars/playground/sealife/020-sunfish.svg',
    'assets/avatars/playground/sealife/021-squid.svg',
    'assets/avatars/playground/sealife/023-octopus.svg',
    'assets/avatars/playground/sealife/024-jellyfish.svg',
    'assets/avatars/playground/sealife/026-crab.svg',
    'assets/avatars/playground/sealife/032-starfish.svg',
    'assets/avatars/playground/sealife/035-seahorse.svg',
    'assets/avatars/playground/sealife/041-dolphin.svg',
    'assets/avatars/playground/sealife/042-shark.svg',
    'assets/avatars/playground/sealife/043-whale.svg',
  ]),
  _AvatarGroup('Wild Animals', [
    'assets/avatars/playground/wild-animals/001-puma.svg',
    'assets/avatars/playground/wild-animals/002-reindeer.svg',
    'assets/avatars/playground/wild-animals/003-tiger.svg',
    'assets/avatars/playground/wild-animals/004-rhino.svg',
    'assets/avatars/playground/wild-animals/005-lion.svg',
    'assets/avatars/playground/wild-animals/006-penguin.svg',
    'assets/avatars/playground/wild-animals/007-elephant.svg',
    'assets/avatars/playground/wild-animals/008-falcon.svg',
    'assets/avatars/playground/wild-animals/009-zebra.svg',
    'assets/avatars/playground/wild-animals/010-toucan.svg',
    'assets/avatars/playground/wild-animals/017-snake.svg',
    'assets/avatars/playground/wild-animals/019-monkey.svg',
    'assets/avatars/playground/wild-animals/021-dolphin.svg',
    'assets/avatars/playground/wild-animals/024-shark.svg',
    'assets/avatars/playground/wild-animals/025-whale.svg',
  ]),
];
