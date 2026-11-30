import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/kaiwe_services.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../app/user/kaiwe_user_profile.dart';
import '../kaiwe_assets.dart';

enum KaiweMode { studio, playground }

class KaiweHeader extends StatelessWidget {
  const KaiweHeader({
    this.dark = false,
    this.compact = false,
    this.showModePill = true,
    this.mode,
    super.key,
  });

  final bool dark;
  final bool compact;
  final bool showModePill;

  /// The side of Kaiwe this header belongs to. When null (shared screens such
  /// as Settings and Notifications) it follows the user's role: students are
  /// in the Playground, teachers in the Studio.
  final KaiweMode? mode;

  KaiweMode _resolveMode(BuildContext context) {
    if (mode != null) return mode!;
    final role = KaiweScope.of(context).userProfileRepository.profile?.role;
    return role == KaiweUserRole.pupil
        ? KaiweMode.playground
        : KaiweMode.studio;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: AnimatedBuilder(
        // Rebuild when the role changes so the mode badge follows it.
        animation: KaiweScope.of(context).userProfileRepository,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) => _buildHeader(
            context,
            // The full header (greeting pill + icon buttons) needs ~700px;
            // narrower screens such as phones get the compact layout.
            compact: compact || constraints.maxWidth < _compactBreakpoint,
          ),
        ),
      ),
    );
  }

  static const double _compactBreakpoint = 700;

  Widget _buildHeader(BuildContext context, {required bool compact}) {
    final foreground = dark ? Colors.white : KaiweColors.ink;
    final logoColor = dark ? Colors.white : const Color(0xFF3E2E08);
    final mode = _resolveMode(context);

    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(
              height: 44,
              child: _LogoHomeButton(
                logoColor: logoColor,
                showModePill: false,
                mode: mode,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Account menu',
              onSelected: (route) => Navigator.of(context).pushNamed(route),
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: '/notifications',
                  child: Text('Notifications'),
                ),
                PopupMenuItem(value: '/settings', child: Text('Settings')),
              ],
              child: const KaiweUserPill(compact: true),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 18),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _LogoHomeButton(
            logoColor: logoColor,
            showModePill: showModePill,
            mode: mode,
          ),
          const Spacer(),
          const KaiweUserPill(),
          const SizedBox(width: 18),
          FutureBuilder<int>(
            future: _unreadNotificationCount(),
            builder: (context, snapshot) {
              return _HeaderIconButton(
                buttonKey: const ValueKey('header:notifications'),
                asset: KaiweAssets.notificationFilled,
                foreground: foreground,
                badgeCount: snapshot.data ?? 0,
                onTap: () {
                  Navigator.of(context).pushNamed('/notifications');
                },
              );
            },
          ),
          const SizedBox(width: 20),
          _HeaderIconButton(
            buttonKey: const ValueKey('header:settings'),
            asset: KaiweAssets.settings,
            foreground: foreground,
            onTap: () {
              Navigator.of(context).pushNamed('/settings');
            },
          ),
        ],
      ),
    );
  }
}

class _LogoHomeButton extends StatelessWidget {
  const _LogoHomeButton({
    required this.logoColor,
    required this.showModePill,
    required this.mode,
  });

  final Color logoColor;
  final bool showModePill;
  final KaiweMode mode;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const ValueKey('header:home'),
        overlayColor: _darkClickOverlay,
        splashColor: KaiweColors.ink.withValues(alpha: .12),
        highlightColor: KaiweColors.ink.withValues(alpha: .08),
        onTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                KaiweAssets.logo,
                width: 62,
                colorFilter: ColorFilter.mode(logoColor, BlendMode.srcIn),
              ),
              if (showModePill) ...[
                const SizedBox(width: 12),
                KaiweModeBadge(mode: mode),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.buttonKey,
    required this.asset,
    required this.foreground,
    required this.onTap,
    this.badgeCount,
  });

  final Key buttonKey;
  final String asset;
  final Color foreground;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        key: buttonKey,
        overlayColor: _darkClickOverlay,
        splashColor: KaiweColors.ink.withValues(alpha: .12),
        highlightColor: KaiweColors.ink.withValues(alpha: .08),
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Center(
                child: SvgPicture.asset(
                  asset,
                  width: 23,
                  colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
                ),
              ),
              if ((badgeCount ?? 0) > 0)
                Positioned(
                  right: 9,
                  top: 7,
                  child: Container(
                    key: const ValueKey('header:notifications-badge'),
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: KaiweColors.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: KaiweColors.ink.withValues(alpha: .22),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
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

final _darkClickOverlay = WidgetStateProperty.resolveWith<Color?>((states) {
  if (states.contains(WidgetState.pressed)) {
    return KaiweColors.ink.withValues(alpha: .14);
  }
  if (states.contains(WidgetState.hovered) ||
      states.contains(WidgetState.focused)) {
    return KaiweColors.ink.withValues(alpha: .06);
  }
  return null;
});

const _notificationIds = <String>['course-export', 'gemma-edit'];

Future<int> _unreadNotificationCount() async {
  final preferences = await SharedPreferences.getInstance();
  final readIds = preferences.getStringList('kaiwe.notifications.read') ?? [];
  return _notificationIds.where((id) => !readIds.contains(id)).length;
}

class KaiweUserPill extends StatelessWidget {
  const KaiweUserPill({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final profileRepository = KaiweScope.of(context).userProfileRepository;
    return AnimatedBuilder(
      animation: profileRepository,
      builder: (context, _) {
        final profile = profileRepository.profile;
        final name = profile?.shortName ?? 'Kaiwe';
        final greeting = _timeOfDayGreeting(DateTime.now());
        final roleLabel = profile?.role.label ?? 'LOCAL';
        final avatarAsset = profile?.avatarAsset;
        final isTeacher = profile?.role == KaiweUserRole.teacher;

        if (compact) {
          return CircleAvatar(
            radius: 22,
            backgroundColor: KaiweColors.paper,
            child: SvgPicture.asset(
              avatarAsset ?? KaiweAssets.family,
              width: 40,
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.fromLTRB(24, 7, 7, 7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .11),
                blurRadius: 18,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: '$greeting, ',
                      children: [
                        TextSpan(
                          text: name,
                          style: const TextStyle(fontWeight: FontWeight.w400),
                        ),
                      ],
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 16, height: 1),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    roleLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 22),
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: isTeacher ? Colors.transparent : KaiweColors.paper,
                  shape: BoxShape.circle,
                  border: isTeacher
                      ? null
                      : Border.all(color: KaiweColors.line, width: 4),
                ),
                alignment: Alignment.center,
                child: avatarAsset == null
                    ? SvgPicture.asset(
                        KaiweAssets.family,
                        width: 50,
                        height: 50,
                      )
                    : SvgPicture.asset(avatarAsset, width: 50, height: 50),
              ),
            ],
          ),
        );
      },
    );
  }
}

String _timeOfDayGreeting(DateTime time) {
  final hour = time.hour;
  if (hour < 12) return 'Morning';
  if (hour < 17) return 'Afternoon';
  return 'Evening';
}

class KaiweModeBadge extends StatelessWidget {
  const KaiweModeBadge({required this.mode, super.key});

  final KaiweMode mode;

  @override
  Widget build(BuildContext context) {
    final isPlayground = mode == KaiweMode.playground;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SvgPicture.asset(
        isPlayground
            ? KaiweAssets.playgroundWordmark
            : KaiweAssets.studioWordmark,
        height: 13,
      ),
    );
  }
}
