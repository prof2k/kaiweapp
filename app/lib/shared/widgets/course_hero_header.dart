import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme/kaiwe_colors.dart';
import '../../data/repositories/draft_editor_progress_store.dart';
import '../../studio/models/studio_course.dart';
import '../kaiwe_assets.dart';
import 'kaiwe_buttons.dart';
import 'kaiwe_grid_background.dart';
import 'kaiwe_header.dart';

part 'course_hero_title.dart';
part 'course_hero_side_panel.dart';
part 'mode_segmented_control.dart';
part 'course_hero_tabs.dart';

class CourseHeroHeader extends StatelessWidget {
  const CourseHeroHeader({
    required this.course,
    required this.onBack,
    required this.tabs,
    required this.activeTab,
    this.draft = false,
    this.editMode = false,
    this.editProgress,
    this.moduleCount = 0,
    this.onToggleMode,
    this.onTabSelected,
    this.height,
    this.collapseProgress = 0,
    this.showTopChrome = true,
    this.topChromeProgress,
    this.topChromeLayoutProgress,
    this.onDelete,
    this.onIconTap,
    this.onDownload,
    this.showModeControl = true,
    this.headerMode = KaiweMode.studio,
    this.masteredModules,
    this.studentReportActions,
    this.compactLayout,
    super.key,
  });

  final StudioCourse course;
  final VoidCallback onBack;
  final List<CourseHeroTabData> tabs;
  final String activeTab;
  final bool draft;
  final bool editMode;
  final DraftEditorProgress? editProgress;
  final int moduleCount;
  final ValueChanged<bool>? onToggleMode;
  final ValueChanged<String>? onTabSelected;
  final double? height;
  final double collapseProgress;
  final bool showTopChrome;
  final double? topChromeProgress;
  final double? topChromeLayoutProgress;
  final VoidCallback? onDelete;
  final VoidCallback? onIconTap;
  final VoidCallback? onDownload;
  final bool showModeControl;
  final KaiweMode headerMode;
  final List<bool>? masteredModules;
  final Widget? studentReportActions;
  final CompactPlaygroundHeroLayout? compactLayout;

  static const previewExpandedHeight = 427.0;
  static const editExpandedHeight = 423.0;
  static const tabsHeight = 61.0;
  static const topChromeHeight = 98.0;
  static const contentHorizontalPadding = 50.0;
  static const maxMainContentWidth = 1500.0;
  static const mainContentWidthFactor = .9;

  // Hero spacing knobs:
  // - collapsedTitleTopPadding is the value that animates to 10 on collapse.
  // - collapsedHeroHeight controls the distance between the collapsed title row
  //   and the nav tabs. Lower it to pull the nav closer to the title.
  // - collapsedTitleRowMinHeight keeps the back button/title from shrinking
  //   when collapsedHeroHeight is intentionally tight.
  static const expandedTitleTopPadding = 150.0;
  static const editExpandedTitleTopPadding = 145.0;
  static const collapsedTitleTopPadding = 30.0;
  static const collapsedHeroHeight = 100.0;
  static const collapsedTitleRowMinHeight = 52.0;

  static const detailFadeEndProgress = .70;

  // Tweak these to fine-tune the mode rail against the title/image group.
  static const expandedModeTopAdjustment = 0.0;
  static const collapsedModeTopAdjustment = 0.0;

  static double mainContentWidthFor(double maxWidth) {
    return (maxWidth * mainContentWidthFactor).clamp(0.0, maxMainContentWidth);
  }

  static double expandedHeightFor({
    required StudioCourse course,
    required bool editMode,
    KaiweMode headerMode = KaiweMode.studio,
  }) {
    final baseHeight = headerMode == KaiweMode.playground
        ? 470.0
        : editMode
        ? editExpandedHeight
        : previewExpandedHeight;
    final titleLength = course.title.characters.length;
    final wrapAllowance = titleLength <= 42
        ? 0.0
        : titleLength <= 78
        ? 58.0
        : 82.0;
    return baseHeight + wrapAllowance;
  }

  @override
  Widget build(BuildContext context) {
    if (compactLayout case final layout?) {
      return _compactHero(layout);
    }
    final heroHeight =
        height ??
        expandedHeightFor(
          course: course,
          editMode: draft || editMode,
          headerMode: headerMode,
        );
    final t = collapseProgress.clamp(0.0, 1.0);
    final titleSize = _lerp(47, 12, t);
    final titleLetterSpacing = _lerp(0, 2, t);
    const titleUppercaseThreshold = 1;
    final displayTitle = t >= titleUppercaseThreshold
        ? course.title.toUpperCase()
        : course.title;
    final detailOpacity = (1 - t / detailFadeEndProgress).clamp(0.0, 1.0);
    final rawChromeProgress = topChromeProgress ?? (showTopChrome ? 1.0 : 0.0);
    final layoutChromeProgress = (topChromeLayoutProgress ?? rawChromeProgress)
        .clamp(0.0, 1.0);
    final chromeProgress = rawChromeProgress.clamp(0.0, 1.0);
    final chromeHidden = chromeProgress <= 0.01;
    final chromeMotionProgress = rawChromeProgress.clamp(-0.12, 1.12);
    final heroColor = KaiweColors.mutedHero(course.color);
    final secondaryColor = KaiweColors.lighter(heroColor, .12);
    final titleStyle = TextStyle(
      color: Colors.white,
      fontSize: titleSize,
      letterSpacing: titleLetterSpacing,
      height: 1.08,
      fontWeight: FontWeight.w400,
    );
    return KaiweGridBackground(
      color: heroColor,
      height: heroHeight,
      child: ClipRect(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const panelWidth = 366.0;
            const panelRight = 102.0;
            const titleImageGap = 56.0;
            const backButtonSize = 31.0;
            const backButtonGap = 22.0;
            final imageSize = draft ? 158.0 : 166.0;
            final pageWidthWithoutPadding =
                (constraints.maxWidth - contentHorizontalPadding * 2).clamp(
                  0.0,
                  double.infinity,
                );
            final mainContentWidth = mainContentWidthFor(
              pageWidthWithoutPadding,
            );
            final mainContentLeft =
                contentHorizontalPadding +
                (pageWidthWithoutPadding - mainContentWidth) / 2;
            final titleStart = mainContentLeft.clamp(
              contentHorizontalPadding + backButtonSize + backButtonGap,
              double.infinity,
            );
            final panelStart = constraints.maxWidth - panelRight - panelWidth;
            final leftPaneWidth = panelStart - titleStart;
            final completionBar = draft && editProgress != null
                ? _CompletionBar.forProgress(
                    progress: editProgress!,
                    moduleCount: moduleCount,
                  )
                : headerMode == KaiweMode.playground && masteredModules != null
                ? _CompletionBar.forMastery(masteredModules!)
                : null;
            final completionWidth = completionBar == null
                ? 0.0
                : _CompletionBar.minWidth;
            final completionGap = completionBar == null ? 0.0 : 28.0;
            final collapsedCompletionProgress = ((t - .42) / .36).clamp(
              0.0,
              1.0,
            );
            final availableTitleWidth =
                leftPaneWidth -
                (completionWidth + completionGap) *
                    collapsedCompletionProgress -
                imageSize -
                titleImageGap -
                72;
            final titleMaxWidth = availableTitleWidth.clamp(72.0, 860.0);
            final measuredTitleWidth = _measureTextWidth(
              displayTitle,
              titleStyle,
              titleMaxWidth,
            );
            final expandedTitleColumnFloor = completionBar == null
                ? 330.0
                : _CompletionBar.labeledMinWidth;
            final expandedTitleColumnWidth = [
              measuredTitleWidth,
              expandedTitleColumnFloor,
            ].reduce((a, b) => a > b ? a : b).clamp(72.0, titleMaxWidth);
            final collapsedTitleColumnWidth = measuredTitleWidth.clamp(
              72.0,
              titleMaxWidth,
            );
            final titleColumnCollapseProgress =
                ((t - detailFadeEndProgress) / (1 - detailFadeEndProgress))
                    .clamp(0.0, 1.0);
            final titleColumnWidth = _lerp(
              expandedTitleColumnWidth,
              collapsedTitleColumnWidth,
              titleColumnCollapseProgress,
            );
            final showImage =
                detailOpacity > 0.02 &&
                titleMaxWidth > 320 &&
                leftPaneWidth >
                    titleColumnWidth +
                        completionWidth +
                        completionGap +
                        imageSize +
                        titleImageGap +
                        60;
            final heroBodyTopPadding =
                topChromeHeight * layoutChromeProgress * t;
            final contentTop = _lerp(
              draft ? editExpandedTitleTopPadding : expandedTitleTopPadding,
              collapsedTitleTopPadding,
              t,
            );
            final titleRowMinHeight = _lerp(0, collapsedTitleRowMinHeight, t);
            final modeTop =
                contentTop +
                _lerp(expandedModeTopAdjustment, collapsedModeTopAdjustment, t);
            final imageScale = _lerp(1, .48, t);

            return Stack(
              children: [
                Transform.translate(
                  offset: Offset(
                    0,
                    -topChromeHeight * (1 - chromeMotionProgress),
                  ),
                  child: IgnorePointer(
                    ignoring: chromeHidden,
                    child: ExcludeFocus(
                      excluding: chromeHidden,
                      child: ExcludeSemantics(
                        excluding: chromeHidden,
                        child: Opacity(
                          key: const ValueKey('course-hero-top-chrome-opacity'),
                          opacity: chromeProgress,
                          child: SizedBox(
                            height: topChromeHeight,
                            child: KaiweHeader(dark: true, mode: headerMode),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: heroBodyTopPadding,
                  right: 0,
                  bottom: 0,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: OverflowBox(
                                alignment: Alignment.topLeft,
                                minHeight: 0,
                                maxHeight: double.infinity,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: contentTop + titleRowMinHeight,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      left: contentHorizontalPadding,
                                      top: contentTop,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        KaiweRoundIconButton(
                                          onTap: onBack,
                                          icon: Icons.arrow_back,
                                          size: 31,
                                        ),
                                        SizedBox(
                                          width:
                                              titleStart -
                                              contentHorizontalPadding -
                                              backButtonSize,
                                        ),
                                        SizedBox(
                                          width: titleColumnWidth,
                                          child: ExcludeFocus(
                                            excluding: detailOpacity <= 0.01,
                                            child: _CourseHeroTitleStack(
                                              course: course,
                                              draft: draft,
                                              displayTitle: displayTitle,
                                              titleStyle: titleStyle,
                                              collapseProgress: t,
                                              detailOpacity: detailOpacity,
                                              accentColor: secondaryColor,
                                              completionBar: completionBar,
                                              onDownload: onDownload,
                                            ),
                                          ),
                                        ),
                                        if (completionBar != null &&
                                            collapsedCompletionProgress > 0)
                                          ClipRect(
                                            child: Align(
                                              alignment: Alignment.topLeft,
                                              widthFactor:
                                                  collapsedCompletionProgress,
                                              child: Opacity(
                                                opacity:
                                                    collapsedCompletionProgress,
                                                child: Padding(
                                                  padding: EdgeInsets.only(
                                                    left: completionGap,
                                                    top: _lerp(88, 0, t),
                                                  ),
                                                  child: SizedBox(
                                                    width: completionWidth,
                                                    child: completionBar,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (showImage) ...[
                                          const SizedBox(width: titleImageGap),
                                          Opacity(
                                            opacity: detailOpacity,
                                            child: Padding(
                                              padding: EdgeInsets.only(
                                                top: draft ? 31 : 0,
                                              ),
                                              child: SizedBox(
                                                width: imageSize,
                                                height: imageSize,
                                                child: Transform.scale(
                                                  scale: imageScale,
                                                  alignment: Alignment.topLeft,
                                                  child: Material(
                                                    color: Colors.transparent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          35,
                                                        ),
                                                    clipBehavior:
                                                        Clip.antiAlias,
                                                    child: InkWell(
                                                      key: const ValueKey(
                                                        'course-hero-icon',
                                                      ),
                                                      onTap: editMode || draft
                                                          ? onIconTap
                                                          : null,
                                                      child: Container(
                                                        width: imageSize,
                                                        height: imageSize,
                                                        decoration: BoxDecoration(
                                                          color: secondaryColor,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                35,
                                                              ),
                                                          border: Border.all(
                                                            color: Colors.white,
                                                            width: 5,
                                                          ),
                                                        ),
                                                        alignment:
                                                            Alignment.center,
                                                        child: SvgPicture.asset(
                                                          course.icon,
                                                          height: 78,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.only(left: titleStart),
                              child: CourseHeroTabs(
                                tabs: tabs,
                                activeTab: activeTab,
                                onTabSelected: onTabSelected,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: panelWidth + panelRight,
                        child: Padding(
                          padding: EdgeInsets.only(
                            top: modeTop,
                            right: panelRight,
                          ),
                          child: _CourseHeroSideStack(
                            width: panelWidth,
                            editMode: editMode,
                            onToggleMode: onToggleMode ?? (_) {},
                            course: course,
                            metadataOpacity: detailOpacity,
                            accentColor: secondaryColor,
                            onDelete: onDelete,
                            studentReportActions: studentReportActions,
                            showModeControl: showModeControl,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _compactHero(CompactPlaygroundHeroLayout layout) {
    final chromeHeight =
        CompactPlaygroundHeroLayout.chromeHeight *
        (topChromeLayoutProgress ?? 1).clamp(0.0, 1.0);
    final chromeOpacity = (topChromeProgress ?? 1).clamp(0.0, 1.0);
    final titleStyle = layout.titleStyle.copyWith(
      fontSize: _lerp(layout.titleStyle.fontSize!, 16, collapseProgress),
    );
    return KaiweGridBackground(
      color: KaiweColors.mutedHero(course.color),
      height: height ?? layout.expandedHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: chromeHeight,
            child: ClipRect(
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: CompactPlaygroundHeroLayout.chromeHeight,
                    child: IgnorePointer(
                      ignoring: chromeOpacity < .5,
                      child: ExcludeFocus(
                        excluding: chromeOpacity < .5,
                        child: ExcludeSemantics(
                          excluding: chromeOpacity < .5,
                          child: Opacity(
                            opacity: chromeOpacity,
                            child: const KaiweHeader(dark: true, compact: true),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: CompactPlaygroundHeroLayout.gutter,
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    color: Colors.white,
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final lineHeight =
                            layout.textScaler.scale(titleStyle.fontSize!) *
                            titleStyle.height!;
                        return Text(
                          course.title,
                          style: titleStyle,
                          maxLines: (constraints.maxHeight / lineHeight)
                              .floor()
                              .clamp(1, 4),
                          overflow: TextOverflow.ellipsis,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (masteredModules case final modules?)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                CompactPlaygroundHeroLayout.gutter,
                0,
                CompactPlaygroundHeroLayout.gutter,
                8,
              ),
              child: _CompletionBar.forMastery(modules).withLabel(),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CompactPlaygroundHeroLayout.gutter,
            ),
            child: CourseHeroTabs(
              tabs: tabs,
              activeTab: activeTab,
              onTabSelected: onTabSelected,
            ),
          ),
        ],
      ),
    );
  }

  double _lerp(double start, double end, double t) {
    return start + (end - start) * t;
  }

  double _measureTextWidth(String text, TextStyle style, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    return painter.width.clamp(0.0, maxWidth);
  }
}

class CompactPlaygroundHeroLayout {
  CompactPlaygroundHeroLayout({
    required double width,
    required this.textScaler,
    required String title,
    required TextDirection direction,
  }) : titleStyle = TextStyle(
         fontFamily: 'Slippery Trial',
         color: Colors.white,
         fontSize: width < 600 ? 32 : 40,
         height: 1.15,
       ) {
    final painter = TextPainter(
      text: TextSpan(text: title, style: titleStyle),
      textDirection: direction,
      textScaler: textScaler,
      maxLines: 4,
      ellipsis: '…',
    )..layout(maxWidth: (width - 2 * gutter - 56).clamp(0, double.infinity));
    expandedHeight =
        chromeHeight +
        collapsedHeight -
        48 +
        painter.height.clamp(48, double.infinity) +
        24;
    painter.dispose();
  }

  static const breakpoint = 1100.0;
  static const gutter = 18.0;
  static const chromeHeight = 64.0;
  static const collapsedHeight = 144.0;

  final TextScaler textScaler;
  final TextStyle titleStyle;
  late final double expandedHeight;
}

class CourseHeroHeaderDelegate extends SliverPersistentHeaderDelegate {
  const CourseHeroHeaderDelegate({
    required this.course,
    required this.onBack,
    required this.tabs,
    required this.activeTab,
    required this.editMode,
    this.editProgress,
    this.moduleCount = 0,
    required this.onToggleMode,
    required this.onTabSelected,
    required this.showTopChrome,
    required this.topChromeProgress,
    required this.topChromeLayoutProgress,
    this.onDelete,
    this.onIconTap,
    this.onDownload,
    this.showModeControl = true,
    this.headerMode = KaiweMode.studio,
    this.masteredModules,
    this.studentReportActions,
    this.compactLayout,
    this.lessonMode = false,
  });

  final StudioCourse course;
  final VoidCallback onBack;
  final List<CourseHeroTabData> tabs;
  final String activeTab;
  final bool editMode;
  final DraftEditorProgress? editProgress;
  final int moduleCount;
  final ValueChanged<bool> onToggleMode;
  final ValueChanged<String> onTabSelected;
  final bool showTopChrome;
  final double topChromeProgress;
  final double topChromeLayoutProgress;
  final VoidCallback? onDelete;
  final VoidCallback? onIconTap;
  final VoidCallback? onDownload;
  final bool showModeControl;
  final KaiweMode headerMode;
  final List<bool>? masteredModules;
  final Widget? studentReportActions;
  final CompactPlaygroundHeroLayout? compactLayout;

  final bool lessonMode;

  @override
  double get maxExtent => lessonMode
      ? minExtent
      : compactLayout?.expandedHeight ??
            CourseHeroHeader.expandedHeightFor(
              course: course,
              editMode: editMode,
              headerMode: headerMode,
            );

  @override
  double get minExtent =>
      (compactLayout == null
          ? CourseHeroHeader.collapsedHeroHeight
          : CompactPlaygroundHeroLayout.collapsedHeight) +
      (compactLayout == null
              ? CourseHeroHeader.topChromeHeight
              : CompactPlaygroundHeroLayout.chromeHeight) *
          topChromeLayoutProgress.clamp(0.0, 1.0);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final progress = lessonMode
        ? 1.0
        : (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final currentExtent = (maxExtent - shrinkOffset).clamp(
      minExtent,
      maxExtent,
    );
    return CourseHeroHeader(
      course: course,
      onBack: onBack,
      draft: editMode,
      editMode: editMode,
      editProgress: editProgress,
      moduleCount: moduleCount,
      tabs: tabs,
      activeTab: activeTab,
      onToggleMode: onToggleMode,
      onTabSelected: onTabSelected,
      height: currentExtent,
      compactLayout: compactLayout,
      collapseProgress: progress,
      showTopChrome: showTopChrome,
      topChromeProgress: topChromeProgress,
      topChromeLayoutProgress: topChromeLayoutProgress,
      onDelete: onDelete,
      onIconTap: onIconTap,
      onDownload: onDownload,
      showModeControl: showModeControl,
      masteredModules: masteredModules,
      studentReportActions: studentReportActions,
      headerMode: headerMode,
    );
  }

  @override
  bool shouldRebuild(covariant CourseHeroHeaderDelegate oldDelegate) {
    return lessonMode != oldDelegate.lessonMode ||
        compactLayout != oldDelegate.compactLayout ||
        course != oldDelegate.course ||
        activeTab != oldDelegate.activeTab ||
        editMode != oldDelegate.editMode ||
        editProgress != oldDelegate.editProgress ||
        moduleCount != oldDelegate.moduleCount ||
        tabs != oldDelegate.tabs ||
        showTopChrome != oldDelegate.showTopChrome ||
        topChromeProgress != oldDelegate.topChromeProgress ||
        topChromeLayoutProgress != oldDelegate.topChromeLayoutProgress ||
        onDelete != oldDelegate.onDelete ||
        onIconTap != oldDelegate.onIconTap ||
        onDownload != oldDelegate.onDownload ||
        showModeControl != oldDelegate.showModeControl ||
        masteredModules != oldDelegate.masteredModules ||
        studentReportActions != oldDelegate.studentReportActions ||
        headerMode != oldDelegate.headerMode;
  }
}

class CourseHeroTabData {
  const CourseHeroTabData({
    required this.id,
    required this.label,
    this.icon,
    this.asset,
    this.enabled = true,
    this.completed = false,
  });

  final String id;
  final String label;
  final IconData? icon;
  final String? asset;
  final bool enabled;
  final bool completed;

  CourseHeroTabData copyWith({bool? enabled, bool? completed}) {
    return CourseHeroTabData(
      id: id,
      label: label,
      icon: icon,
      asset: asset,
      enabled: enabled ?? this.enabled,
      completed: completed ?? this.completed,
    );
  }
}
