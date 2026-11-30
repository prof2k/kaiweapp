part of '../screens/draft_editor_screen.dart';

extension _CourseRevisionHistoryActions on _DraftEditorScreenState {
  Future<void> _showCourseRevisionHistory() async {
    final revisionRepository = KaiweScope.of(context).courseRevisionRepository;
    final revisions = revisionRepository.historyFor(
      packageId: package.manifest.packageId,
      courseId: package.course.id,
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _CourseRevisionHistoryDialog(
        revisions: revisions,
        isCurrent: (revision) =>
            revisionRepository.isCurrentRevision(package, revision),
        onRestore: (revision) => _confirmAndRestoreRevision(
          historyContext: dialogContext,
          revision: revision,
        ),
      ),
    );
  }

  Future<void> _confirmAndRestoreRevision({
    required BuildContext historyContext,
    required CourseRevision revision,
  }) async {
    final historyNavigator = Navigator.of(historyContext);
    final confirmed = await showDialog<bool>(
      context: historyContext,
      builder: (context) => _RestoreCourseRevisionDialog(revision: revision),
    );
    if (!(confirmed ?? false) || !mounted) return;

    await _flushDocumentEdits();
    if (!mounted) return;
    final revisionRepository = KaiweScope.of(context).courseRevisionRepository;
    final restored = revisionRepository.buildRestoredPackage(
      current: package,
      revision: revision,
    );
    await _saveCourseMutation(
      restored,
      revisionSummary:
          'Restored version from ${_formatRevisionTimestamp(revision.createdAt)}',
    );
    if (!mounted) return;
    await _reloadRestoredWorkspace();
    if (!mounted) return;
    historyNavigator.pop();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Previous course version restored.'),
        showCloseIcon: true,
      ),
    );
  }
}

class _CourseRevisionHistoryDialog extends StatelessWidget {
  const _CourseRevisionHistoryDialog({
    required this.revisions,
    required this.isCurrent,
    required this.onRestore,
  });

  final List<CourseRevision> revisions;
  final bool Function(CourseRevision revision) isCurrent;
  final ValueChanged<CourseRevision> onRestore;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Container(
        width: 680,
        constraints: const BoxConstraints(maxHeight: 680),
        decoration: BoxDecoration(
          color: KaiweColors.paperLight,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: KaiweColors.line),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 20, 20),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Revision history',
                          style: TextStyle(
                            color: KaiweColors.ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Saved versions of this course, newest first.',
                          style: TextStyle(
                            color: KaiweColors.mutedInk,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close revision history',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: KaiweColors.line),
            Flexible(
              child: revisions.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: Text(
                        'Saved versions will appear after the first course change.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: KaiweColors.mutedInk,
                          fontSize: 15,
                          height: 1.45,
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: revisions.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        indent: 28,
                        endIndent: 28,
                        color: KaiweColors.line,
                      ),
                      itemBuilder: (context, index) {
                        final revision = revisions[index];
                        final current = isCurrent(revision);
                        return _CourseRevisionRow(
                          revision: revision,
                          current: current,
                          onRestore: current ? null : () => onRestore(revision),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseRevisionRow extends StatelessWidget {
  const _CourseRevisionRow({
    required this.revision,
    required this.current,
    required this.onRestore,
  });

  final CourseRevision revision;
  final bool current;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: current ? KaiweColors.greenSoft : KaiweColors.cream,
              shape: BoxShape.circle,
            ),
            child: Icon(
              current ? Icons.check : Icons.history,
              size: 17,
              color: current ? KaiweColors.green : KaiweColors.mutedInk,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  revision.summary,
                  style: const TextStyle(
                    color: KaiweColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _formatRevisionTimestamp(revision.createdAt),
                  style: const TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          if (current)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'CURRENT',
                style: TextStyle(
                  color: KaiweColors.green,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            IconButton(
              key: ValueKey('restore-revision:${revision.id}'),
              tooltip: 'Restore this version',
              onPressed: onRestore,
              icon: const Icon(Icons.restore),
            ),
        ],
      ),
    );
  }
}

class _RestoreCourseRevisionDialog extends StatelessWidget {
  const _RestoreCourseRevisionDialog({required this.revision});

  final CourseRevision revision;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: KaiweColors.paperLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: const Text('Restore this course version?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Text(
          '${revision.summary}\n${_formatRevisionTimestamp(revision.createdAt)}\n\n'
          'Your current course stays in revision history, so this restore can also be undone.',
          style: const TextStyle(height: 1.45),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          key: const ValueKey('confirm-revision-restore'),
          onPressed: () => Navigator.of(context).pop(true),
          icon: const Icon(Icons.restore, size: 18),
          label: const Text('Restore version'),
        ),
      ],
    );
  }
}

String _formatRevisionTimestamp(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour == 0
      ? 12
      : (local.hour > 12 ? local.hour - 12 : local.hour);
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour >= 12 ? 'PM' : 'AM';
  return '${_monthNames[local.month - 1]} ${local.day}, ${local.year} at $hour:$minute $period';
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
