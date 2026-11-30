part of 'course_hero_header.dart';

class _CourseHeroTitleStack extends StatelessWidget {
  const _CourseHeroTitleStack({
    required this.course,
    required this.draft,
    required this.displayTitle,
    required this.titleStyle,
    required this.collapseProgress,
    required this.detailOpacity,
    required this.accentColor,
    this.completionBar,
    this.onDownload,
  });

  final StudioCourse course;
  final bool draft;
  final String displayTitle;
  final TextStyle titleStyle;
  final double collapseProgress;
  final double detailOpacity;
  final Color accentColor;
  final _CompletionBar? completionBar;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final collapsed = collapseProgress > 0.35;
    final detailHeightFactor = (1 - collapseProgress).clamp(0.0, 1.0);

    final expandedCompletion = completionBar == null
        ? const SizedBox.shrink()
        : _CollapsingFade(
            heightFactor: detailHeightFactor,
            opacity: detailOpacity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                completionBar!.withLabel(),
              ],
            ),
          );

    if (draft) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CollapsingFade(
            heightFactor: detailHeightFactor,
            opacity: detailOpacity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HeroStatusPill(status: course.status ?? CourseStatus.draft),
                const SizedBox(height: 16),
                _CourseSubject(subject: course.subject),
                const SizedBox(height: 16),
              ],
            ),
          ),
          Text(
            displayTitle,
            maxLines: collapsed ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          ),
          expandedCompletion,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CollapsingFade(
          heightFactor: detailHeightFactor,
          opacity: detailOpacity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CourseSubject(subject: course.subject),
              const SizedBox(height: 21),
            ],
          ),
        ),
        Text(
          displayTitle,
          maxLines: collapsed ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
        ),
        expandedCompletion,
        _CollapsingFade(
          heightFactor: detailHeightFactor,
          opacity: detailOpacity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 18),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    _GradePill(label: course.grade, background: accentColor),
                    if (course.status != CourseStatus.inProgress &&
                        onDownload != null) ...[
                      const SizedBox(width: 10),
                      KaiwePillButton(
                        label: 'Download',
                        onTap: onDownload!,
                        icon: Icons.file_download_outlined,
                        background: Colors.white,
                        horizontalPadding: 18,
                        verticalPadding: 11,
                        iconGap: 10,
                        iconSize: 16,
                        textStyle: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CollapsingFade extends StatelessWidget {
  const _CollapsingFade({
    required this.heightFactor,
    required this.opacity,
    required this.child,
  });

  final double heightFactor;
  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hidden = opacity <= 0.01 || heightFactor <= 0.01;
    return Align(
      alignment: Alignment.topLeft,
      heightFactor: heightFactor,
      child: IgnorePointer(
        ignoring: hidden,
        child: ExcludeFocus(
          excluding: hidden,
          child: ExcludeSemantics(
            excluding: hidden,
            child: Opacity(opacity: opacity, child: child),
          ),
        ),
      ),
    );
  }
}

class _CourseSubject extends StatelessWidget {
  const _CourseSubject({required this.subject});

  final String subject;

  @override
  Widget build(BuildContext context) {
    return Text(
      subject.toUpperCase(),
      style: const TextStyle(
        color: Colors.white,
        fontSize: 14,
        letterSpacing: 8,
      ),
    );
  }
}

class _HeroStatusPill extends StatelessWidget {
  const _HeroStatusPill({required this.status});

  final CourseStatus status;

  @override
  Widget build(BuildContext context) {
    final isDraft = status == CourseStatus.draft;
    const background = KaiweColors.yellow;
    final foreground = KaiweColors.darker(background, .48, minLightness: .08);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isDraft ? 'Draft' : 'Published',
            style: TextStyle(
              color: foreground,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1,
            ),
          ),
          const SizedBox(width: 10),
          SvgPicture.asset(
            isDraft ? KaiweAssets.draft : KaiweAssets.published,
            width: 16,
            height: 16,
            colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
          ),
        ],
      ),
    );
  }
}

class _GradePill extends StatelessWidget {
  const _GradePill({required this.label, required this.background});

  final String label;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: const TextStyle(color: Colors.white)),
    );
  }
}

class _CompletionBar extends StatelessWidget {
  const _CompletionBar({
    required this.value,
    this.segmentCount = _defaultSegmentCount,
    this.showLabel = false,
    this.masteredModules,
  });

  factory _CompletionBar.forProgress({
    required DraftEditorProgress progress,
    required int moduleCount,
  }) {
    final fixedCompleted = progress.completedSteps
        .where(
          (step) =>
              step == 1 || step == 2 || step == 3 || step == 5 || step == 6,
        )
        .length;
    final safeModuleCount = moduleCount < 0 ? 0 : moduleCount;
    final totalSegments = 5 + safeModuleCount;
    final completedSegments =
        fixedCompleted +
        progress.completedModuleCount.clamp(0, safeModuleCount);
    return _CompletionBar(
      value: totalSegments == 0 ? 0 : completedSegments / totalSegments,
      segmentCount: totalSegments,
    );
  }

  factory _CompletionBar.forMastery(List<bool> modules) {
    return _CompletionBar(
      value: modules.isEmpty
          ? 0
          : modules.where((mastered) => mastered).length / modules.length,
      segmentCount: modules.length,
      masteredModules: modules,
    );
  }

  static const minWidth = 270.0;
  static const labeledMinWidth = 390.0;
  static const _defaultSegmentCount = 8;
  static const _trackWidth = 150.0;
  static const _trackHeight = 8.0;
  static const _segmentGap = 3.0;

  final double value;
  final int segmentCount;
  final bool showLabel;
  final List<bool>? masteredModules;

  _CompletionBar withLabel() {
    return _CompletionBar(
      value: value,
      segmentCount: segmentCount,
      showLabel: true,
      masteredModules: masteredModules,
    );
  }

  @override
  Widget build(BuildContext context) {
    final percent = (value.clamp(0.0, 1.0) * 100).round();

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLabel) ...[
            Text(
              masteredModules == null ? 'Completion:' : 'Mastery:',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1,
              ),
            ),
            const SizedBox(width: 12),
          ],
          _CompletionSegmentTrack(
            value: value,
            segmentCount: segmentCount,
            width: _trackWidth,
            height: _trackHeight,
            gap: _segmentGap,
            masteredModules: masteredModules,
          ),
          const SizedBox(width: 12),
          Container(
            constraints: const BoxConstraints(minWidth: 46),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$percent%',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF111111),
                fontSize: 12,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletionSegmentTrack extends StatelessWidget {
  const _CompletionSegmentTrack({
    required this.value,
    required this.segmentCount,
    required this.width,
    required this.height,
    required this.gap,
    this.masteredModules,
  });

  final double value;
  final int segmentCount;
  final double width;
  final double height;
  final double gap;
  final List<bool>? masteredModules;

  @override
  Widget build(BuildContext context) {
    final clampedValue = value.clamp(0.0, 1.0);
    if (masteredModules?.isEmpty ?? false) return SizedBox(width: width);
    final safeSegmentCount = segmentCount <= 0 ? 1 : segmentCount;
    final completedSegments = (clampedValue * safeSegmentCount).round();
    final segmentGap = gap.clamp(0.0, width / safeSegmentCount / 2);

    return SizedBox(
      width: width,
      height: height,
      child: Row(
        children: [
          for (var index = 0; index < safeSegmentCount; index++) ...[
            Expanded(
              child: KeyedSubtree(
                key: ValueKey('completion-segment:$index'),
                child: _CompletionSegment(
                  filled:
                      masteredModules?[index] ?? (index < completedSegments),
                  borderRadius: BorderRadius.horizontal(
                    left: index == 0 ? const Radius.circular(999) : Radius.zero,
                    right: index == safeSegmentCount - 1
                        ? const Radius.circular(999)
                        : Radius.zero,
                  ),
                ),
              ),
            ),
            if (index != safeSegmentCount - 1) SizedBox(width: segmentGap),
          ],
        ],
      ),
    );
  }
}

class _CompletionSegment extends StatelessWidget {
  const _CompletionSegment({required this.filled, required this.borderRadius});

  final bool filled;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: filled ? Colors.white : Colors.white.withValues(alpha: .18),
        borderRadius: borderRadius,
      ),
      child: const SizedBox.expand(),
    );
  }
}
