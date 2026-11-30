import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../playground/screens/playground_screen.dart';
import '../studio/screens/dashboard_screen.dart';
import '../studio/screens/onboarding_screen.dart';
import 'file_open_delivery_coordinator.dart';
import 'kaiwe_services.dart';
import 'screens/notifications_screen.dart';
import 'screens/settings_screen.dart';
import 'theme/kaiwe_colors.dart';
import 'theme/kaiwe_theme.dart';
import 'user/kaiwe_user_profile.dart';

class KaiweApp extends StatefulWidget {
  const KaiweApp({super.key, this.services});

  final KaiweServices? services;

  @override
  State<KaiweApp> createState() => _KaiweAppState();
}

class _KaiweAppState extends State<KaiweApp> {
  late final KaiweServices _services;
  static const _channel = MethodChannel('com.kaiwe.app/file_open');
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final FileOpenDeliveryCoordinator _fileOpenCoordinator;

  @override
  void initState() {
    super.initState();
    _services = widget.services ?? KaiweServices();
    _fileOpenCoordinator = FileOpenDeliveryCoordinator(
      onOpen: (path) async {
        if (!mounted) return false;
        return _handleFileOpen(path);
      },
      acknowledge: _acknowledgeFileOpen,
    );
    _initFileOpenListener();
  }

  void _initFileOpenListener() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFileOpened') {
        await _fileOpenCoordinator.receive(call.arguments);
      }
      return null;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final delivery = await _channel.invokeMethod<Object?>('getPendingFile');
        await _fileOpenCoordinator.receive(delivery);
      } catch (e) {
        debugPrint('Error getting pending file: $e');
      }
    });
  }

  Future<bool> _acknowledgeFileOpen(String? deliveryId) async {
    if (deliveryId == null) return true;
    try {
      return await _channel.invokeMethod<bool>(
            'acknowledgeFileOpen',
            deliveryId,
          ) ??
          false;
    } catch (error) {
      debugPrint('Error acknowledging opened file: $error');
      return false;
    }
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<bool> _handleFileOpen(String path) async {
    try {
      var filePath = path;
      if (filePath.startsWith('file://')) {
        filePath = Uri.parse(filePath).toFilePath();
      }

      final package = await _services.fileService.importPackage(filePath);

      final profile = _services.userProfileRepository.profile;
      if (profile != null && profile.role == KaiweUserRole.pupil) {
        // User is already a Student. Save package immediately.
        await _services.repository.savePackage(package);
      } else {
        // User is a Teacher or not onboarded yet. Prompt them first.
        final context = _navigatorKey.currentContext;
        if (context != null && context.mounted) {
          final shouldSwitch = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (_) => FileOpenPromptDialog(
              courseTitle: package.course.title,
              isFirstTime: profile == null,
            ),
          );

          if (!(shouldSwitch ?? false)) {
            return true; // Intentional cancellation consumes the delivery.
          }
        } else {
          return false;
        }

        // Save the package now that they accepted
        await _services.repository.savePackage(package);

        // Perform the switch/creation
        if (profile == null) {
          await _services.userProfileRepository.saveProfile(
            const KaiweUserProfile(
              firstName: 'Student',
              lastName: 'Student',
              role: KaiweUserRole.pupil,
            ),
          );
        } else {
          await _services.userProfileRepository.saveProfile(
            KaiweUserProfile(
              firstName: profile.firstName,
              lastName: profile.lastName,
              role: KaiweUserRole.pupil,
              avatarAsset: profile.avatarAsset,
            ),
          );
        }
      }

      final navigator = _navigatorKey.currentState;
      if (navigator == null) return false;
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => StudentCourseScreen(package: package),
        ),
        (route) => route.isFirst,
      );
      return true;
    } catch (error) {
      debugPrint('Could not import .learn from open file: $error');
      _scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Could not import .learn file: $error')),
      );
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return KaiweScope(
      services: _services,
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        scaffoldMessengerKey: _scaffoldMessengerKey,
        debugShowCheckedModeBanner: false,
        title: 'Kaiwe',
        theme: buildKaiweTheme(),
        home: _KaiweHome(services: _services),
        routes: {
          '/notifications': (_) => const NotificationsScreen(),
          '/settings': (_) => const SettingsScreen(),
        },
      ),
    );
  }
}

class FileOpenPromptDialog extends StatelessWidget {
  const FileOpenPromptDialog({
    required this.courseTitle,
    required this.isFirstTime,
    super.key,
  });

  final String courseTitle;
  final bool isFirstTime;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: KaiweColors.line, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .08),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Icon
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: KaiweColors.yellowBright.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.school_outlined,
                color: KaiweColors.yellow,
                size: 28,
              ),
            ),
            const SizedBox(height: 24),

            // Title
            Text(
              isFirstTime
                  ? 'Set up Student Profile?'
                  : 'Switch to Student Mode?',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w400,
                color: KaiweColors.ink,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 16),

            // Content
            RichText(
              text: TextSpan(
                style: const TextStyle(
                  color: KaiweColors.mutedInk,
                  fontSize: 15,
                  height: 1.6,
                ),
                children: [
                  const TextSpan(
                    text: 'To view and learn from the lesson pack ',
                  ),
                  TextSpan(
                    text: '"$courseTitle"',
                    style: const TextStyle(
                      fontWeight: FontWeight.w400,
                      color: KaiweColors.ink,
                    ),
                  ),
                  TextSpan(
                    text: isFirstTime
                        ? ', let\'s set up a Student profile for you. You can start learning immediately!'
                        : ', Kaiwe needs to switch to Student mode.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: KaiweColors.field,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: KaiweColors.mutedInk,
                    size: 18,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'You can always change your profile type later in Settings under Profile.',
                      style: TextStyle(
                        color: KaiweColors.mutedInk,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: KaiweColors.mutedInk),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: KaiweColors.ink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    isFirstTime
                        ? 'Create Profile & Open'
                        : 'Switch Mode & Open',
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

class _KaiweHome extends StatelessWidget {
  const _KaiweHome({required this.services});

  final KaiweServices services;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: services.userProfileRepository,
      builder: (context, _) {
        final profile = services.userProfileRepository.profile;
        final child = profile == null
            ? const OnboardingScreen()
            : switch (profile.role) {
                KaiweUserRole.teacher => const DashboardScreen(),
                KaiweUserRole.pupil => const PlaygroundScreen(),
              };

        if (profile == null) {
          return child;
        }

        return Stack(
          children: [
            child,
            Positioned(
              right: 18,
              bottom: 18,
              child: SafeArea(child: _ResetProfileButton(services: services)),
            ),
          ],
        );
      },
    );
  }
}

class _ResetProfileButton extends StatelessWidget {
  const _ResetProfileButton({required this.services});

  final KaiweServices services;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: .16),
      child: Tooltip(
        message: 'Reset user type',
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _confirmReset(context),
          child: const SizedBox(
            width: 52,
            height: 52,
            child: Icon(Icons.person_remove_outlined, color: KaiweColors.ink),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context) async {
    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reset user type?'),
          content: const Text(
            'This clears the saved name and student/teacher choice. Courses stay in the app.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );

    if (shouldReset ?? false) {
      await services.userProfileRepository.clearProfile();
    }
  }
}
