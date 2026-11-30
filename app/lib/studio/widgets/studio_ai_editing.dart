part of '../screens/draft_editor_screen.dart';

typedef _OpenStudioAi =
    void Function(_BlockEditorState editor, KaiweAiEditTarget target);
typedef _ShowStudioAiBlock = Future<void> Function(GlobalKey key);

class _StudioAiEditing {
  _StudioAiEditing(this.editor);

  final _BlockEditorState editor;
  final _diffs = <String, _StudioBlockDiff>{};
  final _removedKeys = <String, GlobalKey>{};
  Timer? _animationTimer;
  bool _animating = false;
  bool _savingAiEdit = false;
  int _presentation = 0;

  void dispose() => _animationTimer?.cancel();

  KaiweAiEditTarget get wholeLessonTarget => KaiweAiEditTarget(
    kind: KaiweAiEditTargetKind.lesson,
    label: editor._titleController.text,
    lessonId: editor.widget.lesson.id,
  );

  void openBlock(LessonBlock block, TextSelection? selection) {
    final text = editor._primaryControllers[block.id]?.text ?? '';
    final hasSelection =
        selection != null &&
        selection.isValid &&
        !selection.isCollapsed &&
        selection.end <= text.length;
    final label = (block.title ?? _aiBlockText(block)).split('\n').first.trim();
    editor.widget.onOpenAi(
      editor,
      KaiweAiEditTarget(
        kind: hasSelection
            ? KaiweAiEditTargetKind.selection
            : KaiweAiEditTargetKind.block,
        lessonId: editor.widget.lesson.id,
        blockId: block.id,
        label: label.isEmpty ? 'Text block' : _plainAiTitle(label),
        selectedText: hasSelection ? selection.textInside(text) : null,
        selectionStart: hasSelection ? selection.start : null,
        selectionEnd: hasSelection ? selection.end : null,
      ),
    );
  }

  Future<KaiweAiPanelReply> submit(
    LearnPackage package,
    KaiweAiEditTarget target,
    String instruction,
    String? audioPath,
    InferenceCancellationToken token,
    List<KaiweAiEditTurn> history,
    ValueChanged<InferenceProgress> onProgress,
  ) async {
    if (!editor.mounted) throw StateError('Open the lesson to continue.');
    final services = KaiweScope.of(editor.context);
    final baseline = editor._lessonFromControllers();
    final scope = _scopedBlocks(baseline, target);
    if (target.blockId != null && scope.isEmpty) {
      throw StateError('The selected block was removed. Choose a new scope.');
    }
    final scopedTarget = KaiweAiEditTarget(
      kind: target.kind,
      label: target.label,
      lessonId: baseline.id,
      blockId: target.blockId,
      selectedText: target.selectedText,
      selectionStart: target.selectionStart,
      selectionEnd: target.selectionEnd,
      allowedBlockIds: scope.map((block) => block.id).toList(),
    );
    final document = package.copyWith(
      course: package.course.copyWith(lessons: [baseline]),
    );
    final result = await services.editService.edit(
      package: document,
      instruction: instruction,
      target: scopedTarget,
      audioAssetPath: audioPath,
      cancellationToken: token,
      recentTurns: history,
      onProgress: onProgress,
    );
    token.throwIfCancelled();
    final response = result.response;
    final wantsAddition =
        RegExp(
          r'\b(add|insert|append|include)\b',
          caseSensitive: false,
        ).hasMatch(instruction) &&
        !RegExp(
          r'\b(replace|rewrite|remove|delete)\b',
          caseSensitive: false,
        ).hasMatch(instruction);
    final wantsNewExample =
        wantsAddition &&
        RegExp(
          r'\b(example|scenario)s?\b',
          caseSensitive: false,
        ).hasMatch(instruction) &&
        !RegExp(
          r'\b(duplicate|copy exactly)\b',
          caseSensitive: false,
        ).hasMatch(instruction);
    final edits = response.actions
        .where(
          (action) => switch (action.type) {
            AiEditActionType.askQuestion ||
            AiEditActionType.suggest ||
            AiEditActionType.noAction => false,
            _ => true,
          },
        )
        .toList();
    if (edits.isEmpty &&
        response.editActions.any((action) => action.isMutating)) {
      throw StateError(
        'Kaiwe AI could not apply that edit to the active scope.',
      );
    }
    final proposal = response.editActions
        .where((action) => action.canApplyProposal)
        .firstOrNull;

    Future<KaiweAiChange> apply(
      List<AiEditAction> actions, {
      InferenceCancellationToken? cancellation,
    }) async {
      if (!editor.mounted) {
        throw StateError('Open the lesson to apply this edit.');
      }
      if (!_sameLesson(baseline, editor._lessonFromControllers())) {
        throw StateError(
          'The lesson changed during this request. Ask Kaiwe AI again.',
        );
      }
      var next = document;
      for (final action in actions) {
        next = services.actionApplier.apply(
          next,
          _scopedAction(
            action,
            baseline,
            scopedTarget,
            wantsAddition: wantsAddition,
            wantsNewExample: wantsNewExample,
          ),
          preserveExistingIds: true,
        );
      }
      final beforeIssues = const LearnValidator()
          .validate(document, level: LearnValidationLevel.preview)
          .issues
          .map((issue) => issue.message)
          .toSet();
      final newIssues = const LearnValidator()
          .validate(next, level: LearnValidationLevel.preview)
          .issues
          .where((issue) => !beforeIssues.contains(issue.message));
      if (newIssues.isNotEmpty) {
        throw StateError(
          'The proposed action would create an incomplete or invalid block.',
        );
      }
      final after = next.course.lessons.single;
      final changes = _studioDiffs(baseline, after);
      if (changes.isEmpty) {
        throw const _NoAiChange();
      }
      await _commit(baseline, after, token: cancellation);
      final changeId = Object();
      _lastChange = changeId;
      unawaited(_present(changes));
      final first = changes.values.first;
      final added = changes.values.where((diff) => diff.before == null).length;
      final removed = changes.values.where((diff) => diff.after == null).length;
      final edited = changes.length - added - removed;
      final before = first.before;
      final changed = first.after;
      final listChanges =
          before != null &&
              changed != null &&
              (changed.type == LessonBlockType.bulletList ||
                  changed.type == LessonBlockType.numberedList)
          ? _listItemDiffs(before.text, changed.text ?? '')
                .where((item) => item.added || item.edited || item.removed)
                .toList()
          : null;
      final summary = listChanges != null && changes.length == 1
          ? _changeSummary(
              listChanges.where((item) => item.added).length,
              listChanges.where((item) => item.edited).length,
              listChanges.where((item) => item.removed).length,
              'item',
            )
          : _changeSummary(added, edited, removed, 'block');
      return KaiweAiChange(
        summary: target.blockId == null
            ? summary
            : '$summary · ${target.label}',
        before:
            listChanges
                ?.map((item) => item.before)
                .whereType<String>()
                .join('\n') ??
            (before == null ? null : _aiBlockText(before)),
        after:
            listChanges
                ?.map((item) => item.after)
                .whereType<String>()
                .join('\n') ??
            (changed == null ? null : _aiBlockText(changed)),
        onShow: () => _present(
          changes,
          mark: identical(_lastChange, changeId),
          replay: true,
        ),
        onAccept: () {
          if (identical(_lastChange, changeId)) clearMarkers();
        },
        onUndo: () => _undoChange(baseline, changes),
      );
    }

    KaiweAiChange? change;
    try {
      change = edits.isEmpty ? null : await apply(edits, cancellation: token);
    } on _NoAiChange {
      return KaiweAiPanelReply(
        response: KaiweAiEditResponse(
          message:
              'Nothing needed changing there. Tell me what to change, '
              'for example "make this simpler for Primary 1" or '
              '"add a local example".',
          route: response.route,
        ),
      );
    }
    return KaiweAiPanelReply(
      response: response,
      change: change,
      proposalText: proposal?.proposedText,
      proposalTarget: proposal?.targetId,
      onApply: proposal == null
          ? null
          : () => apply([_proposalAction(proposal, baseline, scopedTarget)]),
    );
  }

  Object? _lastChange;

  AiEditAction _proposalAction(
    KaiweAiEditAction proposal,
    LessonDraft lesson,
    KaiweAiEditTarget target,
  ) {
    if (proposal.targetType == KaiweAiEditTargetType.lesson ||
        proposal.targetType == KaiweAiEditTargetType.section) {
      final scope = _scopedBlocks(lesson, target);
      return AiEditAction(
        type: AiEditActionType.insertContentBlock,
        lessonId: lesson.id,
        referenceId: proposal.targetId.isEmpty
            ? scope.lastOrNull?.id
            : proposal.targetId,
        position: 'after',
        payload: {'type': 'markdown', 'text': proposal.proposedText},
      );
    }
    return proposal.toAiEditAction()!;
  }

  AiEditAction _scopedAction(
    AiEditAction action,
    LessonDraft lesson,
    KaiweAiEditTarget target, {
    required bool wantsAddition,
    required bool wantsNewExample,
  }) {
    final scope = _scopedBlocks(lesson, target);
    final id = action.targetId.isEmpty ? target.blockId ?? '' : action.targetId;
    final block = scope.where((block) => block.id == id).firstOrNull;
    final restricted = target.blockId != null;
    if (target.kind == KaiweAiEditTargetKind.selection) {
      final start = target.selectionStart!;
      final end = target.selectionEnd!;
      final text = block == null ? '' : _aiEditableText(block);
      if (action.type != AiEditActionType.replace ||
          action.value.isEmpty ||
          end > text.length ||
          text.substring(start, end) != target.selectedText) {
        throw StateError('The edit no longer matches the selected text.');
      }
      return _replaceText(block!, text.replaceRange(start, end, action.value));
    }
    switch (action.type) {
      case AiEditActionType.replace:
        if (block != null &&
            action.value.trim().isNotEmpty &&
            block.question == null) {
          if (_headingLevel(block.type) != null) {
            if (wantsAddition) {
              return _addBelowHeading(
                action.value,
                block,
                lesson,
                scope,
                stripExampleHeadings: wantsNewExample,
              );
            }
            if (action.value.trim().contains('\n')) {
              throw StateError(
                'Kaiwe AI tried to put lesson content in a heading. Ask for an insertion below the heading.',
              );
            }
          }
          return _replaceText(block, action.value);
        }
      case AiEditActionType.insertContentBlock:
      case AiEditActionType.append:
        final requestedAnchor =
            action.referenceId ??
            (action.targetId.isEmpty ? null : action.targetId);
        final anchor = requestedAnchor == lesson.id ? null : requestedAnchor;
        final targetSection =
            action.type == AiEditActionType.append &&
                action.lessonId != null &&
                action.lessonId != lesson.id
            ? _scopedBlocks(
                lesson,
                KaiweAiEditTarget(
                  kind: KaiweAiEditTargetKind.block,
                  label: '',
                  blockId: action.lessonId,
                ),
              ).where((block) => scope.contains(block)).lastOrNull?.id
            : null;
        if ((action.lessonId == null ||
                action.lessonId == lesson.id ||
                scope.any((block) => block.id == action.lessonId)) &&
            (anchor == null || scope.any((block) => block.id == anchor))) {
          var payload = action.type == AiEditActionType.append
              ? {'type': 'markdown', 'text': action.value}
              : action.payload;
          final example = payload['text'] ?? payload['content'];
          if (wantsNewExample &&
              payload['type'] == 'markdown' &&
              example is String) {
            final text = _newSectionText(
              example,
              scope,
              stripExampleHeadings: true,
            );
            payload = {'type': 'markdown', 'text': text};
          }
          final afterSection =
              wantsNewExample &&
              anchor != null &&
              anchor == target.blockId &&
              scope.isNotEmpty &&
              _headingLevel(scope.first.type) != null;
          return AiEditAction(
            type: AiEditActionType.insertContentBlock,
            lessonId: lesson.id,
            referenceId:
                (afterSection ? scope.last.id : anchor) ??
                targetSection ??
                (restricted ? scope.lastOrNull?.id : null),
            position: 'after',
            payload: payload,
          );
        }
      case AiEditActionType.updateQuizQuestion:
        if (block?.question != null) return action;
      case AiEditActionType.removeContentBlock:
        if (block != null) return action;
      default:
        break;
    }
    throw StateError(
      'Kaiwe AI returned a change outside the active editing scope.',
    );
  }

  AiEditAction _addBelowHeading(
    String proposed,
    LessonBlock heading,
    LessonDraft lesson,
    List<LessonBlock> scope, {
    required bool stripExampleHeadings,
  }) {
    final section = _scopedBlocks(
      lesson,
      KaiweAiEditTarget(
        kind: KaiweAiEditTargetKind.block,
        label: '',
        blockId: heading.id,
      ),
    ).where(scope.contains).toList();
    return AiEditAction(
      type: AiEditActionType.insertContentBlock,
      lessonId: lesson.id,
      referenceId: section.last.id,
      position: 'after',
      payload: {
        'type': 'markdown',
        'text': _newSectionText(
          proposed,
          section,
          stripExampleHeadings: stripExampleHeadings,
        ),
      },
    );
  }

  String _newSectionText(
    String proposed,
    List<LessonBlock> section, {
    required bool stripExampleHeadings,
  }) {
    String normalized(String text) =>
        _plainAiTitle(text).replaceAll(RegExp(r'\s+'), ' ').trim();
    final existing = section
        .map((item) => normalized(_aiBlockText(item)))
        .toSet();
    final text = proposed
        .trim()
        .split(RegExp(r'\r?\n[ \t]*\r?\n'))
        .map(
          (part) => stripExampleHeadings
              ? part
                    .replaceFirst(RegExp(r'^#{1,6}[ \t]+[^\r\n]*(\r?\n|$)'), '')
                    .trim()
              : part,
        )
        .where(
          (part) =>
              part.trim().isNotEmpty && !existing.contains(normalized(part)),
        )
        .join('\n\n');
    if (text.trim().isEmpty) {
      throw StateError(
        'Kaiwe AI repeated content already in this section. Try again for different material.',
      );
    }
    return text;
  }

  Future<void> _commit(
    LessonDraft expected,
    LessonDraft next, {
    InferenceCancellationToken? token,
  }) async {
    if (_savingAiEdit) throw StateError('Wait for the current edit to finish.');
    editor._updateAi(() => _savingAiEdit = true);
    try {
      await editor.saveNow();
      token?.throwIfCancelled();
      if (!editor.mounted) throw StateError('The lesson has been closed.');
      if (!_sameLesson(expected, editor._lessonFromControllers())) {
        throw StateError('The lesson changed. Ask Kaiwe AI again.');
      }
      await editor.widget.onSaved(next);
      if (editor.mounted) editor._installAiLesson(next);
    } finally {
      if (editor.mounted) editor._updateAi(() => _savingAiEdit = false);
    }
  }

  Future<void> _undoChange(
    LessonDraft baseline,
    Map<String, _StudioBlockDiff> changes,
  ) async {
    if (!editor.mounted) throw StateError('Open the lesson to undo this edit.');
    final current = editor._lessonFromControllers();
    final byId = {for (final block in current.blocks) block.id: block};
    for (final entry in changes.entries) {
      if (!_sameBlock(entry.value.after, byId[entry.key])) {
        throw StateError(
          'The affected content has already been changed or undone.',
        );
      }
    }
    final restored = [
      for (final block in current.blocks)
        if (!changes.containsKey(block.id))
          block
        else
          ?changes[block.id]!.before,
    ];
    // Reinsert removed blocks relative to the nearest surviving predecessor.
    for (final block in baseline.blocks) {
      if (changes[block.id] case _StudioBlockDiff(after: null)) {
        final previous = baseline.blocks
            .takeWhile((item) => item.id != block.id)
            .map((item) => item.id)
            .toSet();
        final index = restored.lastIndexWhere(
          (item) => previous.contains(item.id),
        );
        restored.insert(index + 1, block);
      }
    }
    await _commit(current, current.copyWith(blocks: restored));
    for (final id in changes.keys) {
      _diffs.remove(id);
    }
    stopAnimation();
    if (editor.mounted) editor._updateAi(() {});
  }

  Future<void> _present(
    Map<String, _StudioBlockDiff> changes, {
    bool mark = true,
    bool replay = false,
  }) async {
    if (!editor.mounted) return;
    final revision = ++_presentation;
    if (mark) {
      _animationTimer?.cancel();
      editor._updateAi(() {
        _animating = false;
        if (!replay) {
          _removedKeys.clear();
          _diffs
            ..clear()
            ..addAll(changes);
        }
      });
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!editor.mounted || revision != _presentation) return;
    final first =
        changes.keys
            .map((id) => editor._blockKeys[id] ?? _removedKeys[id])
            .whereType<GlobalKey>()
            .firstOrNull ??
        editor._blockKeys[editor._blocks.firstOrNull?.id];
    if (first != null) await editor.widget.onShowAiBlock(first);
    if (!editor.mounted ||
        revision != _presentation ||
        !mark ||
        MediaQuery.disableAnimationsOf(editor.context)) {
      return;
    }
    editor._updateAi(() => _animating = true);
    _animationTimer = Timer(const Duration(milliseconds: 1100), stopAnimation);
  }

  void stopAnimation() {
    _presentation++;
    _animationTimer?.cancel();
    if (editor.mounted && _animating) {
      editor._updateAi(() => _animating = false);
    }
  }

  void clearMarkers() {
    stopAnimation();
    if (!editor.mounted) return;
    editor._updateAi(() {
      _diffs.clear();
      _removedKeys.clear();
    });
  }

  Iterable<Widget> removedBefore(String? nextId) sync* {
    for (final entry in _diffs.entries) {
      final diff = entry.value;
      if (diff.after != null || diff.nextId != nextId) continue;
      yield Container(
        key: _removedKeys.putIfAbsent(entry.key, GlobalKey.new),
        padding: const EdgeInsets.only(left: _BlockEditorState.gutterWidth),
        child: _animating
            ? _AiDiffMotion(
                removed: true,
                child: _removedText(_aiBlockText(diff.before!)),
              )
            : const SizedBox.shrink(),
      );
    }
  }

  void onHumanEdit() {
    final snapshot = editor._snapshot();
    final byId = {for (final block in snapshot.blocks) block.id: block};
    final previousCount = _diffs.length;
    _diffs.removeWhere((id, diff) => !_sameBlock(diff.after, byId[id]));
    stopAnimation();
    if (_diffs.length != previousCount) editor._updateAi(() {});
  }
}

String _changeSummary(int added, int edited, int removed, String noun) => [
  if (added > 0) 'Added $added $noun${added == 1 ? '' : 's'}',
  if (edited > 0) 'Edited $edited $noun${edited == 1 ? '' : 's'}',
  if (removed > 0) 'Removed $removed $noun${removed == 1 ? '' : 's'}',
].join(' · ');

List<LessonBlock> _scopedBlocks(LessonDraft lesson, KaiweAiEditTarget target) {
  if (target.blockId == null) return lesson.blocks;
  final start = lesson.blocks.indexWhere((block) => block.id == target.blockId);
  if (start < 0) return const [];
  final first = lesson.blocks[start];
  final level = _sectionLevel(first);
  if (level == null || target.kind == KaiweAiEditTargetKind.selection) {
    return [first];
  }
  return [
    first,
    ...lesson.blocks
        .skip(start + 1)
        .takeWhile((block) => (_sectionLevel(block) ?? 4) > level),
  ];
}

int? _sectionLevel(LessonBlock block) =>
    _headingLevel(block.type) ??
    (block.type == LessonBlockType.paragraph && block.title?.isNotEmpty == true
        ? 2
        : null);

int? _headingLevel(LessonBlockType type) => switch (type) {
  LessonBlockType.heading => 1,
  LessonBlockType.heading2 => 2,
  LessonBlockType.heading3 => 3,
  _ => null,
};

String _plainAiTitle(String text) =>
    text.replaceFirst(RegExp(r'^\s*#{1,6}\s+'), '').replaceAll('**', '').trim();

String _aiTextField(LessonBlock block) {
  if (_headingLevel(block.type) != null) return 'title';
  if (block.prompt != null) return 'prompt';
  return 'text';
}

String _aiEditableText(LessonBlock block) => switch (_aiTextField(block)) {
  'title' => block.title ?? block.text ?? '',
  'prompt' => block.prompt ?? '',
  _ => block.text ?? '',
};

AiEditAction _replaceText(LessonBlock block, String value) {
  final field = _aiTextField(block);
  return AiEditAction(
    type: AiEditActionType.replace,
    targetId: block.id,
    field: field,
    value: value,
    payload: field == 'title' ? {'text': value} : const {},
  );
}

String _aiBlockText(LessonBlock block) =>
    block.question?.question ??
    (block.text?.isNotEmpty == true
        ? block.text!
        : block.title ?? block.prompt ?? '');

bool _sameLesson(LessonDraft a, LessonDraft b) =>
    jsonEncode(a.toJson()) == jsonEncode(b.toJson());

bool _sameBlock(LessonBlock? a, LessonBlock? b) =>
    jsonEncode(a?.toJson()) == jsonEncode(b?.toJson());

class _StudioBlockDiff {
  const _StudioBlockDiff({this.before, this.after, this.nextId});

  final LessonBlock? before;
  final LessonBlock? after;
  final String? nextId;
}

Map<String, _StudioBlockDiff> _studioDiffs(
  LessonDraft before,
  LessonDraft after,
) {
  final old = {for (final block in before.blocks) block.id: block};
  final updated = {for (final block in after.blocks) block.id: block};
  final removed = <String?, List<LessonBlock>>{};
  String? nextId;
  for (final block in before.blocks.reversed) {
    if (updated.containsKey(block.id)) {
      nextId = block.id;
    } else {
      (removed[nextId] ??= []).add(block);
    }
  }
  return {
    for (final block in after.blocks) ...{
      for (final deleted
          in (removed[block.id] ?? const <LessonBlock>[]).reversed)
        deleted.id: _StudioBlockDiff(before: deleted, nextId: block.id),
      if (!_sameBlock(old[block.id], block))
        block.id: _StudioBlockDiff(before: old[block.id], after: block),
    },
    for (final deleted in (removed[null] ?? const <LessonBlock>[]).reversed)
      deleted.id: _StudioBlockDiff(before: deleted),
  };
}

const _aiAddedColor = Color(0xFF4A9C74);
const _aiEditedColor = Color(0xFFB98537);
const _aiRemovedColor = Color(0xFF9F4848);

class _AiDocumentBlock extends StatelessWidget {
  const _AiDocumentBlock({
    required this.diff,
    required this.animating,
    required this.child,
  });

  final _StudioBlockDiff? diff;
  final bool animating;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final diff = this.diff;
    if (diff == null) return child;
    final before = diff.before;
    final after = diff.after!;
    final added = before == null;
    final list =
        after.type == LessonBlockType.bulletList ||
        after.type == LessonBlockType.numberedList;
    final tint = added ? _aiAddedColor : _aiEditedColor;
    final marked = Stack(
      key: ValueKey('ai-${added ? 'added' : 'edited'}-block-${after.id}'),
      clipBehavior: Clip.none,
      children: [
        if (animating && !list)
          Positioned.fill(
            child: ColoredBox(color: _aiAddedColor.withValues(alpha: .09)),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (animating && before != null && !list)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
                child: _removedText(_aiBlockText(before)),
              ),
            child,
          ],
        ),
        Positioned(
          left: -8,
          top: 3,
          bottom: 3,
          width: 2,
          child: ColoredBox(color: tint.withValues(alpha: .75)),
        ),
      ],
    );
    return animating && added ? _AiDiffMotion(child: marked) : marked;
  }
}

Widget _removedText(String text) => KaiweCourseText(
  text,
  style: const TextStyle(
    fontSize: 15,
    height: 1.55,
    color: _aiRemovedColor,
    decoration: TextDecoration.lineThrough,
  ),
);

class _AiDiffMotion extends StatelessWidget {
  const _AiDiffMotion({required this.child, this.removed = false});

  final Widget child;
  final bool removed;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: removed ? 1 : 0, end: removed ? 0 : 1),
    duration: Duration(milliseconds: removed ? 620 : 340),
    curve: Curves.easeInOut,
    child: child,
    builder: (context, value, child) => ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: value,
        child: Opacity(opacity: value, child: child),
      ),
    ),
  );
}

class _AiListItemDiff {
  const _AiListItemDiff(this.before, this.after, this.index);

  final String? before;
  final String? after;
  final int index;

  bool get added => before == null;
  bool get removed => after == null;
  bool get edited => !added && !removed && before != after;
}

List<_AiListItemDiff> _listItemDiffs(String? before, String after) {
  final old = before?.split('\n') ?? const <String>[];
  final next = after.split('\n');
  // Align unchanged lines first, then pair replacements within each gap.
  // Cap the matrix for unusually long lists.
  if (old.length * next.length > 40000) {
    return [
      for (var i = 0; i < next.length; i++)
        _AiListItemDiff(i < old.length ? old[i] : null, next[i], i),
    ];
  }
  final lcs = List.generate(
    old.length + 1,
    (_) => List.filled(next.length + 1, 0),
  );
  for (var i = old.length - 1; i >= 0; i--) {
    for (var j = next.length - 1; j >= 0; j--) {
      final skipOld = lcs[i + 1][j];
      final skipNew = lcs[i][j + 1];
      lcs[i][j] = old[i] == next[j]
          ? 1 + lcs[i + 1][j + 1]
          : (skipOld > skipNew ? skipOld : skipNew);
    }
  }
  final changes = <_AiListItemDiff>[];
  var i = 0;
  var j = 0;
  var oldStart = 0;
  var nextStart = 0;
  void flushGap() {
    final removed = i - oldStart;
    final added = j - nextStart;
    for (var k = 0; k < removed || k < added; k++) {
      changes.add(
        _AiListItemDiff(
          k < removed ? old[oldStart + k] : null,
          k < added ? next[nextStart + k] : null,
          nextStart + k,
        ),
      );
    }
  }

  while (i < old.length && j < next.length) {
    if (old[i] == next[j]) {
      flushGap();
      changes.add(_AiListItemDiff(old[i], next[j], j));
      oldStart = ++i;
      nextStart = ++j;
    } else if (lcs[i + 1][j] >= lcs[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  i = old.length;
  j = next.length;
  flushGap();
  return changes;
}

class _NoAiChange implements Exception {
  const _NoAiChange();
}
