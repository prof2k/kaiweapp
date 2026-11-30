part of 'course_hero_header.dart';

class _CourseHeroSideStack extends StatelessWidget {
  const _CourseHeroSideStack({
    required this.width,
    required this.editMode,
    required this.onToggleMode,
    required this.course,
    required this.metadataOpacity,
    required this.accentColor,
    this.onDelete,
    this.showModeControl = true,
    this.studentReportActions,
  });

  final double width;
  final bool editMode;
  final ValueChanged<bool> onToggleMode;
  final StudioCourse course;
  final double metadataOpacity;
  final Color accentColor;
  final VoidCallback? onDelete;
  final bool showModeControl;
  final Widget? studentReportActions;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (showModeControl)
            Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text(
                      'MODE',
                      style: TextStyle(color: Colors.white, letterSpacing: 2),
                    ),
                    const SizedBox(width: 22),
                    ModeSegmentedControl(
                      key: const ValueKey('course-mode-control'),
                      editMode: editMode,
                      selectedForeground: KaiweColors.mutedHero(course.color),
                      onChanged: onToggleMode,
                    ),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0.0, end: metadataOpacity),
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                      builder: (context, value, child) {
                        if (value <= 0.01) return const SizedBox.shrink();
                        return Opacity(
                          opacity: value.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: value,
                            child: Padding(
                              padding: EdgeInsets.only(left: 18.0 * value),
                              child: SizedBox(
                                width: 38.0 * value,
                                height: 38.0,
                                child: child,
                              ),
                            ),
                          ),
                        );
                      },
                      child: Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        elevation: 2,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const ValueKey('course:delete'),
                          onTap: onDelete,
                          child: Center(
                            child: SvgPicture.asset(
                              KaiweAssets.delete,
                              width: 15,
                              height: 17,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const Spacer(),
          const SizedBox(height: 24),
          _CollapsingFade(
            heightFactor: metadataOpacity,
            opacity: metadataOpacity,
            child: IgnorePointer(
              ignoring: metadataOpacity == 0,
              child: ExcludeFocus(
                excluding: metadataOpacity == 0,
                child: CourseMetadataPanel(
                  course: course,
                  color: accentColor,
                  studentReportActions: studentReportActions,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CourseMetadataPanel extends StatelessWidget {
  const CourseMetadataPanel({
    required this.course,
    required this.color,
    this.studentReportActions,
    super.key,
  });

  final StudioCourse course;
  final Color color;
  final Widget? studentReportActions;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 366,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(50)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(35, 40, 35, 35),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MetadataRow(label: 'TITLE', value: course.title),
            _MetadataRow(label: 'SUBJECT', value: course.subject),
            _MetadataRow(label: 'GRADE', value: course.grade),
            _MetadataRow(
              label: 'CURRICULUM',
              value: course.curriculum,
              isLast: true,
            ),
            if (studentReportActions case final actions?)
              IconButtonTheme(
                data: IconButtonThemeData(
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white38,
                  ),
                ),
                child: actions,
              ),
          ],
        ),
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  letterSpacing: 6,
                  fontSize: 10,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}
