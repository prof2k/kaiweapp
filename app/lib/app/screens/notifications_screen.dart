import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/widgets/kaiwe_collapsible_page.dart';
import '../theme/kaiwe_colors.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final Set<String> _readNotificationIds = <String>{};
  bool _courseAlerts = true;
  bool _modelAlerts = true;
  bool _gemmaAlerts = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) {
      return;
    }
    setState(() {
      _courseAlerts =
          preferences.getBool('kaiwe.notifications.courses') ?? true;
      _modelAlerts = preferences.getBool('kaiwe.notifications.models') ?? true;
      _gemmaAlerts = preferences.getBool('kaiwe.notifications.gemma') ?? true;
      _readNotificationIds.addAll(
        preferences.getStringList('kaiwe.notifications.read') ?? const [],
      );
    });
  }

  Future<void> _savePreference(String key, bool value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, value);
  }

  Future<void> _markAsRead(String id) async {
    setState(() => _readNotificationIds.add(id));
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      'kaiwe.notifications.read',
      _readNotificationIds.toList(),
    );
  }

  Future<void> _markAllAsRead() async {
    setState(() {
      _readNotificationIds.addAll(_notifications.map((item) => item.id));
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      'kaiwe.notifications.read',
      _readNotificationIds.toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _notifications
        .where((item) => !_readNotificationIds.contains(item.id))
        .length;

    return KaiweCollapsiblePage(
      title: 'Notifications',
      subtitle: unreadCount == 0
          ? 'All caught up'
          : unreadCount == 1
          ? '1 unread update'
          : '$unreadCount unread updates',
      action: FilledButton.icon(
        onPressed: unreadCount == 0 ? null : _markAllAsRead,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: const Icon(Icons.done_all, size: 18),
        label: const Text('Mark all read'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 960;
          final feed = _NotificationFeed(
            readNotificationIds: _readNotificationIds,
            onRead: _markAsRead,
          );
          final settings = _NotificationSettings(
            courseAlerts: _courseAlerts,
            modelAlerts: _modelAlerts,
            gemmaAlerts: _gemmaAlerts,
            onCourseAlertsChanged: (value) {
              setState(() => _courseAlerts = value);
              _savePreference('kaiwe.notifications.courses', value);
            },
            onModelAlertsChanged: (value) {
              setState(() => _modelAlerts = value);
              _savePreference('kaiwe.notifications.models', value);
            },
            onGemmaAlertsChanged: (value) {
              setState(() => _gemmaAlerts = value);
              _savePreference('kaiwe.notifications.gemma', value);
            },
          );

          if (compact) {
            return Column(
              children: [feed, const SizedBox(height: 24), settings],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: feed),
              const SizedBox(width: 24),
              Expanded(flex: 2, child: settings),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Notification feed
// ---------------------------------------------------------------------------

class _NotificationFeed extends StatelessWidget {
  const _NotificationFeed({
    required this.readNotificationIds,
    required this.onRead,
  });

  final Set<String> readNotificationIds;
  final ValueChanged<String> onRead;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Column(
        children: [
          for (final item in _notifications) ...[
            _NotificationTile(
              notification: item,
              read: readNotificationIds.contains(item.id),
              onRead: () => onRead(item.id),
            ),
            if (item != _notifications.last)
              const Divider(height: 1, color: KaiweColors.line),
          ],
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.read,
    required this.onRead,
  });

  final _NotificationItem notification;
  final bool read;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon badge
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: notification.color.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(notification.icon, color: notification.color, size: 20),
          ),
          const SizedBox(width: 18),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        notification.title,
                        style: const TextStyle(fontSize: 15, height: 1.3),
                      ),
                    ),
                    if (!read) ...[
                      const SizedBox(width: 12),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: KaiweColors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  notification.body,
                  style: const TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      notification.timeLabel,
                      style: const TextStyle(
                        color: KaiweColors.mutedInk,
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    if (!read)
                      GestureDetector(
                        onTap: onRead,
                        child: const Text(
                          'Mark read',
                          style: TextStyle(
                            fontSize: 12,
                            color: KaiweColors.mutedInk,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      )
                    else
                      const Text(
                        'Read',
                        style: TextStyle(
                          fontSize: 12,
                          color: KaiweColors.mutedInk,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Notification preference settings
// ---------------------------------------------------------------------------

class _NotificationSettings extends StatelessWidget {
  const _NotificationSettings({
    required this.courseAlerts,
    required this.modelAlerts,
    required this.gemmaAlerts,
    required this.onCourseAlertsChanged,
    required this.onModelAlertsChanged,
    required this.onGemmaAlertsChanged,
  });

  final bool courseAlerts;
  final bool modelAlerts;
  final bool gemmaAlerts;
  final ValueChanged<bool> onCourseAlertsChanged;
  final ValueChanged<bool> onModelAlertsChanged;
  final ValueChanged<bool> onGemmaAlertsChanged;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionLabel('Preferences'),
            const SizedBox(height: 24),
            _SettingsSwitch(
              title: 'Course activity',
              body: 'Publishing, exports, and course review updates.',
              value: courseAlerts,
              onChanged: onCourseAlertsChanged,
            ),
            const Divider(height: 1, color: KaiweColors.line),
            _SettingsSwitch(
              title: 'Model downloads',
              body: 'Download completion and model storage warnings.',
              value: modelAlerts,
              onChanged: onModelAlertsChanged,
            ),
            const Divider(height: 1, color: KaiweColors.line),
            _SettingsSwitch(
              title: 'Gemma edits',
              body: 'AI edit results and failed generation attempts.',
              value: gemmaAlerts,
              onChanged: onGemmaAlertsChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitch extends StatelessWidget {
  const _SettingsSwitch({
    required this.title,
    required this.body,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String body;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, height: 1.2)),
                const SizedBox(height: 5),
                Text(
                  body,
                  style: const TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: KaiweColors.green,
            activeThumbColor: Colors.white,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Panel shell — matches settings_screen.dart panel style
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

// ---------------------------------------------------------------------------
// Shared label widget
// ---------------------------------------------------------------------------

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

// ---------------------------------------------------------------------------
// Data
// ---------------------------------------------------------------------------

class _NotificationItem {
  const _NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.timeLabel,
    required this.icon,
    required this.color,
  });

  final String id;
  final String title;
  final String body;
  final String timeLabel;
  final IconData icon;
  final Color color;
}

const _notifications = <_NotificationItem>[
  _NotificationItem(
    id: 'model-gemma-4b',
    title: 'Gemma 4 E4B is ready for Cactus setup',
    body:
        'Use Settings to prepare the on-device model profile for Studio drafting.',
    timeLabel: 'Today',
    icon: Icons.memory_outlined,
    color: KaiweColors.projectPurple,
  ),
  _NotificationItem(
    id: 'course-export',
    title: 'Fractions course can be exported',
    body: 'The latest draft has enough lesson structure for a .learn bundle.',
    timeLabel: 'Yesterday',
    icon: Icons.file_download_outlined,
    color: KaiweColors.green,
  ),
  _NotificationItem(
    id: 'gemma-edit',
    title: 'Gemma edit completed',
    body: 'The editor applied a small course update and kept the source notes.',
    timeLabel: '2 days ago',
    icon: Icons.auto_awesome,
    color: KaiweColors.projectOchre,
  ),
];
