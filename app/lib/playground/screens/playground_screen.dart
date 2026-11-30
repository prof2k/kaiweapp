import 'dart:ui' show ImageFilter;
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../ai/inference/inference_client.dart';
import '../../ai/inference/inference_policy.dart';
import '../../ai/prompts/prompt_templates.dart';
import '../../app/kaiwe_services.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/course_draft.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/models/lesson_block.dart';
import '../../shared/kaiwe_assets.dart';
import '../../shared/widgets/ask_kaiwe_ai.dart';
import '../../shared/widgets/fyre_mark.dart';
import '../../shared/widgets/inference_source_badge.dart';
import '../../shared/widgets/course_card.dart';
import '../../shared/widgets/course_hero_header.dart';
import '../../shared/widgets/kaiwe_course_text.dart';
import '../../shared/widgets/kaiwe_lesson_content.dart';
import '../../shared/widgets/kaiwe_grid_background.dart';
import '../../shared/widgets/kaiwe_header.dart';
import '../../studio/models/studio_course.dart';
import '../tutor_context.dart';
import '../view_models/playground_view_model.dart';

const _phoneWidth = 600.0;
const _studentFyreEmptyText =
    'Stuck or curious? Ask Fyre for a hint, a simpler explanation, '
    'or another example from this lesson.';

bool _isPhone(BuildContext context) =>
    MediaQuery.sizeOf(context).width < _phoneWidth;

bool _usesCompactPlayground(BuildContext context) =>
    MediaQuery.of(context).size.width < CompactPlaygroundHeroLayout.breakpoint;

CompactPlaygroundHeroLayout _compactHeroLayout(
  BuildContext context,
  double width,
  StudioCourse course,
) => CompactPlaygroundHeroLayout(
  width: width,
  textScaler: MediaQuery.textScalerOf(context),
  title: course.title,
  direction: Directionality.of(context),
);

class _PlaygroundViewport extends StatelessWidget {
  const _PlaygroundViewport({required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => MediaQuery(
        data: MediaQuery.of(context).copyWith(size: constraints.biggest),
        child: Builder(builder: builder),
      ),
    );
  }
}

class PlaygroundScreen extends StatefulWidget {
  const PlaygroundScreen({super.key});

  @override
  State<PlaygroundScreen> createState() => _PlaygroundScreenState();
}

class _PlaygroundScreenState extends State<PlaygroundScreen> {
  bool _importing = false;

  @override
  Widget build(BuildContext context) =>
      _PlaygroundViewport(builder: _buildPage);

  Widget _buildPage(BuildContext context) {
    final repository = KaiweScope.of(context).repository;
    final compact = _usesCompactPlayground(context);
    return Scaffold(
      body: SafeArea(
        top: compact,
        left: compact,
        right: compact,
        bottom: compact,
        child: Stack(
          children: [
            Column(
              children: [
                const KaiweGridBackground(
                  color: KaiweColors.yellow,
                  height: 374,
                ),
                Expanded(child: Container(color: KaiweColors.paper)),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: compact
                  ? const SizedBox(
                      height: CompactPlaygroundHeroLayout.chromeHeight,
                      child: KaiweHeader(
                        mode: KaiweMode.playground,
                        compact: true,
                      ),
                    )
                  : const KaiweHeader(mode: KaiweMode.playground),
            ),
            Positioned.fill(
              top: compact ? 96 : 160,
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 18 : 50,
                ).copyWith(bottom: 96),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final dashboardWidth = (constraints.maxWidth * 0.9).clamp(
                      0.0,
                      1500.0,
                    );

                    return Center(
                      child: SizedBox(
                        width: dashboardWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'My Lessons',
                              style: TextStyle(fontSize: 36, height: 1),
                            ),
                            const SizedBox(height: 56),
                            AnimatedBuilder(
                              animation: repository,
                              builder: (context, _) {
                                final packages = repository.packages;
                                if (packages.isEmpty) {
                                  return const _EmptyPlaygroundState();
                                }
                                return LayoutBuilder(
                                  builder: (context, constraints) {
                                    const gap = 31.0;
                                    const maxCardSize = 320.0;
                                    const minCardSize = 230.0;
                                    final columns =
                                        ((constraints.maxWidth + gap) /
                                                (minCardSize + gap))
                                            .floor()
                                            .clamp(1, 6);
                                    final cardSize =
                                        ((constraints.maxWidth -
                                                    gap * (columns - 1)) /
                                                columns)
                                            .clamp(minCardSize, maxCardSize);

                                    return Wrap(
                                      spacing: gap,
                                      runSpacing: gap,
                                      children: [
                                        for (final package in packages)
                                          SizedBox(
                                            width: cardSize,
                                            height: cardSize,
                                            child: CourseCard(
                                              course: _studentCourse(package),
                                              onTap: () => _openCourse(package),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Positioned(
              right: compact ? CompactPlaygroundHeroLayout.gutter : 102,
              bottom: compact ? 18 : 98,
              child: Semantics(
                label: 'Import .learn',
                button: true,
                enabled: !_importing,
                onTap: _importing ? null : _importLearnFile,
                child: Tooltip(
                  message: 'Import .learn',
                  excludeFromSemantics: true,
                  child: Material(
                    color: KaiweColors.yellowBright,
                    borderRadius: BorderRadius.circular(999),
                    elevation: 10,
                    shadowColor: Colors.black.withValues(alpha: .25),
                    child: InkWell(
                      key: const ValueKey('playground:import-learn'),
                      onTap: _importing ? null : _importLearnFile,
                      excludeFromSemantics: true,
                      borderRadius: BorderRadius.circular(999),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          height: 72,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 26),
                            child: _ImportLearnContent(importing: _importing),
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

  StudioCourse _studentCourse(LearnPackage package) {
    final course = StudioCourse.fromLearnPackage(package);
    final status = course.status == CourseStatus.sample
        ? CourseStatus.sample
        : CourseStatus.inProgress;
    return StudioCourse(
      subject: course.subject,
      title: course.title,
      grade: course.grade,
      curriculum: course.curriculum,
      icon: course.icon,
      color: course.color,
      status: status,
      modules: course.modules,
      completion: course.completion,
    );
  }

  void _openCourse(LearnPackage package) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudentCourseScreen(package: package),
      ),
    );
  }

  Future<void> _importLearnFile() async {
    final services = KaiweScope.of(context);
    setState(() => _importing = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['learn'],
        allowMultiple: false,
        withData: kIsWeb,
      );
      final file = result?.files.single;
      if (file == null) return;
      final package = file.bytes != null
          ? services.fileService.importPackageBytes(file.bytes!)
          : file.path == null
          ? null
          : await services.fileService.importPackage(file.path!);
      if (package == null) return;
      await services.repository.savePackage(package);
      if (!mounted) return;
      _openCourse(package);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not import .learn: $error')),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }
}

class _ImportLearnContent extends StatelessWidget {
  const _ImportLearnContent({required this.importing});

  final bool importing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (importing)
          const SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 3),
          )
        else
          const Icon(Icons.add, size: 34),
        const SizedBox(width: 12),
        const Text(
          'Import .learn',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
        ),
      ],
    );
  }
}

class _EmptyPlaygroundState extends StatelessWidget {
  const _EmptyPlaygroundState();

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 620),
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: KaiweColors.line),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.school_outlined, size: 34, color: KaiweColors.green),
          SizedBox(height: 18),
          Text(
            'Import a .learn course to begin.',
            style: TextStyle(fontSize: 24, height: 1.15),
          ),
          SizedBox(height: 10),
          Text(
            'Playground opens real learning files exported from Studio and keeps student progress on this device.',
            style: TextStyle(color: KaiweColors.mutedInk, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class StudentCourseScreen extends StatefulWidget {
  const StudentCourseScreen({required this.package, this.viewModel, super.key});

  final LearnPackage package;
  final PlaygroundViewModel? viewModel;

  @override
  State<StudentCourseScreen> createState() => _StudentCourseScreenState();
}

class _StudentCourseScreenState extends State<StudentCourseScreen>
    with SingleTickerProviderStateMixin {
  PlaygroundViewModel? _viewModel;
  late final ScrollController _scrollController;
  late final AnimationController _topChromeController;
  bool _showTopChrome = true;
  double _lastScrollOffset = 0;
  double _scrollOffset = 0;
  String activeTab = 'overview';
  final _overviewKey = GlobalKey();
  final _modulesKey = GlobalKey();

  static const _tabs = [
    CourseHeroTabData(
      id: 'overview',
      label: 'Overview',
      asset: KaiweAssets.info,
    ),
    CourseHeroTabData(
      id: 'modules',
      label: 'Continue',
      icon: Icons.play_arrow_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()
      ..addListener(_handleScrollOffsetChanged);
    _topChromeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      value: 1,
    )..addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_viewModel != null) return;
    if (widget.viewModel != null) {
      _viewModel = widget.viewModel;
      return;
    }
    final services = KaiweScope.of(context);
    _viewModel = PlaygroundViewModel(
      package: widget.package,
      tutorService: services.tutorService,
      learnerProfile: services.userProfileRepository.profile,
    );
    _viewModel!.restoreProgress();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScrollOffsetChanged);
    _scrollController.dispose();
    _topChromeController.dispose();
    if (widget.viewModel == null) _viewModel?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _PlaygroundViewport(builder: _buildPage);

  Widget _buildPage(BuildContext context) {
    final viewModel = _viewModel;
    if (viewModel == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    return AnimatedBuilder(
      animation: viewModel,
      builder: (context, _) {
        final compact = _usesCompactPlayground(context);
        return Scaffold(
          backgroundColor: KaiweColors.paper,
          body: SafeArea(
            top: compact,
            left: compact,
            right: compact,
            bottom: compact,
            child: LayoutBuilder(
              builder: (context, viewport) {
                final course = _studentCourse(viewModel.package);
                final compactLayout = compact
                    ? _compactHeroLayout(context, viewport.maxWidth, course)
                    : null;
                final contentLeft = compact
                    ? CompactPlaygroundHeroLayout.gutter
                    : _heroTitleStartFor(viewport.maxWidth);
                return Stack(
                  children: [
                    NotificationListener<UserScrollNotification>(
                      onNotification: _handleUserScroll,
                      child: CustomScrollView(
                        controller: _scrollController,
                        slivers: [
                          SliverPersistentHeader(
                            pinned: true,
                            delegate: CourseHeroHeaderDelegate(
                              course: course,
                              compactLayout: compactLayout,
                              editMode: false,
                              activeTab: activeTab,
                              tabs: _tabs,
                              showTopChrome: _showTopChrome,
                              topChromeProgress: _topChromeController.value,
                              topChromeLayoutProgress:
                                  _topChromeController.value,
                              onBack: () => Navigator.of(context).pop(),
                              onToggleMode: (_) {},
                              onTabSelected: _selectTab,
                              showModeControl: false,
                              headerMode: KaiweMode.playground,
                              masteredModules: [
                                for (
                                  var index = 0;
                                  index <
                                      viewModel.package.course.lessons.length;
                                  index++
                                )
                                  viewModel.isLessonComplete(index),
                              ],
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                contentLeft,
                                28,
                                compact
                                    ? CompactPlaygroundHeroLayout.gutter
                                    : 50,
                                150,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 930,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _ContinueCard(
                                        anchorKey: _modulesKey,
                                        viewModel: viewModel,
                                        onOpenLesson: _openLesson,
                                      ),
                                      const SizedBox(height: 42),
                                      _OverviewSection(
                                        anchorKey: _overviewKey,
                                        viewModel: viewModel,
                                      ),
                                    ],
                                  ),
                                ),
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
      },
    );
  }

  bool _handleUserScroll(UserScrollNotification notification) {
    final direction = notification.direction;
    final offset = notification.metrics.pixels;
    final shouldShow = offset <= 8 || direction == ScrollDirection.forward;
    final shouldHide =
        _isHeroCollapseComplete(offset) && direction == ScrollDirection.reverse;
    if (shouldShow != _showTopChrome && (shouldShow || shouldHide)) {
      _setTopChromeVisible(shouldShow);
    }
    return false;
  }

  void _handleScrollOffsetChanged() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;
    if ((offset - _scrollOffset).abs() > .5) {
      setState(() => _scrollOffset = offset);
    }
    final shouldShow = offset <= 8 || delta < -3;
    final shouldHide = _isHeroCollapseComplete(offset) && delta > 3;
    if (shouldShow != _showTopChrome && (shouldShow || shouldHide)) {
      _setTopChromeVisible(shouldShow);
    }
  }

  bool _isHeroCollapseComplete(double offset) {
    final course = _studentCourse(widget.package);
    final width = context.size!.width;
    if (width < CompactPlaygroundHeroLayout.breakpoint) {
      final contentWidth = width - MediaQuery.paddingOf(context).horizontal;
      final layout = _compactHeroLayout(context, contentWidth, course);
      return offset >=
          layout.expandedHeight -
              CompactPlaygroundHeroLayout.collapsedHeight -
              CompactPlaygroundHeroLayout.chromeHeight;
    }
    final expandedHeight = CourseHeroHeader.expandedHeightFor(
      course: course,
      editMode: false,
      headerMode: KaiweMode.playground,
    );
    final collapseCompleteOffset =
        expandedHeight -
        CourseHeroHeader.collapsedHeroHeight -
        CourseHeroHeader.topChromeHeight;
    return offset >= collapseCompleteOffset;
  }

  void _setTopChromeVisible(bool visible) {
    setState(() => _showTopChrome = visible);
    if (visible) {
      _topChromeController.forward();
    } else {
      _topChromeController.reverse();
    }
  }

  double _heroTitleStartFor(double maxWidth) {
    const contentHorizontalPadding = CourseHeroHeader.contentHorizontalPadding;
    const backButtonSize = 31.0;
    const backButtonGap = 22.0;
    final pageWidthWithoutPadding = (maxWidth - contentHorizontalPadding * 2)
        .clamp(0.0, double.infinity);
    final mainContentWidth = CourseHeroHeader.mainContentWidthFor(
      pageWidthWithoutPadding,
    );
    final mainContentLeft =
        contentHorizontalPadding +
        (pageWidthWithoutPadding - mainContentWidth) / 2;
    return mainContentLeft.clamp(
      contentHorizontalPadding + backButtonSize + backButtonGap,
      double.infinity,
    );
  }

  void _selectTab(String tabId) {
    setState(() => activeTab = tabId);
    final key = switch (tabId) {
      'overview' => _overviewKey,
      'modules' => _modulesKey,
      _ => _overviewKey,
    };
    final context = key.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: .08,
    );
  }

  void _openLesson(int index) {
    final viewModel = _viewModel;
    if (!(viewModel?.isLessonUnlocked(index) ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Master the current lesson before opening the next one.',
          ),
        ),
      );
      return;
    }
    viewModel!.selectLesson(index);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudentLessonScreen(
          viewModel: viewModel,
          initialLessonIndex: index,
        ),
      ),
    );
  }
}

class StudentLessonScreen extends StatefulWidget {
  const StudentLessonScreen({
    required this.viewModel,
    required this.initialLessonIndex,
    super.key,
  });

  final PlaygroundViewModel viewModel;
  final int initialLessonIndex;

  @override
  State<StudentLessonScreen> createState() => _StudentLessonScreenState();
}

class _StudentLessonScreenState extends State<StudentLessonScreen>
    with TickerProviderStateMixin {
  late final ScrollController _scrollController;
  late final AnimationController _topChromeController;
  late final AnimationController _confettiController;
  bool _showTopChrome = true;
  double _lastScrollOffset = 0;
  double _scrollOffset = 0;
  final _learnKey = GlobalKey();
  final _lessonCardKey = GlobalKey();
  double? _transitionContentHeight;
  double _lessonScrollFloor = 0;
  int _lessonTransition = 0;
  String activeTab = 'learn';
  bool _showAi = true;
  final _sideFyreFocus = FocusNode();
  final _mobileConversation = KaiweAiConversation();
  final _celebratedLessons = <String>{};
  bool _openingMastery = false;
  OverlayEntry? _confettiOverlay;

  static const _tabs = [
    CourseHeroTabData(id: 'learn', label: 'Lesson', asset: KaiweAssets.modules),
    CourseHeroTabData(
      id: 'support',
      label: 'Fyre',
      icon: Icons.local_fire_department_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_checkMastery);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkMastery());
    if (widget.viewModel.selectedLessonIndex != widget.initialLessonIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.viewModel.selectLesson(widget.initialLessonIndex);
      });
    }
    _scrollController = ScrollController()
      ..addListener(_handleScrollOffsetChanged);
    _topChromeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      value: 1,
    )..addListener(() => setState(() {}));
    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_checkMastery);
    _sideFyreFocus.dispose();
    _removeConfetti();
    _scrollController.removeListener(_handleScrollOffsetChanged);
    _scrollController.dispose();
    _topChromeController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _PlaygroundViewport(builder: _buildPage);

  Widget _buildPage(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.viewModel,
      builder: (context, _) {
        final viewModel = widget.viewModel;
        final compact = _usesCompactPlayground(context);
        return Scaffold(
          backgroundColor: KaiweColors.paper,
          floatingActionButton: compact
              ? FloatingActionButton(
                  tooltip: 'Ask Fyre',
                  onPressed: _openAiSheet,
                  child: const FyreMark(),
                )
              : null,
          body: SafeArea(
            top: compact,
            left: compact,
            right: compact,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, viewport) {
                const sideChatWidth = 376.0;
                const sideChatGap = 54.0;
                const contentTopPadding = 28.0;
                const contentBottomPadding = 150.0;
                final course = _studentCourse(viewModel.package);
                final compactLayout = compact
                    ? _compactHeroLayout(context, viewport.maxWidth, course)
                    : null;
                final contentLeft = compact
                    ? CompactPlaygroundHeroLayout.gutter
                    : _heroTitleStartFor(viewport.maxWidth);
                final showSideChat = _showAi && !compact;
                final heroDelegate = CourseHeroHeaderDelegate(
                  lessonMode: true,
                  course: course,
                  compactLayout: compactLayout,
                  editMode: false,
                  activeTab: activeTab,
                  tabs: _tabs,
                  showTopChrome: _showTopChrome,
                  topChromeProgress: _topChromeController.value,
                  topChromeLayoutProgress: _topChromeController.value,
                  onBack: () => Navigator.of(context).pop(),
                  onToggleMode: (_) {},
                  onTabSelected: _selectTab,
                  showModeControl: false,
                  headerMode: KaiweMode.playground,
                  masteredModules: [
                    for (
                      var index = 0;
                      index < viewModel.package.course.lessons.length;
                      index++
                    )
                      viewModel.isLessonComplete(index),
                  ],
                );
                // The side chat starts where the hero header ends, so it grows
                // as the header collapses and shrinks as it comes back.
                final heroBottom = (heroDelegate.maxExtent - _scrollOffset)
                    .clamp(heroDelegate.minExtent, heroDelegate.maxExtent)
                    .toDouble();
                return Stack(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => FocusScope.of(context).unfocus(),
                      child: NotificationListener<UserScrollNotification>(
                        onNotification: _handleUserScroll,
                        child: CustomScrollView(
                          controller: _scrollController,
                          slivers: [
                            SliverPersistentHeader(
                              pinned: true,
                              delegate: heroDelegate,
                            ),
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  contentLeft,
                                  contentTopPadding,
                                  showSideChat
                                      ? sideChatWidth + sideChatGap
                                      : compact
                                      ? CompactPlaygroundHeroLayout.gutter
                                      : 50,
                                  contentBottomPadding,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: 930,
                                      minHeight:
                                          _transitionContentHeight ??
                                          math.max(
                                            0.0,
                                            viewport.maxHeight +
                                                _lessonScrollFloor -
                                                heroDelegate.maxExtent -
                                                contentTopPadding -
                                                contentBottomPadding,
                                          ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _LessonRunnerSection(
                                          anchorKey: _learnKey,
                                          cardKey: _lessonCardKey,
                                          viewModel: viewModel,
                                          onLessonSelected: _selectLesson,
                                          onStageChanged: _changeStage,
                                          onAdvanceStage: _advanceStage,
                                          onQuizHelp: (block) =>
                                              _openAiSheet(question: block),
                                          onAskFyre: () {
                                            if (compact) {
                                              _openAiSheet();
                                            } else {
                                              setState(() => _showAi = true);
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback((_) {
                                                    if (mounted) {
                                                      _sideFyreFocus
                                                          .requestFocus();
                                                    }
                                                  });
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (showSideChat)
                      Positioned(
                        top: heroBottom + 20,
                        right: 24,
                        bottom: 22,
                        width: sideChatWidth,
                        child: SafeArea(
                          left: false,
                          child: AskKaiweAiBar.panel(
                            composerFocusNode: _sideFyreFocus,
                            hintText: 'Ask for a hint...',
                            emptyText: _studentFyreEmptyText,
                            onSubmitted: _askKaiweAi,
                            onClose: () => setState(() => _showAi = false),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  bool _handleUserScroll(UserScrollNotification notification) {
    final direction = notification.direction;
    final offset = notification.metrics.pixels;
    if (_transitionContentHeight != null) return false;
    final shouldShow = offset <= 8 || direction == ScrollDirection.forward;
    final shouldHide = offset > 8 && direction == ScrollDirection.reverse;
    if (shouldShow != _showTopChrome && (shouldShow || shouldHide)) {
      _setTopChromeVisible(shouldShow);
    }
    return false;
  }

  void _handleScrollOffsetChanged() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;
    if ((offset - _scrollOffset).abs() > .5) {
      setState(() => _scrollOffset = offset);
    }
    if (_transitionContentHeight != null) return;
    final shouldShow = offset <= 8 || delta < -3;
    final shouldHide = offset > 8 && delta > 3;
    if (shouldShow != _showTopChrome && (shouldShow || shouldHide)) {
      _setTopChromeVisible(shouldShow);
    }
  }

  void _setTopChromeVisible(bool visible) {
    setState(() => _showTopChrome = visible);
    if (visible) {
      _topChromeController.forward();
    } else {
      _topChromeController.reverse();
    }
  }

  double _heroTitleStartFor(double maxWidth) {
    const contentHorizontalPadding = CourseHeroHeader.contentHorizontalPadding;
    const backButtonSize = 31.0;
    const backButtonGap = 22.0;
    final pageWidthWithoutPadding = (maxWidth - contentHorizontalPadding * 2)
        .clamp(0.0, double.infinity);
    final mainContentWidth = CourseHeroHeader.mainContentWidthFor(
      pageWidthWithoutPadding,
    );
    final mainContentLeft =
        contentHorizontalPadding +
        (pageWidthWithoutPadding - mainContentWidth) / 2;
    return mainContentLeft.clamp(
      contentHorizontalPadding + backButtonSize + backButtonGap,
      double.infinity,
    );
  }

  Future<void> _openAiSheet({LessonBlock? question}) async {
    FocusScope.of(context).unfocus();
    final conversation = question == null
        ? _mobileConversation
        : KaiweAiConversation();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      requestFocus: false,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: .35),
      pageBuilder: (sheetContext, _, _) => Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          SafeArea(
            child: AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.viewInsetsOf(sheetContext).bottom,
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: LayoutBuilder(
                  builder: (context, constraints) => ConstrainedBox(
                    // The card hugs its conversation and grows up to the
                    // space below the status bar.
                    constraints: BoxConstraints(
                      maxWidth: 680,
                      maxHeight: constraints.maxHeight,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: AskKaiweAiBar.panel(
                        floating: true,
                        conversation: conversation,
                        hintText: 'Ask for a hint...',
                        emptyText: question == null
                            ? _studentFyreEmptyText
                            : 'Ask for help thinking through this question.',
                        onSubmitted: (message, token, progress) => _askKaiweAi(
                          message,
                          token,
                          progress,
                          question: question,
                        ),
                        onClose: () => Navigator.of(sheetContext).pop(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _selectTab(String tabId) {
    setState(() {
      activeTab = tabId;
      if (tabId == 'support') _showAi = true;
    });
    if (tabId == 'support') {
      if (this.context.size!.width < CompactPlaygroundHeroLayout.breakpoint) {
        _openAiSheet();
      }
      return;
    }
    final context = _learnKey.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: .08,
    );
  }

  Future<void> _selectLesson(int index, {bool startAtNotes = false}) async {
    final model = widget.viewModel;
    if (index == model.selectedLessonIndex || !model.isLessonUnlocked(index)) {
      return;
    }
    final transition = _holdLessonScrollExtent();
    try {
      await model.selectLesson(index);
      if (mounted && startAtNotes && transition == _lessonTransition) {
        model.showLessonStage(LessonStage.notes);
      }
    } finally {
      if (mounted && transition == _lessonTransition) {
        _returnToLessonTop(transition);
      }
    }
  }

  void _changeStage(LessonStage stage) {
    if (stage == widget.viewModel.selectedStage) return;
    final transition = _holdLessonScrollExtent();
    widget.viewModel.showLessonStage(stage);
    _returnToLessonTop(transition);
  }

  void _advanceStage() {
    final transition = _holdLessonScrollExtent();
    widget.viewModel.advanceLessonStage();
    _returnToLessonTop(transition);
  }

  int _holdLessonScrollExtent() {
    final position = _scrollController.position;
    // Keep the current offset valid while the replacement content lays out.
    setState(() {
      _transitionContentHeight = position.pixels + position.viewportDimension;
    });
    return ++_lessonTransition;
  }

  void _checkMastery() {
    if (!mounted || _openingMastery) return;
    final model = widget.viewModel;
    if (model.selectedStage != LessonStage.quiz ||
        !model.selectedLessonReadyToAdvance ||
        !_celebratedLessons.add(model.selectedLesson.id)) {
      return;
    }
    _openingMastery = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showMastery();
    });
  }

  Future<void> _showMastery() async {
    final model = widget.viewModel;
    final nextIndex = model.selectedLessonIndex + 1;
    final lessons = model.package.course.lessons;
    final next = nextIndex < lessons.length ? lessons[nextIndex] : null;
    final start = showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(next == null ? 'Course complete' : 'Unlocked'),
          content: Text(
            next == null
                ? model.package.course.title
                : 'Module ${nextIndex + 1} · ${next.title}',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(next == null ? 'Back to course' : 'Start'),
            ),
          ],
        ),
      ),
    );
    if (!MediaQuery.disableAnimationsOf(context)) _showConfetti();
    final accepted = await start;
    _openingMastery = false;
    if (!mounted || accepted != true) return;
    if (next == null) {
      Navigator.of(context).pop();
    } else {
      await _selectLesson(nextIndex, startAtNotes: true);
    }
  }

  void _showConfetti() {
    _removeConfetti();
    final overlay = Overlay.of(context, rootOverlay: true);
    final random = math.Random();
    final particles = List.generate(100, (_) => _ConfettiParticle(random));
    _confettiOverlay = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _KaiweConfettiPainter(_confettiController, particles),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_confettiOverlay!);
    _confettiController.forward(from: 0).whenComplete(_removeConfetti);
  }

  void _removeConfetti() {
    _confettiOverlay?.remove();
    _confettiOverlay?.dispose();
    _confettiOverlay = null;
  }

  void _returnToLessonTop(int transition) {
    _setTopChromeVisible(true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || transition != _lessonTransition) return;
      try {
        final card = _lessonCardKey.currentContext?.findRenderObject();
        if (card is! RenderBox || !_scrollController.hasClients) {
          return;
        }
        final viewport = RenderAbstractViewport.of(card);
        final position = _scrollController.position;
        // getOffsetToReveal already accounts for pinned sliver obstructions.
        final target = (viewport.getOffsetToReveal(card, 0).offset - 16).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        // Short stages still need enough scroll range to align the card.
        _lessonScrollFloor = target;
        if (MediaQuery.disableAnimationsOf(context)) {
          position.jumpTo(target);
        } else {
          await position.animateTo(
            target,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          );
        }
      } finally {
        if (mounted && transition == _lessonTransition) {
          setState(() => _transitionContentHeight = null);
        }
      }
    });
  }

  Future<InferenceResponse> _askKaiweAi(
    String instruction,
    InferenceCancellationToken cancellationToken,
    ValueChanged<InferenceProgress> onProgress, {
    LessonBlock? question,
  }) {
    widget.viewModel.recordKaiweAiInteraction();
    final services = KaiweScope.of(context);
    final viewModel = widget.viewModel;
    if (question != null) {
      return services.router.completeWithProgress(
        InferenceRequest(
          systemPrompt: PromptTemplates.quizHelp,
          purpose: 'student_tutor',
          maxOutputTokens: 480,
          cancellationToken: cancellationToken,
          prompt: instruction,
          context: {
            'question':
                question.question?.question ?? question.prompt ?? question.text,
            if (question.question case final choice?) 'options': choice.options,
          },
        ),
        onProgress,
      );
    }
    final lesson = viewModel.selectedLesson;
    InferenceRequest tutorRequest(
      Map<String, Object?> context,
    ) => InferenceRequest(
      systemPrompt: PromptTemplates.playgroundTutor,
      purpose: 'student_tutor',
      maxOutputTokens: 480,
      cancellationToken: cancellationToken,
      prompt:
          'Help me with this lesson. Keep your answer short and do not give away quiz answers immediately.\n\nMy question:\n$instruction',
      context: context,
    );
    var request = tutorRequest({
      'lessonJson': lesson.toJson(),
      'courseTitle': viewModel.package.course.title,
      'courseOverview': viewModel.package.course.overview,
      'learningGoals': viewModel.package.course.objectives,
      'lessonTitles': viewModel.package.course.lessons
          .map((lesson) => lesson.title)
          .toList(),
      'lessonNumber': viewModel.selectedLessonIndex + 1,
      'currentLessonId': lesson.id,
      'currentLessonTitle': lesson.title,
      'unlockedLessonCount': viewModel.unlockedLessonCount,
      'masteryThreshold': viewModel.masteryThreshold,
    });
    final allowCloud = services
        .modelRuntimeSettingsRepository
        .settings
        .allowFirebaseCloudInference;
    if (!allowCloud && !canRunOnDevice(request)) {
      // Full lessons are too large for the on-device model. Without cloud
      // fallback, send the lesson as plain text trimmed to fit its budget.
      request = fitTutorRequestOnDevice(
        lessonText: lessonPlainText(lesson),
        build: (lessonText) => tutorRequest({
          'courseTitle': viewModel.package.course.title,
          'lessonNumber': viewModel.selectedLessonIndex + 1,
          'currentLessonTitle': lesson.title,
          'lessonText': lessonText,
        }),
      );
    }
    return services.router.completeWithProgress(request, onProgress);
  }
}

class _ConfettiParticle {
  _ConfettiParticle(math.Random random)
    : x = random.nextDouble(),
      startY = random.nextDouble() - 1,
      radius = 5 + random.nextInt(11),
      phase = random.nextDouble() * 100 + 11,
      color = _colors[random.nextInt(_colors.length)],
      initialTilt = random.nextInt(15) - 5,
      tiltIncrement = random.nextDouble() * .07 + .05;

  static const _colors = [
    Color(0xff1e90ff),
    Color(0xff6b8e23),
    Color(0xffffd700),
    Color(0xffffc0cb),
    Color(0xff6a5acd),
    Color(0xffadd8e6),
    Color(0xffffd700),
    Color(0xffee82ee),
    Color(0xff98fb98),
    Color(0xff4682b4),
    Color(0xfff4a460),
    Color(0xffd2691e),
    Color(0xffdc143c),
  ];

  final double x, startY, phase, tiltIncrement;
  final int radius, initialTilt;
  final Color color;
}

class _KaiweConfettiPainter extends CustomPainter {
  _KaiweConfettiPainter(this.animation, this.particles)
    : super(repaint: animation);

  final Animation<double> animation;
  final List<_ConfettiParticle> particles;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final frames = animation.value * 300;
    final rainFrames = math.min(frames, 210);
    final paint = Paint()..strokeCap = StrokeCap.butt;
    for (var index = 0; index < particles.length; index++) {
      final flake = particles[index];
      final speed = (math.cos(flake.phase) + 3 + flake.radius / 2) / 2;
      final drop = flake.startY * size.height + rainFrames * speed;
      final y =
          (drop > size.height ? drop % size.height : drop) +
          (frames - rainFrames) * speed;
      if (y < -20 || y > size.height + 20) continue;
      final tilt = frames == 0
          ? flake.initialTilt.toDouble()
          : math.sin(frames * flake.tiltIncrement - index / 3) * 15;
      final x = flake.x * size.width + tilt;
      paint
        ..color = flake.color.withValues(
          alpha: ((1 - animation.value) * 10).clamp(0, 1),
        )
        ..strokeWidth = flake.radius / 2;
      canvas.drawLine(
        Offset(x + flake.radius / 3, y),
        Offset(x, y + tilt + flake.radius / 5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _KaiweConfettiPainter oldDelegate) =>
      oldDelegate.particles != particles || oldDelegate.animation != animation;
}

StudioCourse _studentCourse(LearnPackage package) {
  final course = StudioCourse.fromLearnPackage(package);
  return StudioCourse(
    subject: course.subject,
    title: course.title,
    grade: course.grade,
    curriculum: course.curriculum,
    icon: course.icon,
    color: course.color,
    status: CourseStatus.inProgress,
    modules: course.modules,
    completion: course.completion,
  );
}

class _OverviewSection extends StatelessWidget {
  const _OverviewSection({required this.anchorKey, required this.viewModel});

  final GlobalKey anchorKey;
  final PlaygroundViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final phone = _isPhone(context);
    final package = viewModel.package;
    return _StudentSection(
      anchorKey: anchorKey,
      title: 'Overview',
      child: Container(
        padding: EdgeInsets.all(phone ? 20 : 40),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(phone ? 28 : 40),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KaiweLessonMarkdown(package.course.overview),
            const SizedBox(height: KaiweLessonTypography.gap),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final objective in package.course.objectives)
                  _LearningChip(label: objective),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LessonRunnerSection extends StatelessWidget {
  const _LessonRunnerSection({
    required this.anchorKey,
    required this.cardKey,
    required this.viewModel,
    required this.onLessonSelected,
    required this.onAdvanceStage,
    required this.onStageChanged,
    required this.onQuizHelp,
    required this.onAskFyre,
  });

  final GlobalKey anchorKey;
  final GlobalKey cardKey;
  final PlaygroundViewModel viewModel;
  final ValueChanged<int> onLessonSelected;
  final VoidCallback onAdvanceStage;
  final ValueChanged<LessonStage> onStageChanged;
  final ValueChanged<LessonBlock> onQuizHelp;
  final VoidCallback onAskFyre;

  @override
  Widget build(BuildContext context) {
    final phone = _isPhone(context);
    final lesson = viewModel.selectedLesson;
    final stage = viewModel.selectedStage;
    final lessonBlocks = _visibleLessonBlocks(lesson);
    final notes = [
      for (final block in lessonBlocks)
        if (!_isQuizBlock(block)) KaiweLessonContent(block: block),
    ];
    return _StudentSection(
      anchorKey: anchorKey,
      title: 'Today',
      titleStyle: KaiweLessonTypography.section,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LessonRail(viewModel: viewModel, onLessonSelected: onLessonSelected),
          const SizedBox(height: 24),
          Container(
            key: cardKey,
            padding: EdgeInsets.all(phone ? 20 : 40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(phone ? 28 : 40),
            ),
            child: Column(
              key: const ValueKey('playground-lesson-card-content'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: KaiweLessonTypography.gap,
              children: [
                KaiweCourseText(
                  lesson.title,
                  style: KaiweLessonTypography.title,
                  inlineOnly: true,
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (value, label) in const [
                      (LessonStage.notes, 'Notes'),
                      (LessonStage.summary, 'Summary'),
                      (LessonStage.quiz, 'Quiz'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: value == stage,
                        onSelected: value.index <= viewModel.reachedStage.index
                            ? (_) => onStageChanged(value)
                            : null,
                      ),
                  ],
                ),
                if (stage == LessonStage.notes) ...notes,
                if (stage == LessonStage.summary ||
                    (stage == LessonStage.quiz && notes.isNotEmpty))
                  ExpansionTile(
                    key: ValueKey((lesson.id, stage)),
                    tilePadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    title: Semantics(
                      header: true,
                      child: Text(
                        'Notes',
                        style: KaiweLessonTypography.section,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.only(bottom: 16),
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: KaiweLessonTypography.gap,
                        children: notes,
                      ),
                    ],
                  ),
                if (stage == LessonStage.summary) ...[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Semantics(
                        header: true,
                        child: const Text(
                          'Summary',
                          style: KaiweLessonTypography.section,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: KaiweColors.greenSoft,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: KaiweCourseText(
                          _lessonSummary(lesson, lessonBlocks),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Semantics(
                        header: true,
                        child: const Text(
                          'Do you have a question?',
                          style: KaiweLessonTypography.section,
                        ),
                      ),
                      Material(
                        color: const Color(0xFFF5F6F4),
                        borderRadius: BorderRadius.circular(28),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(28),
                          onTap: onAskFyre,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Ask Fyre about this lesson…',
                                    style: TextStyle(fontSize: 14),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const CircleAvatar(
                                  radius: 21,
                                  backgroundColor: KaiweColors.ink,
                                  foregroundColor: Colors.white,
                                  child: Icon(Icons.arrow_upward),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (stage == LessonStage.quiz) ...[
                  for (final block in lessonBlocks.where(_isQuizBlock)) ...[
                    _PlaygroundBlock(
                      key: ValueKey((lesson.id, block.id)),
                      block: block,
                      onQuizHelp: () => onQuizHelp(block),
                      inlineFeedback: _showsInlineFeedback(viewModel, block)
                          ? viewModel.feedback
                          : null,
                      working: viewModel.working,
                      complete: viewModel.isBlockComplete(block),
                      correct: viewModel.isBlockCorrect(block),
                      multiSelect: viewModel.isMultiSelectQuestion(block),
                      selectedChoiceIndexes: viewModel.selectedChoiceIndexes(
                        block,
                      ),
                      recordingAudio: viewModel.isRecordingAudio(block),
                      capturingMedia: viewModel.isCapturingMedia(block),
                      onChoice: (index) {
                        if (viewModel.isMultiSelectQuestion(block)) {
                          viewModel.toggleMultipleChoiceSelection(block, index);
                        } else {
                          viewModel.answerMultipleChoice(block, index);
                        }
                      },
                      onChoiceSubmit: () =>
                          viewModel.submitMultipleChoice(block),
                      onText: (answer) => viewModel.answerText(block, answer),
                      onAudio: () => viewModel.answerAudio(block),
                      onImage: () => viewModel.answerImage(block),
                    ),
                    if (viewModel.feedbackBlockId == block.id &&
                        !_showsInlineFeedback(viewModel, block) &&
                        (viewModel.feedback != null ||
                            viewModel.feedbackStatus != null))
                      KeyedSubtree(
                        key: ValueKey('playground-feedback:${block.id}'),
                        child: _TutorFeedback(
                          message: viewModel.feedback,
                          route: viewModel.feedbackRoute,
                          status: viewModel.feedbackStatus,
                          needsCloud: viewModel.feedbackNeedsCloud,
                          onRetry: viewModel.retryFeedback,
                          onStop: viewModel.evaluating
                              ? viewModel.stopEvaluation
                              : null,
                        ),
                      ),
                  ],
                  if (viewModel.working &&
                      viewModel.feedbackBlockId == null) ...[
                    const LinearProgressIndicator(),
                  ],
                  if (viewModel.feedback != null &&
                      viewModel.feedbackBlockId == null) ...[
                    _TutorFeedback(message: viewModel.feedback!),
                  ],
                ],
              ],
            ),
          ),
          if (stage != LessonStage.quiz)
            Padding(
              padding: EdgeInsets.only(
                top: KaiweLessonTypography.gap,
                right: _usesCompactPlayground(context) ? 72 : 0,
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: _usesCompactPlayground(context)
                      ? double.infinity
                      : null,
                  child: KaiweActionButton(
                    label: stage == LessonStage.summary
                        ? 'Next: Quiz'
                        : 'I understand',
                    enabled: true,
                    onTap: onAdvanceStage,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool _isQuizBlock(LessonBlock block) => switch (block.type) {
    LessonBlockType.multipleChoice ||
    LessonBlockType.textInput ||
    LessonBlockType.audioResponse ||
    LessonBlockType.imageResponse => true,
    _ => false,
  };

  String _lessonSummary(LessonDraft lesson, List<LessonBlock> blocks) {
    final summary = lesson.summary?.trim();
    if (summary != null && summary.isNotEmpty) return summary;
    final headings = [
      for (final block in blocks)
        if (_isHeadingBlock(block.type)) block.title ?? block.text ?? '',
    ].where((text) => text.trim().isNotEmpty);
    final bullets = [
      for (final block in blocks)
        if (block.type == LessonBlockType.highlight)
          block.text ?? block.title ?? '',
      if (headings.isNotEmpty) headings.join(' · '),
      for (final block in blocks)
        if (block.type == LessonBlockType.definitions)
          for (final entry in block.items.entries)
            '**${entry.key}** — ${entry.value}',
    ].where((text) => text.trim().isNotEmpty).take(5).toList();
    if (bullets.isEmpty) {
      final paragraph = blocks
          .where((block) => block.type == LessonBlockType.paragraph)
          .map((block) => block.text?.trim() ?? '')
          .where((text) => text.isNotEmpty)
          .firstOrNull;
      return paragraph ?? lesson.title;
    }
    return bullets.map((text) => '- $text').join('\n');
  }

  List<LessonBlock> _visibleLessonBlocks(LessonDraft lesson) {
    if (lesson.blocks.isEmpty) return lesson.blocks;
    final first = lesson.blocks.first;
    final firstTitle = (first.title ?? first.text ?? '').trim();
    if (_isHeadingBlock(first.type) &&
        firstTitle.toLowerCase() == lesson.title.trim().toLowerCase()) {
      return lesson.blocks.skip(1).toList();
    }
    return lesson.blocks;
  }

  bool _isHeadingBlock(LessonBlockType type) {
    return type == LessonBlockType.heading ||
        type == LessonBlockType.heading2 ||
        type == LessonBlockType.heading3;
  }
}

class _LessonRail extends StatelessWidget {
  const _LessonRail({required this.viewModel, required this.onLessonSelected});

  final PlaygroundViewModel viewModel;
  final ValueChanged<int> onLessonSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: viewModel.package.course.lessons.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final lesson = viewModel.package.course.lessons[index];
          final unlocked = viewModel.isLessonUnlocked(index);
          final selected = index == viewModel.selectedLessonIndex;
          final mastered = viewModel.isLessonComplete(index);
          final foreground = selected
              ? Colors.white
              : unlocked
              ? KaiweColors.ink
              : KaiweColors.mutedInk;
          final pill = Material(
            color: selected
                ? KaiweColors.ink
                : unlocked
                ? Colors.white
                : KaiweColors.line,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              onTap: unlocked ? () => onLessonSelected(index) : null,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (mastered || !unlocked) ...[
                      Icon(
                        mastered ? Icons.check : Icons.lock,
                        size: 17,
                        color: foreground,
                      ),
                      const SizedBox(width: 8),
                    ],
                    KaiweCourseText(
                      '${index + 1}. ${lesson.title}',
                      inlineOnly: true,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: foreground),
                    ),
                  ],
                ),
              ),
            ),
          );
          return unlocked
              ? pill
              : Tooltip(
                  message: 'Master the previous module to unlock',
                  child: pill,
                );
        },
      ),
    );
  }
}

class _StudentSection extends StatelessWidget {
  const _StudentSection({
    required this.anchorKey,
    required this.title,
    this.titleStyle,
    required this.child,
  });

  final GlobalKey anchorKey;
  final String title;
  final TextStyle? titleStyle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: anchorKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: titleStyle ?? const TextStyle(fontSize: 31, height: 1.1),
        ),
        const SizedBox(height: 22),
        child,
      ],
    );
  }
}

class _LearningChip extends StatelessWidget {
  const _LearningChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: KaiweColors.greenSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: KaiweCourseText(
        label,
        style: KaiweLessonTypography.secondary.copyWith(
          color: KaiweColors.deepGreen,
        ),
      ),
    );
  }
}

class _PlaygroundBlock extends StatefulWidget {
  const _PlaygroundBlock({
    super.key,
    required this.block,
    required this.onQuizHelp,
    required this.working,
    required this.complete,
    required this.correct,
    required this.multiSelect,
    required this.selectedChoiceIndexes,
    required this.recordingAudio,
    required this.capturingMedia,
    required this.onChoice,
    required this.onChoiceSubmit,
    required this.onText,
    required this.onAudio,
    required this.onImage,
    this.inlineFeedback,
  });

  final LessonBlock block;
  final VoidCallback onQuizHelp;
  final bool working;
  final bool complete;
  final bool? correct;
  final bool multiSelect;
  final Set<int> selectedChoiceIndexes;
  final bool recordingAudio;
  final bool capturingMedia;
  final ValueChanged<int> onChoice;
  final VoidCallback onChoiceSubmit;
  final ValueChanged<String> onText;
  final VoidCallback onAudio;
  final VoidCallback onImage;
  final String? inlineFeedback;

  @override
  State<_PlaygroundBlock> createState() => _PlaygroundBlockState();
}

class _PlaygroundBlockState extends State<_PlaygroundBlock> {
  bool _showHint = false;
  final TextEditingController controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final response = switch (block.type) {
      LessonBlockType.heading ||
      LessonBlockType.heading2 ||
      LessonBlockType.heading3 ||
      LessonBlockType.paragraph ||
      LessonBlockType.bulletList ||
      LessonBlockType.numberedList ||
      LessonBlockType.highlight ||
      LessonBlockType.definitions => KaiweLessonContent(block: block),
      LessonBlockType.multipleChoice => _MultipleChoiceBlock(
        block: block,
        working: widget.working,
        complete: widget.complete,
        correct: widget.correct,
        multiSelect: widget.multiSelect,
        selectedChoiceIndexes: widget.selectedChoiceIndexes,
        onChoice: widget.onChoice,
        onSubmit: widget.onChoiceSubmit,
        feedback: widget.inlineFeedback,
      ),
      LessonBlockType.textInput => _InputBlock(
        block: block,
        controller: controller,
        working: widget.working,
        complete: widget.complete,
        onSubmit: () => widget.onText(controller.text),
      ),
      LessonBlockType.audioResponse => _ActionBlock(
        block: block,
        actionKey: ValueKey('playground-audio:${block.id}'),
        icon: widget.recordingAudio ? Icons.stop_circle : Icons.mic,
        label: widget.complete
            ? 'Evaluated'
            : widget.capturingMedia
            ? 'Processing...'
            : widget.recordingAudio
            ? 'Stop & submit'
            : 'Record answer',
        working: widget.working,
        complete: widget.complete,
        enabled: !widget.capturingMedia,
        onTap: widget.onAudio,
      ),
      LessonBlockType.imageResponse => _ActionBlock(
        block: block,
        actionKey: ValueKey('playground-image:${block.id}'),
        icon: Icons.camera_alt_outlined,
        label: widget.complete
            ? 'Evaluated'
            : widget.capturingMedia
            ? 'Opening...'
            : 'Choose image',
        working: widget.working,
        complete: widget.complete,
        enabled: !widget.capturingMedia,
        onTap: widget.onImage,
      ),
    };
    final authoredHint = block.question?.hint.trim() ?? '';
    final hint = authoredHint.isNotEmpty
        ? authoredHint
        : switch (block.type) {
            LessonBlockType.multipleChoice =>
              'Think about what the question is asking, then compare each option with the notes.',
            LessonBlockType.imageResponse =>
              'Look for an example that shows the idea clearly. Check that the important details are visible.',
            _ =>
              'Pick one idea from the notes and use your own words to connect it to the question.',
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        response,
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('Hint'),
              selected: _showHint,
              onSelected: (value) => setState(() => _showHint = value),
            ),
            ActionChip(
              label: const Text('Ask Fyre'),
              onPressed: widget.onQuizHelp,
            ),
          ],
        ),
        if (_showHint) KaiweCourseText(hint),
      ],
    );
  }
}

class _MultipleChoiceBlock extends StatelessWidget {
  const _MultipleChoiceBlock({
    required this.block,
    required this.working,
    required this.complete,
    required this.correct,
    required this.multiSelect,
    required this.selectedChoiceIndexes,
    required this.onChoice,
    required this.onSubmit,
    this.feedback,
  });

  final LessonBlock block;
  final bool working;
  final bool complete;
  final bool? correct;
  final bool multiSelect;
  final Set<int> selectedChoiceIndexes;
  final ValueChanged<int> onChoice;
  final VoidCallback onSubmit;
  final String? feedback;

  @override
  Widget build(BuildContext context) {
    final question = block.question!;
    return Container(
      padding: _isPhone(context)
          ? const EdgeInsets.all(16)
          : const EdgeInsets.fromLTRB(40, 30, 40, 40),
      decoration: BoxDecoration(
        color: complete ? _completeCardColor : const Color(0xFFF0F0EE),
        borderRadius: BorderRadius.circular(30),
        border: complete ? null : Border.all(color: const Color(0xFFE1E1E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: KaiweCourseText(
                  question.question,
                  style: KaiweLessonTypography.subheading,
                  inlineOnly: true,
                ),
              ),
              if (complete)
                const Icon(Icons.check_circle, color: KaiweColors.green),
            ],
          ),
          if (multiSelect) ...[
            const SizedBox(height: 8),
            Text(
              'Select all that apply.',
              style: KaiweLessonTypography.secondary.copyWith(
                color: KaiweColors.mutedInk,
              ),
            ),
          ],
          const SizedBox(height: 24),
          for (var index = 0; index < question.options.length; index++) ...[
            if (index > 0)
              const Divider(height: 13, thickness: 1, color: Color(0xFFDADAD6)),
            KaiweAnswerButton(
              key: ValueKey('playground-choice:${block.id}:$index'),
              index: index,
              label: question.options[index],
              enabled: !working && !complete,
              selected: selectedChoiceIndexes.contains(index),
              incorrect:
                  correct == false &&
                  selectedChoiceIndexes.contains(index) &&
                  !(question.correctIndexes.isNotEmpty
                      ? question.correctIndexes.contains(index)
                      : question.correctIndex == index),
              multiSelect: multiSelect,
              explanation:
                  !multiSelect &&
                      selectedChoiceIndexes.length == 1 &&
                      selectedChoiceIndexes.contains(index)
                  ? feedback
                  : null,
              explanationKey: ValueKey('playground-feedback:${block.id}'),
              onTap: () => onChoice(index),
            ),
          ],
          if (multiSelect && feedback != null && feedback!.trim().isNotEmpty)
            Padding(
              key: ValueKey('playground-feedback:${block.id}'),
              padding: const EdgeInsets.fromLTRB(15, 14, 15, 0),
              child: KaiweCourseText(
                feedback!,
                style: KaiweLessonTypography.secondary.copyWith(
                  color: correct == true
                      ? const Color(0xFF197836)
                      : const Color(0xFFB3261E),
                ),
              ),
            ),
          if (multiSelect) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: KaiweActionButton(
                key: ValueKey('playground-multi-submit:${block.id}'),
                label: complete ? 'Checked' : 'Check answers',
                done: complete,
                enabled:
                    !working && !complete && selectedChoiceIndexes.isNotEmpty,
                onTap: onSubmit,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InputBlock extends StatelessWidget {
  const _InputBlock({
    required this.block,
    required this.controller,
    required this.working,
    required this.complete,
    required this.onSubmit,
  });

  final LessonBlock block;
  final TextEditingController controller;
  final bool working;
  final bool complete;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: complete ? _completeCardColor : KaiweColors.paperLight,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KaiweCourseText(
            block.prompt ?? '',
            style: KaiweLessonTypography.subheading,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: controller,
            minLines: 2,
            maxLines: 4,
            enabled: !complete,
            style: KaiweLessonTypography.body.copyWith(color: KaiweColors.ink),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: 'Type your answer...',
              hintStyle: KaiweLessonTypography.secondary,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: KaiweActionButton(
              label: complete ? 'Checked' : 'Check',
              done: complete,
              enabled: !working && !complete,
              onTap: onSubmit,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionBlock extends StatelessWidget {
  const _ActionBlock({
    required this.block,
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.working,
    required this.complete,
    required this.enabled,
    required this.onTap,
  });

  final LessonBlock block;
  final Key actionKey;
  final IconData icon;
  final String label;
  final bool working;
  final bool complete;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: complete ? _completeCardColor : KaiweColors.paperLight,
        borderRadius: BorderRadius.circular(22),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final prompt = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: KaiweColors.green),
              const SizedBox(width: 16),
              Expanded(
                child: KaiweCourseText(
                  block.prompt ?? 'Show your work.',
                  style: KaiweLessonTypography.subheading,
                ),
              ),
            ],
          );
          final action = KaiweActionButton(
            key: actionKey,
            label: label,
            enabled: enabled && !working && !complete,
            done: complete,
            onTap: onTap,
          );
          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                prompt,
                const SizedBox(height: 16),
                Align(alignment: Alignment.centerRight, child: action),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: prompt),
              const SizedBox(width: 16),
              action,
            ],
          );
        },
      ),
    );
  }
}

class KaiweAnswerButton extends StatelessWidget {
  const KaiweAnswerButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.index = 0,
    this.selected = false,
    this.incorrect = false,
    this.multiSelect = false,
    this.explanation,
    this.explanationKey,
    super.key,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;
  final int index;
  final bool selected;
  final bool incorrect;
  final bool multiSelect;

  /// Why this answer is right or wrong, shown directly under the option.
  final String? explanation;
  final Key? explanationKey;

  static const _wrongInk = Color(0xFFB3261E);
  static const _rightInk = Color(0xFF197836);
  static const _rightFill = Color(0xFF45AC64);

  @override
  Widget build(BuildContext context) {
    final answered = selected && !multiSelect;
    final correct = answered && !incorrect;
    final ink = incorrect
        ? _wrongInk
        : correct
        ? _rightInk
        : KaiweColors.ink;
    final letter = String.fromCharCode(65 + index % 26);
    final marker = multiSelect
        ? Icon(
            selected ? Icons.check_box : Icons.check_box_outline_blank,
            size: 26,
            color: KaiweColors.ink,
          )
        : Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: incorrect
                  ? _wrongInk.withValues(alpha: .9)
                  : correct
                  ? _rightFill.withValues(alpha: .9)
                  : null,
              border: answered
                  ? null
                  : Border.all(color: KaiweColors.ink.withValues(alpha: .9)),
            ),
            child: incorrect
                ? const Icon(Icons.close, size: 16, color: Colors.white)
                : Text(
                    letter,
                    style: KaiweLessonTypography.secondary.copyWith(
                      color: correct ? Colors.white : KaiweColors.ink,
                    ),
                  ),
          );
    final note = explanation?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          enabled: enabled,
          selected: selected,
          child: Material(
            color: incorrect
                ? const Color(0xFFFBECEA)
                : selected
                ? Colors.white
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: enabled ? onTap : null,
              borderRadius: BorderRadius.circular(14),
              hoverColor: Colors.white.withValues(alpha: .7),
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Row(
                  spacing: 20,
                  children: [
                    marker,
                    Expanded(
                      child: KaiweCourseText(
                        label,
                        style: KaiweLessonTypography.body.copyWith(color: ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (note != null && note.isNotEmpty)
          Padding(
            key: explanationKey,
            padding: _isPhone(context)
                ? const EdgeInsets.fromLTRB(16, 10, 16, 6)
                : const EdgeInsets.fromLTRB(65, 10, 30, 6),
            child: Semantics(
              liveRegion: true,
              child: KaiweCourseText(
                note,
                style: KaiweLessonTypography.secondary.copyWith(
                  color: incorrect ? _wrongInk : _rightInk,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class KaiweActionButton extends StatelessWidget {
  const KaiweActionButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.done = false,
    super.key,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  /// The check passed: solid green with a check mark.
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: done
          ? KaiweColors.green
          : enabled
          ? KaiweColors.yellowBright
          : KaiweColors.line,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: enabled && !done ? onTap : null,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: BoxConstraints(minHeight: _isPhone(context) ? 44 : 0),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (done) const Icon(Icons.check, size: 18, color: Colors.white),
              Flexible(
                child: Text(
                  label,
                  style: done
                      ? const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Completed checks sit on a very light green card with no border.
const _completeCardColor = Color(0xFFEFF8F2);

class _TutorFeedback extends StatelessWidget {
  const _TutorFeedback({
    required this.message,
    this.route,
    this.status,
    this.needsCloud = false,
    this.onRetry,
    this.onStop,
  });

  final String? message;
  final InferenceRoute? route;
  final String? status;
  final bool needsCloud;
  final VoidCallback? onRetry;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: KaiweColors.greenSoft,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FyreMark(working: onStop != null),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message case final feedback?)
                  KaiweCourseText(feedback, style: KaiweLessonTypography.body),
                if (onStop != null && (message?.trim().isEmpty ?? true))
                  _CheckingIndicator(label: status ?? 'Checking your answer')
                else if (status case final detail? when detail.isNotEmpty)
                  Text(
                    detail,
                    style: KaiweLessonTypography.secondary.copyWith(
                      color: KaiweColors.mutedInk,
                    ),
                  ),
                if (route case final source?) ...[
                  const SizedBox(height: 6),
                  InferenceSourceBadge(route: source),
                ],
                if (onStop != null || onRetry != null || needsCloud)
                  Wrap(
                    spacing: 8,
                    children: [
                      if (onStop != null)
                        TextButton(
                          onPressed: onStop,
                          child: const Text('Stop check'),
                        ),
                      if (onRetry != null)
                        TextButton(
                          onPressed: onRetry,
                          child: const Text('Retry'),
                        ),
                      if (needsCloud)
                        TextButton(
                          onPressed: () =>
                              Navigator.of(context).pushNamed('/settings'),
                          child: const Text('Open Settings'),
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

/// Shown inside a question while Fyre checks the student's answer.
class _CheckingIndicator extends StatefulWidget {
  const _CheckingIndicator({required this.label});

  final String label;

  @override
  State<_CheckingIndicator> createState() => _CheckingIndicatorState();
}

class _CheckingIndicatorState extends State<_CheckingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label.replaceAll(RegExp(r'[.…]+$'), '');
    return Semantics(
      liveRegion: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: KaiweLessonTypography.secondary),
              const SizedBox(width: 6),
              AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Opacity(
                          opacity: _dotOpacity(_controller.value, i),
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                              color: KaiweColors.ink,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 3,
              color: KaiweColors.ink,
              backgroundColor: KaiweColors.ink.withValues(alpha: .08),
            ),
          ),
        ],
      ),
    );
  }

  double _dotOpacity(double t, int index) {
    final phase = (t - index * .18) % 1;
    return .25 + .75 * (phase < .5 ? phase * 2 : (1 - phase) * 2);
  }
}

/// Local multiple-choice results explain themselves under the chosen answer;
/// AI-checked answers keep the Fyre feedback card.
bool _showsInlineFeedback(PlaygroundViewModel viewModel, LessonBlock block) =>
    block.type == LessonBlockType.multipleChoice &&
    viewModel.feedbackBlockId == block.id &&
    !viewModel.evaluating &&
    viewModel.feedbackStatus == null &&
    viewModel.feedbackRoute == null;

/// Where a returning student picks up: their current module, its stage in the
/// course, and one clear way back in.
class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.anchorKey,
    required this.viewModel,
    required this.onOpenLesson,
  });

  final GlobalKey anchorKey;
  final PlaygroundViewModel viewModel;
  final ValueChanged<int> onOpenLesson;

  @override
  Widget build(BuildContext context) {
    final phone = _isPhone(context);
    final lessons = viewModel.package.course.lessons;
    if (lessons.isEmpty) return SizedBox(key: anchorKey);
    final mastered = [
      for (var index = 0; index < lessons.length; index++)
        viewModel.lessonMasteryStatus(index).readyToAdvance,
    ];
    final current = mastered.indexWhere((done) => !done);
    final finished = current < 0;
    final index = finished ? lessons.length - 1 : current;
    final status = viewModel.lessonMasteryStatus(index);
    final started =
        status.completedChecks > 0 ||
        viewModel.lessonStage(index) != LessonStage.notes;
    final eyebrow = finished
        ? 'Course complete'
        : '${started ? 'Continue' : 'Up next'} · Module ${index + 1} of ${lessons.length}';
    final detail = finished
        ? 'You mastered all ${lessons.length} modules. Revisit any lesson to practise.'
        : status.totalChecks == 0
        ? 'Read through the lesson to finish this module.'
        : '${status.completedChecks} of ${status.totalChecks} checks complete';

    return Container(
      key: anchorKey,
      padding: EdgeInsets.all(phone ? 20 : 40),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(phone ? 28 : 40),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 560;
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(eyebrow.toUpperCase(), style: KaiweLessonTypography.eyebrow),
              const SizedBox(height: 20),
              KaiweCourseText(
                finished
                    ? viewModel.package.course.title
                    : lessons[index].title,
                style: KaiweLessonTypography.title,
                inlineOnly: true,
              ),
              const SizedBox(height: 24),
              _ModuleStages(mastered: mastered, current: finished ? -1 : index),
              const SizedBox(height: 14),
              Text(
                detail,
                style: KaiweLessonTypography.secondary.copyWith(
                  color: KaiweColors.mutedInk,
                ),
              ),
            ],
          );
          final button = Material(
            color: KaiweColors.ink,
            borderRadius: BorderRadius.circular(30),
            child: InkWell(
              key: const ValueKey('playground-continue'),
              onTap: () => onOpenLesson(finished ? 0 : index),
              borderRadius: BorderRadius.circular(30),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 18,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 10,
                  children: [
                    Text(
                      finished
                          ? 'Review'
                          : started
                          ? 'Continue'
                          : 'Start',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward,
                      color: Colors.white,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: 28),
                if (phone)
                  SizedBox(width: double.infinity, child: button)
                else
                  button,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: text),
              const SizedBox(width: 32),
              button,
            ],
          );
        },
      ),
    );
  }
}

/// One segment per module: mastered, current, or still ahead.
class _ModuleStages extends StatelessWidget {
  const _ModuleStages({required this.mastered, required this.current});

  final List<bool> mastered;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          '${mastered.where((done) => done).length} of ${mastered.length} modules mastered',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Row(
          spacing: 6,
          children: [
            for (var index = 0; index < mastered.length; index++)
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: mastered[index]
                        ? KaiweColors.green
                        : index == current
                        ? KaiweColors.ink
                        : KaiweColors.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
