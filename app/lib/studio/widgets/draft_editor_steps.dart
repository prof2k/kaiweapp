part of '../screens/draft_editor_screen.dart';

class _ObjectivesStep extends StatefulWidget {
  const _ObjectivesStep({
    required this.package,
    required this.onPackageChanged,
    required this.onNext,
  });

  final LearnPackage package;
  final Future<void> Function(LearnPackage package) onPackageChanged;
  final VoidCallback onNext;

  @override
  State<_ObjectivesStep> createState() => _ObjectivesStepState();
}

class _ObjectivesStepState extends State<_ObjectivesStep> {
  late final TextEditingController _objectivesController;
  late final List<TextEditingController> _goalControllers;
  late final List<FocusNode> _goalFocusNodes;
  bool _pruneQueued = false;

  @override
  void initState() {
    super.initState();
    _objectivesController = TextEditingController(
      text:
          'By the end of the lesson, pupils should be able to:\n\n${widget.package.course.objectives.map((objective) => '- $objective').join('\n')}',
    );
    _goalControllers = [
      for (final goal in widget.package.course.tutorGoals)
        TextEditingController(text: goal.description),
      TextEditingController(),
    ];
    _goalFocusNodes = [
      for (var index = 0; index < _goalControllers.length; index++)
        _createGoalFocusNode(),
    ];
    for (final controller in _goalControllers) {
      controller.addListener(_syncGoalRows);
    }
  }

  @override
  void dispose() {
    _objectivesController.dispose();
    for (final controller in _goalControllers) {
      controller.dispose();
    }
    for (final node in _goalFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'Objectives and Goals',
      eyebrow: 'Define the objectives of this course.',
      onNext: _saveAndContinue,
      child: Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Objectives', style: TextStyle(fontSize: 22)),
                      const SizedBox(height: 34),
                      _ObjectivesTextBox(controller: _objectivesController),
                    ],
                  ),
                ),
                const SizedBox(width: 42),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5F5EA),
                      borderRadius: BorderRadius.circular(40),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Goals', style: TextStyle(fontSize: 22)),
                        const SizedBox(height: 28),
                        for (
                          var index = 0;
                          index < _goalControllers.length;
                          index++
                        )
                          _GoalRow(
                            controller: _goalControllers[index],
                            focusNode: _goalFocusNodes[index],
                            placeholder: index == _goalControllers.length - 1
                                ? 'Add a new goal'
                                : null,
                            onCheckTap: () => _handleGoalCheckTap(index),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveAndContinue() async {
    _pruneExtraEmptyGoals();
    final objectives = _objectivesController.text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim().replaceFirst(RegExp(r'^[-•]\s*'), ''))
        .where(
          (text) =>
              text.isNotEmpty &&
              !text.toLowerCase().startsWith('by the end of the lesson'),
        )
        .toList(growable: false);
    final goalTexts = _goalControllers
        .map((controller) => controller.text.trim())
        .where((text) => text.isNotEmpty)
        .toList(growable: false);
    final goals = [
      for (var index = 0; index < goalTexts.length; index++)
        TutorGoal(
          id: 'goal-${index + 1}',
          description: goalTexts[index],
          successCriteria: goalTexts[index],
        ),
    ];
    final nextPackage = widget.package.copyWith(
      course: widget.package.course.copyWith(
        objectives: objectives.isEmpty
            ? widget.package.course.objectives
            : objectives,
        tutorGoals: goals.isEmpty ? widget.package.course.tutorGoals : goals,
      ),
    );
    await widget.onPackageChanged(nextPackage);
    widget.onNext();
  }

  FocusNode _createGoalFocusNode() {
    final node = FocusNode();
    node.addListener(() {
      if (!node.hasFocus && mounted) _schedulePruneExtraEmptyGoals();
    });
    return node;
  }

  void _syncGoalRows() {
    if (!mounted || _goalControllers.isEmpty) return;
    if (_goalControllers.last.text.trim().isEmpty) return;
    setState(() {
      final controller = TextEditingController()..addListener(_syncGoalRows);
      _goalControllers.add(controller);
      _goalFocusNodes.add(_createGoalFocusNode());
    });
  }

  void _pruneExtraEmptyGoals() {
    _pruneQueued = false;
    final emptyIndexes = <int>[];
    for (var index = 0; index < _goalControllers.length; index++) {
      if (_goalControllers[index].text.trim().isEmpty) emptyIndexes.add(index);
    }
    if (emptyIndexes.length <= 1) return;
    setState(() {
      for (var i = emptyIndexes.length - 2; i >= 0; i--) {
        final index = emptyIndexes[i];
        _goalControllers.removeAt(index).dispose();
        _goalFocusNodes.removeAt(index).dispose();
      }
    });
  }

  void _schedulePruneExtraEmptyGoals() {
    if (_pruneQueued) return;
    _pruneQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pruneExtraEmptyGoals();
    });
  }

  void _handleGoalCheckTap(int index) {
    if (index >= _goalControllers.length) return;
    if (_goalControllers[index].text.trim().isEmpty) {
      _goalFocusNodes[index].requestFocus();
      return;
    }
    setState(() {
      _goalControllers.removeAt(index).dispose();
      _goalFocusNodes.removeAt(index).dispose();
      if (_goalControllers.isEmpty ||
          _goalControllers.last.text.trim().isNotEmpty) {
        final controller = TextEditingController()..addListener(_syncGoalRows);
        _goalControllers.add(controller);
        _goalFocusNodes.add(_createGoalFocusNode());
      }
    });
  }
}

class _SubmodulesStep extends StatefulWidget {
  const _SubmodulesStep({
    super.key,
    required this.package,
    required this.lessonPlan,
    required this.activeModuleIndex,
    required this.completedModuleCount,
    required this.generatedLessonsBySubmoduleId,
    required this.onPackageChanged,
    required this.onGenerateSubmodule,
    required this.onGeneratedLessonsChanged,
    required this.onReturnToLessonPlan,
    required this.onNext,
    required this.onModuleProgressChanged,
    required this.onOpenAi,
    required this.onShowAiBlock,
    required this.onEditorClosed,
  });

  final LearnPackage package;
  final CourseLessonPlan? lessonPlan;
  final int activeModuleIndex;
  final int completedModuleCount;
  final Map<String, Map<String, dynamic>> generatedLessonsBySubmoduleId;
  final Future<void> Function(LearnPackage package) onPackageChanged;
  final Stream<SubmoduleGenerationStreamUpdate> Function({
    required CourseLessonPlan lessonPlan,
    required Map<String, dynamic> submodule,
  })
  onGenerateSubmodule;
  final Future<void> Function(
    Map<String, Map<String, dynamic>> generatedLessonsBySubmoduleId,
  )
  onGeneratedLessonsChanged;
  final VoidCallback onReturnToLessonPlan;
  final VoidCallback onNext;
  final void Function({
    required int activeModuleIndex,
    required int completedModuleCount,
    required bool completedAllModules,
  })
  onModuleProgressChanged;
  final _OpenStudioAi onOpenAi;
  final _ShowStudioAiBlock onShowAiBlock;
  final ValueChanged<_BlockEditorState> onEditorClosed;
  @override
  State<_SubmodulesStep> createState() => _SubmodulesStepState();
}

class _SubmodulesStepState extends State<_SubmodulesStep> {
  bool _building = false;
  bool _buildRequested = false;
  int? _expandedIndex;
  final Set<int> _buildingIndexes = {};
  final Map<int, String> _moduleErrors = {};
  final Map<int, SubmoduleGenerationStreamUpdate> _moduleUpdates = {};
  final Map<int, DateTime> _lastModuleUiUpdates = {};
  List<Map<String, dynamic>> _plannedSubmodules = const [];
  List<LessonDraft?> _generatedLessons = const [];
  Future<void> _persistenceQueue = Future.value();
  GlobalKey<_BlockEditorState> _lessonEditorKey = GlobalKey();
  String? _editorLessonId;

  _BlockEditorState? get _documentEditor => _lessonEditorKey.currentState;

  Future<void> _flushLessonEdits() async {
    await _documentEditor?._flushPendingEdits();
  }

  @override
  void initState() {
    super.initState();
    if (widget.package.course.lessons.isNotEmpty) {
      _expandedIndex = widget.activeModuleIndex
          .clamp(0, widget.package.course.lessons.length - 1)
          .toInt();
    }
    _scheduleAutoBuild();
  }

  @override
  void didUpdateWidget(covariant _SubmodulesStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncGeneratedLessonsFromPackage();
    if (oldWidget.activeModuleIndex != widget.activeModuleIndex &&
        widget.package.course.lessons.isNotEmpty) {
      _expandedIndex = widget.activeModuleIndex
          .clamp(0, widget.package.course.lessons.length - 1)
          .toInt();
    }
    _scheduleAutoBuild();
  }

  void _scheduleAutoBuild() {
    final plannedCount = widget.lessonPlan?.submodules.length ?? 0;
    if (_buildRequested ||
        _building ||
        widget.lessonPlan == null ||
        plannedCount == 0 ||
        !_currentGeneratedLessons(plannedCount).contains(null)) {
      return;
    }
    _buildRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startBuildModules();
    });
  }

  @override
  Widget build(BuildContext context) {
    final plannedSubmodules = _currentSubmodules;
    final generatedLessons = _currentGeneratedLessons(plannedSubmodules.length);
    if (plannedSubmodules.isEmpty) {
      return _StepScaffold(
        title: 'Modules',
        eyebrow: 'The reviewed lesson plan is needed before modules can begin.',
        onNext: _startBuildModules,
        showNextButton: false,
        child: _ModulesStartingStep(
          lessonPlan: widget.lessonPlan,
          onReturnToLessonPlan: widget.onReturnToLessonPlan,
        ),
      );
    }
    final completedCount = widget.completedModuleCount
        .clamp(0, plannedSubmodules.length)
        .toInt();
    final allGenerated =
        !_building &&
        generatedLessons.length == plannedSubmodules.length &&
        generatedLessons.every((lesson) => lesson != null);
    return _StepScaffold(
      title: 'Modules',
      eyebrow: 'Work on course content',
      showNextButton: false,
      onNext: _completeModules,
      child: Column(
        children: [
          if (_building) ...[
            _ModuleBuildOverview(
              total: plannedSubmodules.length,
              ready: generatedLessons.whereType<LessonDraft>().length,
              active: _buildingIndexes.length,
              failed: _moduleErrors.length,
              concurrencyLimit:
                  _submoduleGenerationPolicy.maxConcurrentSubmodules,
            ),
            const SizedBox(height: 18),
          ],
          for (var index = 0; index < plannedSubmodules.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 25),
              child: _moduleCard(
                index: index,
                lesson: generatedLessons[index],
                title:
                    generatedLessons[index]?.title ??
                    plannedSubmodules[index]['title'] as String? ??
                    'Lesson ${index + 1}',
                completedCount: completedCount,
                errorText: _moduleErrors[index],
                generationUpdate: _moduleUpdates[index],
              ),
            ),
          if (allGenerated && completedCount >= plannedSubmodules.length)
            _StepNextButton(label: 'Continue', onTap: _completeModules),
        ],
      ),
    );
  }

  Widget _moduleCard({
    required int index,
    required LessonDraft? lesson,
    required String title,
    required int completedCount,
    required SubmoduleGenerationStreamUpdate? generationUpdate,
    String? errorText,
  }) {
    final isGenerating = _buildingIndexes.contains(index);
    if (_building || isGenerating || errorText != null) {
      return _ModuleGenerationCard(
        key: ValueKey('module-generation-card:$index'),
        index: index,
        title: title,
        update: generationUpdate,
        ready: lesson != null,
        errorText: errorText,
        onRetry: !_building && !isGenerating && errorText != null
            ? () => _retryModule(index)
            : null,
      );
    }
    if (lesson == null) {
      return _LessonSummaryCard(
        title: title,
        lesson: 'Lesson ${index + 1}',
        compact: true,
        complete: false,
        errorText: errorText == null
            ? null
            : 'Generation failed. Retry this module.',
        onReview: () => _retryModule(index),
      );
    }
    if (_expandedIndex == index) {
      if (_editorLessonId != lesson.id) {
        _editorLessonId = lesson.id;
        _lessonEditorKey = GlobalKey();
      }
      return Column(
        children: [
          if (generationUpdate?.route case final route?)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: InferenceSourceBadge(route: route),
              ),
            ),
          _BlockEditor(
            key: _lessonEditorKey,
            lesson: lesson,
            onSaved: (nextLesson) => _saveLesson(index, nextLesson),
            onOpenAi: widget.onOpenAi,
            onShowAiBlock: widget.onShowAiBlock,
            onEditorClosed: widget.onEditorClosed,
          ),
          const SizedBox(height: 24),
          if (index < completedCount)
            _StepNextButton(
              label: 'Next Lesson',
              onTap: () => _openNextGeneratedLesson(index),
            )
          else
            _StepNextButton(
              label: index == _currentSubmodules.length - 1
                  ? 'Complete Modules'
                  : 'Next Lesson',
              onTap: () => _completeActiveModule(index),
            ),
        ],
      );
    }
    return _LessonSummaryCard(
      title: title,
      route: generationUpdate?.route,
      lesson: 'Lesson ${index + 1}',
      compact: true,
      complete: index < completedCount,
      reviewKey: ValueKey('module-review:$index'),
      onReview: () => _openModuleForReview(index),
    );
  }

  Future<void> _openModuleForReview(int index) async {
    await _flushLessonEdits();
    if (!mounted) return;
    setState(() => _expandedIndex = index);
    widget.onModuleProgressChanged(
      activeModuleIndex: index,
      completedModuleCount: widget.completedModuleCount,
      completedAllModules:
          widget.completedModuleCount >= _currentSubmodules.length,
    );
  }

  Future<void> _startBuildModules() async {
    final plan = widget.lessonPlan;
    if (_building || plan == null) {
      return;
    }
    final editedPlan = plan.withCourseEdits(widget.package.course);
    final submodules = editedPlan.submodules;
    if (submodules.isEmpty) return;
    final generated = _currentGeneratedLessons(submodules.length);
    final pendingIndexes = [
      for (var index = 0; index < generated.length; index++)
        if (generated[index] == null) index,
    ];
    if (pendingIndexes.isEmpty) return;

    setState(() {
      _building = true;
      _plannedSubmodules = submodules;
      _generatedLessons = [...generated];
      _expandedIndex = null;
      _buildingIndexes.clear();
      for (final index in pendingIndexes) {
        _moduleErrors.remove(index);
        _moduleUpdates[index] = const SubmoduleGenerationStreamUpdate(
          rawText: '',
          previewText: '',
          stage: SubmoduleGenerationStage.queued,
          generatedItemCount: 0,
        );
      }
    });

    await _submoduleGenerationPolicy.run(
      taskCount: pendingIndexes.length,
      task: (pendingIndex) async {
        final index = pendingIndexes[pendingIndex];
        if (!mounted) return;
        setState(() {
          _buildingIndexes.add(index);
          _moduleUpdates[index] = const SubmoduleGenerationStreamUpdate(
            rawText: '',
            previewText: '',
            stage: SubmoduleGenerationStage.connecting,
            generatedItemCount: 0,
          );
        });
        await _generateOneModule(editedPlan, submodules, index, generated);
      },
    );

    if (!mounted) return;
    setState(() {
      _building = false;
      _buildingIndexes.clear();
      final firstGenerated = generated.indexWhere((lesson) => lesson != null);
      if (_moduleErrors.isEmpty &&
          firstGenerated >= 0 &&
          firstGenerated <= widget.completedModuleCount) {
        _expandedIndex ??= firstGenerated;
      }
    });
  }

  static const _submoduleGenerationPolicy = SubmoduleGenerationPolicy();

  Future<void> _retryModule(int index) async {
    final plan = widget.lessonPlan;
    if (plan == null || _buildingIndexes.contains(index)) return;
    final submodules = _currentSubmodules;
    if (index < 0 || index >= submodules.length) return;
    final generated = _currentGeneratedLessons(submodules.length);
    setState(() {
      _moduleErrors.remove(index);
      _buildingIndexes.add(index);
      _moduleUpdates[index] = const SubmoduleGenerationStreamUpdate(
        rawText: '',
        previewText: '',
        stage: SubmoduleGenerationStage.connecting,
        generatedItemCount: 0,
      );
    });
    await _generateOneModule(
      plan.withCourseEdits(widget.package.course),
      submodules,
      index,
      generated,
    );
  }

  Future<void> _generateOneModule(
    CourseLessonPlan plan,
    List<Map<String, dynamic>> submodules,
    int index,
    List<LessonDraft?> generated,
  ) async {
    final submodule = submodules[index];
    try {
      SubmoduleGenerationStreamUpdate? latestUpdate;
      await for (final update in widget.onGenerateSubmodule(
        lessonPlan: plan,
        submodule: submodule,
      )) {
        latestUpdate = update;
        if (!mounted) return;
        if (_shouldPublishModuleUpdate(index, update)) {
          setState(() => _moduleUpdates[index] = update);
        }
      }
      final generatedLesson = latestUpdate?.lesson;
      if (generatedLesson == null) {
        throw CourseGenerationException(
          'Fyre did not finish module ${index + 1}.',
        );
      }
      final submoduleId = _submoduleId(submodule, index);
      final lesson = generatedLesson.id == submoduleId
          ? generatedLesson
          : generatedLesson.copyWith(id: submoduleId);
      generated[index] = lesson;
      if (!mounted) return;
      setState(() {
        _buildingIndexes.remove(index);
        _moduleErrors.remove(index);
        _generatedLessons = [...generated];
        _moduleUpdates[index] = latestUpdate!;
        if (!_building &&
            _expandedIndex == null &&
            index <= widget.completedModuleCount) {
          _expandedIndex = index;
        }
      });
      await _queueGeneratedLessonsPersistence(generated);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _buildingIndexes.remove(index);
        _moduleErrors[index] = inferenceErrorMessage(
          error,
          fallback: 'Could not build this module. Try again.',
        );
      });
      if (!_building) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_moduleErrors[index]!), showCloseIcon: true),
        );
      }
    }
  }

  bool _shouldPublishModuleUpdate(
    int index,
    SubmoduleGenerationStreamUpdate update,
  ) {
    final previous = _moduleUpdates[index];
    final now = DateTime.now();
    final lastUpdate = _lastModuleUiUpdates[index];
    final stageChanged = previous?.stage != update.stage;
    final itemCountChanged =
        previous?.generatedItemCount != update.generatedItemCount;
    final previewChanged = previous?.previewText != update.previewText;
    final intervalElapsed =
        lastUpdate == null || now.difference(lastUpdate).inMilliseconds >= 140;
    final shouldPublish =
        update.done ||
        update.lesson != null ||
        stageChanged ||
        itemCountChanged ||
        (previewChanged && intervalElapsed);
    if (shouldPublish) _lastModuleUiUpdates[index] = now;
    return shouldPublish;
  }

  Future<void> _queueGeneratedLessonsPersistence(List<LessonDraft?> generated) {
    final snapshot = List<LessonDraft?>.from(generated);
    final operation = _persistenceQueue.then(
      (_) => _persistGeneratedLessons(snapshot),
    );
    _persistenceQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _completeModules() async {
    await _flushLessonEdits();
    if (!mounted) return;
    final generatedLessons = _currentGeneratedLessons(
      _currentSubmodules.length,
    );
    final lessonCount = generatedLessons.whereType<LessonDraft>().length;
    if (lessonCount == 0 ||
        _buildingIndexes.isNotEmpty ||
        _building ||
        generatedLessons.any((lesson) => lesson == null)) {
      return;
    }
    await _persistenceQueue;
    await _persistGeneratedLessons(generatedLessons);
    if (!mounted) return;
    widget.onModuleProgressChanged(
      activeModuleIndex: 0,
      completedModuleCount: lessonCount,
      completedAllModules: true,
    );
    widget.onNext();
  }

  Future<void> _completeActiveModule(int index) async {
    await _flushLessonEdits();
    if (!mounted) return;
    final generatedLessons = _currentGeneratedLessons(
      _currentSubmodules.length,
    );
    if (index >= generatedLessons.length || generatedLessons[index] == null) {
      return;
    }
    await _persistenceQueue;
    await _persistGeneratedLessons(generatedLessons);
    if (!mounted) return;
    final nextCompletedCount = (index + 1)
        .clamp(widget.completedModuleCount, _currentSubmodules.length)
        .toInt();
    final completedAll = nextCompletedCount >= _currentSubmodules.length;
    widget.onModuleProgressChanged(
      activeModuleIndex: completedAll ? 0 : nextCompletedCount,
      completedModuleCount: nextCompletedCount,
      completedAllModules: completedAll,
    );
    if (completedAll) {
      widget.onNext();
      return;
    }
    setState(() => _expandedIndex = _nextGeneratedIndex(index));
  }

  Future<void> _openNextGeneratedLesson(int index) async {
    await _flushLessonEdits();
    if (!mounted) return;
    final nextIndex = _nextGeneratedIndex(index);
    if (nextIndex == null) return;
    setState(() => _expandedIndex = nextIndex);
  }

  int? _nextGeneratedIndex(int index) {
    final generatedLessons = _currentGeneratedLessons(
      _currentSubmodules.length,
    );
    for (var next = index + 1; next < generatedLessons.length; next++) {
      if (generatedLessons[next] != null) return next;
    }
    return null;
  }

  Future<void> _saveLesson(int index, LessonDraft lesson) async {
    final generated = _currentGeneratedLessons(_currentSubmodules.length);
    if (index >= generated.length) return;
    generated[index] = lesson;
    setState(() => _generatedLessons = generated);
    await _queueGeneratedLessonsPersistence(generated);
  }

  List<Map<String, dynamic>> get _currentSubmodules {
    if (_plannedSubmodules.isNotEmpty) return _plannedSubmodules;
    final planned = widget.lessonPlan?.submodules;
    if (planned != null && planned.isNotEmpty) return planned;
    return [
      for (final lesson in widget.package.course.lessons)
        {'title': lesson.title},
    ];
  }

  List<LessonDraft?> _currentGeneratedLessons(int length) {
    if (_generatedLessons.length == length) return [..._generatedLessons];
    final lessons = List<LessonDraft?>.filled(length, null);
    final submodules = _currentSubmodules;
    final plannedIds = [
      for (var index = 0; index < length && index < submodules.length; index++)
        _submoduleId(submodules[index], index),
    ];
    for (var index = 0; index < plannedIds.length; index++) {
      final lessonJson =
          widget.generatedLessonsBySubmoduleId[plannedIds[index]];
      if (lessonJson == null) continue;
      try {
        lessons[index] = LessonDraft.fromJson(lessonJson);
      } catch (_) {
        // Ignore one corrupt checkpoint and retry that module.
      }
    }
    if (widget.generatedLessonsBySubmoduleId.isNotEmpty) return lessons;

    final persistedById = {
      for (final lesson in widget.package.course.lessons) lesson.id: lesson,
    };
    final hasStableIdMatch = plannedIds.any(persistedById.containsKey);
    if (hasStableIdMatch) {
      for (var index = 0; index < plannedIds.length; index++) {
        lessons[index] = persistedById[plannedIds[index]];
      }
      return lessons;
    }

    // Older drafts predate stable submodule IDs and can only be restored by
    // their original position.
    for (
      var index = 0;
      index < widget.package.course.lessons.length && index < length;
      index++
    ) {
      lessons[index] = widget.package.course.lessons[index];
    }
    return lessons;
  }

  String _submoduleId(Map<String, dynamic> submodule, int index) {
    final id = submodule['id'] as String?;
    return id == null || id.trim().isEmpty ? 'submodule-${index + 1}' : id;
  }

  void _syncGeneratedLessonsFromPackage() {
    final submodules = _currentSubmodules;
    if (submodules.isEmpty || _building) return;
    _generatedLessons = _currentGeneratedLessons(submodules.length);
  }

  Future<void> _persistGeneratedLessons(List<LessonDraft?> generated) async {
    final submodules = _currentSubmodules;
    final generatedLessonsBySubmoduleId = <String, Map<String, dynamic>>{
      for (
        var index = 0;
        index < generated.length && index < submodules.length;
        index++
      )
        if (generated[index] != null)
          _submoduleId(submodules[index], index): generated[index]!.toJson(),
    };
    await widget.onGeneratedLessonsChanged(generatedLessonsBySubmoduleId);
    await widget.onPackageChanged(
      widget.package.copyWith(
        course: widget.package.course.copyWith(
          lessons: _successfulGeneratedLessons(generated),
        ),
      ),
    );
  }

  List<LessonDraft> _successfulGeneratedLessons(List<LessonDraft?> generated) =>
      generated.whereType<LessonDraft>().toList(growable: false);
}

class _ModulesStartingStep extends StatelessWidget {
  const _ModulesStartingStep({
    required this.lessonPlan,
    required this.onReturnToLessonPlan,
  });

  final CourseLessonPlan? lessonPlan;
  final VoidCallback onReturnToLessonPlan;

  @override
  Widget build(BuildContext context) {
    final hasPlan = lessonPlan != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(32, 30, 32, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: KaiweColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: KaiweColors.blueSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.description_outlined,
                  color: KaiweColors.blue,
                  size: 21,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  hasPlan
                      ? 'No submodules were found in this lesson plan.'
                      : 'The module plan was not saved with this draft.',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            hasPlan
                ? 'Review the lesson plan and add at least one proposed submodule before continuing.'
                : 'Return to Review Notes and restore the lesson structure, then continue to Modules.',
            style: const TextStyle(
              color: KaiweColors.mutedInk,
              fontSize: 14,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 24),
          KaiwePillButton(
            label: 'Review Lesson Plan',
            onTap: onReturnToLessonPlan,
            icon: Icons.arrow_back,
            horizontalPadding: 28,
            verticalPadding: 16,
          ),
        ],
      ),
    );
  }
}

class _ModuleBuildOverview extends StatelessWidget {
  const _ModuleBuildOverview({
    required this.total,
    required this.ready,
    required this.active,
    required this.failed,
    required this.concurrencyLimit,
  });

  final int total;
  final int ready;
  final int active;
  final int failed;
  final int concurrencyLimit;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('module-build-overview'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6D6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE9D58D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _GeneratingStar(size: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Drafting $total modules, up to $concurrencyLimit at a time',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              Text(
                '$ready of $total ready',
                style: const TextStyle(
                  color: KaiweColors.mutedInk,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 5,
              value: total == 0 ? 0 : ready / total,
              backgroundColor: Colors.white.withValues(alpha: .75),
              valueColor: const AlwaysStoppedAnimation(KaiweColors.green),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            failed > 0
                ? '$active active, $failed need attention'
                : '$active active now',
            style: TextStyle(
              color: failed > 0 ? KaiweColors.red : KaiweColors.mutedInk,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleGenerationCard extends StatelessWidget {
  const _ModuleGenerationCard({
    required this.index,
    required this.title,
    required this.update,
    required this.ready,
    required this.errorText,
    required this.onRetry,
    super.key,
  });

  final int index;
  final String title;
  final SubmoduleGenerationStreamUpdate? update;
  final bool ready;
  final String? errorText;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final preview = update?.previewText.trim() ?? '';
    final status = _moduleStatus;
    final statusColor = _moduleStatusColor;
    final statusBackground = _moduleStatusBackground;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 306),
      padding: const EdgeInsets.fromLTRB(32, 28, 32, 30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(36),
        border: Border.all(
          color: errorText != null
              ? const Color(0xFFF1B8AF)
              : ready
              ? const Color(0xFFB9DFC4)
              : const Color(0xFFE7D48D),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LESSON ${index + 1}',
                      style: const TextStyle(
                        color: KaiweColors.mutedInk,
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 10),
                    KaiweCourseText(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Slippery Trial',
                        fontSize: 27,
                        height: 1.12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Container(
                key: ValueKey('module-generation-status:$index'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: statusBackground,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (errorText != null)
                      Icon(Icons.error_outline, size: 16, color: statusColor)
                    else if (ready)
                      Icon(Icons.check, size: 16, color: statusColor)
                    else
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: statusColor,
                        ),
                      ),
                    const SizedBox(width: 9),
                    Text(
                      status,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if ((ready, update?.route) case (true, final route?))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: InferenceSourceBadge(route: route),
            ),
          const SizedBox(height: 22),
          const Divider(height: 1, color: KaiweColors.line),
          const SizedBox(height: 20),
          SizedBox(
            height: 164,
            width: double.infinity,
            child: errorText != null
                ? Align(
                    alignment: Alignment.topLeft,
                    child: Text(
                      errorText!,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF9F2F24),
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  )
                : preview.isEmpty
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _moduleEmptyState,
                      style: const TextStyle(
                        color: KaiweColors.mutedInk,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  )
                : ClipRect(
                    child: SingleChildScrollView(
                      reverse: true,
                      child: _LiveModuleMarkdown(markdown: preview),
                    ),
                  ),
          ),
          if ((update?.generatedItemCount ?? 0) > 0) ...[
            const SizedBox(height: 14),
            Text(
              '${update!.generatedItemCount} content ${update!.generatedItemCount == 1 ? 'block' : 'blocks'} drafted',
              style: const TextStyle(color: KaiweColors.mutedInk, fontSize: 12),
            ),
          ],
          if (errorText != null && onRetry != null) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: ValueKey('module-generation-retry:$index'),
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF9F2F24),
                  backgroundColor: const Color(0xFFFFE7E1),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String get _moduleStatus {
    if (errorText != null) return 'Needs attention';
    if (ready) return 'Ready';
    return switch (update?.stage ?? SubmoduleGenerationStage.connecting) {
      SubmoduleGenerationStage.queued => 'Queued',
      SubmoduleGenerationStage.connecting => 'Connecting',
      SubmoduleGenerationStage.structuring => 'Structuring',
      SubmoduleGenerationStage.writingLesson => 'Writing lesson',
      SubmoduleGenerationStage.addingPractice => 'Adding practice',
      SubmoduleGenerationStage.addingReflection => 'Adding reflection',
      SubmoduleGenerationStage.complete => 'Ready',
    };
  }

  String get _moduleEmptyState {
    return switch (update?.stage ?? SubmoduleGenerationStage.connecting) {
      SubmoduleGenerationStage.queued => 'Waiting for a drafting slot...',
      SubmoduleGenerationStage.connecting => 'Opening a drafting session...',
      SubmoduleGenerationStage.structuring =>
        'Setting up the lesson structure and content blocks...',
      SubmoduleGenerationStage.writingLesson => 'Writing lesson content...',
      SubmoduleGenerationStage.addingPractice =>
        'Building checks for understanding...',
      SubmoduleGenerationStage.addingReflection =>
        'Adding the final reflection prompt...',
      SubmoduleGenerationStage.complete => 'The draft is ready for review.',
    };
  }

  Color get _moduleStatusColor {
    if (errorText != null) return const Color(0xFF9F2F24);
    if (ready) return KaiweColors.green;
    return KaiweColors.blue;
  }

  Color get _moduleStatusBackground {
    if (errorText != null) return const Color(0xFFFFE7E1);
    if (ready) return KaiweColors.greenSoft;
    return KaiweColors.blueSoft;
  }
}

class _LiveModuleMarkdown extends StatelessWidget {
  const _LiveModuleMarkdown({required this.markdown});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    const bodyStyle = TextStyle(
      fontFamily: 'DM Sans',
      color: KaiweColors.ink,
      fontSize: 13,
      height: 1.55,
    );
    return GptMarkdownTheme(
      gptThemeData: GptMarkdownThemeData(
        brightness: Theme.of(context).brightness,
        autoAddDividerLineAfterH1: false,
        h1: const TextStyle(
          fontFamily: 'DM Sans',
          fontSize: 19,
          fontWeight: FontWeight.w400,
          height: 1.25,
        ),
        h2: const TextStyle(
          fontFamily: 'DM Sans',
          fontSize: 18,
          fontWeight: FontWeight.w400,
          height: 1.3,
        ),
        h3: const TextStyle(
          fontFamily: 'DM Sans',
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.35,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: bodyStyle,
        child: KaiweCourseText(markdown, style: bodyStyle),
      ),
    );
  }
}

class _GeneratingStar extends StatefulWidget {
  const _GeneratingStar({this.size = 18});

  final double size;

  @override
  State<_GeneratingStar> createState() => _GeneratingStarState();
}

class _GeneratingStarState extends State<_GeneratingStar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final pulse =
            .85 +
            (.15 *
                Curves.easeInOut.transform(
                  (_controller.value <= .5
                          ? _controller.value * 2
                          : (1 - _controller.value) * 2)
                      .clamp(0.0, 1.0),
                ));
        return Transform.rotate(
          angle: _controller.value * 6.283185307179586,
          child: Transform.scale(scale: pulse, child: child),
        );
      },
      child: Icon(
        Icons.auto_awesome,
        size: widget.size,
        color: KaiweColors.ink,
      ),
    );
  }
}

class _SettingsStep extends StatefulWidget {
  const _SettingsStep({
    required this.package,
    required this.onNext,
    required this.onPackageChanged,
  });

  final LearnPackage package;
  final VoidCallback onNext;

  final Future<void> Function(LearnPackage) onPackageChanged;

  @override
  State<_SettingsStep> createState() => _SettingsStepState();
}

class _SettingsStepState extends State<_SettingsStep> {
  double? _pendingThreshold;
  bool _saving = false;

  Future<void> _saveThreshold(double value) async {
    final package = widget.package;
    setState(() => _saving = true);
    try {
      await widget.onPackageChanged(
        package.copyWith(
          course: package.course.copyWith(
            masteryRule: MasteryRule(
              threshold: value / 100,
              requiredCorrectAnswers:
                  package.course.masteryRule.requiredCorrectAnswers,
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save the mastery threshold.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _pendingThreshold = null;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final package = widget.package;
    final threshold =
        _pendingThreshold ?? package.course.masteryRule.threshold * 100;
    return _StepScaffold(
      title: 'Settings',
      eyebrow: 'Tune mastery, language, and classroom behavior.',
      onNext: () {
        if (!_saving) widget.onNext();
      },
      child: Container(
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(42),
        ),
        child: Column(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Mastery threshold',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
                Text(
                  '${threshold.round()}%',
                  style: const TextStyle(fontSize: 16),
                ),
              ],
            ),
            Slider(
              min: 50,
              max: 100,
              divisions: 10,
              value: threshold.clamp(50.0, 100.0),
              semanticFormatterCallback: (value) => '${value.round()}%',
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _pendingThreshold = value),
              onChangeEnd: _saveThreshold,
            ),
            _SettingsRow(
              label: 'Tutor language',
              value: package.course.language,
            ),
            const _SettingsRow(
              label: 'Inference mode',
              value: 'Classroom first, local fallback',
            ),
          ],
        ),
      ),
    );
  }
}

class _PublishStep extends StatelessWidget {
  const _PublishStep({
    required this.package,
    required this.exportPath,
    required this.onNext,
  });

  final LearnPackage package;
  final String? exportPath;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: 'Publish',
      eyebrow: 'Package this course into a portable .learn file.',
      onNext: onNext,
      nextLabel: 'Export',
      child: Container(
        padding: const EdgeInsets.all(42),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(42),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              size: 42,
              color: KaiweColors.green,
            ),
            const SizedBox(width: 22),
            Expanded(
              child: Text(
                exportPath == null
                    ? '${package.course.title}.learn is ready to export with manifest.json, course.json, and bundled assets.'
                    : 'Exported ${package.course.title}.learn to $exportPath',
                style: const TextStyle(fontSize: 18, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepScaffold extends StatelessWidget {
  const _StepScaffold({
    required this.title,
    required this.eyebrow,
    required this.child,
    required this.onNext,
    this.nextLabel = 'Next',
    this.showNextButton = true,
  });

  final String title;
  final String eyebrow;
  final Widget child;
  final VoidCallback onNext;
  final String nextLabel;
  final bool showNextButton;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: ValueKey(title),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(eyebrow, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 26),
        child,
        if (showNextButton) ...[
          const SizedBox(height: 34),
          _StepNextButton(label: nextLabel, onTap: onNext),
        ],
      ],
    );
  }
}

class _ObjectivesTextBox extends StatelessWidget {
  const _ObjectivesTextBox({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      minLines: 8,
      maxLines: 14,
      cursorColor: KaiweColors.green,
      style: const TextStyle(fontSize: 15, height: 1.55),
      decoration: const InputDecoration(
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
        hintText: 'Write the objective for this course...',
      ),
    );
  }
}

class _GoalTextField extends StatelessWidget {
  const _GoalTextField({
    required this.controller,
    required this.focusNode,
    this.placeholder,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasText = value.text.trim().isNotEmpty;
        return _InlineTextField(
          controller: controller,
          focusNode: focusNode,
          hintText: placeholder,
          style: TextStyle(
            color: hasText ? KaiweColors.ink : const Color(0xFF84958D),
            fontSize: 14,
          ),
          hintStyle: const TextStyle(color: Color(0xFF788A81), fontSize: 14),
        );
      },
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({
    required this.controller,
    required this.focusNode,
    required this.onCheckTap,
    this.placeholder,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onCheckTap;
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFC7DDD1))),
      ),
      child: Row(
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final isChecked = value.text.trim().isNotEmpty;
              return GestureDetector(
                onTap: onCheckTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    color: isChecked
                        ? const Color(0xFF55B976)
                        : Colors.transparent,
                    border: isChecked
                        ? null
                        : Border.all(color: const Color(0xFF8FA79A), width: 2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeInCubic,
                    child: isChecked
                        ? const Icon(
                            Icons.check,
                            key: ValueKey('checked'),
                            color: Colors.white,
                            size: 17,
                          )
                        : const SizedBox(key: ValueKey('unchecked')),
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 20),
          Expanded(
            child: _GoalTextField(
              controller: controller,
              focusNode: focusNode,
              placeholder: placeholder,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineTextField extends StatelessWidget {
  const _InlineTextField({
    required this.controller,
    required this.focusNode,
    required this.style,
    required this.hintStyle,
    this.hintText,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final TextStyle style;
  final TextStyle hintStyle;
  final String? hintText;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        minLines: 1,
        maxLines: null,
        style: style,
        cursorColor: KaiweColors.green,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: hintStyle,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          border: InputBorder.none,
          enabledBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Colors.transparent),
          ),
          focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Colors.transparent),
          ),
        ),
      ),
    );
  }
}
