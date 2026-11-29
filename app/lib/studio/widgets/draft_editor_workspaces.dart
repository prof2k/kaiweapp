part of '../screens/draft_editor_screen.dart';

class _EditWorkspace extends StatefulWidget {
  const _EditWorkspace({
    required this.package,
    required this.exportPath,
    required this.progress,
    required this.progressTop,
    required this.imagePicker,
    required this.audioPicker,
    required this.onPackageChanged,
    required this.onGenerateLessonPlan,
    required this.onLessonPlanChanged,
    required this.onLessonPlanStatusChanged,
    required this.onLessonPlanRecoveryStarted,
    required this.onGenerateSubmodule,
    required this.onGeneratedLessonsChanged,
    required this.onLessonPlanReviewed,
    required this.onStepChanged,
    required this.onStepCompleted,
    required this.onModuleProgressChanged,
    required this.onContextualGemma,
    required this.step1Key,
    required this.step2Key,
    required this.step3Key,
    required this.step4Key,
    required this.step5Key,
    required this.step6Key,
  });

  final LearnPackage package;
  final String? exportPath;
  final DraftEditorProgress progress;
  final double progressTop;
  final DraftSourcePicker imagePicker;
  final DraftSourcePicker audioPicker;
  final Future<void> Function(LearnPackage package) onPackageChanged;
  final Stream<CourseLessonPlanStreamUpdate> Function(
    String sourceMaterial,
    List<InferenceAttachment> sourceAttachments,
  )
  onGenerateLessonPlan;
  final Future<void> Function(CourseLessonPlan lessonPlan) onLessonPlanChanged;
  final Future<void> Function(DraftLessonPlanStatus status)
  onLessonPlanStatusChanged;
  final VoidCallback onLessonPlanRecoveryStarted;
  final Stream<SubmoduleGenerationStreamUpdate> Function({
    required CourseLessonPlan lessonPlan,
    required Map<String, dynamic> submodule,
  })
  onGenerateSubmodule;
  final Future<void> Function(
    Map<String, Map<String, dynamic>> generatedLessonsBySubmoduleId,
  )
  onGeneratedLessonsChanged;
  final Future<void> Function() onLessonPlanReviewed;
  final ValueChanged<int> onStepChanged;
  final VoidCallback onStepCompleted;
  final void Function({
    required int activeModuleIndex,
    required int completedModuleCount,
    required bool completedAllModules,
  })
  onModuleProgressChanged;
  final Future<GemmaEditResponse> Function(
    GemmaEditTarget target,
    String instruction,
    String? audioPath,
  )
  onContextualGemma;
  final GlobalKey step1Key;
  final GlobalKey step2Key;
  final GlobalKey step3Key;
  final GlobalKey step4Key;
  final GlobalKey step5Key;
  final GlobalKey step6Key;

  @override
  State<_EditWorkspace> createState() => _EditWorkspaceState();
}

class _EditWorkspaceState extends State<_EditWorkspace> {
  late List<DraftSourceItem> _sources;
  bool _pickingImages = false;
  bool _pickingAudio = false;
  bool _generatingCourse = false;
  bool _reviewCompleted = false;
  String? _generationError;
  CourseLessonPlan? _generatedLessonPlan;
  LessonDraft? _lessonPlanDocument;
  bool _preserveExistingLessons = false;
  final _lessonPlanEditorKey = GlobalKey<_BlockEditorState>();

  @override
  void initState() {
    super.initState();
    _sources = _draftSourcesFromPackage(widget.package);
    _reviewCompleted = widget.progress.completedSteps.contains(2);
    _restoreLessonPlan();
  }

  @override
  void didUpdateWidget(covariant _EditWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.package.course.sourceMaterials !=
            widget.package.course.sourceMaterials ||
        oldWidget.package.assetBytes != widget.package.assetBytes) {
      _sources = _draftSourcesFromPackage(widget.package);
    }
    if (!setEquals(
      oldWidget.progress.completedSteps,
      widget.progress.completedSteps,
    )) {
      _reviewCompleted = widget.progress.completedSteps.contains(2);
    }
    if (_generatedLessonPlan == null &&
        !mapEquals(
          oldWidget.progress.lessonPlanJson,
          widget.progress.lessonPlanJson,
        )) {
      _restoreLessonPlan();
    }
  }

  void _restoreLessonPlan() {
    final savedPlan = widget.progress.lessonPlanJson;
    CourseLessonPlan? plan;
    if (savedPlan.isNotEmpty &&
        widget.progress.lessonPlanStatus != DraftLessonPlanStatus.failed &&
        widget.progress.lessonPlanStatus != DraftLessonPlanStatus.generating) {
      plan = CourseLessonPlan(json: savedPlan);
    } else if (_courseCanRestoreLessonPlan(widget.package)) {
      plan = CourseLessonPlan.fromCourseDraft(widget.package.course);
    }
    if (plan == null) return;
    _generatedLessonPlan = plan;
    _lessonPlanDocument = plan.toEditableDocument();
    _preserveExistingLessons = widget.package.course.lessons.isNotEmpty;
  }

  bool _courseCanRestoreLessonPlan(LearnPackage package) {
    if (package.course.lessons.isEmpty) return false;
    return package.manifest.status == LearnPackageStatus.published ||
        widget.progress.currentStep > 1 ||
        widget.progress.maxUnlockedStep > 1 ||
        widget.progress.completedSteps.isNotEmpty ||
        widget.progress.completedModuleCount > 0;
  }

  List<DraftSourceItem> _draftSourcesFromPackage(LearnPackage package) {
    return [
      for (final source in package.course.sourceMaterials)
        DraftSourceItem.fromSourceMaterial(source).copyWith(
          bytes: source.assetPath == null
              ? null
              : Uint8List.fromList(package.assetBytes[source.assetPath] ?? []),
          byteCount: source.assetPath == null
              ? null
              : package.assetBytes[source.assetPath]?.length,
        ),
    ];
  }

  void _addTextContent(String text) {
    setState(() {
      _sources.insert(
        0,
        DraftSourceItem(
          id: 'text-${DateTime.now().microsecondsSinceEpoch}',
          kind: DraftSourceKind.text,
          name: 'Typed notes',
          text: text,
        ),
      );
    });
    _persistSources();
  }

  void _updateTextContent(int index, String text) {
    setState(() {
      _sources[index] = _sources[index].copyWith(text: text);
    });
    _persistSources();
  }

  Future<void> _pickImages() async {
    setState(() => _pickingImages = true);
    try {
      final selected = await widget.imagePicker();
      if (!mounted || selected.isEmpty) return;
      setState(() => _sources.insertAll(0, _sourcesWithAssetPaths(selected)));
      _persistSources();
    } finally {
      if (mounted) setState(() => _pickingImages = false);
    }
  }

  Future<void> _pickAudio() async {
    setState(() => _pickingAudio = true);
    try {
      final selected = await widget.audioPicker();
      if (!mounted || selected.isEmpty) return;
      setState(() => _sources.insertAll(0, _sourcesWithAssetPaths(selected)));
      await _persistSources();
    } finally {
      if (mounted) setState(() => _pickingAudio = false);
    }
  }

  void _removeContent(int index) {
    setState(() => _sources.removeAt(index));
    _persistSources();
  }

  Future<void> _handleReviewNext() async {
    if (_generatingCourse) {
      GenerationDebugLog.state('lesson plan generation skipped duplicate', {
        'mounted': mounted,
      });
      return;
    }
    if (_generatedLessonPlan != null && _lessonPlanDocument != null) {
      await _handleLessonPlanProceed();
      return;
    }
    if (_reviewCompleted) {
      setState(() => _reviewCompleted = false);
      widget.onLessonPlanRecoveryStarted();
    }
    GenerationDebugLog.generation('lesson plan generation start', {
      'phase': 'reviewNotes',
      'sourceCount': _sources.length,
      'attachmentCount': _sourceAttachments().length,
      'mounted': mounted,
    });
    setState(() {
      _generatingCourse = true;
      _generationError = null;
      _preserveExistingLessons = false;
    });
    try {
      await widget.onLessonPlanStatusChanged(DraftLessonPlanStatus.generating);
      CourseLessonPlan? lessonPlan;
      var updateCount = 0;
      await for (final update in widget.onGenerateLessonPlan(
        _sourceMaterial(),
        _sourceAttachments(),
      )) {
        updateCount++;
        if (!mounted) {
          GenerationDebugLog.state('lesson plan state update skipped', {
            'reason': 'unmounted',
            'update': updateCount,
          });
          return;
        }
        final streamedPlan = update.lessonPlan;
        if (GenerationDebugLog.shouldSampleStreamEvent(
          updateCount,
          terminal: update.done,
        )) {
          GenerationDebugLog.state('lesson plan stream update received', {
            'update': updateCount,
            'rawLength': update.rawText.length,
            'hasPlan': streamedPlan != null,
            'submodules': streamedPlan?.submodules.length,
            'objectives': streamedPlan?.objectives.length,
            'goals': streamedPlan?.goals.length,
            'done': update.done,
          });
        }
        setState(() {
          if (streamedPlan != null) {
            if (update.done &&
                streamedPlan.submodules.isNotEmpty &&
                streamedPlan.objectives.length >= 2 &&
                streamedPlan.goals.isNotEmpty) {
              _generatedLessonPlan = streamedPlan;
            }
            _lessonPlanDocument = streamedPlan.toEditableDocument();
          }
        });
        if (update.done &&
            streamedPlan != null &&
            streamedPlan.submodules.isNotEmpty &&
            streamedPlan.objectives.length >= 2 &&
            streamedPlan.goals.isNotEmpty) {
          lessonPlan = streamedPlan;
        }
      }
      final readyPlan = lessonPlan;
      if (readyPlan == null) {
        throw const CourseGenerationException(
          'Gemma did not return valid lesson plan JSON.',
        );
      }
      if (!mounted) return;
      setState(() {
        _generatedLessonPlan = readyPlan;
        _lessonPlanDocument = readyPlan.toEditableDocument();
      });
      await widget.onLessonPlanChanged(readyPlan);
      GenerationDebugLog.state('lesson plan applied to state', {
        'submodules': readyPlan.submodules.length,
        'objectives': readyPlan.objectives.length,
        'goals': readyPlan.goals.length,
        'mounted': mounted,
      });
    } catch (error, stackTrace) {
      if (!mounted) return;
      GenerationDebugLog.error(
        '[Generation]',
        'lesson plan generation failed',
        error,
        stackTrace,
      );
      setState(() {
        _generatedLessonPlan = null;
        _generationError = null;
        _generatingCourse = false;
      });
      try {
        await widget.onLessonPlanStatusChanged(DraftLessonPlanStatus.failed);
      } catch (persistenceError, persistenceStackTrace) {
        GenerationDebugLog.error(
          '[State]',
          'lesson plan failure checkpoint could not be saved',
          persistenceError,
          persistenceStackTrace,
        );
      }
      if (mounted) await _showGenerationIssue(error);
    } finally {
      if (mounted) setState(() => _generatingCourse = false);
    }
  }

  Future<void> _handleLessonPlanProceed() async {
    GenerationDebugLog.state('lesson plan review proceed start', {
      'mounted': mounted,
    });
    setState(() {
      _generatingCourse = true;
      _generationError = null;
    });
    try {
      await _reviewLessonPlanAndProceed();
    } catch (error, stackTrace) {
      if (!mounted) return;
      GenerationDebugLog.error(
        '[State]',
        'lesson plan review proceed failed',
        error,
        stackTrace,
      );
      setState(() {
        _generationError =
            'Could not save the reviewed lesson plan. Try again.';
      });
    } finally {
      if (mounted) setState(() => _generatingCourse = false);
    }
  }

  Future<void> _showGenerationIssue(Object error) async {
    final services = KaiweScope.of(context);
    final settings = services.modelRuntimeSettingsRepository.settings;
    final provider = settings.cloudProvider;
    final providerLabel = services.usesFirebaseAI
        ? 'Firebase AI Logic'
        : provider.label;
    final hasProviderKey = provider == CloudModelProvider.cerebras
        ? settings.cerebrasApiKey.trim().isNotEmpty
        : settings.openRouterApiKey.trim().isNotEmpty;
    final providerIssue = error is InferenceUnavailableException;
    final issueMessage = error is InferenceUnavailableException
        ? error.message
        : null;
    final needsSetup =
        providerIssue &&
        !services.usesFirebaseAI &&
        !hasProviderKey &&
        (issueMessage?.contains('not configured') == true ||
            issueMessage?.contains('No inference backend is ready') == true);
    final authenticationIssue =
        providerIssue &&
        (issueMessage?.contains('status 401') == true ||
            issueMessage?.contains('status 403') == true);
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          needsSetup
              ? 'Connect ${provider.label}'
              : providerIssue
              ? '$providerLabel could not complete this request'
              : 'Generation paused',
        ),
        content: Text(
          needsSetup
              ? 'Enter a ${provider.label} API key in Settings, then try again.'
              : providerIssue
              ? issueMessage ?? '$providerLabel did not accept the request.'
              : 'Kaiwe could not complete this lesson plan. Close this message and try again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Close'),
          ),
          if (needsSetup ||
              authenticationIssue ||
              (services.usesFirebaseAI && providerIssue))
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Open Settings'),
            ),
        ],
      ),
    );
    if (openSettings == true && mounted) {
      await Navigator.of(context).pushNamed('/settings');
    }
  }

  Future<void> _reviewLessonPlanAndProceed() async {
    await _lessonPlanEditorKey.currentState?.saveNow();
    final plan = _generatedLessonPlan;
    final document = _lessonPlanDocument;
    if (plan == null || document == null) return;
    final reviewedPlan = plan.withReviewedDocument(document);
    final retainedLessons = _preserveExistingLessons
        ? reviewedPlan.matchingLessons(widget.package.course.lessons)
        : const <LessonDraft>[];
    await widget.onPackageChanged(
      widget.package.copyWith(
        course: reviewedPlan.applyToCourse(
          widget.package.course,
          lessons: retainedLessons,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _generatedLessonPlan = reviewedPlan;
      _lessonPlanDocument = document;
      _reviewCompleted = true;
      _preserveExistingLessons = retainedLessons.isNotEmpty;
    });
    await widget.onLessonPlanChanged(reviewedPlan);
    await widget.onLessonPlanReviewed();
  }

  Future<void> _saveLessonPlanDocument(LessonDraft lesson) async {
    if (!mounted) return;
    final plan = _generatedLessonPlan;
    if (plan == null) {
      setState(() => _lessonPlanDocument = lesson);
      return;
    }
    final reviewedPlan = plan.withReviewedDocument(lesson);
    setState(() {
      _generatedLessonPlan = reviewedPlan;
      _lessonPlanDocument = lesson;
    });
    await widget.onLessonPlanChanged(reviewedPlan);
  }

  Future<LessonDraft> _applyLessonPlanPatch(
    LearnPatch patch,
    LessonDraft currentLesson,
  ) async {
    final temporaryPackage = widget.package.copyWith(
      course: widget.package.course.copyWith(lessons: [currentLesson]),
    );
    final patchedPackage = _DraftEditorScreenState._patchApplier.apply(
      temporaryPackage,
      patch,
    );
    final nextLesson = patchedPackage.course.lessons.first;
    await _saveLessonPlanDocument(nextLesson);
    return nextLesson;
  }

  Future<GemmaEditResponse> _editLessonPlanWithGemma(
    GemmaEditTarget target,
    String instruction,
    String? audioPath,
  ) async {
    final document = _lessonPlanDocument;
    if (document == null) {
      return widget.onContextualGemma(target, instruction, audioPath);
    }

    final temporaryPackage = widget.package.copyWith(
      course: widget.package.course.copyWith(lessons: [document]),
    );
    final result = await KaiweScope.of(context).editService.edit(
      package: temporaryPackage,
      instruction: instruction,
      target: target,
      audioAssetPath: audioPath,
    );
    return result.response;
  }

  String _sourceMaterial() {
    return _sources
        .map((source) => '# ${source.name}\n${source.reviewText}')
        .join('\n\n');
  }

  List<InferenceAttachment> _sourceAttachments() {
    return [
      for (final source in _sources)
        if ((source.isImage || source.isAudio) && source.bytes != null)
          InferenceAttachment(
            name: source.name,
            mimeType: _mimeTypeForSource(source),
            bytes: source.bytes!,
          ),
    ];
  }

  String _mimeTypeForSource(DraftSourceItem source) {
    final name = source.name.toLowerCase();
    if (source.isImage) return 'image/jpeg';
    if (name.endsWith('.wav')) return 'audio/wav';
    if (name.endsWith('.m4a')) return 'audio/mp4';
    if (name.endsWith('.aac')) return 'audio/aac';
    return 'audio/mpeg';
  }

  List<DraftSourceItem> _sourcesWithAssetPaths(List<DraftSourceItem> sources) {
    return [
      for (final source in sources)
        if (source.kind == DraftSourceKind.text || source.bytes == null)
          source
        else
          source.copyWith(assetPath: _assetPathForSource(source)),
    ];
  }

  String _assetPathForSource(DraftSourceItem source) {
    final safeName = source.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9.]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final fileName = safeName.isEmpty ? source.id : safeName;
    return 'assets/sources/${source.id}-$fileName';
  }

  Future<void> _persistSources() async {
    final sourceMaterials = [
      for (final source in _sources) source.toSourceMaterial(),
    ];
    final nextAssetBytes = Map<String, List<int>>.of(widget.package.assetBytes);
    for (final source in _sources) {
      final assetPath = source.assetPath;
      final bytes = source.bytes;
      if (assetPath != null && bytes != null) {
        nextAssetBytes[assetPath] = bytes;
      }
    }
    final sourceAssetPaths = sourceMaterials
        .map((source) => source.assetPath)
        .whereType<String>()
        .toSet();
    nextAssetBytes.removeWhere(
      (path, _) =>
          path.startsWith('assets/sources/') &&
          !sourceAssetPaths.contains(path),
    );

    final existingAssets = widget.package.manifest.assets
        .where((asset) => !asset.path.startsWith('assets/sources/'))
        .toList();
    final sourceAssets = [
      for (final source in _sources)
        if (source.assetPath != null)
          LearnAsset(
            path: source.assetPath!,
            mediaType: source.kind == DraftSourceKind.image
                ? 'image/jpeg'
                : source.kind == DraftSourceKind.audio
                ? _mimeTypeForSource(source)
                : 'text/plain',
            description: source.name,
          ),
    ];

    await widget.onPackageChanged(
      widget.package.copyWith(
        manifest: widget.package.manifest.copyWith(
          assets: [...existingAssets, ...sourceAssets],
        ),
        course: widget.package.course.copyWith(
          sourceMaterials: sourceMaterials,
        ),
        assetBytes: nextAssetBytes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            _WizardSection(
              stepNumber: 1,
              currentStep: widget.progress.currentStep,
              maxStepReached: widget.progress.maxUnlockedStep,
              title: 'Add Content',
              sectionKey: widget.step1Key,
              summary: _CompletedSummaryCard(
                eyebrow: 'Add Content',
                title: 'Source Content Added',
                details: _sources.isEmpty
                    ? 'No source content added.'
                    : _sources.map((source) => source.name).join(', '),
                onEdit: () => widget.onStepChanged(1),
              ),
              child: _AddContentCard(
                sources: _sources,
                onAddText: () => _showAddTextDialog(context, _addTextContent),
                onTakePicture: _pickImages,
                onAddAudio: _pickAudio,
                pickingImages: _pickingImages,
                pickingAudio: _pickingAudio,
                onRemove: _removeContent,
                onPreview: (index) {
                  final source = _sources[index];
                  if (source.kind == DraftSourceKind.text) {
                    _showAddTextDialog(
                      context,
                      (text) => _updateTextContent(index, text),
                      initialText: source.text,
                      title: 'Edit Text Source',
                      actionLabel: 'Save Text',
                    );
                  } else {
                    _showSourcePreview(context, source, _sources);
                  }
                },
                onNext: widget.onStepCompleted,
              ),
            ),
            _WizardSection(
              stepNumber: 2,
              currentStep: widget.progress.currentStep,
              maxStepReached: widget.progress.maxUnlockedStep,
              title: 'Review Notes',
              activeTitle: 'Review notes',
              sectionKey: widget.step2Key,
              summary: _CompletedSummaryCard(
                eyebrow: 'Review Notes',
                title: 'Lesson Plan Reviewed',
                details: _lessonPlanDocument == null
                    ? 'No lesson plan generated yet.'
                    : '${_lessonPlanDocument!.blocks.length} editable lesson-plan blocks.',
                onEdit: () => widget.onStepChanged(2),
              ),
              child: _ReviewNotesCard(
                sources: _sources,
                generating: _generatingCourse,
                errorText: _generationError,
                completed: _reviewCompleted,
                hasGeneratedLessonPlan: _generatedLessonPlan != null,
                editorKey: _lessonPlanEditorKey,
                lessonPlanDocument: _lessonPlanDocument,
                onNext: _handleReviewNext,
                onLessonPlanSaved: _saveLessonPlanDocument,
                onLessonPlanPatch: _applyLessonPlanPatch,
                onEditWithGemma: _editLessonPlanWithGemma,
              ),
            ),
            _WizardSection(
              stepNumber: 3,
              currentStep: widget.progress.currentStep,
              maxStepReached: widget.progress.maxUnlockedStep,
              title: 'Objectives and Goals',
              sectionKey: widget.step3Key,
              summary: _CompletedSummaryCard(
                eyebrow: 'Objectives and Goals',
                title: 'Objectives and Goals Defined',
                details:
                    '${widget.package.course.objectives.length} objectives, ${widget.package.course.tutorGoals.length} goals',
                onEdit: () => widget.onStepChanged(3),
              ),
              child: _ObjectivesStep(
                package: widget.package,
                onPackageChanged: widget.onPackageChanged,
                onNext: widget.onStepCompleted,
              ),
            ),
            _WizardSection(
              stepNumber: 4,
              currentStep: widget.progress.currentStep,
              maxStepReached: widget.progress.maxUnlockedStep,
              title: 'Modules',
              sectionKey: widget.step4Key,
              summary: _CompletedSummaryCard(
                eyebrow: 'Modules',
                title: 'Modules Structured',
                details:
                    '${widget.package.course.lessons.length} lessons with content cards.',
                onEdit: () => widget.onStepChanged(4),
              ),
              child: _SubmodulesStep(
                package: widget.package,
                lessonPlan: _generatedLessonPlan,
                activeModuleIndex: widget.progress.activeModuleIndex,
                completedModuleCount: widget.progress.completedModuleCount,
                generatedLessonsBySubmoduleId:
                    widget.progress.generatedLessonsBySubmoduleId,
                onPackageChanged: widget.onPackageChanged,
                onGenerateSubmodule: widget.onGenerateSubmodule,
                onGeneratedLessonsChanged: widget.onGeneratedLessonsChanged,
                onReturnToLessonPlan: () => widget.onStepChanged(2),
                onNext: widget.onStepCompleted,
                onModuleProgressChanged: widget.onModuleProgressChanged,
                onContextualGemma: widget.onContextualGemma,
              ),
            ),
            _WizardSection(
              stepNumber: 5,
              currentStep: widget.progress.currentStep,
              maxStepReached: widget.progress.maxUnlockedStep,
              title: 'Settings',
              sectionKey: widget.step5Key,
              summary: _CompletedSummaryCard(
                eyebrow: 'Settings',
                title: 'Mastery and Tutor Tuned',
                details:
                    'Mastery threshold: ${(widget.package.course.masteryRule.threshold * 100).round()}%. Language: ${widget.package.course.language}.',
                onEdit: () => widget.onStepChanged(5),
              ),
              child: _SettingsStep(
                package: widget.package,
                onNext: widget.onStepCompleted,
              ),
            ),
            _WizardSection(
              stepNumber: 6,
              currentStep: widget.progress.currentStep,
              maxStepReached: widget.progress.maxUnlockedStep,
              title: 'Publish',
              sectionKey: widget.step6Key,
              summary: widget.exportPath == null
                  ? const SizedBox.shrink()
                  : _CompletedSummaryCard(
                      eyebrow: 'Publish',
                      title: 'Portable Course Exported',
                      details:
                          'Exported ${widget.package.course.title}.learn to ${widget.exportPath}',
                    ),
              child: _PublishStep(
                package: widget.package,
                exportPath: widget.exportPath,
                onNext: widget.onStepCompleted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PreviewWorkspace extends StatelessWidget {
  const _PreviewWorkspace({
    required this.package,
    required this.overviewKey,
    required this.modulesKey,
    required this.onEditStep,
    required this.readOnly,
  });

  final LearnPackage package;
  final GlobalKey overviewKey;
  final GlobalKey modulesKey;
  final void Function(int step, {int? moduleIndex}) onEditStep;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final quizCount = package.course.lessons.fold<int>(
      0,
      (count, lesson) =>
          count +
          lesson.blocks
              .where((block) => block.type == LessonBlockType.multipleChoice)
              .length,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _WorkspaceAnchor(
          anchorKey: overviewKey,
          title: 'Course Review',
          action: readOnly
              ? null
              : _PreviewEditButton(onTap: () => onEditStep(2)),
          child: _ReviewSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Overview',
                  style: TextStyle(
                    fontFamily: 'Slippery Trial',
                    fontSize: 34,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 18),
                if (package.course.overview.trim().isEmpty)
                  const Text(
                    'No overview has been generated yet.',
                    style: TextStyle(fontSize: 16, height: 1.85),
                  )
                else
                  _MarkdownContent(markdown: package.course.overview),
                const SizedBox(height: 32),
                _ReviewMetricWrap(
                  metrics: [
                    _ReviewMetric(
                      icon: Icons.article_outlined,
                      label: 'Sources',
                      value: '${package.course.sourceMaterials.length}',
                    ),
                    _ReviewMetric(
                      icon: Icons.flag_outlined,
                      label: 'Objectives',
                      value: '${package.course.objectives.length}',
                    ),
                    _ReviewMetric(
                      icon: Icons.school_outlined,
                      label: 'Modules',
                      value: '${package.course.lessons.length}',
                    ),
                    _ReviewMetric(
                      icon: Icons.quiz_outlined,
                      label: 'Quizzes',
                      value: '$quizCount',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 34),
        _PreviewTwoColumn(
          left: _ReviewSurface(
            child: _ReviewListSection(
              icon: Icons.flag_outlined,
              title: 'Objectives',
              emptyText: 'No objectives have been added yet.',
              items: package.course.objectives,
              onEdit: readOnly ? null : () => onEditStep(3),
            ),
          ),
          right: _ReviewSurface(
            tone: const Color(0xFFE5F5EA),
            child: _ReviewListSection(
              icon: Icons.track_changes_outlined,
              title: 'Tutor Goals',
              emptyText: 'No tutor goals have been added yet.',
              items: [
                for (final goal in package.course.tutorGoals) goal.description,
              ],
              onEdit: readOnly ? null : () => onEditStep(3),
            ),
          ),
        ),
        const SizedBox(height: 54),
        _WorkspaceAnchor(
          anchorKey: modulesKey,
          title: 'Modules',
          action: readOnly
              ? null
              : _PreviewEditButton(onTap: () => onEditStep(4)),
          child: package.course.lessons.isEmpty
              ? const _EmptyPreviewModules()
              : Column(
                  children: [
                    for (
                      var index = 0;
                      index < package.course.lessons.length;
                      index++
                    )
                      Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: _PreviewLessonReviewCard(
                          lesson: package.course.lessons[index],
                          index: index,
                          onEdit: readOnly
                              ? null
                              : () => onEditStep(4, moduleIndex: index),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 34),
        _ReviewSurface(
          child: _PublishReviewSection(
            package: package,
            onEditSettings: readOnly ? null : () => onEditStep(5),
            onPublish: readOnly ? null : () => onEditStep(6),
          ),
        ),
      ],
    );
  }
}

class _ReviewSurface extends StatelessWidget {
  const _ReviewSurface({required this.child, this.tone = Colors.white});

  final Widget child;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(34),
      decoration: BoxDecoration(
        color: tone,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: KaiweColors.line),
      ),
      child: child,
    );
  }
}

class _PreviewTwoColumn extends StatelessWidget {
  const _PreviewTwoColumn({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 820) {
          return Column(children: [left, const SizedBox(height: 22), right]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 22),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

class _ReviewMetricWrap extends StatelessWidget {
  const _ReviewMetricWrap({required this.metrics});

  final List<_ReviewMetric> metrics;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final metric in metrics)
          Container(
            width: 148,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: KaiweColors.cream,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(metric.icon, size: 19, color: KaiweColors.mutedInk),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        metric.value,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        metric.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: KaiweColors.mutedInk,
                          fontSize: 12,
                        ),
                      ),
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

class _ReviewMetric {
  const _ReviewMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;
}

class _WorkspaceAnchor extends StatelessWidget {
  const _WorkspaceAnchor({
    required this.anchorKey,
    required this.title,
    required this.child,
    this.action,
  });

  final GlobalKey anchorKey;
  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: anchorKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontSize: 31, height: 1.1),
              ),
            ),
            ?action,
          ],
        ),
        const SizedBox(height: 26),
        child,
      ],
    );
  }
}

class _PreviewEditButton extends StatelessWidget {
  const _PreviewEditButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: KaiweColors.ink,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_outlined, color: Colors.white, size: 17),
              SizedBox(width: 9),
              Text('Edit', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewListSection extends StatelessWidget {
  const _ReviewListSection({
    required this.icon,
    required this.title,
    required this.emptyText,
    required this.items,
    this.onEdit,
  });

  final IconData icon;
  final String title;
  final String emptyText;
  final List<String> items;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 23))),
            if (onEdit != null)
              IconButton(
                tooltip: 'Edit',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 19),
              ),
          ],
        ),
        const SizedBox(height: 22),
        if (items.isEmpty)
          Text(
            emptyText,
            style: const TextStyle(
              color: KaiweColors.mutedInk,
              fontSize: 14,
              height: 1.6,
            ),
          )
        else
          for (final item in items) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 7),
                  child: CircleAvatar(
                    radius: 3,
                    backgroundColor: KaiweColors.ink,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: KaiweCourseText(
                    item,
                    style: const TextStyle(height: 1.65),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _PreviewLessonReviewCard extends StatelessWidget {
  const _PreviewLessonReviewCard({
    required this.lesson,
    required this.index,
    this.onEdit,
  });

  final LessonDraft lesson;
  final int index;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final contentBlocks = _visiblePreviewBlocks(lesson);
    final quizBlocks = lesson.blocks
        .where((block) => block.type == LessonBlockType.multipleChoice)
        .toList();
    return _ReviewSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LESSON ${index + 1}',
                      style: const TextStyle(letterSpacing: 8, fontSize: 11),
                    ),
                    const SizedBox(height: 14),
                    KaiweCourseText(
                      lesson.title,
                      style: const TextStyle(
                        fontFamily: 'Slippery Trial',
                        fontSize: 31,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              if (onEdit != null) _PreviewEditButton(onTap: onEdit!),
            ],
          ),
          const SizedBox(height: 26),
          for (final block in contentBlocks.take(4))
            _LessonBlockView(block: block),
          if (contentBlocks.length > 4) ...[
            const SizedBox(height: 20),
            Text(
              '${contentBlocks.length - 4} more content blocks',
              style: const TextStyle(color: KaiweColors.mutedInk),
            ),
          ],
          if (quizBlocks.isNotEmpty) ...[
            const SizedBox(height: 34),
            _QuizPanel(blocks: quizBlocks, isEditing: false),
          ],
        ],
      ),
    );
  }

  List<LessonBlock> _visiblePreviewBlocks(LessonDraft lesson) {
    final blocks = lesson.blocks
        .where((block) => block.type != LessonBlockType.multipleChoice)
        .toList();
    if (blocks.isEmpty) return blocks;

    final first = blocks.first;
    final firstTitle = (first.title ?? first.text ?? '').trim();
    if (_isHeadingBlock(first.type) &&
        firstTitle.toLowerCase() == lesson.title.trim().toLowerCase()) {
      return blocks.skip(1).toList();
    }
    return blocks;
  }

  bool _isHeadingBlock(LessonBlockType type) {
    return type == LessonBlockType.heading ||
        type == LessonBlockType.heading2 ||
        type == LessonBlockType.heading3;
  }
}

class _EmptyPreviewModules extends StatelessWidget {
  const _EmptyPreviewModules();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 38),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: KaiweColors.line),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No modules yet',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 12),
          Text(
            'Switch back to Edit and use Review Notes to generate lesson notes and build submodules.',
            style: TextStyle(fontSize: 15, height: 1.7, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _PublishReviewSection extends StatelessWidget {
  const _PublishReviewSection({
    required this.package,
    this.onEditSettings,
    this.onPublish,
  });

  final LearnPackage package;
  final VoidCallback? onEditSettings;
  final VoidCallback? onPublish;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Course Settings',
          style: TextStyle(
            fontFamily: 'Slippery Trial',
            fontSize: 31,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 24),
        _SettingsRow(
          label: 'Mastery threshold',
          value: '${(package.course.masteryRule.threshold * 100).round()}%',
        ),
        _SettingsRow(label: 'Tutor language', value: package.course.language),
        _SettingsRow(
          label: 'Package status',
          value: package.manifest.status.name,
        ),
        if (onEditSettings != null || onPublish != null) ...[
          const SizedBox(height: 26),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              if (onEditSettings != null)
                KaiwePillButton(
                  label: 'Edit Settings',
                  onTap: onEditSettings!,
                  icon: Icons.settings_outlined,
                  horizontalPadding: 28,
                  verticalPadding: 16,
                ),
              if (onPublish != null)
                KaiwePillButton(
                  label: 'Publish',
                  onTap: onPublish!,
                  icon: Icons.inventory_2_outlined,
                  horizontalPadding: 28,
                  verticalPadding: 16,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _WizardSection extends StatelessWidget {
  const _WizardSection({
    required this.stepNumber,
    required this.currentStep,
    required this.maxStepReached,
    required this.title,
    required this.child,
    required this.summary,
    required this.sectionKey,
    this.activeTitle,
  });

  final int stepNumber;
  final int currentStep;
  final int maxStepReached;
  final String title;
  final String? activeTitle;
  final Widget child;
  final Widget summary;
  final GlobalKey sectionKey;

  @override
  Widget build(BuildContext context) {
    final isActive = stepNumber == currentStep;
    final isCompleted = stepNumber < maxStepReached;
    final inactiveCard = isCompleted
        ? summary
        : Opacity(
            opacity: .42,
            child: _CollapsedSectionCard(
              eyebrow: 'Step $stepNumber',
              title: title,
              complete: false,
            ),
          );
    return KeyedSubtree(
      key: sectionKey,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isActive) ...[
              Text(
                activeTitle ?? title,
                style: const TextStyle(fontSize: 31, height: 1.1),
              ),
              const SizedBox(height: 16),
            ],
            if (isActive) child else inactiveCard,
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class _CompletedSummaryCard extends StatelessWidget {
  const _CompletedSummaryCard({
    required this.eyebrow,
    required this.title,
    required this.details,
    this.onEdit,
  });

  final String eyebrow;
  final String title;
  final String details;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onEdit,
      child: _CollapsedSectionCard(
        eyebrow: eyebrow,
        title: title,
        detail: details,
        complete: true,
      ),
    );
  }
}

class _CollapsedSectionCard extends StatelessWidget {
  const _CollapsedSectionCard({
    required this.eyebrow,
    required this.title,
    required this.complete,
    this.detail,
  });

  final String eyebrow;
  final String title;
  final bool complete;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 144),
      padding: const EdgeInsets.fromLTRB(40, 26, 34, 26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow.toUpperCase(),
                  style: const TextStyle(letterSpacing: 8, fontSize: 11),
                ),
                const SizedBox(height: 18),
                Text(title, style: const TextStyle(fontSize: 31)),
                if (detail != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: KaiweColors.mutedInk,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const _ReviewDropdown(),
          const SizedBox(width: 18),
          complete ? const _CheckBubble() : const _DimmedCheckBubble(),
        ],
      ),
    );
  }
}

class _DimmedCheckBubble extends StatelessWidget {
  const _DimmedCheckBubble();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: const BoxDecoration(
        color: Color(0xFFEDEEEA),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.more_horiz, color: Color(0xFF90938A), size: 24),
    );
  }
}

class _AddContentCard extends StatelessWidget {
  const _AddContentCard({
    required this.sources,
    required this.pickingImages,
    required this.pickingAudio,
    required this.onAddText,
    required this.onTakePicture,
    required this.onAddAudio,
    required this.onRemove,
    required this.onPreview,
    required this.onNext,
  });

  final List<DraftSourceItem> sources;
  final bool pickingImages;
  final bool pickingAudio;
  final VoidCallback onAddText;
  final VoidCallback onTakePicture;
  final VoidCallback onAddAudio;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onPreview;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Add your existing lesson notes.',
          style: TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 24),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(34, 34, 34, 52),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(48),
            border: Border.all(color: const Color(0xFFE8E9E5)),
          ),
          child: Column(
            children: [
              if (sources.isEmpty)
                Container(
                  height: 68,
                  margin: const EdgeInsets.only(bottom: 34),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F0EF),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Text(
                    'No source content added yet.',
                    style: TextStyle(color: KaiweColors.mutedInk),
                  ),
                )
              else ...[
                for (var index = 0; index < sources.length; index++) ...[
                  _SourceListTile(
                    source: sources[index],
                    onTap: () => onPreview(index),
                    onDelete: () => onRemove(index),
                  ),
                  if (index < sources.length - 1) const SizedBox(height: 10),
                ],
                const SizedBox(height: 40),
              ],
              const Text('Add Source', style: TextStyle(fontSize: 17)),
              const SizedBox(height: 22),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 44),
                child: Wrap(
                  spacing: 18,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: [
                    _SourcePillButton(
                      label: pickingImages ? 'Opening...' : 'Add Images',
                      iconPath: KaiweAssets.textCapture,
                      onTap: pickingImages ? null : onTakePicture,
                    ),
                    _SourcePillButton(
                      label: pickingAudio ? 'Opening...' : 'Add Audio',
                      iconPath: KaiweAssets.attachment,
                      onTap: pickingAudio ? null : onAddAudio,
                    ),
                    _SourcePillButton(
                      label: 'Add Text',
                      iconPath: KaiweAssets.text,
                      onTap: onAddText,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 34),
        _StepNextButton(onTap: onNext),
      ],
    );
  }
}

class _ReviewNotesCard extends StatelessWidget {
  const _ReviewNotesCard({
    required this.sources,
    required this.generating,
    required this.errorText,
    required this.completed,
    required this.hasGeneratedLessonPlan,
    required this.editorKey,
    required this.lessonPlanDocument,
    required this.onNext,
    required this.onLessonPlanSaved,
    required this.onLessonPlanPatch,
    required this.onEditWithGemma,
  });

  final List<DraftSourceItem> sources;
  final bool generating;
  final String? errorText;
  final bool completed;
  final bool hasGeneratedLessonPlan;
  final GlobalKey<_BlockEditorState> editorKey;
  final LessonDraft? lessonPlanDocument;
  final VoidCallback onNext;
  final Future<void> Function(LessonDraft lesson) onLessonPlanSaved;
  final Future<LessonDraft> Function(
    LearnPatch patch,
    LessonDraft currentLesson,
  )
  onLessonPlanPatch;
  final Future<GemmaEditResponse> Function(
    GemmaEditTarget target,
    String instruction,
    String? audioPath,
  )
  onEditWithGemma;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          lessonPlanDocument == null
              ? 'Confirm the lesson notes Kaiwe should use before course sections are built.'
              : 'Review and edit the generated lesson-plan document before building submodules.',
          style: TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 26),
        if (lessonPlanDocument == null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(44),
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(34, 28, 34, 34),
              decoration: BoxDecoration(
                color: const Color(0xFFD9DAD6),
                borderRadius: BorderRadius.circular(34),
              ),
              child: generating
                  ? const _PreparingLessonPlanCard()
                  : sources.isEmpty
                  ? const Text(
                      'No source content has been added. Gemma will create a lesson plan from the course title, subject, grade, and curriculum.',
                      style: TextStyle(fontSize: 14, height: 1.8),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final source in sources) ...[
                          _ReviewSourceBlock(source: source),
                          const SizedBox(height: 20),
                        ],
                      ],
                    ),
            ),
          )
        else
          Column(
            children: [
              if (generating) const _LessonPlanGeneratingBanner(),
              if (errorText != null) ...[
                _GenerationErrorBanner(message: errorText!),
                const SizedBox(height: 18),
              ],
              _BlockEditor(
                key: editorKey,
                lesson: lessonPlanDocument!,
                label: 'Lesson Plan',
                onSaved: onLessonPlanSaved,
                onPatch: onLessonPlanPatch,
                onEditWithGemma: onEditWithGemma,
              ),
            ],
          ),
        if (lessonPlanDocument == null && errorText != null) ...[
          const SizedBox(height: 18),
          _GenerationErrorBanner(message: errorText!),
        ],
        const SizedBox(height: 34),
        Align(
          alignment: Alignment.center,
          child: KaiwePillButton(
            label: generating
                ? 'Generating...'
                : completed && hasGeneratedLessonPlan
                ? 'Next'
                : completed
                ? 'Restore Lesson Plan'
                : hasGeneratedLessonPlan
                ? 'Proceed'
                : errorText != null
                ? 'Retry'
                : 'Generate Lesson Plan',
            onTap: generating ? () {} : onNext,
            icon: Icons.arrow_forward,
            horizontalPadding: 52,
            verticalPadding: 22,
          ),
        ),
      ],
    );
  }
}

class _PreparingLessonPlanCard extends StatelessWidget {
  const _PreparingLessonPlanCard();
  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        SizedBox(width: 14),
        Text(
          'Preparing lesson plan...',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _LessonPlanGeneratingBanner extends StatelessWidget {
  const _LessonPlanGeneratingBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6D6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 12),
          Text('Building sections...', style: TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

class _SourceListTile extends StatelessWidget {
  const _SourceListTile({
    required this.source,
    required this.onTap,
    required this.onDelete,
  });

  final DraftSourceItem source;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF0F0EF),
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          child: Row(
            children: [
              SvgPicture.asset(
                source.kind == DraftSourceKind.audio
                    ? KaiweAssets.attachment
                    : source.kind == DraftSourceKind.image
                    ? KaiweAssets.textCapture
                    : KaiweAssets.text,
                width: 19,
                colorFilter: const ColorFilter.mode(
                  KaiweColors.ink,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(source.name, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 5),
                    Text(
                      source.tileSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: KaiweColors.mutedInk,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _DeleteIconButton(onTap: onDelete),
            ],
          ),
        ),
      ),
    );
  }
}

void _showSourcePreview(
  BuildContext context,
  DraftSourceItem source,
  List<DraftSourceItem> sources,
) {
  final images = sources.where((item) => item.isImage).toList();
  final initialImageIndex = images.indexWhere((item) => item.id == source.id);
  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return _SourcePreviewDialog(
        source: source,
        images: images,
        initialImageIndex: initialImageIndex < 0 ? 0 : initialImageIndex,
      );
    },
  );
}

class _SourcePreviewDialog extends StatefulWidget {
  const _SourcePreviewDialog({
    required this.source,
    required this.images,
    required this.initialImageIndex,
  });

  final DraftSourceItem source;
  final List<DraftSourceItem> images;
  final int initialImageIndex;

  @override
  State<_SourcePreviewDialog> createState() => _SourcePreviewDialogState();
}

class _SourcePreviewDialogState extends State<_SourcePreviewDialog> {
  late int _imageIndex = widget.initialImageIndex;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 620,
        constraints: const BoxConstraints(maxHeight: 680),
        padding: const EdgeInsets.all(30),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.source.isImage && widget.images.isNotEmpty
                        ? widget.images[_imageIndex].name
                        : widget.source.name,
                    style: const TextStyle(fontSize: 24, height: 1.1),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Flexible(child: _previewBody()),
          ],
        ),
      ),
    );
  }

  Widget _previewBody() {
    if (widget.source.kind == DraftSourceKind.text) {
      return SingleChildScrollView(
        child: Text(
          widget.source.text?.trim().isEmpty ?? true
              ? 'No text was saved for this source.'
              : widget.source.text!.trim(),
          style: const TextStyle(fontSize: 15, height: 1.7),
        ),
      );
    }

    if (widget.source.isImage && widget.images.isNotEmpty) {
      final image = widget.images[_imageIndex];
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 420,
            width: double.infinity,
            decoration: BoxDecoration(
              color: KaiweColors.cream,
              borderRadius: BorderRadius.circular(24),
            ),
            clipBehavior: Clip.antiAlias,
            child: image.bytes == null
                ? const Center(child: Text('Image preview is unavailable.'))
                : Image.memory(image.bytes!, fit: BoxFit.contain),
          ),
          if (widget.images.length > 1) ...[
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: _imageIndex == 0
                      ? null
                      : () => setState(() => _imageIndex--),
                  icon: const Icon(Icons.arrow_back),
                ),
                Text('${_imageIndex + 1} / ${widget.images.length}'),
                IconButton(
                  onPressed: _imageIndex == widget.images.length - 1
                      ? null
                      : () => setState(() => _imageIndex++),
                  icon: const Icon(Icons.arrow_forward),
                ),
              ],
            ),
          ],
        ],
      );
    }

    if (widget.source.isAudio) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: KaiweColors.cream,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          '${widget.source.summary}\n\nGemini will receive this audio source directly when generating the lesson plan.',
          style: const TextStyle(fontSize: 15, height: 1.7),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: KaiweColors.cream,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(
        widget.source.extractedText?.trim().isNotEmpty ?? false
            ? widget.source.extractedText!.trim()
            : '${widget.source.summary}\n\nText extraction was not available for this file.',
        style: const TextStyle(fontSize: 15, height: 1.7),
      ),
    );
  }
}

class _GenerationErrorBanner extends StatelessWidget {
  const _GenerationErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE7E1),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Color(0xFF9F2F24), size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF9F2F24),
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewSourceBlock extends StatelessWidget {
  const _ReviewSourceBlock({required this.source});

  final DraftSourceItem source;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .82),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                source.kind == DraftSourceKind.audio
                    ? KaiweAssets.attachment
                    : source.kind == DraftSourceKind.image
                    ? KaiweAssets.textCapture
                    : KaiweAssets.text,
                width: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  source.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            source.reviewText,
            style: const TextStyle(fontSize: 14, height: 1.8),
          ),
        ],
      ),
    );
  }
}

class _SourcePillButton extends StatelessWidget {
  const _SourcePillButton({
    required this.label,
    required this.iconPath,
    required this.onTap,
  });

  final String label;
  final String iconPath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 208,
      child: Material(
        color: KaiweColors.ink,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          child: SizedBox(
            height: 54,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SvgPicture.asset(
                    iconPath,
                    width: 18,
                    height: 18,
                    colorFilter: const ColorFilter.mode(
                      Colors.white,
                      BlendMode.srcIn,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteIconButton extends StatelessWidget {
  const _DeleteIconButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Center(
            child: SvgPicture.asset(
              KaiweAssets.delete,
              width: 15,
              colorFilter: const ColorFilter.mode(
                KaiweColors.red,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _showAddTextDialog(
  BuildContext context,
  ValueChanged<String> onTextAdded, {
  String? initialText,
  String title = 'Add Text Source',
  String actionLabel = 'Add Text',
}) {
  final controller = TextEditingController(text: initialText);
  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          width: 520,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 24, height: 1.1)),
              const SizedBox(height: 12),
              const Text(
                'Type or paste lesson notes, curriculum notes, or classroom material.',
                style: TextStyle(color: KaiweColors.mutedInk, height: 1.5),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F3F1),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 7,
                  maxLines: 9,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Enter your course notes here...',
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: () {
                      final text = controller.text.trim();
                      if (text.isNotEmpty) onTextAdded(text);
                      Navigator.of(dialogContext).pop();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: KaiweColors.yellowBright,
                      foregroundColor: KaiweColors.ink,
                    ),
                    child: Text(actionLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DeleteCourseDialog extends StatelessWidget {
  const _DeleteCourseDialog({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 480,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: KaiweColors.red,
          borderRadius: BorderRadius.circular(32),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Delete this course?',
              style: TextStyle(color: Colors.white, fontSize: 28, height: 1.1),
            ),
            const SizedBox(height: 18),
            Text(
              "This deletes \"$title\" from this device only. Shared courses cannot be deleted from other users' devices or accounts, and existing .learn exports will continue to work.",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: KaiweColors.red,
                  ),
                  child: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
