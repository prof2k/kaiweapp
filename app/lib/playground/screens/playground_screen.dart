import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../ai/inference/inference_client.dart';
import '../../ai/prompts/prompt_templates.dart';
import '../../app/kaiwe_services.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/course_draft.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/models/lesson_block.dart';
import '../../shared/kaiwe_assets.dart';
import '../../shared/widgets/ask_kaiwe_ai.dart';
import '../../shared/widgets/inference_source_badge.dart';
import '../../shared/widgets/course_card.dart';
import '../../shared/widgets/course_hero_header.dart';
import '../../shared/widgets/kaiwe_course_text.dart';
import '../../shared/widgets/kaiwe_lesson_content.dart';
import '../../shared/widgets/kaiwe_grid_background.dart';
import '../../shared/widgets/kaiwe_header.dart';
import '../../studio/models/studio_course.dart';
import '../view_models/playground_view_model.dart';

class PlaygroundScreen extends StatefulWidget {
  const PlaygroundScreen({super.key});

  @override
  State<PlaygroundScreen> createState() => _PlaygroundScreenState();
}

class _PlaygroundScreenState extends State<PlaygroundScreen> {
  bool _importing = false;

  @override
  Widget build(BuildContext context) {
    final repository = KaiweScope.of(context).repository;
    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              const KaiweGridBackground(color: KaiweColors.yellow, height: 374),
              Expanded(child: Container(color: KaiweColors.paper)),
            ],
          ),
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: KaiweHeader(mode: KaiweMode.playground),
          ),
          Positioned.fill(
            top: 160,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(50, 0, 50, 96),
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
            right: 102,
            bottom: 98,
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
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
      label: 'Modules',
      asset: KaiweAssets.modules,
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
  Widget build(BuildContext context) {
    final viewModel = _viewModel;
    if (viewModel == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    return AnimatedBuilder(
      animation: viewModel,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: KaiweColors.paper,
          body: LayoutBuilder(
            builder: (context, viewport) {
              final contentLeft = _heroTitleStartFor(viewport.maxWidth);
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
                            course: _studentCourse(viewModel.package),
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
                            studentReportActions: _ProgressReportActions(
                              viewModel: viewModel,
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              contentLeft,
                              28,
                              50,
                              150,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 930,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _OverviewSection(
                                      anchorKey: _overviewKey,
                                      viewModel: viewModel,
                                    ),
                                    const SizedBox(height: 42),
                                    _ModulesSection(
                                      anchorKey: _modulesKey,
                                      viewModel: viewModel,
                                      onOpenLesson: _openLesson,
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
    final expandedHeight = CourseHeroHeader.expandedHeightFor(
      course: _studentCourse(widget.package),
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
  final _supportKey = GlobalKey();
  final _progressKey = GlobalKey();
  String activeTab = 'learn';
  bool _showAi = true;

  static const _tabs = [
    CourseHeroTabData(id: 'learn', label: 'Lesson', asset: KaiweAssets.modules),
    CourseHeroTabData(
      id: 'support',
      label: 'Kaiwe AI',
      icon: Icons.auto_awesome,
    ),
  ];

  @override
  void initState() {
    super.initState();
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
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScrollOffsetChanged);
    _scrollController.dispose();
    _topChromeController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.viewModel,
      builder: (context, _) {
        final viewModel = widget.viewModel;
        return Scaffold(
          backgroundColor: KaiweColors.paper,
          body: LayoutBuilder(
            builder: (context, viewport) {
              const sideChatWidth = 376.0;
              const sideChatGap = 54.0;
              final contentLeft = _heroTitleStartFor(viewport.maxWidth);
              final showSideChat = _showAi && viewport.maxWidth >= 1100;
              final heroDelegate = CourseHeroHeaderDelegate(
                course: _studentCourse(viewModel.package),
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
                studentReportActions: _ProgressReportActions(
                  viewModel: viewModel,
                ),
              );
              // The side chat starts where the hero header ends, so it grows
              // as the header collapses and shrinks as it comes back.
              final heroBottom = (heroDelegate.maxExtent - _scrollOffset)
                  .clamp(heroDelegate.minExtent, heroDelegate.maxExtent)
                  .toDouble();
              return Stack(
                children: [
                  NotificationListener<UserScrollNotification>(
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
                              28,
                              showSideChat ? sideChatWidth + sideChatGap : 50,
                              150,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 930,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _LessonRunnerSection(
                                      anchorKey: _learnKey,
                                      viewModel: viewModel,
                                      onLessonSelected: _selectLesson,
                                      onAdvance: _completeAndAdvance,
                                    ),
                                    const SizedBox(height: 42),
                                    _KaiweAiSupportSection(
                                      anchorKey: _supportKey,
                                      viewModel: viewModel,
                                    ),
                                    const SizedBox(height: 42),
                                    _ProgressSection(
                                      anchorKey: _progressKey,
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
                  if (showSideChat)
                    Positioned(
                      top: heroBottom + 20,
                      right: 24,
                      bottom: 22,
                      width: sideChatWidth,
                      child: SafeArea(
                        left: false,
                        child: AskKaiweAiBar.panel(
                          hintText: 'Ask for a hint...',
                          emptyText:
                              'Stuck or curious? Ask Kaiwe AI for a hint, a simpler explanation, or another example from this lesson.',
                          onSubmitted: _askKaiweAi,
                          onClose: () => setState(() => _showAi = false),
                        ),
                      ),
                    )
                  else if (_showAi)
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: 22,
                      child: SafeArea(
                        top: false,
                        child: AskKaiweAiBar(
                          hintText: 'Ask for a hint...',
                          emptyText:
                              'Stuck or curious? Ask Kaiwe AI for a hint, a simpler explanation, or another example from this lesson.',
                          onSubmitted: _askKaiweAi,
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _confettiController,
                          builder: (context, _) {
                            return CustomPaint(
                              painter: _KaiweConfettiPainter(
                                progress: _confettiController.value,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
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
    final expandedHeight = CourseHeroHeader.expandedHeightFor(
      course: _studentCourse(widget.viewModel.package),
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
    setState(() {
      activeTab = tabId;
      if (tabId == 'support') _showAi = true;
    });
    final key = switch (tabId) {
      'learn' => _learnKey,
      'support' => _supportKey,
      _ => _learnKey,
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

  Future<void> _selectLesson(int index) async {
    final previousIndex = widget.viewModel.selectedLessonIndex;
    await widget.viewModel.selectLesson(index);
    if (!mounted || widget.viewModel.selectedLessonIndex == previousIndex) {
      return;
    }
    _returnToLessonTop();
  }

  Future<void> _completeAndAdvance() async {
    if (!widget.viewModel.selectedLessonReadyToAdvance) return;
    await widget.viewModel.advanceSelectedLesson();
    if (!mounted) return;
    _returnToLessonTop();
    if (!(MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
      _confettiController.forward(from: 0);
    }
  }

  void _returnToLessonTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _setTopChromeVisible(true);
      if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
        _scrollController.jumpTo(0);
        return;
      }
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<InferenceResponse> _askKaiweAi(
    String instruction,
    InferenceCancellationToken cancellationToken,
    ValueChanged<InferenceProgress> onProgress,
  ) {
    widget.viewModel.recordKaiweAiInteraction();
    final services = KaiweScope.of(context);
    final viewModel = widget.viewModel;
    final lesson = viewModel.selectedLesson;
    return services.router.completeWithProgress(
      InferenceRequest(
        systemPrompt: PromptTemplates.playgroundTutor,
        purpose: 'student_tutor',
        maxOutputTokens: 480,
        cancellationToken: cancellationToken,
        prompt:
            'Help me with this lesson. Keep your answer short and do not give away quiz answers immediately.\n\nMy question:\n$instruction',
        context: {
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
        },
      ),
      onProgress,
    );
  }
}

class _KaiweConfettiPainter extends CustomPainter {
  const _KaiweConfettiPainter({required this.progress});

  final double progress;

  static const _colors = [
    KaiweColors.yellowBright,
    KaiweColors.deepGreen,
    KaiweColors.blue,
    KaiweColors.projectPurple,
    KaiweColors.red,
    KaiweColors.projectOchre,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final paint = Paint();

    for (var index = 0; index < 112; index++) {
      final delay = (index % 14) * .012;
      final localProgress = ((progress - delay) / (1 - delay))
          .clamp(0.0, 1.0)
          .toDouble();
      if (localProgress <= 0 || localProgress >= 1) continue;

      final lane = ((index * 37) % 113) / 112;
      final drift = math.sin(localProgress * math.pi * 4 + index) * 24;
      final x = size.width * lane + drift;
      final fall = Curves.easeInCubic.transform(localProgress);
      final y = -28 + (size.height + 84) * fall;
      final opacity = math
          .sin(math.pi * localProgress)
          .clamp(0.0, 1.0)
          .toDouble();
      final width = 5.0 + (index % 4) * 1.6;
      final height = 9.0 + (index % 5) * 1.8;

      paint.color = _colors[index % _colors.length].withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(localProgress * math.pi * 3 + (index % 7));
      if (index % 4 == 0) {
        canvas.drawCircle(Offset.zero, width * .58, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: width, height: height),
            const Radius.circular(2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _KaiweConfettiPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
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
    final package = viewModel.package;
    return _StudentSection(
      anchorKey: anchorKey,
      title: 'Overview',
      child: Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(40),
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

class _ProgressReportActions extends StatelessWidget {
  const _ProgressReportActions({required this.viewModel});

  final PlaygroundViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final status = viewModel.reportStatusMessage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              key: const ValueKey('playground-progress-report-save'),
              tooltip: 'Download progress report',
              onPressed: viewModel.reportWorking
                  ? null
                  : viewModel.saveProgressReport,
              icon: const Icon(Icons.download_outlined, size: 18),
            ),
            Builder(
              builder: (shareContext) => IconButton(
                key: const ValueKey('playground-progress-report-share'),
                tooltip: 'Share progress report',
                onPressed: viewModel.reportWorking
                    ? null
                    : () => viewModel.shareProgressReport(
                        sharePositionOrigin: _shareOrigin(shareContext),
                      ),
                icon: const Icon(Icons.ios_share_outlined, size: 18),
              ),
            ),
          ],
        ),
        if (viewModel.reportWorking) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(minHeight: 2),
        ],
        if (status != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Icon(
                  viewModel.reportStatusIsError
                      ? Icons.error_outline
                      : Icons.check_circle_outline,
                  size: 18,
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Rect? _shareOrigin(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}

class _ModulesSection extends StatelessWidget {
  const _ModulesSection({
    required this.anchorKey,
    required this.viewModel,
    required this.onOpenLesson,
  });

  final GlobalKey anchorKey;
  final PlaygroundViewModel viewModel;
  final ValueChanged<int> onOpenLesson;

  @override
  Widget build(BuildContext context) {
    return _StudentSection(
      anchorKey: anchorKey,
      title: 'Modules',
      child: Column(
        children: [
          for (
            var index = 0;
            index < viewModel.package.course.lessons.length;
            index++
          )
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _ModuleRow(
                index: index,
                viewModel: viewModel,
                onTap: () => onOpenLesson(index),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({
    required this.index,
    required this.viewModel,
    required this.onTap,
  });

  final int index;
  final PlaygroundViewModel viewModel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lesson = viewModel.package.course.lessons[index];
    final unlocked = viewModel.isLessonUnlocked(index);
    final status = viewModel.lessonMasteryStatus(index);
    return Material(
      color: unlocked ? Colors.white : KaiweColors.line.withValues(alpha: .45),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: unlocked ? KaiweColors.greenSoft : Colors.white,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  status.readyToAdvance
                      ? Icons.check
                      : unlocked
                      ? Icons.play_arrow
                      : Icons.lock,
                  color: unlocked
                      ? KaiweColors.deepGreen
                      : KaiweColors.mutedInk,
                  size: 20,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KaiweCourseText(
                      '${index + 1}. ${lesson.title}',
                      inlineOnly: true,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1.18,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      status.readyToAdvance
                          ? 'Mastered'
                          : unlocked
                          ? '${status.completedChecks}/${status.totalChecks} checks complete'
                          : 'Locked until the previous module is mastered',
                      style: const TextStyle(
                        color: KaiweColors.mutedInk,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Icon(
                unlocked ? Icons.arrow_forward : Icons.lock_outline,
                color: KaiweColors.mutedInk,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: KaiweColors.green),
          const SizedBox(width: 7),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _LessonRunnerSection extends StatelessWidget {
  const _LessonRunnerSection({
    required this.anchorKey,
    required this.viewModel,
    required this.onLessonSelected,
    required this.onAdvance,
  });

  final GlobalKey anchorKey;
  final PlaygroundViewModel viewModel;
  final ValueChanged<int> onLessonSelected;
  final VoidCallback onAdvance;

  @override
  Widget build(BuildContext context) {
    final lesson = viewModel.selectedLesson;
    final lessonBlocks = _visibleLessonBlocks(lesson);
    final mastery = viewModel.lessonMasteryStatus(
      viewModel.selectedLessonIndex,
    );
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
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(40),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: KaiweLessonTypography.gap,
              children: [
                KaiweCourseText(
                  lesson.title,
                  style: KaiweLessonTypography.title,
                  inlineOnly: true,
                ),
                _LessonMasteryBanner(status: mastery),
                for (final block in lessonBlocks) ...[
                  _PlaygroundBlock(
                    block: block,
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
                    onChoiceSubmit: () => viewModel.submitMultipleChoice(block),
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
                if (viewModel.working && viewModel.feedbackBlockId == null) ...[
                  const LinearProgressIndicator(),
                ],
                if (viewModel.feedback != null &&
                    viewModel.feedbackBlockId == null) ...[
                  _TutorFeedback(message: viewModel.feedback!),
                ],
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.end,
                  children: [
                    KaiweActionButton(
                      label: mastery.understood ? 'Understood' : 'I understand',
                      enabled: !mastery.understood,
                      onTap: viewModel.markSelectedLessonUnderstood,
                    ),
                    FilledButton.icon(
                      onPressed: viewModel.selectedLessonReadyToAdvance
                          ? onAdvance
                          : null,
                      icon: const Icon(Icons.arrow_forward),
                      label: Text(
                        viewModel.selectedLessonIndex ==
                                viewModel.package.course.lessons.length - 1
                            ? 'Finish course'
                            : 'Next module',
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

class _LessonMasteryBanner extends StatelessWidget {
  const _LessonMasteryBanner({required this.status});

  final PlaygroundLessonMasteryStatus status;

  @override
  Widget build(BuildContext context) {
    final message = status.readyToAdvance
        ? 'Mastery reached. You can move to the next module.'
        : status.masteryReached
        ? 'Checks passed. Mark that you understand before moving on.'
        : status.totalChecks == 0
        ? 'Read the lesson, then mark that you understand.'
        : 'Complete the checks with enough correct answers to unlock the next module.';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: KaiweColors.greenSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            status.readyToAdvance ? Icons.check_circle : Icons.lock_clock,
            color: KaiweColors.deepGreen,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: KaiweColors.deepGreen, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _KaiweAiSupportSection extends StatelessWidget {
  const _KaiweAiSupportSection({
    required this.anchorKey,
    required this.viewModel,
  });

  final GlobalKey anchorKey;
  final PlaygroundViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return _StudentSection(
      anchorKey: anchorKey,
      title: 'Kaiwe AI help',
      child: Container(
        padding: const EdgeInsets.all(26),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: KaiweColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ask Kaiwe AI for help with this module.',
              style: TextStyle(fontSize: 20, height: 1.25),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ask for a simpler explanation, another example, or help reviewing a missed check.',
              style: TextStyle(color: KaiweColors.mutedInk, height: 1.5),
            ),
            const SizedBox(height: 18),
            _StatusPill(
              icon: Icons.forum_outlined,
              label:
                  '${viewModel.aiHelpInteractionsForLesson(viewModel.selectedLessonIndex)} saved help interactions',
            ),
          ],
        ),
      ),
    );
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
          return Material(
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
                    Icon(
                      unlocked ? Icons.lock_open : Icons.lock,
                      size: 17,
                      color: selected ? Colors.white : KaiweColors.ink,
                    ),
                    const SizedBox(width: 8),
                    KaiweCourseText(
                      '${index + 1}. ${lesson.title}',
                      inlineOnly: true,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? Colors.white : KaiweColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProgressSection extends StatelessWidget {
  const _ProgressSection({required this.anchorKey, required this.viewModel});

  final GlobalKey anchorKey;
  final PlaygroundViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final total = viewModel.package.course.lessons.length;
    return _StudentSection(
      anchorKey: anchorKey,
      title: 'Your progress',
      child: Container(
        padding: const EdgeInsets.all(30),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(34),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${viewModel.unlockedLessonCount} of $total lessons ready',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: viewModel.courseProgress),
            const SizedBox(height: 22),
            for (var index = 0; index < total; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(
                      viewModel.isLessonUnlocked(index)
                          ? Icons.check_circle
                          : Icons.lock,
                      color: viewModel.isLessonUnlocked(index)
                          ? KaiweColors.green
                          : KaiweColors.mutedInk,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: KaiweCourseText(
                        viewModel.package.course.lessons[index].title,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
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
        style: const TextStyle(color: KaiweColors.deepGreen, fontSize: 13),
      ),
    );
  }
}

class _PlaygroundBlock extends StatefulWidget {
  const _PlaygroundBlock({
    required this.block,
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
  final TextEditingController controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    return switch (block.type) {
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
      padding: const EdgeInsets.fromLTRB(40, 30, 40, 40),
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
            const Text(
              'Select all that apply.',
              style: TextStyle(color: KaiweColors.mutedInk),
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
                style: KaiweLessonTypography.body.copyWith(
                  height: 1.5,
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
            style: KaiweLessonTypography.body.copyWith(
              height: 1.5,
              color: KaiweColors.ink,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: 'Type your answer...',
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
                    style: KaiweLessonTypography.body.copyWith(
                      height: 1,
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
                        style: KaiweLessonTypography.body.copyWith(
                          fontWeight: FontWeight.w500,
                          height: 1.5,
                          color: ink,
                        ),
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
            padding: const EdgeInsets.fromLTRB(65, 10, 30, 6),
            child: Semantics(
              liveRegion: true,
              child: KaiweCourseText(
                note,
                style: KaiweLessonTypography.body.copyWith(
                  fontSize: 13.5,
                  height: 1.5,
                  letterSpacing: -.26,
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (done) const Icon(Icons.check, size: 18, color: Colors.white),
              Text(
                label,
                style: done
                    ? const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      )
                    : null,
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
          Icon(Icons.auto_awesome, size: 22, color: KaiweColors.ink),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message case final feedback?)
                  KaiweCourseText(
                    feedback,
                    style: const TextStyle(height: 1.55),
                  ),
                if (onStop != null && (message?.trim().isEmpty ?? true))
                  _CheckingIndicator(label: status ?? 'Checking your answer')
                else if (status case final detail? when detail.isNotEmpty)
                  Text(
                    detail,
                    style: const TextStyle(color: KaiweColors.mutedInk),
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

/// Shown inside a question while Kaiwe AI checks the student's answer.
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
              Text(
                label,
                style: KaiweLessonTypography.body.copyWith(height: 1.4),
              ),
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
/// AI-checked answers keep the Kaiwe AI feedback card.
bool _showsInlineFeedback(PlaygroundViewModel viewModel, LessonBlock block) =>
    block.type == LessonBlockType.multipleChoice &&
    viewModel.feedbackBlockId == block.id &&
    !viewModel.evaluating &&
    viewModel.feedbackStatus == null &&
    viewModel.feedbackRoute == null;
