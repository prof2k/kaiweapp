part of '../screens/draft_editor_screen.dart';

// ---------------------------------------------------------------------------
// _BlockEditor — clean markdown authoring, polished rendered lesson preview
// ---------------------------------------------------------------------------

class _BlockEditor extends StatefulWidget {
  const _BlockEditor({
    required this.lesson,
    required this.label,
    required this.onSaved,
    required this.onPatch,
    this.onEditWithKaiweAi,
    super.key,
  });

  final LessonDraft lesson;
  final String label;
  final Future<void> Function(LessonDraft lesson) onSaved;
  final Future<LessonDraft> Function(
    LearnPatch patch,
    LessonDraft currentLesson,
  )
  onPatch;
  final Future<KaiweAiEditResponse> Function(
    KaiweAiEditTarget target,
    String instruction,
    String? audioPath,
    InferenceCancellationToken cancellationToken,
  )?
  onEditWithKaiweAi;

  @override
  State<_BlockEditor> createState() => _BlockEditorState();
}

class _BlockEditorState extends State<_BlockEditor> {
  static const _contentFont = 'Slippery Trial';

  final _nativeEditorKey = GlobalKey<_LegacyBlockEditorState>();
  late final TextEditingController _titleController;
  late final TextEditingController _markdownController;
  late final FocusNode _markdownFocusNode;
  late String _previewMarkdown;
  late List<_MarkdownSegment> _previewSegments;

  Timer? _saveDebounce;
  int _saveGeneration = 0;
  // Retained for the inactive Markdown renderer while GUI experiments run.
  // ignore: unused_field
  bool _editingMarkdown = false;
  LessonDraft? _nativeLessonSnapshot;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.lesson.title);
    _previewMarkdown = _KaiweMarkdownCodec.encode(
      widget.lesson.blocks,
      lessonTitle: widget.lesson.title,
    );
    _previewSegments = _MarkdownSegment.parse(_previewMarkdown);
    _markdownController = TextEditingController(text: _previewMarkdown)
      ..addListener(() {
        if (mounted) setState(() {});
      });
    _markdownFocusNode = FocusNode()
      ..addListener(() {
        if (_markdownFocusNode.hasFocus) {
          setState(() => _editingMarkdown = true);
        } else {
          _commitMarkdown(renderAfterSave: true);
        }
      });
  }

  @override
  void didUpdateWidget(covariant _BlockEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_lessonSignature(widget.lesson) == _lessonSignature(oldWidget.lesson)) {
      return;
    }
    if (_markdownFocusNode.hasFocus) return;
    final nextMarkdown = _KaiweMarkdownCodec.encode(
      widget.lesson.blocks,
      lessonTitle: widget.lesson.title,
    );
    _titleController.text = widget.lesson.title;
    _markdownController.text = nextMarkdown;
    _setPreviewMarkdown(nextMarkdown, editing: false);
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _titleController.dispose();
    _markdownController.dispose();
    _markdownFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _LegacyBlockEditor(
      key: _nativeEditorKey,
      lesson: widget.lesson,
      label: widget.label,
      onSaved: widget.onSaved,
      onPatch: widget.onPatch,
      onEditWithKaiweAi: widget.onEditWithKaiweAi == null
          ? null
          : _openNativeLessonKaiweAi,
    );
  }

  LessonDraft get _activeLesson => _nativeLessonSnapshot ?? widget.lesson;

  Future<void> _openNativeLessonKaiweAi() async {
    final nativeState = _nativeEditorKey.currentState;
    await nativeState?.saveNow();
    final lesson = nativeState?.currentLesson ?? widget.lesson;
    final markdown = _KaiweMarkdownCodec.encode(
      lesson.blocks,
      lessonTitle: lesson.title,
    );
    _nativeLessonSnapshot = lesson;
    _markdownController.value = TextEditingValue(
      text: markdown,
      selection: TextSelection.collapsed(offset: markdown.length),
    );
    try {
      await _openLessonKaiweAi();
    } finally {
      _nativeLessonSnapshot = null;
    }
  }

  // ignore: unused_element
  Widget _buildMarkdownEditor() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        TextField(
          key: const ValueKey('clean-markdown-editor'),
          controller: _markdownController,
          focusNode: _markdownFocusNode,
          minLines: 18,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          cursorColor: KaiweColors.ink,
          style: const TextStyle(
            fontFamily: 'DM Sans',
            fontSize: 14,
            height: 1.75,
            color: KaiweColors.ink,
          ),
          decoration: const InputDecoration(
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.zero,
            hintText:
                '# What is a fraction?\n\nWrite clean Markdown here.\n\n::highlight\nA fraction is a part of a whole.\n::',
          ),
          onChanged: (_) => _scheduleSave(),
        ),
        if (_hasSelectedText)
          Positioned(
            right: 0,
            top: -48,
            child: _SelectionKaiweAiMenu(onTap: _openSelectionKaiweAi),
          ),
      ],
    );
  }

  bool get _hasSelectedText {
    final selection = _markdownController.selection;
    return selection.isValid &&
        !selection.isCollapsed &&
        selection.start >= 0 &&
        selection.end <= _markdownController.text.length;
  }

  Future<void> _openLessonKaiweAi() async {
    final lesson = _activeLesson;
    final target = KaiweAiEditTarget(
      kind: KaiweAiEditTargetKind.lesson,
      label: lesson.title,
      lessonId: lesson.id,
      context: _markdownController.text.trim(),
      markdown: _markdownController.text,
      markdownBlocks: _markdownBlockContexts(),
    );
    await _openKaiweAiPopup(target);
  }

  Future<void> _openSelectionKaiweAi() async {
    if (!_hasSelectedText) return;
    final selection = _markdownController.selection;
    final selectedText = selection.textInside(_markdownController.text);
    final target = KaiweAiEditTarget(
      kind: KaiweAiEditTargetKind.selection,
      label: '${widget.lesson.title} selection',
      lessonId: widget.lesson.id,
      blockId: _nearestBlockIdForSelection(selection.start),
      selectedText: selectedText,
      selectionStart: selection.start,
      selectionEnd: selection.end,
      context: _markdownController.text.trim(),
      markdown: _markdownController.text,
      markdownBlocks: _markdownBlockContexts(),
    );
    await _openKaiweAiPopup(target);
  }

  Future<void> _openKaiweAiPopup(KaiweAiEditTarget target) async {
    final submit = widget.onEditWithKaiweAi;
    if (submit == null) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .18),
      builder: (context) {
        return KaiweAiEditPopup(
          target: target,
          onSubmitted: (instruction, audioPath, cancellationToken) async {
            final response = await submit(
              target,
              instruction,
              audioPath,
              cancellationToken,
            );
            final applied = await _applyMarkdownEditIfNeeded(target, response);
            return applied
                ? KaiweAiEditResponse(
                    message: response.message,
                    summary: response.summary,
                    route: response.route,
                    actions: const [],
                  )
                : response;
          },
          onApplyAction: (action) =>
              _applyProposedKaiweAiAction(target, action),
        );
      },
    );
  }

  Future<void> _applyProposedKaiweAiAction(
    KaiweAiEditTarget target,
    KaiweAiEditAction action,
  ) async {
    final aiAction = action.toAiEditAction(fallbackLessonId: widget.lesson.id);
    if (aiAction == null) {
      throw Exception('Kaiwe AI did not provide an editable proposal.');
    }
    final response = KaiweAiEditResponse(
      message: action.summary.isEmpty ? 'Applied edit.' : action.summary,
      actions: [aiAction],
    );
    final applied = await _applyMarkdownEditIfNeeded(target, response);
    if (!applied) {
      throw Exception(
        'Kaiwe AI proposed an edit, but the target text could not be found.',
      );
    }
  }

  Future<bool> _applyMarkdownEditIfNeeded(
    KaiweAiEditTarget target,
    KaiweAiEditResponse response,
  ) async {
    if (target.kind == KaiweAiEditTargetKind.selection &&
        await _applySelectionEditIfNeeded(target, response)) {
      return true;
    }
    return _applyMarkdownBlockEditIfNeeded(target, response);
  }

  Future<bool> _applySelectionEditIfNeeded(
    KaiweAiEditTarget target,
    KaiweAiEditResponse response,
  ) async {
    if (target.selectionStart == null ||
        target.selectionEnd == null ||
        target.selectedText == null) {
      return false;
    }
    final replacement = _replacementFromResponse(response, target.blockId);
    if (replacement == null || replacement.trim().isEmpty) return false;
    final text = _markdownController.text;
    final start = target.selectionStart!;
    final end = target.selectionEnd!;
    final rangeStillMatches =
        start >= 0 &&
        end <= text.length &&
        text.substring(start, end) == target.selectedText;
    if (!rangeStillMatches) return false;
    final next = text.replaceRange(start, end, replacement.trim());
    _markdownController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: start + replacement.trim().length,
      ),
    );
    await _commitMarkdown(renderAfterSave: !_markdownFocusNode.hasFocus);
    return true;
  }

  Future<bool> _applyMarkdownBlockEditIfNeeded(
    KaiweAiEditTarget target,
    KaiweAiEditResponse response,
  ) async {
    for (final action in response.actions) {
      if (!_isMarkdownMutatingAction(action)) continue;
      final targetId = action.targetId.isNotEmpty
          ? action.targetId
          : target.blockId;
      if (targetId == null || targetId.isEmpty) continue;
      final replacement = _replacementFromAction(action);
      if (replacement == null || replacement.trim().isEmpty) continue;
      final block = _markdownBlockContexts().where((block) {
        return block.id == targetId;
      }).firstOrNull;
      if (block == null) continue;
      final text = _markdownController.text;
      if (block.start < 0 ||
          block.end > text.length ||
          block.start >= block.end) {
        continue;
      }
      final next = switch (action.type) {
        AiEditActionType.append => text.replaceRange(
          block.start,
          block.end,
          '${text.substring(block.start, block.end).trimRight()}\n\n${replacement.trim()}',
        ),
        AiEditActionType.insert => text.replaceRange(
          block.end,
          block.end,
          '\n\n${replacement.trim()}',
        ),
        _ => text.replaceRange(block.start, block.end, replacement.trim()),
      };
      _markdownController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(
          offset: (block.start + replacement.trim().length).clamp(
            0,
            next.length,
          ),
        ),
      );
      await _commitMarkdown(renderAfterSave: !_markdownFocusNode.hasFocus);
      return true;
    }
    return false;
  }

  String? _replacementFromResponse(
    KaiweAiEditResponse response,
    String? preferredTargetId,
  ) {
    for (final action in response.actions) {
      if (preferredTargetId != null &&
          action.targetId.isNotEmpty &&
          action.targetId != preferredTargetId) {
        continue;
      }
      final replacement = _replacementFromAction(action);
      if (replacement != null) return replacement;
    }
    return null;
  }

  String? _replacementFromAction(AiEditAction action) {
    if ((action.type == AiEditActionType.replace ||
            action.type == AiEditActionType.edit) &&
        action.value.trim().isNotEmpty) {
      return action.value;
    }
    final text = action.payload['text'] ?? action.payload['content'];
    if ((action.type == AiEditActionType.replace ||
            action.type == AiEditActionType.edit) &&
        text is String &&
        text.trim().isNotEmpty) {
      return text;
    }
    return null;
  }

  bool _isMarkdownMutatingAction(AiEditAction action) {
    return switch (action.type) {
      AiEditActionType.edit ||
      AiEditActionType.replace ||
      AiEditActionType.insert ||
      AiEditActionType.append ||
      AiEditActionType.updateContentBlock ||
      AiEditActionType.updateBlockText ||
      AiEditActionType.updateBlockTitle => true,
      _ => false,
    };
  }

  String? _nearestBlockIdForSelection(int offset) {
    final lesson = _activeLesson;
    final safeOffset = offset.clamp(0, _markdownController.text.length);
    final before = _markdownController.text.substring(0, safeOffset).trim();
    final parsed = _KaiweMarkdownCodec.decode(
      before.isEmpty ? _markdownController.text : before,
      previousBlocks: lesson.blocks,
      lessonTitle: _titleController.text,
    );
    if (parsed.blocks.isEmpty) {
      return lesson.blocks.isEmpty ? null : lesson.blocks.first.id;
    }
    return parsed.blocks.last.id;
  }

  List<KaiweAiMarkdownBlockContext> _markdownBlockContexts() {
    final lesson = _activeLesson;
    final markdown = _markdownController.text;
    final encodedBlocks = [
      for (final block in lesson.blocks)
        (
          id: block.id,
          type: block.type.name,
          text: _KaiweMarkdownCodec._encodeBlock(block),
        ),
    ];
    final contexts = <KaiweAiMarkdownBlockContext>[];
    var searchOffset = 0;
    for (final block in encodedBlocks) {
      final value = block.text.trim();
      if (value.isEmpty) continue;
      var start = markdown.indexOf(value, searchOffset);
      if (start == -1) start = markdown.indexOf(value);
      if (start == -1) continue;
      final end = start + value.length;
      contexts.add(
        KaiweAiMarkdownBlockContext(
          id: block.id,
          type: block.type,
          start: start,
          end: end,
          text: value,
        ),
      );
      searchOffset = end;
    }
    return contexts;
  }

  // ignore: unused_element
  Widget _buildRenderedPreview() {
    return GestureDetector(
      key: const ValueKey('polished-markdown-preview'),
      behavior: HitTestBehavior.opaque,
      onTap: _focusMarkdownEditor,
      child: _previewSegments.isEmpty
          ? const _EmptyMarkdownPreview()
          : _RenderedMarkdownDocument(
              segments: _previewSegments,
              onAddQuiz: _insertQuizTemplate,
            ),
    );
  }

  void _focusMarkdownEditor() {
    setState(() => _editingMarkdown = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _markdownFocusNode.requestFocus();
    });
  }

  void _scheduleSave() {
    final generation = ++_saveGeneration;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted || generation != _saveGeneration) return;
      _commitMarkdown(renderAfterSave: false);
    });
  }

  void _insertQuizTemplate() {
    const questionPlaceholder = 'Write the question here';
    final snippet =
        '::quiz\n'
        'question: $questionPlaceholder\n'
        'correct: 0\n'
        'hint: Add a helpful hint.\n'
        '- Correct answer\n'
        '- Common misconception\n'
        '- Distractor\n'
        '- Another possible answer\n'
        '::';
    final current = _markdownController.text.trimRight();
    final nextText = current.isEmpty ? snippet : '$current\n\n$snippet';
    final questionOffset = nextText.indexOf(questionPlaceholder);
    _markdownController.text = nextText;
    _markdownController.selection = TextSelection(
      baseOffset: questionOffset,
      extentOffset: questionOffset + questionPlaceholder.length,
    );
    _scheduleSave();
    _focusMarkdownEditor();
  }

  Future<void> _commitMarkdown({required bool renderAfterSave}) async {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    _saveGeneration++;

    final authorMarkdown = _MarkdownSegment._sanitizeMarkdown(
      _markdownController.text.trim(),
    );
    if (authorMarkdown != _markdownController.text.trim()) {
      _markdownController.value = TextEditingValue(
        text: authorMarkdown,
        selection: TextSelection.collapsed(offset: authorMarkdown.length),
      );
    }
    final lesson = _activeLesson;
    final parsed = _KaiweMarkdownCodec.decode(
      authorMarkdown,
      previousBlocks: lesson.blocks,
      lessonTitle: _titleController.text.trim().isEmpty
          ? lesson.title
          : _titleController.text.trim(),
    );
    final nextLesson = lesson.copyWith(
      title: _titleController.text.trim().isEmpty
          ? lesson.title
          : _titleController.text.trim(),
      blocks: parsed.blocks,
    );

    setState(() {
      _setPreviewMarkdown(authorMarkdown, editing: !renderAfterSave);
    });
    await widget.onSaved(nextLesson);
  }

  Future<void> saveNow() async {
    await _nativeEditorKey.currentState?.saveNow();
  }

  void _setPreviewMarkdown(String markdown, {required bool editing}) {
    _previewMarkdown = markdown.trim();
    _previewSegments = _MarkdownSegment.parse(_previewMarkdown);
    _editingMarkdown = editing;
  }

  String _lessonSignature(LessonDraft lesson) {
    final buffer = StringBuffer(lesson.title);
    for (final block in lesson.blocks) {
      buffer
        ..write('|')
        ..write(block.toJson());
    }
    return buffer.toString();
  }
}

class _SelectionKaiweAiMenu extends StatelessWidget {
  const _SelectionKaiweAiMenu({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 10,
      shadowColor: const Color(0x22000000),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome,
                size: 16,
                color: KaiweColors.projectPurple,
              ),
              const SizedBox(width: 7),
              const Text(
                'Edit with Kaiwe AI',
                style: TextStyle(fontSize: 13, color: KaiweColors.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ignore: unused_element
class _BlockEditorActions extends StatelessWidget {
  const _BlockEditorActions({
    required this.editing,
    required this.onEdit,
    required this.onRender,
    required this.onKaiweAi,
  });

  final bool editing;
  final VoidCallback onEdit;
  final VoidCallback onRender;
  final VoidCallback? onKaiweAi;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .94),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TinyEditorAction(
            label: editing ? 'Render' : 'Edit',
            icon: editing ? Icons.visibility_outlined : Icons.edit_outlined,
            onTap: editing ? onRender : onEdit,
          ),
          const SizedBox(width: 6),
          _TinyEditorAction(
            label: 'Edit with Kaiwe AI',
            icon: Icons.auto_awesome,
            onTap: onKaiweAi,
          ),
        ],
      ),
    );
  }
}

class _TinyEditorAction extends StatelessWidget {
  const _TinyEditorAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F4),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: KaiweColors.ink),
            const SizedBox(width: 7),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _EmptyMarkdownPreview extends StatelessWidget {
  const _EmptyMarkdownPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 42),
      child: const Text(
        'Click to write lesson Markdown',
        style: TextStyle(color: KaiweColors.mutedInk, fontSize: 15),
      ),
    );
  }
}

class _RenderedMarkdownDocument extends StatelessWidget {
  const _RenderedMarkdownDocument({
    required this.segments,
    required this.onAddQuiz,
  });

  final List<_MarkdownSegment> segments;
  final VoidCallback onAddQuiz;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _buildChildren(),
    );
  }

  List<Widget> _buildChildren() {
    final children = <Widget>[];
    var index = 0;
    var quizNumber = 1;
    while (index < segments.length) {
      final segment = segments[index];
      if (segment.kind == _MarkdownSegmentKind.quiz) {
        final quizSegments = <_MarkdownSegment>[];
        while (index < segments.length &&
            segments[index].kind == _MarkdownSegmentKind.quiz) {
          quizSegments.add(segments[index]);
          index++;
        }
        children.add(
          _MarkdownQuizPanel(
            quizzes: [
              for (var i = 0; i < quizSegments.length; i++)
                _CleanQuizBlock.fromMarkdown(
                  quizSegments[i].body,
                  number: quizNumber + i,
                  showDivider: i < quizSegments.length - 1,
                ),
            ],
            onAddQuiz: onAddQuiz,
          ),
        );
        quizNumber += quizSegments.length;
        continue;
      }

      children.add(switch (segment.kind) {
        _MarkdownSegmentKind.markdown => _MarkdownContent(
          markdown: segment.body,
        ),
        _MarkdownSegmentKind.highlight => _SoftCallout(
          label: 'Highlight',
          iconAsset: KaiweAssets.highlight,
          body: segment.body,
          background: const Color(0xFFEAF3FF),
          accent: const Color(0xFF1F5D98),
        ),
        _MarkdownSegmentKind.description => _SoftCallout(
          label: 'Description',
          iconAsset: KaiweAssets.text,
          body: segment.body,
          background: const Color(0xFFF7F7F4),
          accent: KaiweColors.ink,
        ),
        _MarkdownSegmentKind.summary => _SummaryBlock(markdown: segment.body),
        _MarkdownSegmentKind.quiz => const SizedBox.shrink(),
      });
      index++;
    }
    return children;
  }
}

class _MarkdownQuizPanel extends StatelessWidget {
  const _MarkdownQuizPanel({required this.quizzes, required this.onAddQuiz});

  final List<Widget> quizzes;
  final VoidCallback onAddQuiz;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 24, bottom: 36),
      padding: const EdgeInsets.fromLTRB(56, 42, 56, 48),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1EF),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFE2E2DC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quiz',
            style: TextStyle(
              fontFamily: _BlockEditorState._contentFont,
              fontSize: 26,
              color: KaiweColors.ink,
            ),
          ),
          const SizedBox(height: 28),
          ...quizzes,
          _AddQuizButton(onTap: onAddQuiz),
        ],
      ),
    );
  }
}

class _MarkdownContent extends StatelessWidget {
  const _MarkdownContent({required this.markdown});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    if (markdown.trim().isEmpty) return const SizedBox.shrink();
    const bodyStyle = TextStyle(
      fontFamily: 'DM Sans',
      fontSize: 14,
      height: 1.68,
      color: KaiweColors.ink,
    );
    return GptMarkdownTheme(
      gptThemeData: GptMarkdownThemeData(
        brightness: Theme.of(context).brightness,
        autoAddDividerLineAfterH1: false,
        hrLineColor: const Color(0xFFE8E9E5),
        h1: const TextStyle(
          fontFamily: _BlockEditorState._contentFont,
          fontSize: 35,
          height: 1.12,
          color: KaiweColors.ink,
        ),
        h2: const TextStyle(
          fontFamily: _BlockEditorState._contentFont,
          fontSize: 29,
          height: 1.16,
          color: KaiweColors.ink,
        ),
        h3: const TextStyle(
          fontFamily: _BlockEditorState._contentFont,
          fontSize: 24,
          height: 1.18,
          color: KaiweColors.ink,
        ),
        h4: const TextStyle(
          fontFamily: _BlockEditorState._contentFont,
          fontSize: 20,
          height: 1.22,
          color: KaiweColors.ink,
        ),
        h5: const TextStyle(
          fontFamily: _BlockEditorState._contentFont,
          fontSize: 17,
          height: 1.24,
          color: KaiweColors.ink,
          fontStyle: FontStyle.italic,
        ),
        h6: const TextStyle(
          fontFamily: _BlockEditorState._contentFont,
          fontSize: 15,
          height: 1.24,
          color: KaiweColors.mutedInk,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: bodyStyle,
        child: GptMarkdown(
          markdown,
          style: bodyStyle,
          useDollarSignsForLatex: true,
        ),
      ),
    );
  }
}

class _SoftCallout extends StatelessWidget {
  const _SoftCallout({
    required this.label,
    required this.iconAsset,
    required this.body,
    required this.background,
    required this.accent,
  });

  final String label;
  final String iconAsset;
  final String body;
  final Color background;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 560,
      constraints: const BoxConstraints(maxWidth: double.infinity),
      margin: const EdgeInsets.only(top: 12, bottom: 28),
      padding: const EdgeInsets.fromLTRB(22, 20, 28, 22),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SvgPicture.asset(iconAsset, width: 25),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    letterSpacing: 6,
                    color: KaiweColors.mutedInk,
                  ),
                ),
                const SizedBox(height: 8),
                _MarkdownContent(markdown: body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryBlock extends StatelessWidget {
  const _SummaryBlock({required this.markdown});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(KaiweAssets.textCapture, width: 25),
              const SizedBox(width: 10),
              const Text(
                'Key Definitions/Summary',
                style: TextStyle(
                  fontFamily: _BlockEditorState._contentFont,
                  fontSize: 25,
                  height: 1.15,
                  color: KaiweColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _MarkdownContent(markdown: markdown),
        ],
      ),
    );
  }
}

class _CleanQuizBlock extends StatelessWidget {
  const _CleanQuizBlock({
    required this.number,
    required this.question,
    required this.options,
    required this.correctIndexes,
    required this.questionType,
    required this.hint,
    required this.showDivider,
  });

  factory _CleanQuizBlock.fromMarkdown(
    String markdown, {
    required int number,
    required bool showDivider,
  }) {
    final lines = markdown.split(RegExp(r'\r?\n'));
    var question = 'What should learners understand next?';
    var hint = '';
    var questionType = 'singleChoice';
    var correctIndexes = <int>[0];
    final options = <String>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.startsWith('question:')) {
        question = line.substring('question:'.length).trim();
      } else if (line.startsWith('type:')) {
        questionType = line.substring('type:'.length).trim();
      } else if (line.startsWith('hint:')) {
        hint = line.substring('hint:'.length).trim();
      } else if (line.startsWith('correct:')) {
        correctIndexes = _parseCorrectIndexes(
          line.substring('correct:'.length),
        );
      } else if (RegExp(r'^[-*]\s+').hasMatch(line)) {
        options.add(line.replaceFirst(RegExp(r'^[-*]\s+'), '').trim());
      } else if (line.isNotEmpty &&
          question == 'What should learners understand next?') {
        question = line;
      }
    }
    return _CleanQuizBlock(
      number: number,
      question: question,
      options: options.isEmpty
          ? const ['Correct answer', 'Common misconception', 'Distractor']
          : options,
      correctIndexes: correctIndexes,
      questionType: questionType,
      hint: hint,
      showDivider: showDivider,
    );
  }

  final int number;
  final String question;
  final List<String> options;
  final List<int> correctIndexes;
  final String questionType;
  final String hint;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: number == 1 ? 18 : 30, bottom: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: KaiweColors.ink,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              const SizedBox(width: 72),
              Expanded(
                child: Text(
                  question,
                  style: const TextStyle(
                    fontSize: 21,
                    height: 1.28,
                    color: KaiweColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 30),
              Icon(
                Icons.auto_awesome,
                size: 20,
                color: KaiweColors.projectPurple,
              ),
            ],
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(left: 102),
            child: Column(
              children: [
                for (var i = 0; i < options.length; i++)
                  _QuizOptionRow(
                    letter: String.fromCharCode(65 + i),
                    text: options[i],
                    selected: _normalizedCorrectIndexes.contains(i),
                    multiSelect: questionType == 'multipleChoice',
                  ),
                if (hint.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7E7E4),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SvgPicture.asset(KaiweAssets.hint, width: 16),
                          const SizedBox(width: 7),
                          const Text('Hint', style: TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      hint,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: Color(0xFF454743),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (showDivider)
            const Padding(
              padding: EdgeInsets.only(top: 30, left: 102, right: 64),
              child: Divider(color: Color(0xFFDADBD6), height: 1),
            ),
        ],
      ),
    );
  }

  List<int> get _normalizedCorrectIndexes {
    final valid = [
      for (final index in correctIndexes)
        if (index >= 0 && index < options.length) index,
    ];
    return valid.isEmpty ? [0] : valid;
  }

  static List<int> _parseCorrectIndexes(String value) {
    final indexes = [
      for (final part in value.split(','))
        if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
    ];
    return indexes.isEmpty ? [0] : indexes;
  }
}

class _QuizOptionRow extends StatelessWidget {
  const _QuizOptionRow({
    required this.letter,
    required this.text,
    required this.selected,
    required this.multiSelect,
  });

  final String letter;
  final String text;
  final bool selected;
  final bool multiSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: selected ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? const Color(0xFFE7E7E2) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? const Color(0xFF67C783) : Colors.transparent,
              shape: multiSelect ? BoxShape.rectangle : BoxShape.circle,
              borderRadius: multiSelect ? BorderRadius.circular(8) : null,
              border: selected
                  ? null
                  : Border.all(color: KaiweColors.ink.withValues(alpha: .75)),
            ),
            child: Text(
              letter,
              style: TextStyle(
                color: selected ? Colors.white : KaiweColors.ink,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: selected ? KaiweColors.green : KaiweColors.ink,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddQuizButton extends StatelessWidget {
  const _AddQuizButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFDADBD6)),
          ),
          child: const Icon(Icons.add, size: 22, color: KaiweColors.ink),
        ),
      ),
    );
  }
}

enum _MarkdownSegmentKind { markdown, highlight, description, summary, quiz }

class _MarkdownSegment {
  const _MarkdownSegment({required this.kind, required this.body});

  final _MarkdownSegmentKind kind;
  final String body;

  static List<_MarkdownSegment> parse(String source) {
    final segments = <_MarkdownSegment>[];
    final markdownBuffer = StringBuffer();
    final lines = _sanitizeMarkdown(source).split('\n');
    var index = 0;

    void flushMarkdown() {
      final value = markdownBuffer.toString().trim();
      if (value.isNotEmpty) {
        segments.add(
          _MarkdownSegment(kind: _MarkdownSegmentKind.markdown, body: value),
        );
      }
      markdownBuffer.clear();
    }

    while (index < lines.length) {
      final marker = RegExp(
        r'^::(highlight|description|summary|quiz)\s*$',
      ).firstMatch(lines[index].trim());
      if (marker == null) {
        markdownBuffer.writeln(lines[index]);
        index++;
        continue;
      }

      flushMarkdown();
      final kindName = marker.group(1)!;
      final body = <String>[];
      index++;
      while (index < lines.length && lines[index].trim() != '::') {
        body.add(lines[index]);
        index++;
      }
      if (index < lines.length) index++;
      segments.add(
        _MarkdownSegment(
          kind: switch (kindName) {
            'highlight' => _MarkdownSegmentKind.highlight,
            'description' => _MarkdownSegmentKind.description,
            'summary' => _MarkdownSegmentKind.summary,
            'quiz' => _MarkdownSegmentKind.quiz,
            _ => _MarkdownSegmentKind.markdown,
          },
          body: body.join('\n').trim(),
        ),
      );
    }

    flushMarkdown();
    return segments;
  }

  static String _sanitizeMarkdown(String source) {
    return source
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((line) {
          var cleaned = line.replaceAll(r'\#', '#').replaceAll(r'\$', r'$');
          cleaned = _stripPlaceholderDollarTokens(cleaned);
          cleaned = cleaned.replaceFirst(
            RegExp(r'^(\s*(?:[-*]|\d+\.)\s*)\$1[:\s]+'),
            r'$1',
          );
          cleaned = cleaned.replaceFirst(RegExp(r'^\s*\$1\s*$'), '');
          cleaned = cleaned.replaceFirst(
            RegExp(r'^\s*hash\s+one\s+', caseSensitive: false),
            '# ',
          );
          return cleaned;
        })
        .where((line) => line.trim() != r'$1')
        .join('\n');
  }

  static String _stripPlaceholderDollarTokens(String line) {
    var cleaned = line.replaceAll(RegExp(r'^\s*\$1:\s*'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\$1\s+(?=\()'), '');
    cleaned = cleaned.replaceAllMapped(
      RegExp(r'([:;,]\s*)\$1(?=,|\s+and|\s+or|[.;:]|$)'),
      (match) => match.group(1) ?? '',
    );
    cleaned = cleaned.replaceAllMapped(
      RegExp(
        r'\b(a|an|the|called|into|as|is|are|means|mean)\s+\$[A-Za-z0-9]+(?=[\s.,;:!?)]|$)',
        caseSensitive: false,
      ),
      (match) => match.group(1) ?? '',
    );
    cleaned = cleaned.replaceAll(RegExp(r'\s+([.,;:!?])'), r'$1');
    cleaned = cleaned.replaceAll(RegExp(r'\s{2,}'), ' ');
    return cleaned;
  }
}

class _KaiweMarkdownParseResult {
  const _KaiweMarkdownParseResult({required this.blocks});

  final List<LessonBlock> blocks;
}

class _KaiweMarkdownCodec {
  const _KaiweMarkdownCodec._();

  static String encode(
    List<LessonBlock> blocks, {
    required String lessonTitle,
  }) {
    final normalizedTitle = _normalizeTitle(lessonTitle);
    return [
      for (var index = 0; index < blocks.length; index++)
        if (!_isDuplicateTitleBlock(blocks[index], normalizedTitle, index))
          _encodeBlock(blocks[index]),
    ].where((value) => value.isNotEmpty).join('\n\n');
  }

  static String _encodeBlock(LessonBlock block) {
    return switch (block.type) {
      LessonBlockType.heading => '# ${block.title ?? block.text ?? ''}',
      LessonBlockType.heading2 => '## ${block.title ?? block.text ?? ''}',
      LessonBlockType.heading3 => '### ${block.title ?? block.text ?? ''}',
      LessonBlockType.paragraph => _encodeParagraph(block),
      LessonBlockType.bulletList =>
        (block.text ?? '')
            .split(RegExp(r'\r?\n'))
            .where((line) => line.trim().isNotEmpty)
            .map((line) => '- ${line.trim()}')
            .join('\n'),
      LessonBlockType.numberedList => _encodeNumberedList(block),
      LessonBlockType.highlight => '::highlight\n${block.text ?? ''}\n::',
      LessonBlockType.definitions => _encodeSummary(block),
      LessonBlockType.multipleChoice => _encodeQuiz(block),
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse =>
        '::description\n${block.prompt ?? ''}\n::',
    };
  }

  static String _encodeParagraph(LessonBlock block) {
    final title = block.title?.trim();
    final text = block.text?.trim() ?? '';
    if (title == null || title.isEmpty) return text;
    return '## $title\n\n$text'.trim();
  }

  static String _encodeNumberedList(LessonBlock block) {
    final lines = (block.text ?? '')
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    return [
      for (var i = 0; i < lines.length; i++) '${i + 1}. ${lines[i].trim()}',
    ].join('\n');
  }

  static String _encodeSummary(LessonBlock block) {
    final buffer = StringBuffer('::summary');
    for (final entry in block.items.entries) {
      buffer
        ..writeln()
        ..write('**${entry.key}** - ${entry.value}');
    }
    buffer.write('\n::');
    return buffer.toString();
  }

  static String _encodeQuiz(LessonBlock block) {
    final q = block.question;
    if (q == null) return '';
    final correctIndexes = q.correctIndexes.isEmpty
        ? [q.correctIndex]
        : q.correctIndexes;
    final buffer = StringBuffer('::quiz');
    buffer
      ..writeln()
      ..writeln('question: ${q.question}')
      ..writeln('type: ${q.questionType}')
      ..writeln('correct: ${correctIndexes.join(',')}');
    if (q.hint.trim().isNotEmpty) buffer.writeln('hint: ${q.hint}');
    for (final option in q.options) {
      buffer.writeln('- $option');
    }
    buffer.write('::');
    return buffer.toString();
  }

  static _KaiweMarkdownParseResult decode(
    String source, {
    required List<LessonBlock> previousBlocks,
    required String lessonTitle,
  }) {
    final blocks = <LessonBlock>[];
    final counters = <LessonBlockType, int>{};

    String stableId(LessonBlockType type, String prefix) {
      final index = counters.update(
        type,
        (value) => value + 1,
        ifAbsent: () => 0,
      );
      final matches = previousBlocks
          .where((block) => block.type == type)
          .toList();
      if (index < matches.length) return matches[index].id;
      return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$index';
    }

    final sanitizedSource = _MarkdownSegment._sanitizeMarkdown(source);
    for (final segment in _MarkdownSegment.parse(sanitizedSource)) {
      switch (segment.kind) {
        case _MarkdownSegmentKind.markdown:
          blocks.addAll(_decodeMarkdownBlocks(segment.body, stableId));
        case _MarkdownSegmentKind.highlight:
          blocks.add(
            LessonBlock(
              id: stableId(LessonBlockType.highlight, 'highlight'),
              type: LessonBlockType.highlight,
              title: 'Highlight',
              text: segment.body.trim(),
            ),
          );
        case _MarkdownSegmentKind.description:
          blocks.add(
            LessonBlock(
              id: stableId(LessonBlockType.textInput, 'response'),
              type: LessonBlockType.textInput,
              prompt: segment.body.trim(),
            ),
          );
        case _MarkdownSegmentKind.summary:
          blocks.add(
            LessonBlock(
              id: stableId(LessonBlockType.definitions, 'summary'),
              type: LessonBlockType.definitions,
              title: 'Key Definitions/Summary',
              items: _parseSummary(segment.body),
            ),
          );
        case _MarkdownSegmentKind.quiz:
          final id = stableId(LessonBlockType.multipleChoice, 'quiz');
          blocks.add(
            LessonBlock(
              id: id,
              type: LessonBlockType.multipleChoice,
              question: _parseQuiz(id, segment.body),
            ),
          );
      }
    }

    final normalizedTitle = _normalizeTitle(lessonTitle);
    if (blocks.isNotEmpty &&
        _isDuplicateTitleBlock(blocks.first, normalizedTitle, 0)) {
      blocks.removeAt(0);
    }

    return _KaiweMarkdownParseResult(blocks: blocks);
  }

  static bool _isDuplicateTitleBlock(
    LessonBlock block,
    String normalizedTitle,
    int index,
  ) {
    if (index != 0 || normalizedTitle.isEmpty) return false;
    final isHeading =
        block.type == LessonBlockType.heading ||
        block.type == LessonBlockType.heading2 ||
        block.type == LessonBlockType.heading3;
    if (!isHeading) return false;
    return _normalizeTitle(block.title ?? block.text ?? '') == normalizedTitle;
  }

  static String _normalizeTitle(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  static List<LessonBlock> _decodeMarkdownBlocks(
    String source,
    String Function(LessonBlockType type, String prefix) stableId,
  ) {
    final blocks = <LessonBlock>[];
    final lines = _MarkdownSegment._sanitizeMarkdown(source).split('\n');
    var index = 0;

    while (index < lines.length) {
      final trimmed = lines[index].trim();
      if (trimmed.isEmpty) {
        index++;
        continue;
      }

      final heading = RegExp(r'^(#{1,5})\s+(.+)$').firstMatch(trimmed);
      if (heading != null) {
        final level = heading.group(1)!.length;
        final text = heading.group(2)!.trim();
        final type = switch (level) {
          1 => LessonBlockType.heading,
          2 => LessonBlockType.heading2,
          3 => LessonBlockType.heading3,
          _ => LessonBlockType.paragraph,
        };
        blocks.add(
          LessonBlock(
            id: stableId(
              type,
              type == LessonBlockType.paragraph ? 'paragraph' : 'heading',
            ),
            type: type,
            title: type == LessonBlockType.paragraph ? null : text,
            text: type == LessonBlockType.paragraph ? trimmed : text,
          ),
        );
        index++;
        continue;
      }

      if (RegExp(r'^[-*]\s+').hasMatch(trimmed)) {
        final items = <String>[];
        while (index < lines.length &&
            RegExp(r'^[-*]\s+').hasMatch(lines[index].trim())) {
          items.add(lines[index].trim().replaceFirst(RegExp(r'^[-*]\s+'), ''));
          index++;
        }
        blocks.add(
          LessonBlock(
            id: stableId(LessonBlockType.bulletList, 'list'),
            type: LessonBlockType.bulletList,
            text: items.join('\n'),
          ),
        );
        continue;
      }

      if (RegExp(r'^\d+\.\s+').hasMatch(trimmed)) {
        final items = <String>[];
        while (index < lines.length &&
            RegExp(r'^\d+\.\s+').hasMatch(lines[index].trim())) {
          items.add(lines[index].trim().replaceFirst(RegExp(r'^\d+\.\s+'), ''));
          index++;
        }
        blocks.add(
          LessonBlock(
            id: stableId(LessonBlockType.numberedList, 'list'),
            type: LessonBlockType.numberedList,
            text: items.join('\n'),
          ),
        );
        continue;
      }

      final paragraph = <String>[];
      while (index < lines.length) {
        final current = lines[index].trim();
        if (current.isEmpty ||
            RegExp(r'^(#{1,5})\s+').hasMatch(current) ||
            RegExp(r'^[-*]\s+').hasMatch(current) ||
            RegExp(r'^\d+\.\s+').hasMatch(current)) {
          break;
        }
        paragraph.add(lines[index]);
        index++;
      }
      if (paragraph.isNotEmpty) {
        blocks.add(
          LessonBlock(
            id: stableId(LessonBlockType.paragraph, 'paragraph'),
            type: LessonBlockType.paragraph,
            text: paragraph.join('\n').trim(),
          ),
        );
      } else {
        index++;
      }
    }
    return blocks;
  }

  static Map<String, String> _parseSummary(String source) {
    final items = <String, String>{};
    for (final line in source.split(RegExp(r'\r?\n'))) {
      final match = RegExp(
        r'^\*\*(.+?)\*\*\s*[-–]\s*(.+)$',
      ).firstMatch(line.trim());
      if (match != null) {
        items[match.group(1)!.trim()] = match.group(2)!.trim();
      }
    }
    if (items.isEmpty && source.trim().isNotEmpty) {
      items['Summary'] = source.trim();
    }
    return items;
  }

  static QuestionBlock _parseQuiz(String blockId, String source) {
    var question = 'What should learners understand next?';
    var hint = '';
    var questionType = 'singleChoice';
    var correctIndexes = <int>[0];
    final options = <String>[];
    for (final rawLine in source.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.startsWith('question:')) {
        question = line.substring('question:'.length).trim();
      } else if (line.startsWith('type:')) {
        questionType = line.substring('type:'.length).trim();
      } else if (line.startsWith('hint:')) {
        hint = line.substring('hint:'.length).trim();
      } else if (line.startsWith('correct:')) {
        correctIndexes = _parseCorrectIndexes(
          line.substring('correct:'.length),
        );
      } else if (RegExp(r'^[-*]\s+').hasMatch(line)) {
        options.add(line.replaceFirst(RegExp(r'^[-*]\s+'), '').trim());
      }
    }
    if (options.isEmpty) {
      options.addAll(const [
        'Correct answer',
        'Common misconception',
        'Distractor',
      ]);
    }
    return QuestionBlock(
      id: '$blockId-question',
      question: question,
      options: options,
      optionIds: [
        for (var i = 0; i < options.length; i++)
          '$blockId-question-option-${i + 1}',
      ],
      correctIndex: correctIndexes.first.clamp(0, options.length - 1),
      questionType: questionType,
      correctIndexes: [
        for (final index in correctIndexes)
          if (index >= 0 && index < options.length) index,
      ],
      hint: hint,
    );
  }

  static List<int> _parseCorrectIndexes(String value) {
    final indexes = [
      for (final part in value.split(','))
        if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
    ];
    return indexes.isEmpty ? [0] : indexes;
  }
}
