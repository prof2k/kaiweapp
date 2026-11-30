import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:image/image.dart' as img;

import '../../ai/inference/inference_client.dart';
import '../../ai/services/course_generation_service.dart';
import '../../app/kaiwe_services.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../data/repositories/draft_editor_progress_store.dart';
import '../../domain/models/ai_edit_action.dart';
import '../../domain/models/course_revision.dart';
import '../../domain/models/course_draft.dart';
import '../../domain/models/ai_edit.dart';
import '../../domain/models/learn_asset.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/models/lesson_block.dart';
import '../../domain/models/tutor_goal.dart';
import '../../domain/services/learn_codec.dart';
import '../../domain/services/learn_document.dart';
import '../../domain/services/learn_id_normalizer.dart';
import '../../domain/services/learn_validator.dart';
import '../../shared/course_icons/course_icon_picker.dart';
import '../../shared/course_icons/course_icon_selector.dart';
import '../../shared/kaiwe_assets.dart';
import '../../shared/widgets/ask_kaiwe_ai.dart';
import '../../shared/widgets/inference_source_badge.dart';
import '../../shared/widgets/course_hero_header.dart';
import '../../shared/widgets/kaiwe_buttons.dart';
import '../../shared/widgets/kaiwe_course_text.dart';
import '../../shared/widgets/kaiwe_lesson_content.dart';
import '../../studio/models/draft_source_item.dart';
import '../../studio/models/studio_course.dart';

part '../widgets/draft_editor_workspaces.dart';
part '../widgets/course_revision_history.dart';
part '../widgets/draft_editor_steps.dart';
part '../widgets/draft_export_modal.dart';
part '../widgets/draft_lesson_cards.dart';
part '../widgets/draft_editor_controls.dart';
part '../widgets/block_editor.dart';
part '../widgets/studio_ai_editing.dart';

class DraftEditorScreen extends StatefulWidget {
  const DraftEditorScreen({
    required this.course,
    required this.package,
    this.initialEditMode = true,
    this.sourcePicker,
    this.imagePicker,
    this.audioPicker,
    super.key,
  });

  final StudioCourse course;
  final LearnPackage package;
  final bool initialEditMode;
  final DraftSourcePicker? sourcePicker;
  final DraftSourcePicker? imagePicker;
  final DraftSourcePicker? audioPicker;

  @override
  State<DraftEditorScreen> createState() => _DraftEditorScreenState();
}

class _DraftEditorScreenState extends State<DraftEditorScreen>
    with SingleTickerProviderStateMixin {
  late bool editMode;
  late final ScrollController _scrollController;
  late final AnimationController _topChromeController;
  bool _showTopChrome = true;
  double _lastScrollOffset = 0;
  late DraftEditorProgress _progress;
  bool _loadedProgress = false;
  String activeTab = 'overview';
  final _overviewKey = GlobalKey();
  final _modulesKey = GlobalKey();
  final _step1Key = GlobalKey();
  final _step2Key = GlobalKey();
  final _step3Key = GlobalKey();
  final _step4Key = GlobalKey();
  final _step5Key = GlobalKey();
  final _step6Key = GlobalKey();
  var _workspaceKey = GlobalKey<_EditWorkspaceState>();
  late LearnPackage package;
  String? exportPath;
  double _scrollOffset = 0;
  bool _suppressChromeReaction = false;
  int _anchorScrollRequestId = 0;
  static const _learnCodec = LearnCodec();
  _BlockEditorState? _aiEditor;
  KaiweAiEditTarget? _aiTarget;
  bool _showAi = false;
  int _aiFocusRequest = 0;
  static const courseEditorScrollSafePadding = 44.0;

  bool get _isSamplePackage =>
      package.manifest.status == LearnPackageStatus.sample;

  static const _previewTabs = [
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

  static const _editTabs = [
    CourseHeroTabData(
      id: 'step-1',
      label: '1. Add Content',
      icon: Icons.note_add_outlined,
    ),
    CourseHeroTabData(
      id: 'step-2',
      label: '2. Review Notes',
      icon: Icons.fact_check_outlined,
    ),
    CourseHeroTabData(
      id: 'step-3',
      label: '3. Objectives',
      icon: Icons.flag_outlined,
    ),
    CourseHeroTabData(
      id: 'step-4',
      label: '4. Modules',
      asset: KaiweAssets.modules,
    ),
    CourseHeroTabData(id: 'step-5', label: '5. Settings', icon: Icons.settings),
    CourseHeroTabData(
      id: 'step-6',
      label: '6. Publish',
      icon: Icons.inventory_2_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_handleScrollOffsetChanged);
    _topChromeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      value: 1,
    )..addListener(() => setState(() {}));
    package = LearnDocument.fromPackage(widget.package).toLearnPackage();
    editMode = widget.initialEditMode;
    _progress = DraftEditorProgress.initial(
      package.manifest.packageId,
    ).normalized(moduleCount: package.course.lessons.length);
    activeTab = editMode ? _stepTabId(_progress.currentStep) : 'overview';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadedProgress) return;
    final savedProgress = KaiweScope.of(context).draftEditorProgressStore
        .loadProgress(package.manifest.packageId)
        .normalized(moduleCount: package.course.lessons.length);
    _progress = savedProgress;
    activeTab = editMode ? _stepTabId(_progress.currentStep) : activeTab;
    _loadedProgress = true;
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScrollOffsetChanged);
    _scrollController.dispose();
    _topChromeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = editMode ? _editTabsForProgress : _previewTabs;
    return Scaffold(
      backgroundColor: KaiweColors.paper,
      body: LayoutBuilder(
        builder: (context, viewport) {
          final editor = _aiEditor;
          final target = _aiTarget;
          final hasPanel = editMode && editor != null && target != null;
          final showPanel = hasPanel && _showAi;
          final docked = viewport.maxWidth >= 900;
          final panelWidth = (viewport.maxWidth * .28).clamp(290.0, 370.0);
          final documentWidth = showPanel && docked
              ? viewport.maxWidth - panelWidth
              : viewport.maxWidth;
          final bodyRail = _heroContentRailFor(documentWidth);
          return Stack(
            children: [
              Positioned.fill(
                right: showPanel && docked ? panelWidth : 0,
                child: Stack(
                  children: [
                    NotificationListener<UserScrollNotification>(
                      onNotification: _handleUserScroll,
                      child: CustomScrollView(
                        controller: _scrollController,
                        slivers: [
                          SliverPersistentHeader(
                            pinned: true,
                            delegate: CourseHeroHeaderDelegate(
                              course: StudioCourse.fromLearnPackage(package),
                              editMode: editMode,
                              activeTab: activeTab,
                              tabs: tabs,
                              editProgress: editMode ? _progress : null,
                              moduleCount: package.course.lessons.length,
                              showTopChrome: _showTopChrome,
                              topChromeProgress: _topChromeController.value,
                              topChromeLayoutProgress:
                                  _topChromeController.value,
                              onBack: () => Navigator.of(context).maybePop(),
                              onToggleMode: _setMode,
                              onTabSelected: _selectTab,
                              onDelete: _confirmDeleteCourse,
                              onIconTap: _showCourseIconPicker,
                              onDownload: () => unawaited(_showExportModal()),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: Container(
                              color: KaiweColors.paper,
                              padding: EdgeInsets.fromLTRB(
                                bodyRail.left,
                                editMode ? 46 : 24,
                                (documentWidth - bodyRail.left - bodyRail.width)
                                    .clamp(0.0, double.infinity),
                                180,
                              ),
                              child: _buildWorkspace(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!_isSamplePackage && !showPanel)
                      Positioned(
                        right: 31,
                        bottom: 26,
                        child: SafeArea(
                          top: false,
                          child: KaiweRoundIconButton(
                            key: const ValueKey('course-revision-history'),
                            onTap: _showCourseRevisionHistory,
                            icon: Icons.history,
                            size: 48,
                            semanticLabel: 'Revision history',
                            tooltip: 'Revision history',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (hasPanel)
                Positioned(
                  top: docked ? 0 : MediaQuery.paddingOf(context).top + 12,
                  right: 0,
                  bottom: 0,
                  width: docked
                      ? panelWidth
                      : panelWidth.clamp(0.0, viewport.maxWidth * .94),
                  child: Offstage(
                    offstage: !showPanel,
                    child: TickerMode(
                      enabled: showPanel,
                      child: KaiweAiEditPanel(
                        key: ObjectKey(editor),
                        target: target,
                        focusRequest: _aiFocusRequest,
                        onDocumentUndo: editor._restoreFromHistory,
                        visible: showPanel,
                        allowCloud: () => KaiweScope.of(context)
                            .modelRuntimeSettingsRepository
                            .settings
                            .allowFirebaseCloudInference,
                        onSubmitted:
                            (
                              instruction,
                              audioPath,
                              token,
                              history,
                              onProgress,
                            ) => editor._ai.submit(
                              package,
                              target,
                              instruction,
                              audioPath,
                              token,
                              history,
                              onProgress,
                            ),
                        onWholeLesson: target.blockId == null
                            ? null
                            : () =>
                                  _openAi(editor, editor._ai.wholeLessonTarget),
                        onClose: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => _showAi = false);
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
  }

  Widget _buildWorkspace() {
    final workspace = editMode
        ? _EditWorkspace(
            key: _workspaceKey,
            package: package,
            exportPath: exportPath,
            progress: _progress,
            progressTop: _progressTop,
            imagePicker:
                widget.imagePicker ?? widget.sourcePicker ?? _pickImageSources,
            audioPicker: widget.audioPicker ?? _pickAudioSources,
            onPackageChanged: _replacePackage,
            onGenerateLessonPlan: _generateLessonPlan,
            onLessonPlanChanged: _rememberLessonPlan,
            onLessonPlanStatusChanged: _setLessonPlanStatus,
            onLessonPlanRecoveryStarted: _resetLessonPlanReview,
            onGenerateSubmodule: _generateSubmodule,
            onGeneratedLessonsChanged: _rememberGeneratedLessons,
            onLessonPlanReviewed: _moveToObjectivesStep,
            onStepChanged: _setStep,
            onStepCompleted: _completeStepAndAdvance,
            onModuleProgressChanged: _setModuleProgress,
            onOpenAi: _openAi,
            onShowAiBlock: _scrollToAiBlock,
            onEditorClosed: _closeAiFor,
            step1Key: _step1Key,
            step2Key: _step2Key,
            step3Key: _step3Key,
            step4Key: _step4Key,
            step5Key: _step5Key,
            step6Key: _step6Key,
          )
        : _PreviewWorkspace(
            package: package,
            overviewKey: _overviewKey,
            modulesKey: _modulesKey,
            onEditStep: _editFromPreview,
            readOnly: false,
          );
    return workspace;
  }

  bool _handleUserScroll(UserScrollNotification notification) {
    if (notification.direction != ScrollDirection.idle) {
      _aiEditor?._ai.stopAnimation();
    }
    final direction = notification.direction;
    final offset = notification.metrics.pixels;
    final heroCollapseComplete = _isHeroCollapseComplete(offset);
    final shouldShow = offset <= 8 || direction == ScrollDirection.forward;
    final shouldHide =
        heroCollapseComplete && direction == ScrollDirection.reverse;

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

    if (_suppressChromeReaction) return;

    final heroCollapseComplete = _isHeroCollapseComplete(offset);
    final shouldShow = offset <= 8 || delta < -3;
    final shouldHide = heroCollapseComplete && delta > 3;

    if (shouldShow != _showTopChrome && (shouldShow || shouldHide)) {
      _setTopChromeVisible(shouldShow);
    }
  }

  bool _isHeroCollapseComplete(double offset) {
    final collapseCompleteOffset =
        _expandedHeroHeight -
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

  Future<void> _flushDocumentEdits() async {
    await _workspaceKey.currentState?._documentEditor?._flushPendingEdits();
  }

  Future<void> _reloadRestoredWorkspace() async {
    setState(() {
      _progress = _progress.copyWith(generatedLessonsBySubmoduleId: const {});
      _workspaceKey = GlobalKey<_EditWorkspaceState>();
    });
    await KaiweScope.of(
      context,
    ).draftEditorProgressStore.saveProgress(_progress);
  }

  Future<void> _setMode(bool value) async {
    await _flushDocumentEdits();
    if (!mounted) return;
    setState(() {
      editMode = value;
      activeTab = editMode ? _stepTabId(_progress.currentStep) : 'overview';
    });
  }

  void _selectTab(String id) {
    if (editMode && id.startsWith('step-')) {
      final nextStep = int.tryParse(id.substring(5));
      if (nextStep == null) return;
      _setStep(nextStep);
      return;
    }
    setState(() => activeTab = id);
    final key = switch (id) {
      'overview' => _overviewKey,
      'modules' => _modulesKey,
      _ => null,
    };
    if (key != null) _scrollToAnchor(key, collapseTopUi: true);
  }

  void _editFromPreview(int step, {int? moduleIndex}) {
    final nextStep = step.clamp(1, 6);
    setState(() {
      editMode = true;
      activeTab = _stepTabId(nextStep);
    });
    _commitProgress(
      _progress.copyWith(
        currentStep: nextStep,
        maxUnlockedStep: _progress.maxUnlockedStep < nextStep
            ? nextStep
            : _progress.maxUnlockedStep,
        activeModuleIndex: moduleIndex ?? _progress.activeModuleIndex,
      ),
    );
    _scrollToStep(nextStep, collapseTopUi: true);
  }

  Future<void> _setStep(int value) async {
    if (!_isStepClickable(value)) return;
    await _flushDocumentEdits();
    if (!mounted) return;
    final nextStep = value.clamp(1, _progress.maxUnlockedStep);
    _commitProgress(_progress.copyWith(currentStep: nextStep));
    _scrollToStep(nextStep, collapseTopUi: true);
  }

  Future<void> _completeStepAndAdvance() async {
    final completedStep = _progress.currentStep;
    if (completedStep >= 6) {
      final exported = await _showExportModal();
      if (exported) {
        _commitProgress(
          _progress.copyWith(completedSteps: {..._progress.completedSteps, 6}),
        );
      }
      return;
    }
    final nextStep = (completedStep + 1).clamp(1, 6);
    _commitProgress(
      _progress.copyWith(
        currentStep: nextStep,
        maxUnlockedStep: _progress.maxUnlockedStep < nextStep
            ? nextStep
            : _progress.maxUnlockedStep,
        completedSteps: {..._progress.completedSteps, completedStep},
      ),
    );
    _scrollToStep(nextStep, collapseTopUi: true);
  }

  void _setModuleProgress({
    required int activeModuleIndex,
    required int completedModuleCount,
    required bool completedAllModules,
  }) {
    final completedSteps = {..._progress.completedSteps};
    if (completedAllModules) completedSteps.add(4);
    _commitProgress(
      _progress.copyWith(
        activeModuleIndex: activeModuleIndex,
        completedModuleCount: completedModuleCount,
        completedSteps: completedSteps,
      ),
    );
  }

  Future<void> _moveToObjectivesStep() async {
    final completedSteps = {..._progress.completedSteps}
      ..add(2)
      ..removeWhere((step) => step >= 3);
    _commitProgress(
      _progress.copyWith(
        currentStep: 3,
        maxUnlockedStep: 3,
        completedSteps: completedSteps,
        activeModuleIndex: 0,
        completedModuleCount: 0,
        lessonPlanJson: const {},
        lessonPlanStatus: DraftLessonPlanStatus.none,
      ),
    );
    _scrollToStep(3, collapseTopUi: true);
  }

  void _resetLessonPlanReview() {
    final completedSteps = {..._progress.completedSteps}
      ..removeWhere((step) => step >= 2);
    _commitProgress(
      _progress.copyWith(
        currentStep: 2,
        maxUnlockedStep: 2,
        completedSteps: completedSteps,
        activeModuleIndex: 0,
        completedModuleCount: 0,
      ),
    );
  }

  bool _isStepClickable(int value) {
    return value >= 1 && value <= _progress.maxUnlockedStep;
  }

  void _commitProgress(DraftEditorProgress progress) {
    final normalized = progress.normalized(
      moduleCount: package.course.lessons.length,
    );
    setState(() {
      _progress = normalized;
      activeTab = editMode ? _stepTabId(_progress.currentStep) : activeTab;
    });
    KaiweScope.of(context).draftEditorProgressStore.saveProgress(normalized);
  }

  Future<void> _rememberLessonPlan(CourseLessonPlan lessonPlan) async {
    final nextProgress = _progress
        .copyWith(
          lessonPlanJson: Map<String, dynamic>.from(lessonPlan.json),
          lessonPlanStatus: DraftLessonPlanStatus.ready,
        )
        .normalized(moduleCount: package.course.lessons.length);
    setState(() {
      _progress = nextProgress;
      activeTab = editMode ? _stepTabId(_progress.currentStep) : activeTab;
    });
    await KaiweScope.of(
      context,
    ).draftEditorProgressStore.saveProgress(nextProgress);
  }

  Future<void> _rememberGeneratedLessons(
    Map<String, Map<String, dynamic>> generatedLessonsBySubmoduleId,
  ) async {
    final nextProgress = _progress
        .copyWith(generatedLessonsBySubmoduleId: generatedLessonsBySubmoduleId)
        .normalized(moduleCount: package.course.lessons.length);
    setState(() => _progress = nextProgress);
    await KaiweScope.of(
      context,
    ).draftEditorProgressStore.saveProgress(nextProgress);
  }

  Future<void> _setLessonPlanStatus(DraftLessonPlanStatus status) async {
    final nextProgress = _progress
        .copyWith(
          lessonPlanJson: status == DraftLessonPlanStatus.ready
              ? _progress.lessonPlanJson
              : const {},
          lessonPlanStatus: status,
        )
        .normalized(moduleCount: package.course.lessons.length);
    setState(() {
      _progress = nextProgress;
      activeTab = editMode ? _stepTabId(_progress.currentStep) : activeTab;
    });
    await KaiweScope.of(
      context,
    ).draftEditorProgressStore.saveProgress(nextProgress);
  }

  void _scrollToStep(int nextStep, {bool collapseTopUi = false}) {
    final key = switch (nextStep) {
      1 => _step1Key,
      2 => _step2Key,
      3 => _step3Key,
      4 => _step4Key,
      5 => _step5Key,
      _ => _step6Key,
    };
    _scrollToAnchor(key, collapseTopUi: collapseTopUi);
  }

  void _scrollToAnchor(GlobalKey key, {bool collapseTopUi = false}) {
    final requestId = ++_anchorScrollRequestId;
    unawaited(
      _scrollToAnchorAfterLayout(
        key,
        requestId: requestId,
        collapseTopUi: collapseTopUi,
      ),
    );
  }

  Future<void> _scrollToAiBlock(GlobalKey key) async {
    final request = ++_anchorScrollRequestId;
    await _scrollToAnchorAfterLayout(
      key,
      requestId: request,
      collapseTopUi: true,
    );
  }

  Future<void> _scrollToAnchorAfterLayout(
    GlobalKey key, {
    required int requestId,
    required bool collapseTopUi,
  }) async {
    if (collapseTopUi) {
      await _collapseTopUiForNavSelection();
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || requestId != _anchorScrollRequestId) return;
    await _performAnchorScroll(key, requestId);
  }

  Future<void> _performAnchorScroll(GlobalKey key, int requestId) async {
    final targetContext = key.currentContext;
    if (targetContext == null) return;
    final targetRenderObject = targetContext.findRenderObject();
    var viewport = RenderAbstractViewport.maybeOf(targetRenderObject);
    // Document blocks live inside a shrink-wrapped, non-scrolling reorder
    // list. Reveal them in the enclosing Studio scroll viewport.
    while (viewport is RenderShrinkWrappingViewport) {
      viewport = RenderAbstractViewport.maybeOf(viewport.parent);
    }
    if (targetRenderObject == null ||
        viewport == null ||
        !_scrollController.hasClients) {
      return;
    }

    _suppressChromeReaction = true;
    final targetOffset =
        viewport.getOffsetToReveal(targetRenderObject, 0).offset -
        _scrollTargetClearance();
    final position = _scrollController.position;
    final offset = targetOffset.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _scrollController.jumpTo(offset);
    } else {
      await _scrollController.animateTo(
        offset,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && requestId == _anchorScrollRequestId) {
        _suppressChromeReaction = false;
      }
    });
  }

  double _scrollTargetClearance() {
    final topChromeProgress = editMode
        ? _topChromeController.value.clamp(0.0, 1.0)
        : 0.0;
    final pinnedHeaderHeight =
        CourseHeroHeader.collapsedHeroHeight +
        CourseHeroHeader.topChromeHeight * topChromeProgress;
    return pinnedHeaderHeight + courseEditorScrollSafePadding;
  }

  Future<void> _collapseTopUiForNavSelection() async {
    if (_showTopChrome) {
      setState(() => _showTopChrome = false);
    }
    if (_topChromeController.value <= 0) return;
    try {
      await _topChromeController.reverse().orCancel;
    } on TickerCanceled {
      return;
    }
  }

  double get _progressTop {
    if (!editMode) return 0;
    final headerTravel =
        _expandedHeroHeight - CourseHeroHeader.collapsedHeroHeight;
    return (_scrollOffset - headerTravel + 44).clamp(0.0, double.infinity);
  }

  double get _expandedHeroHeight {
    return CourseHeroHeader.expandedHeightFor(
      course: StudioCourse.fromLearnPackage(package),
      editMode: editMode,
    );
  }

  ({double left, double width}) _heroContentRailFor(double maxWidth) {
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
    final left = mainContentLeft.clamp(
      contentHorizontalPadding + backButtonSize + backButtonGap,
      double.infinity,
    );
    final right = mainContentLeft + mainContentWidth;
    return (left: left, width: (right - left).clamp(0.0, double.infinity));
  }

  void _openAi(_BlockEditorState editor, KaiweAiEditTarget target) {
    setState(() {
      _aiEditor = editor;
      _aiTarget = target;
      _showAi = true;
      _aiFocusRequest++;
    });
  }

  void _closeAiFor(_BlockEditorState editor) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(editor, _aiEditor)) return;
      setState(() {
        _showAi = false;
        _aiEditor = null;
        _aiTarget = null;
      });
    });
  }

  Future<bool> _showExportModal() async {
    final exported = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        return _CourseExportModal(
          courseTitle: package.course.title,
          onExportLearn: _exportLearnPackage,
          onExportPdf: _exportPdfPackage,
          onOpenLocation: _openExportLocation,
        );
      },
    );
    return exported ?? false;
  }

  Future<LearnPackage> _packageReadyForExport() async {
    await _flushDocumentEdits();
    final repairedPackage = _recoverGeneratedLessons(package);
    if (_learnCodec.encodeCourse(repairedPackage.course) ==
        _learnCodec.encodeCourse(package.course)) {
      return package;
    }
    await _saveCourseMutation(
      repairedPackage,
      revisionSummary: 'Recovered generated lessons before export',
    );
    return package;
  }

  LearnPackage _recoverGeneratedLessons(LearnPackage sourcePackage) {
    final checkpointJson = _progress.generatedLessonsBySubmoduleId;
    if (checkpointJson.isEmpty) return sourcePackage;

    final checkpointLessons = <String, LessonDraft>{};
    for (final entry in checkpointJson.entries) {
      try {
        checkpointLessons[entry.key] = LessonDraft.fromJson(entry.value);
      } catch (_) {
        // Leave one corrupt checkpoint out so validation can describe any
        // remaining incomplete course data.
      }
    }
    if (checkpointLessons.isEmpty) return sourcePackage;

    final persistedLessons = sourcePackage.course.lessons;
    final plannedSubmodules = _plannedSubmodulesForRecovery();
    final recovered = <LessonDraft>[];
    final usedIds = <String>{};
    final usedTitles = <String>{};

    void addLesson(LessonDraft? lesson) {
      if (lesson == null) return;
      final normalizedTitle = lesson.title.trim().toLowerCase();
      if (usedIds.contains(lesson.id) ||
          (normalizedTitle.isNotEmpty &&
              usedTitles.contains(normalizedTitle))) {
        return;
      }
      recovered.add(lesson);
      usedIds.add(lesson.id);
      if (normalizedTitle.isNotEmpty) usedTitles.add(normalizedTitle);
    }

    LessonDraft? persistedLessonWhere(bool Function(LessonDraft) matches) {
      for (final lesson in persistedLessons) {
        if (matches(lesson)) return lesson;
      }
      return null;
    }

    for (var index = 0; index < plannedSubmodules.length; index++) {
      final submodule = plannedSubmodules[index];
      final rawId = (submodule['id'] as String? ?? '').trim();
      final checkpointId = rawId.isEmpty ? 'submodule-${index + 1}' : rawId;
      final title = (submodule['title'] as String? ?? '').trim().toLowerCase();
      LessonDraft? lesson = checkpointLessons[checkpointId];
      lesson ??= persistedLessonWhere(
        (candidate) => candidate.id == checkpointId,
      );
      if (lesson == null && title.isNotEmpty) {
        lesson = persistedLessonWhere(
          (candidate) => candidate.title.trim().toLowerCase() == title,
        );
      }
      if (lesson == null && index < persistedLessons.length) {
        lesson = persistedLessons[index];
      }
      addLesson(lesson);
    }

    for (final lesson in checkpointLessons.values) {
      addLesson(lesson);
    }
    for (final lesson in persistedLessons) {
      addLesson(lesson);
    }
    if (recovered.isEmpty) return sourcePackage;

    return sourcePackage.copyWith(
      course: sourcePackage.course.copyWith(lessons: recovered),
    );
  }

  List<Map<String, dynamic>> _plannedSubmodulesForRecovery() {
    if (_progress.lessonPlanJson.isEmpty) return const [];
    try {
      return CourseLessonPlan(json: _progress.lessonPlanJson).submodules;
    } catch (_) {
      return const [];
    }
  }

  Future<String?> _exportLearnPackage() async {
    final services = KaiweScope.of(context);
    final sourcePackage = await _packageReadyForExport();
    final exportStatus =
        sourcePackage.manifest.status == LearnPackageStatus.sample
        ? LearnPackageStatus.sample
        : LearnPackageStatus.published;
    final publishedPackage = LearnDocument.fromPackage(
      sourcePackage.copyWith(
        manifest: sourcePackage.manifest.copyWith(status: exportStatus),
      ),
    ).toLearnPackage();
    final validation = const LearnValidator().validate(
      publishedPackage,
      level: LearnValidationLevel.export,
    );
    if (!validation.isValid) {
      throw Exception(validation.issues.map((i) => i.message).join(' '));
    }
    final path = await services.fileService.exportPackage(publishedPackage);
    if (path == null) return null;
    await services.repository.savePackage(publishedPackage);
    services.repository.rememberExportPath(path);
    if (!mounted) return path;
    setState(() {
      package = publishedPackage;
      exportPath = path;
    });
    return path;
  }

  Future<String?> _exportPdfPackage() async {
    final services = KaiweScope.of(context);
    final sourcePackage = await _packageReadyForExport();
    final normalizedPackage = LearnDocument.fromPackage(
      sourcePackage,
    ).toLearnPackage();
    final validation = const LearnValidator().validate(
      normalizedPackage,
      level: LearnValidationLevel.preview,
    );
    if (!validation.isValid) {
      throw Exception(validation.issues.map((i) => i.message).join(' '));
    }
    return services.fileService.exportPdf(normalizedPackage);
  }

  Future<void> _openExportLocation(String path) async {
    await KaiweScope.of(context).fileService.openLocation(path);
  }

  Future<List<DraftSourceItem>> _pickImageSources() async {
    final result = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (result == null) return const [];
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final sources = <DraftSourceItem>[];
    for (var index = 0; index < result.files.length; index++) {
      final file = result.files[index];
      final extension = file.extension?.toLowerCase() ?? '';
      if (!const {'jpg', 'jpeg', 'png'}.contains(extension)) continue;
      final originalBytes = file.bytes ?? await file.xFile.readAsBytes();
      final bytes = await _compressImageSource(originalBytes);
      sources.add(
        DraftSourceItem(
          id: 'image-$stamp-$index',
          kind: DraftSourceKind.image,
          name: _jpegSourceName(file.name),
          byteCount: bytes.length,
          bytes: bytes,
        ),
      );
    }
    return sources;
  }

  Future<List<DraftSourceItem>> _pickAudioSources() async {
    final result = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['wav', 'mp3', 'm4a', 'aac'],
      withData: true,
    );
    if (result == null) return const [];
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final sources = <DraftSourceItem>[];
    for (var index = 0; index < result.files.length; index++) {
      final file = result.files[index];
      final extension = file.extension?.toLowerCase() ?? '';
      if (!const {'wav', 'mp3', 'm4a', 'aac'}.contains(extension)) continue;
      final bytes = file.bytes ?? await file.xFile.readAsBytes();
      if (bytes.isEmpty) continue;
      sources.add(
        DraftSourceItem(
          id: 'audio-$stamp-$index',
          kind: DraftSourceKind.audio,
          name: file.name,
          byteCount: bytes.length,
          bytes: bytes,
        ),
      );
    }
    return sources;
  }

  Future<void> _confirmDeleteCourse() async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          _DeleteCourseDialog(title: package.course.title),
    );
    if (!(shouldDelete ?? false)) return;
    if (!mounted) return;

    final services = KaiweScope.of(context);
    await services.repository.deletePackage(package.manifest.packageId);
    await services.courseRevisionRepository.deleteHistory(
      packageId: package.manifest.packageId,
      courseId: package.course.id,
    );
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _replacePackage(LearnPackage nextPackage) async {
    await _saveCourseMutation(nextPackage);
  }

  Future<void> _saveCourseMutation(
    LearnPackage nextPackage, {
    String? revisionSummary,
  }) async {
    final services = KaiweScope.of(context);
    final previous = package;
    final candidate = CourseIconSelector.applyAutomaticSelection(nextPackage);
    var normalized = LearnDocument.fromPackage(candidate).toLearnPackage();
    if (_learnCodec.encodeCourse(normalized.course) ==
        _learnCodec.encodeCourse(previous.course)) {
      return;
    }
    if (previous.manifest.status == LearnPackageStatus.sample) {
      normalized = normalized.copyWith(
        manifest: normalized.manifest.copyWith(
          status: LearnPackageStatus.draft,
        ),
      );
    }
    await services.repository.savePackage(normalized);
    try {
      await services.courseRevisionRepository.recordMutation(
        previous: previous,
        next: normalized,
        summary: revisionSummary,
      );
    } catch (revisionError) {
      try {
        await services.repository.savePackage(previous);
      } catch (rollbackError) {
        throw StateError(
          'Course revision could not be saved, and restoring the previous '
          'course also failed. Revision error: $revisionError. Rollback '
          'error: $rollbackError.',
        );
      }
      rethrow;
    }
    if (!mounted) return;
    final nextProgress = _progress.normalized(
      moduleCount: normalized.course.lessons.length,
    );
    setState(() {
      package = normalized;
      _progress = nextProgress;
    });
    services.draftEditorProgressStore.saveProgress(nextProgress);
  }

  Future<void> _showCourseIconPicker() async {
    if (!editMode) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => CourseIconPicker(
        selectedIconId: package.course.iconId,
        onSelected: (icon) {
          final selection = CourseIconSelector.fromIcon(
            icon,
            manualOverride: true,
          );
          final nextPackage = package.copyWith(
            course: CourseIconSelector.applySelection(
              package.course,
              selection,
              manualOverride: true,
            ),
          );
          unawaited(_replacePackage(nextPackage));
        },
      ),
    );
  }

  Stream<CourseLessonPlanStreamUpdate> _generateLessonPlan(
    String sourceMaterial,
    List<InferenceAttachment> sourceAttachments,
  ) {
    final services = KaiweScope.of(context);
    return services.generationService.streamLessonPlan(
      title: package.course.title,
      subject: package.course.subject,
      grade: package.course.grade,
      curriculum: package.course.curriculum,
      sourceMaterial: sourceMaterial,
      sourceAttachments: sourceAttachments,
    );
  }

  Stream<SubmoduleGenerationStreamUpdate> _generateSubmodule({
    required CourseLessonPlan lessonPlan,
    required Map<String, dynamic> submodule,
  }) {
    final services = KaiweScope.of(context);
    return services.generationService.streamSubmodule(
      lessonPlanJson: const JsonEncoder.withIndent(
        '  ',
      ).convert(lessonPlan.json),
      submoduleJson: submodule,
    );
  }

  String _stepTabId(int value) => 'step-${value.clamp(1, 6)}';

  List<CourseHeroTabData> get _editTabsForProgress {
    return [
      for (var index = 0; index < _editTabs.length; index++)
        _editTabs[index].copyWith(
          enabled: index + 1 <= _progress.maxUnlockedStep,
          completed: _progress.completedSteps.contains(index + 1),
        ),
    ];
  }

  Future<Uint8List> _compressImageSource(Uint8List bytes) async {
    final image = img.decodeImage(bytes);
    if (image == null) return bytes;
    final largestSide = image.width > image.height ? image.width : image.height;
    final resized = largestSide > 1000
        ? img.copyResize(
            image,
            width: image.width >= image.height ? 1000 : null,
            height: image.height > image.width ? 1000 : null,
            interpolation: img.Interpolation.average,
          )
        : image;
    return Uint8List.fromList(img.encodeJpg(resized, quality: 75));
  }

  String _jpegSourceName(String name) {
    final base = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return '$base.jpg';
  }
}
