part of '../screens/draft_editor_screen.dart';

// ignore_for_file: unused_element, unused_element_parameter

enum _EditorCommand {
  h1,
  h2,
  h3,
  paragraph,
  bulletList,
  numberedList,
  highlight,
  definitions,
  quiz,
  exercise,
  audio,
  image,
}

enum _NativeEditorPresentation { page, blocks }

class _SlashCommandDef {
  const _SlashCommandDef({
    required this.label,
    required this.icon,
    required this.command,
    required this.category,
    this.shortcut,
  });

  final String label;
  final IconData icon;
  final _EditorCommand command;
  final String category;
  final String? shortcut;
}

const _slashCommands = [
  _SlashCommandDef(
    label: 'Text',
    icon: Icons.notes,
    command: _EditorCommand.paragraph,
    category: 'Basic blocks',
  ),
  _SlashCommandDef(
    label: 'Heading 1',
    icon: Icons.title,
    command: _EditorCommand.h1,
    shortcut: '#',
    category: 'Basic blocks',
  ),
  _SlashCommandDef(
    label: 'Heading 2',
    icon: Icons.title,
    command: _EditorCommand.h2,
    shortcut: '##',
    category: 'Basic blocks',
  ),
  _SlashCommandDef(
    label: 'Heading 3',
    icon: Icons.title,
    command: _EditorCommand.h3,
    shortcut: '###',
    category: 'Basic blocks',
  ),
  _SlashCommandDef(
    label: 'Bulleted list',
    icon: Icons.format_list_bulleted,
    command: _EditorCommand.bulletList,
    shortcut: '-',
    category: 'Basic blocks',
  ),
  _SlashCommandDef(
    label: 'Numbered list',
    icon: Icons.format_list_numbered,
    command: _EditorCommand.numberedList,
    shortcut: '1.',
    category: 'Basic blocks',
  ),
  _SlashCommandDef(
    label: 'Highlight',
    icon: Icons.border_color_outlined,
    command: _EditorCommand.highlight,
    shortcut: 'callout',
    category: 'Kaiwe blocks',
  ),
  _SlashCommandDef(
    label: 'Key Definitions',
    icon: Icons.list_alt,
    command: _EditorCommand.definitions,
    shortcut: 'define',
    category: 'Kaiwe blocks',
  ),
  _SlashCommandDef(
    label: 'Quiz question',
    icon: Icons.quiz_outlined,
    command: _EditorCommand.quiz,
    shortcut: 'quiz',
    category: 'Kaiwe blocks',
  ),
  _SlashCommandDef(
    label: 'Text answer',
    icon: Icons.short_text,
    command: _EditorCommand.exercise,
    shortcut: 'answer',
    category: 'Kaiwe blocks',
  ),
  _SlashCommandDef(
    label: 'Audio answer',
    icon: Icons.mic,
    command: _EditorCommand.audio,
    shortcut: 'mic',
    category: 'Kaiwe blocks',
  ),
  _SlashCommandDef(
    label: 'Image answer',
    icon: Icons.camera_alt_outlined,
    command: _EditorCommand.image,
    shortcut: 'photo',
    category: 'Kaiwe blocks',
  ),
];

// ---------------------------------------------------------------------------
// _LegacyBlockEditor — typed GUI lesson editor used by the active editor shell
// ---------------------------------------------------------------------------

class _NativeEditorPresentationSwitch extends StatelessWidget {
  const _NativeEditorPresentationSwitch({
    required this.value,
    required this.onChanged,
  });

  final _NativeEditorPresentation value;
  final ValueChanged<_NativeEditorPresentation> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F2EE),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _NativeEditorPresentationButton(
            key: const ValueKey('native-editor-page'),
            label: 'Page',
            icon: Icons.article_outlined,
            selected: value == _NativeEditorPresentation.page,
            onTap: () => onChanged(_NativeEditorPresentation.page),
          ),
          _NativeEditorPresentationButton(
            key: const ValueKey('native-editor-blocks'),
            label: 'Blocks',
            icon: Icons.view_agenda_outlined,
            selected: value == _NativeEditorPresentation.blocks,
            onTap: () => onChanged(_NativeEditorPresentation.blocks),
          ),
        ],
      ),
    );
  }
}

class _NativeEditorPresentationButton extends StatelessWidget {
  const _NativeEditorPresentationButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '$label editor view',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x16000000),
                      blurRadius: 5,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: KaiweColors.ink),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: KaiweColors.ink,
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegacyBlockEditor extends StatefulWidget {
  const _LegacyBlockEditor({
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
  final VoidCallback? onEditWithKaiweAi;

  @override
  State<_LegacyBlockEditor> createState() => _LegacyBlockEditorState();
}

class _LegacyBlockEditorState extends State<_LegacyBlockEditor> {
  late final TextEditingController _titleController;
  late final FocusNode _titleFocusNode;
  late List<LessonBlock> _blocks;

  final Map<String, FocusNode> _focusNodes = {};
  final Map<String, TextEditingController> _primaryControllers = {};
  final Map<String, TextEditingController> _secondaryControllers = {};
  final Map<String, TextEditingController> _promptControllers = {};
  final Map<String, _QuizQuestionControllers> _quizControllers = {};
  final Map<String, GlobalKey> _blockKeys = {};

  String? _focusedBlockId;
  OverlayEntry? _slashMenuOverlay;
  String _slashFilter = '';
  int _slashMenuSelection = 0;
  bool _slashMenuActive = false;
  Timer? _saveDebounce;
  int _editRevision = 0;
  int _savedRevision = 0;
  Future<void>? _saveOperation;
  _NativeEditorPresentation _presentation = _NativeEditorPresentation.page;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.lesson.title);
    _titleFocusNode = FocusNode();
    _syncFromLesson(widget.lesson);
  }

  @override
  void didUpdateWidget(covariant _LegacyBlockEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ownsLiveEditingState) return;
    if (_lessonSignature(widget.lesson) !=
        _lessonSignature(_lessonFromControllers())) {
      _titleController.text = widget.lesson.title;
      _syncFromLesson(widget.lesson);
    }
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _dismissSlashMenu();
    _titleController.dispose();
    _titleFocusNode.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    for (final c in _primaryControllers.values) {
      c.dispose();
    }
    for (final c in _secondaryControllers.values) {
      c.dispose();
    }
    for (final c in _promptControllers.values) {
      c.dispose();
    }
    for (final c in _quizControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(34, 30, 34, 38),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFE8E9E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                widget.label.toUpperCase(),
                style: const TextStyle(
                  color: KaiweColors.mutedInk,
                  letterSpacing: 6,
                  fontSize: 10,
                ),
              ),
              const Spacer(),
              _NativeEditorPresentationSwitch(
                value: _presentation,
                onChanged: (value) => setState(() => _presentation = value),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: widget.onEditWithKaiweAi,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F7F4),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 14,
                        color: KaiweColors.ink,
                      ),
                      SizedBox(width: 7),
                      Text(
                        'Edit with Kaiwe AI',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _titleController,
            focusNode: _titleFocusNode,
            style: const TextStyle(
              fontSize: 34,
              height: 1.08,
              fontWeight: FontWeight.w500,
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              hintText: 'Lesson title',
            ),
            onChanged: (_) => _save(),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i <= _blocks.length; i++) ...[
            _BlockInsertionGap(
              key: ValueKey('native-insert-block-$i'),
              onInsert: (anchor) => _showInsertionMenu(i, anchor),
            ),
            if (i < _blocks.length)
              _EditorBlockRow(
                key: _blockKeys[_blocks[i].id],
                block: _blocks[i],
                presentation: _presentation,
                isFocused: _focusedBlockId == _blocks[i].id,
                canDelete: _blocks.length > 1,
                focusNode: _focusNodes[_blocks[i].id]!,
                primaryController: _primaryControllers[_blocks[i].id],
                secondaryController: _secondaryControllers[_blocks[i].id],
                promptController: _promptControllers[_blocks[i].id],
                quizController: _quizControllers[_blocks[i].id],
                onTap: () => _requestFocusOn(_blocks[i].id),
                onDelete: () => _removeBlockAt(i),
                onChanged: () => _handleTextChanged(_blocks[i].id),
                onKeyEvent: (event) => _handleBlockKey(_blocks[i].id, i, event),
              ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Focus management
  // ---------------------------------------------------------------------------

  void _requestFocusOn(String blockId) {
    if (_focusedBlockId != blockId) {
      setState(() => _focusedBlockId = blockId);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = _focusNodes[blockId];
      if (node != null && !node.hasFocus) {
        node.requestFocus();
      }
    });
  }

  void _handleFocusChange(String blockId, bool hasFocus) {
    if (hasFocus) {
      setState(() => _focusedBlockId = blockId);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final anyFocused = _focusNodes.values.any((n) => n.hasFocus);
        if (!anyFocused && _focusedBlockId == blockId) {
          _dismissSlashMenu();
          setState(() => _focusedBlockId = null);
          _save();
        }
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Keyboard handling
  // ---------------------------------------------------------------------------

  KeyEventResult _handleBlockKey(String blockId, int index, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final block = _blocks[index];

    // Slash menu navigation
    if (_slashMenuActive) {
      if (key == LogicalKeyboardKey.escape) {
        _dismissSlashMenu();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp) {
        _moveSlashSelection(-1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        _moveSlashSelection(1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.enter) {
        final filtered = _filteredCommands;
        if (filtered.isNotEmpty) {
          _executeSlashCommand(
            blockId,
            index,
            filtered[_slashMenuSelection].command,
          );
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.tab) {
        final filtered = _filteredCommands;
        if (filtered.isNotEmpty) {
          _executeSlashCommand(
            blockId,
            index,
            filtered[_slashMenuSelection].command,
          );
        }
        return KeyEventResult.handled;
      }
    }

    // Enter → new block (only for simple text blocks)
    if (key == LogicalKeyboardKey.enter && _isSimpleTextType(block.type)) {
      final controller = _primaryControllers[blockId];
      if (controller != null) {
        final cursorPos = controller.selection.baseOffset;
        final text = controller.text;

        if (cursorPos < text.length && cursorPos >= 0) {
          // Split text at cursor
          final before = text.substring(0, cursorPos);
          final after = text.substring(cursorPos);
          controller.text = before;
          controller.selection = TextSelection.collapsed(offset: before.length);
          final newBlock = _createBlock(_EditorCommand.paragraph);
          _primaryControllers[newBlock.id]!.text = after;
          _insertBlockAfter(index, newBlock, selectionOffset: 0);
        } else {
          final newBlock = _createBlock(_EditorCommand.paragraph);
          _insertBlockAfter(index, newBlock);
        }
        return KeyEventResult.handled;
      }
    }

    // Backspace on empty block → delete and focus previous
    if (key == LogicalKeyboardKey.backspace) {
      final controller = _primaryControllers[blockId];
      if (controller != null &&
          controller.text.isEmpty &&
          index > 0 &&
          _blocks.length > 1) {
        _removeBlockAt(index);
        return KeyEventResult.handled;
      }
    }

    // Arrow up at position 0 → focus previous block
    if (key == LogicalKeyboardKey.arrowUp && index > 0) {
      final controller = _primaryControllers[blockId];
      if (controller != null && controller.selection.baseOffset == 0) {
        final prevId = _blocks[index - 1].id;
        _requestFocusOn(prevId);
        final prevController = _primaryControllers[prevId];
        if (prevController != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            prevController.selection = TextSelection.collapsed(
              offset: prevController.text.length,
            );
          });
        }
        return KeyEventResult.handled;
      }
    }

    // Arrow down at end → focus next block
    if (key == LogicalKeyboardKey.arrowDown && index < _blocks.length - 1) {
      final controller = _primaryControllers[blockId];
      if (controller != null &&
          controller.selection.baseOffset == controller.text.length) {
        final nextId = _blocks[index + 1].id;
        _requestFocusOn(nextId);
        final nextController = _primaryControllers[nextId];
        if (nextController != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            nextController.selection = const TextSelection.collapsed(offset: 0);
          });
        }
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  bool _isSimpleTextType(LessonBlockType type) {
    return switch (type) {
      LessonBlockType.heading ||
      LessonBlockType.heading2 ||
      LessonBlockType.heading3 ||
      LessonBlockType.paragraph ||
      LessonBlockType.bulletList ||
      LessonBlockType.numberedList => true,
      _ => false,
    };
  }

  // ---------------------------------------------------------------------------
  // Slash command system
  // ---------------------------------------------------------------------------

  void _handleTextChanged(String blockId) {
    final controller = _primaryControllers[blockId];
    if (controller != null) {
      final text = controller.text;
      if (text.startsWith('/')) {
        _slashFilter = text.substring(1).toLowerCase();
        _slashMenuSelection = 0;
        _editorDebugLog(
          'slash filter block=$blockId filter="$_slashFilter" text="$text"',
        );
        _showSlashMenu(blockId);
      } else if (_slashMenuActive) {
        _dismissSlashMenu();
      }
    }
    _save();
  }

  List<_SlashCommandDef> get _filteredCommands {
    if (_slashFilter.isEmpty) return _slashCommands;
    return _slashCommands
        .where(
          (cmd) =>
              cmd.label.toLowerCase().contains(_slashFilter) ||
              (cmd.shortcut?.toLowerCase().contains(_slashFilter) ?? false),
        )
        .toList();
  }

  void _showSlashMenu(String blockId) {
    _dismissSlashMenu();
    final key = _blockKeys[blockId];
    if (key == null) return;
    final renderBox = key.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final overlay = Overlay.of(context);
    final offset = renderBox.localToGlobal(Offset.zero);

    _slashMenuActive = true;
    _slashMenuOverlay = OverlayEntry(
      builder: (context) => _SlashMenuOverlay(
        position: Offset(offset.dx, offset.dy + renderBox.size.height + 4),
        commands: _filteredCommands,
        selectedIndex: _slashMenuSelection,
        onSelected: (command) {
          final index = _blocks.indexWhere((b) => b.id == blockId);
          if (index >= 0) _executeSlashCommand(blockId, index, command);
        },
        onDismiss: _dismissSlashMenu,
      ),
    );
    overlay.insert(_slashMenuOverlay!);
  }

  void _showInsertionMenu(int index, Rect anchor) {
    _dismissSlashMenu();
    _slashFilter = '';
    _slashMenuSelection = 0;
    final overlay = Overlay.of(context);
    _slashMenuOverlay = OverlayEntry(
      builder: (context) => _SlashMenuOverlay(
        position: Offset(anchor.left + 34, anchor.bottom + 4),
        commands: _slashCommands,
        selectedIndex: 0,
        onSelected: (command) => _executeInsertionCommand(index, command),
        onDismiss: _dismissSlashMenu,
      ),
    );
    overlay.insert(_slashMenuOverlay!);
  }

  void _dismissSlashMenu() {
    _slashMenuOverlay?.remove();
    _slashMenuOverlay = null;
    _slashMenuActive = false;
  }

  void _moveSlashSelection(int delta) {
    final filtered = _filteredCommands;
    if (filtered.isEmpty) return;
    setState(() {
      _slashMenuSelection = (_slashMenuSelection + delta).clamp(
        0,
        filtered.length - 1,
      );
    });
    _rebuildSlashOverlay();
  }

  void _rebuildSlashOverlay() {
    if (_slashMenuOverlay != null && _focusedBlockId != null) {
      _slashMenuOverlay!.markNeedsBuild();
    }
  }

  void _executeSlashCommand(String blockId, int index, _EditorCommand command) {
    _dismissSlashMenu();
    final newBlock = _createBlock(command);
    _editorDebugLog(
      'slash selected command=$command replacing=$blockId index=$index newType=${newBlock.type}',
    );
    unawaited(_replaceBlockAt(index, newBlock));
  }

  void _executeInsertionCommand(int index, _EditorCommand command) {
    _dismissSlashMenu();
    final newBlock = _createBlock(command);
    _editorDebugLog(
      'insert selected command=$command index=$index newType=${newBlock.type}',
    );
    unawaited(_insertBlockAt(index, newBlock));
  }

  // ---------------------------------------------------------------------------
  // Block creation
  // ---------------------------------------------------------------------------

  LessonBlock _createBlock(_EditorCommand command) {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final block = switch (command) {
      _EditorCommand.h1 => LessonBlock(
        id: 'heading-$stamp',
        type: LessonBlockType.heading,
        title: '',
        text: '',
      ),
      _EditorCommand.h2 => LessonBlock(
        id: 'heading2-$stamp',
        type: LessonBlockType.heading2,
        title: '',
        text: '',
      ),
      _EditorCommand.h3 => LessonBlock(
        id: 'heading3-$stamp',
        type: LessonBlockType.heading3,
        title: '',
        text: '',
      ),
      _EditorCommand.paragraph => LessonBlock(
        id: 'paragraph-$stamp',
        type: LessonBlockType.paragraph,
        text: '',
      ),
      _EditorCommand.bulletList => LessonBlock(
        id: 'bulletlist-$stamp',
        type: LessonBlockType.bulletList,
        text: '',
      ),
      _EditorCommand.numberedList => LessonBlock(
        id: 'numberedlist-$stamp',
        type: LessonBlockType.numberedList,
        text: '',
      ),
      _EditorCommand.highlight => LessonBlock(
        id: 'highlight-$stamp',
        type: LessonBlockType.highlight,
        title: 'Highlight',
        text: '',
      ),
      _EditorCommand.definitions => LessonBlock(
        id: 'definitions-$stamp',
        type: LessonBlockType.definitions,
        title: 'Key Definitions/Summary',
        items: const {},
      ),
      _EditorCommand.quiz => LessonBlock(
        id: 'quiz-$stamp',
        type: LessonBlockType.multipleChoice,
        question: QuestionBlock(
          id: 'quiz-$stamp-question',
          question: 'What should learners understand next?',
          options: const [
            'Correct answer',
            'Common misconception',
            'Distractor',
          ],
          optionIds: [
            'quiz-$stamp-question-option-1',
            'quiz-$stamp-question-option-2',
            'quiz-$stamp-question-option-3',
          ],
          correctIndex: 0,
          hint: 'Point learners back to the key idea in the lesson.',
          explanations: const {
            0: 'This matches the lesson goal.',
            1: 'This is close, but not complete.',
            2: 'This does not answer the question.',
          },
        ),
      ),
      _EditorCommand.exercise => LessonBlock(
        id: 'exercise-$stamp',
        type: LessonBlockType.textInput,
        prompt: 'Ask learners to explain the idea in their own words.',
      ),
      _EditorCommand.audio => LessonBlock(
        id: 'audio-$stamp',
        type: LessonBlockType.audioResponse,
        prompt: 'Ask learners to say their answer aloud.',
      ),
      _EditorCommand.image => LessonBlock(
        id: 'image-$stamp',
        type: LessonBlockType.imageResponse,
        prompt: 'Ask learners to share a photo of their work.',
      ),
    };
    _ensureBlockState(block);
    return block;
  }

  // ---------------------------------------------------------------------------
  // Block state (controllers, focus nodes, keys)
  // ---------------------------------------------------------------------------

  void _ensureBlockState(LessonBlock block) {
    _blockKeys.putIfAbsent(block.id, GlobalKey.new);
    _focusNodes.putIfAbsent(block.id, () {
      final node = FocusNode();
      node.addListener(() => _handleFocusChange(block.id, node.hasFocus));
      return node;
    });

    switch (block.type) {
      case LessonBlockType.heading:
      case LessonBlockType.heading2:
      case LessonBlockType.heading3:
        _primaryControllers.putIfAbsent(block.id, () {
          return TextEditingController(text: block.title ?? block.text ?? '');
        });
      case LessonBlockType.paragraph:
        if (block.title != null) {
          _secondaryControllers.putIfAbsent(
            block.id,
            () => TextEditingController(text: block.title),
          );
        }
        _primaryControllers.putIfAbsent(block.id, () {
          return TextEditingController(text: block.text ?? '');
        });
      case LessonBlockType.bulletList:
      case LessonBlockType.numberedList:
        _primaryControllers.putIfAbsent(block.id, () {
          return TextEditingController(text: block.text ?? '');
        });
      case LessonBlockType.highlight:
        _secondaryControllers.putIfAbsent(
          block.id,
          () => TextEditingController(text: block.title ?? 'Highlight'),
        );
        _primaryControllers.putIfAbsent(block.id, () {
          return TextEditingController(text: block.text ?? '');
        });
      case LessonBlockType.definitions:
        _secondaryControllers.putIfAbsent(
          block.id,
          () => TextEditingController(
            text: block.title ?? 'Key Definitions/Summary',
          ),
        );
        _primaryControllers.putIfAbsent(block.id, () {
          return TextEditingController(
            text: block.items.entries
                .map((e) => '${e.key} – ${e.value}')
                .join('\n'),
          );
        });
      case LessonBlockType.textInput:
      case LessonBlockType.audioResponse:
      case LessonBlockType.imageResponse:
        _promptControllers.putIfAbsent(
          block.id,
          () => TextEditingController(text: block.prompt ?? ''),
        );
      case LessonBlockType.multipleChoice:
        _quizControllers.putIfAbsent(
          block.id,
          () => _QuizQuestionControllers.fromQuestion(block.question!),
        );
    }
  }

  void _removeBlockState(String id) {
    _focusNodes.remove(id)?.dispose();
    _primaryControllers.remove(id)?.dispose();
    _secondaryControllers.remove(id)?.dispose();
    _promptControllers.remove(id)?.dispose();
    _quizControllers.remove(id)?.dispose();
    _blockKeys.remove(id);
  }

  void _syncFromLesson(LessonDraft lesson) {
    _dismissSlashMenu();
    for (final id in _focusNodes.keys.toList()) {
      _removeBlockState(id);
    }
    _blocks = [...lesson.withUniqueBlockIds().blocks];
    if (_blocks.isEmpty) {
      _blocks.add(_createBlock(_EditorCommand.paragraph));
    }
    for (final block in _blocks) {
      _ensureBlockState(block);
    }
    _savedRevision = _editRevision;
    if (mounted) {
      setState(() {});
    }
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  void _save() {
    _editRevision++;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 300), () {
      _saveDebounce = null;
      if (!mounted) return;
      unawaited(_runAutosave());
    });
  }

  Future<void> saveNow() async {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    _editRevision++;
    await _flushSaves();
  }

  bool get _ownsLiveEditingState =>
      _titleFocusNode.hasFocus ||
      _focusNodes.values.any((node) => node.hasFocus) ||
      _saveDebounce != null ||
      _saveOperation != null ||
      _savedRevision < _editRevision;

  Future<void> _runAutosave() async {
    try {
      await _flushSaves();
    } catch (error) {
      _editorDebugLog('autosave failed: $error');
    }
  }

  Future<void> _flushSaves() {
    final activeOperation = _saveOperation;
    if (activeOperation != null) return activeOperation;

    late final Future<void> trackedOperation;
    trackedOperation = _drainSaves().whenComplete(() {
      if (identical(_saveOperation, trackedOperation)) {
        _saveOperation = null;
      }
    });
    _saveOperation = trackedOperation;
    return trackedOperation;
  }

  Future<void> _drainSaves() async {
    while (mounted && _savedRevision < _editRevision) {
      final revision = _editRevision;
      final nextLesson = _lessonFromControllers();
      await widget.onSaved(nextLesson);
      _savedRevision = revision;
    }
  }

  LessonDraft get currentLesson => _lessonFromControllers();

  LessonDraft _lessonFromControllers() {
    return widget.lesson.copyWith(
      title: _titleController.text.trim().isEmpty
          ? widget.lesson.title
          : _titleController.text.trim(),
      blocks: _blocksFromControllers(),
    );
  }

  List<LessonBlock> _blocksFromControllers() {
    final nextBlocks = [
      for (final block in _blocks) _blockFromControllers(block),
    ];
    while (nextBlocks.length > 1 &&
        nextBlocks.last.type == LessonBlockType.paragraph &&
        (nextBlocks.last.text ?? '').trim().isEmpty &&
        nextBlocks.last.title == null) {
      nextBlocks.removeLast();
    }
    return nextBlocks;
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

  Future<void> _insertBlockAfter(
    int index,
    LessonBlock newBlock, {
    int? selectionOffset,
  }) async {
    await _insertBlockAt(index + 1, newBlock, selectionOffset: selectionOffset);
  }

  Future<void> _insertBlockAt(
    int index,
    LessonBlock newBlock, {
    int? selectionOffset,
  }) async {
    await _prepareForStructuralEdit();
    final insertIndex = index.clamp(0, _blocks.length);
    _editorDebugLog(
      'insert block index=$insertIndex newType=${newBlock.type} lesson=${widget.lesson.id}',
    );
    final updated = await widget.onPatch(
      LearnPatch.insertBlock(
        lessonId: widget.lesson.id,
        block: _blockFromControllers(newBlock),
        index: insertIndex,
        position: LearnPatchPosition.atIndex,
      ),
      _lessonFromControllers(),
    );
    final insertedIndex = insertIndex.clamp(0, updated.blocks.length - 1);
    final insertedId = updated.blocks[insertedIndex].id;
    _editorDebugLog(
      'insert result requested=$insertIndex actualId=$insertedId count=${updated.blocks.length}',
    );
    _syncFromLesson(updated);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestFocusOn(insertedId);
      if (selectionOffset != null) {
        _primaryControllers[insertedId]?.selection = TextSelection.collapsed(
          offset: selectionOffset,
        );
      }
    });
  }

  Future<void> _replaceBlockAt(int index, LessonBlock newBlock) async {
    await _prepareForStructuralEdit();
    final oldId = _blocks[index].id;
    final updated = await widget.onPatch(
      LearnPatch.replaceBlock(
        targetId: oldId,
        block: _blockFromControllers(newBlock),
      ),
      _lessonFromControllers(),
    );
    final replacementIndex = index.clamp(0, updated.blocks.length - 1);
    final replacementId = updated.blocks[replacementIndex].id;
    _editorDebugLog(
      'replace result old=$oldId newId=$replacementId type=${updated.blocks[replacementIndex].type}',
    );
    _syncFromLesson(updated);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestFocusOn(replacementId);
    });
  }

  Future<void> _removeBlockAt(int index) async {
    if (_blocks.length <= 1) return;
    await _prepareForStructuralEdit();
    final removedId = _blocks[index].id;
    final focusIndex = index == 0 ? 0 : index - 1;
    final updated = await widget.onPatch(
      LearnPatch.removeBlock(targetId: removedId),
      _lessonFromControllers(),
    );
    final focusId =
        updated.blocks[focusIndex.clamp(0, updated.blocks.length - 1)].id;
    _syncFromLesson(updated);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestFocusOn(focusId);
      final focusController = _primaryControllers[focusId];
      if (focusController != null) {
        focusController.selection = TextSelection.collapsed(
          offset: focusController.text.length,
        );
      }
    });
  }

  Future<void> _prepareForStructuralEdit() async {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    final activeOperation = _saveOperation;
    if (activeOperation != null) {
      await activeOperation;
    }
  }

  LessonBlock _blockFromControllers(LessonBlock block) {
    return switch (block.type) {
      LessonBlockType.heading ||
      LessonBlockType.heading2 ||
      LessonBlockType.heading3 => block.copyWith(
        title: _primaryControllers[block.id]?.text.trim(),
        text: _primaryControllers[block.id]?.text.trim(),
      ),
      LessonBlockType.paragraph => block.copyWith(
        title: _secondaryControllers[block.id]?.text.trim() ?? block.title,
        text: _primaryControllers[block.id]?.text ?? block.text,
      ),
      LessonBlockType.bulletList || LessonBlockType.numberedList =>
        block.copyWith(text: _primaryControllers[block.id]?.text ?? block.text),
      LessonBlockType.highlight => block.copyWith(
        title: _secondaryControllers[block.id]?.text.trim(),
        text: _primaryControllers[block.id]?.text.trim() ?? block.text,
      ),
      LessonBlockType.definitions => block.copyWith(
        title: _secondaryControllers[block.id]?.text.trim(),
        items: _parseDefinitions(_primaryControllers[block.id]?.text ?? ''),
      ),
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => block.copyWith(
        prompt: _promptControllers[block.id]?.text.trim() ?? block.prompt,
      ),
      LessonBlockType.multipleChoice => block.copyWith(
        question: _quizControllers[block.id]?.toQuestion(block.id),
      ),
    };
  }

  Map<String, String> _parseDefinitions(String text) {
    final entries = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    return {
      for (final entry in entries)
        if (entry.contains('–') || entry.contains('-'))
          _defKey(entry): _defValue(entry),
    };
  }

  static String _defKey(String entry) {
    final sep = entry.contains('–') ? '–' : '-';
    return entry.split(sep).first.trim();
  }

  static String _defValue(String entry) {
    final sep = entry.contains('–') ? '–' : '-';
    return entry.split(sep).skip(1).join(sep).trim();
  }
}

void _editorDebugLog(String message) {
  if (kDebugMode) {
    debugPrint('[BlockEditor] $message');
  }
}

// ---------------------------------------------------------------------------
// _EditorBlockRow — a single block that toggles between edit and view mode
// ---------------------------------------------------------------------------

class _BlockInsertionGap extends StatefulWidget {
  const _BlockInsertionGap({required this.onInsert, super.key});

  final ValueChanged<Rect> onInsert;

  @override
  State<_BlockInsertionGap> createState() => _BlockInsertionGapState();
}

class _BlockInsertionGapState extends State<_BlockInsertionGap> {
  bool _hovered = false;

  void _requestInsert() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);
    widget.onInsert(offset & box.size);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _requestInsert,
        child: SizedBox(
          height: 18,
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: AnimatedOpacity(
                  opacity: _hovered ? 1 : .45,
                  duration: const Duration(milliseconds: 120),
                  child: _RoundEditorIconButton(
                    icon: Icons.add,
                    tooltip: 'Insert block',
                    onTap: _requestInsert,
                  ),
                ),
              ),
              Expanded(
                child: AnimatedOpacity(
                  opacity: _hovered ? 1 : .25,
                  duration: const Duration(milliseconds: 120),
                  child: Container(height: 1, color: const Color(0xFFE5E7E1)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockSideControls extends StatefulWidget {
  const _BlockSideControls({
    required this.block,
    required this.isActive,
    required this.canDelete,
    required this.onDelete,
  });

  final LessonBlock block;
  final bool isActive;
  final bool canDelete;
  final VoidCallback onDelete;

  @override
  State<_BlockSideControls> createState() => _BlockSideControlsState();
}

class _BlockSideControlsState extends State<_BlockSideControls> {
  bool _hovered = false;

  bool get _isComponentBlock {
    return switch (widget.block.type) {
      LessonBlockType.highlight ||
      LessonBlockType.definitions ||
      LessonBlockType.multipleChoice ||
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => true,
      _ => false,
    };
  }

  IconData get _icon {
    return switch (widget.block.type) {
      LessonBlockType.heading ||
      LessonBlockType.heading2 ||
      LessonBlockType.heading3 => Icons.title,
      LessonBlockType.bulletList => Icons.format_list_bulleted,
      LessonBlockType.numberedList => Icons.format_list_numbered,
      LessonBlockType.highlight => Icons.border_color_outlined,
      LessonBlockType.definitions => Icons.list_alt,
      LessonBlockType.multipleChoice => Icons.quiz_outlined,
      LessonBlockType.textInput => Icons.short_text,
      LessonBlockType.audioResponse => Icons.mic,
      LessonBlockType.imageResponse => Icons.camera_alt_outlined,
      LessonBlockType.paragraph => Icons.drag_indicator,
    };
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.isActive || _hovered || _isComponentBlock;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        width: 34,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 120),
          child: Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Column(
              children: [
                Icon(_icon, size: 17, color: KaiweColors.mutedInk),
                if (widget.canDelete && (_hovered || widget.isActive)) ...[
                  const SizedBox(height: 8),
                  _RoundEditorIconButton(
                    icon: Icons.delete_outline,
                    tooltip: 'Delete block',
                    onTap: widget.onDelete,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundEditorIconButton extends StatelessWidget {
  const _RoundEditorIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE0E2DC)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x10000000),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, size: 15, color: KaiweColors.ink),
        ),
      ),
    );
  }
}

class _EditorBlockRow extends StatelessWidget {
  const _EditorBlockRow({
    required this.block,
    required this.presentation,
    required this.isFocused,
    required this.canDelete,
    required this.focusNode,
    required this.onTap,
    required this.onDelete,
    required this.onChanged,
    required this.onKeyEvent,
    this.primaryController,
    this.secondaryController,
    this.promptController,
    this.quizController,
    super.key,
  });

  final LessonBlock block;
  final _NativeEditorPresentation presentation;
  final bool isFocused;
  final bool canDelete;
  final FocusNode focusNode;
  final TextEditingController? primaryController;
  final TextEditingController? secondaryController;
  final TextEditingController? promptController;
  final _QuizQuestionControllers? quizController;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onChanged;
  final KeyEventResult Function(KeyEvent) onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BlockSideControls(
          block: block,
          isActive: isFocused,
          canDelete: canDelete,
          onDelete: onDelete,
        ),
        Expanded(child: _buildBlock()),
      ],
    );
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: presentation == _NativeEditorPresentation.blocks ? 5 : 2,
        ),
        child: presentation == _NativeEditorPresentation.blocks
            ? AnimatedContainer(
                key: const ValueKey('native-editor-block-card'),
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.fromLTRB(8, 0, 18, 16),
                decoration: BoxDecoration(
                  color: isFocused
                      ? const Color(0xFFFFFFFF)
                      : const Color(0xFFFAFAF8),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isFocused
                        ? const Color(0xFFB8B9B3)
                        : const Color(0xFFE5E6E1),
                  ),
                ),
                child: content,
              )
            : content,
      ),
    );
  }

  Widget _buildBlock() {
    return switch (block.type) {
      LessonBlockType.heading => _headingBlock(34, 10),
      LessonBlockType.heading2 => _headingBlock(27, 12),
      LessonBlockType.heading3 => _headingBlock(22, 8),
      LessonBlockType.paragraph => _paragraphBlock(),
      LessonBlockType.bulletList => _listBlock(),
      LessonBlockType.numberedList => _listBlock(),
      LessonBlockType.highlight => _highlightBlock(),
      LessonBlockType.definitions => _definitionsBlock(),
      LessonBlockType.multipleChoice => _quizBlock(),
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => _responseBlock(),
    };
  }

  Widget _wrapFocus({required Widget child}) {
    if (!isFocused) return child;
    return Focus(
      focusNode: focusNode,
      onKeyEvent: (_, event) => onKeyEvent(event),
      child: child,
    );
  }

  // ---------------------------------------------------------------------------
  // Heading — shared layout for view and edit
  // ---------------------------------------------------------------------------

  Widget _headingBlock(double fontSize, double topPad) {
    final text = block.title ?? block.text ?? '';
    final isEmpty = text.trim().isEmpty && !isFocused;
    if (isEmpty) return _emptyPlaceholder();
    return _wrapFocus(
      child: Padding(
        padding: EdgeInsets.only(top: topPad),
        child: isFocused
            ? TextField(
                key: ValueKey('native-block-input-${block.id}'),
                controller: primaryController,
                autofocus: true,
                maxLines: null,
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1.15,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  hintText: 'Heading',
                  hintStyle: TextStyle(
                    color: KaiweColors.mutedInk.withValues(alpha: .4),
                    fontSize: fontSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onChanged: (_) => onChanged(),
              )
            : KaiweCourseText(
                text,
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1.15,
                  fontWeight: FontWeight.w500,
                ),
              ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Paragraph — shared layout
  // ---------------------------------------------------------------------------

  Widget _paragraphBlock() {
    final text = block.text ?? '';
    final title = block.title?.trim() ?? '';
    final isEmpty = text.trim().isEmpty && !isFocused;
    if (isEmpty) return _emptyPlaceholder();
    return _wrapFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title.isNotEmpty) ...[
              if (isFocused)
                TextField(
                  controller: secondaryController,
                  maxLines: null,
                  style: const TextStyle(fontSize: 27, height: 1.2),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (_) => onChanged(),
                )
              else
                KaiweCourseText(
                  title,
                  style: const TextStyle(fontSize: 27, height: 1.2),
                ),
              const SizedBox(height: 8),
            ],
            if (isFocused)
              TextField(
                key: ValueKey('native-block-input-${block.id}'),
                controller: primaryController,
                autofocus: true,
                maxLines: null,
                style: const TextStyle(fontSize: 15, height: 1.55),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  hintText: "Type '/' for commands, or just start writing...",
                  hintStyle: TextStyle(
                    color: KaiweColors.mutedInk.withValues(alpha: .4),
                  ),
                ),
                onChanged: (_) => onChanged(),
              )
            else
              KaiweCourseText(
                text,
                style: const TextStyle(fontSize: 15, height: 1.55),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Lists — shared layout
  // ---------------------------------------------------------------------------

  Widget _listBlock() {
    final text = block.text ?? '';
    final isEmpty = text.trim().isEmpty && !isFocused;
    if (isEmpty) return _emptyPlaceholder();
    final isBullet = block.type == LessonBlockType.bulletList;
    return _wrapFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: isFocused
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _listMarker(isBullet: isBullet, index: 0),
                  Expanded(
                    child: TextField(
                      controller: primaryController,
                      autofocus: true,
                      maxLines: null,
                      style: const TextStyle(fontSize: 15, height: 1.55),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintText: 'List items (one per line)',
                        hintStyle: TextStyle(
                          color: KaiweColors.mutedInk.withValues(alpha: .4),
                        ),
                      ),
                      onChanged: (_) => onChanged(),
                    ),
                  ),
                ],
              )
            : _listViewContent(text),
      ),
    );
  }

  Widget _listViewContent(String text) {
    final items = text
        .split(RegExp(r'\r?\n'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    final isBullet = block.type == LessonBlockType.bulletList;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _listMarker(isBullet: isBullet, index: i),
                Expanded(
                  child: KaiweCourseText(
                    items[i].trim(),
                    style: const TextStyle(fontSize: 15, height: 1.55),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _listMarker({required bool isBullet, required int index}) {
    return SizedBox(
      width: 32,
      child: isBullet
          ? const Padding(
              padding: EdgeInsets.only(top: 9),
              child: Align(
                alignment: Alignment.topLeft,
                child: CircleAvatar(
                  radius: 3,
                  backgroundColor: KaiweColors.ink,
                ),
              ),
            )
          : Text(
              '${index + 1}.',
              style: const TextStyle(
                fontSize: 15,
                height: 1.55,
                fontWeight: FontWeight.w600,
              ),
            ),
    );
  }

  // ---------------------------------------------------------------------------
  // Highlight — shared container layout
  // ---------------------------------------------------------------------------

  Widget _highlightBlock() {
    final text = block.text ?? '';
    final title = block.title ?? 'Highlight';
    final isEmpty = text.trim().isEmpty && title.trim().isEmpty && !isFocused;
    if (isEmpty) return _emptyPlaceholder();
    return _wrapFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Container(
          width: 630,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: KaiweColors.blueSoft,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SvgPicture.asset(KaiweAssets.highlight, width: 30),
              const SizedBox(width: 22),
              Expanded(
                child: isFocused
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: secondaryController,
                            style: const TextStyle(
                              color: KaiweColors.blue,
                              fontSize: 12,
                              letterSpacing: 7,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              hintText: 'HIGHLIGHT',
                              hintStyle: TextStyle(
                                color: KaiweColors.blue.withValues(alpha: .45),
                                letterSpacing: 7,
                              ),
                            ),
                            onChanged: (_) => onChanged(),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: primaryController,
                            autofocus: true,
                            maxLines: null,
                            style: const TextStyle(
                              color: KaiweColors.blue,
                              fontSize: 15,
                              height: 1.55,
                            ),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              hintText: 'Important idea...',
                              hintStyle: TextStyle(
                                color: KaiweColors.blue.withValues(alpha: .45),
                              ),
                            ),
                            onChanged: (_) => onChanged(),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.toUpperCase(),
                            style: const TextStyle(
                              color: KaiweColors.blue,
                              fontSize: 12,
                              letterSpacing: 7,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          KaiweCourseText(
                            text,
                            style: const TextStyle(
                              color: KaiweColors.blue,
                              fontSize: 15,
                              height: 1.55,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Definitions — shared layout
  // ---------------------------------------------------------------------------

  Widget _definitionsBlock() {
    final isEmpty = block.items.isEmpty && !isFocused;
    if (isEmpty) return _emptyPlaceholder();
    return _wrapFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: isFocused
            ? Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F8F6),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome,
                          size: 16,
                          color: KaiweColors.ink,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: secondaryController,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              hintText: 'Key Definitions/Summary',
                            ),
                            onChanged: (_) => onChanged(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: primaryController,
                      autofocus: true,
                      maxLines: null,
                      style: const TextStyle(fontSize: 15, height: 1.55),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintText: 'Term – Definition (one per line)',
                        hintStyle: TextStyle(
                          color: KaiweColors.mutedInk.withValues(alpha: .4),
                        ),
                      ),
                      onChanged: (_) => onChanged(),
                    ),
                  ],
                ),
              )
            : _KeyDefinitionsSection(items: block.items),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Quiz — shared layout
  // ---------------------------------------------------------------------------

  Widget _quizBlock() {
    final question = block.question;
    if (question == null && quizController == null) {
      return const SizedBox.shrink();
    }
    return _wrapFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: KaiweColors.cream,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: KaiweColors.line),
          ),
          child: isFocused && quizController != null
              ? _EditableQuestionBlock(
                  number: 1,
                  controllers: quizController!,
                  onChanged: onChanged,
                  onRemove: null,
                )
              : _quizViewContent(question),
        ),
      ),
    );
  }

  Widget _quizViewContent(QuestionBlock? question) {
    if (question == null) return const Text('Quiz question');
    const letters = ['A', 'B', 'C', 'D', 'E', 'F'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KaiweCourseText(
          question.question,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < question.options.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: i == question.correctIndex
                  ? Colors.white
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: i == question.correctIndex
                      ? const Color(0xFF5BBE78)
                      : Colors.white,
                  child: Text(
                    i < letters.length ? letters[i] : '${i + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      color: i == question.correctIndex
                          ? Colors.white
                          : KaiweColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: KaiweCourseText(
                    question.options[i],
                    style: TextStyle(
                      color: i == question.correctIndex
                          ? KaiweColors.green
                          : KaiweColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (question.hint.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.lightbulb_outline,
                size: 16,
                color: KaiweColors.mutedInk,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: KaiweCourseText(
                  question.hint,
                  style: const TextStyle(
                    fontSize: 13,
                    color: KaiweColors.mutedInk,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Response prompts — shared container layout
  // ---------------------------------------------------------------------------

  Widget _responseBlock() {
    final prompt = block.prompt ?? '';
    final isEmpty = prompt.trim().isEmpty && !isFocused;
    if (isEmpty) return _emptyPlaceholder();
    final icon = switch (block.type) {
      LessonBlockType.audioResponse => Icons.mic,
      LessonBlockType.imageResponse => Icons.camera_alt_outlined,
      _ => Icons.short_text,
    };
    return _wrapFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: KaiweColors.greenSoft,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              Icon(icon, color: KaiweColors.green),
              const SizedBox(width: 16),
              Expanded(
                child: isFocused
                    ? TextField(
                        controller: promptController,
                        autofocus: true,
                        maxLines: null,
                        style: const TextStyle(fontSize: 15, height: 1.55),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          hintText: 'Learner prompt...',
                          hintStyle: TextStyle(
                            color: KaiweColors.green.withValues(alpha: .4),
                          ),
                        ),
                        onChanged: (_) => onChanged(),
                      )
                    : KaiweCourseText(
                        prompt.isEmpty ? 'Respond in your own words.' : prompt,
                        style: const TextStyle(fontSize: 15, height: 1.55),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Empty placeholder — matches paragraph spacing
  // ---------------------------------------------------------------------------

  Widget _emptyPlaceholder() {
    if (isFocused) {
      return _wrapFocus(
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: TextField(
            controller: primaryController,
            autofocus: true,
            maxLines: null,
            style: const TextStyle(fontSize: 15, height: 1.55),
            decoration: InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              hintText: "Type '/' for commands, or just start writing...",
              hintStyle: TextStyle(
                color: KaiweColors.mutedInk.withValues(alpha: .4),
              ),
            ),
            onChanged: (_) => onChanged(),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        "Type '/' for commands, or just start writing...",
        style: TextStyle(
          color: KaiweColors.mutedInk,
          fontSize: 15,
          height: 1.55,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// _SlashMenuOverlay — floating command palette
// ---------------------------------------------------------------------------

class _SlashMenuOverlay extends StatelessWidget {
  const _SlashMenuOverlay({
    required this.position,
    required this.commands,
    required this.selectedIndex,
    required this.onSelected,
    required this.onDismiss,
  });

  final Offset position;
  final List<_SlashCommandDef> commands;
  final int selectedIndex;
  final ValueChanged<_EditorCommand> onSelected;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    if (commands.isEmpty) return const SizedBox.shrink();
    final viewport = MediaQuery.sizeOf(context);
    final menuHeight = (viewport.height - 32).clamp(240.0, 520.0).toDouble();
    final maxLeft = viewport.width > 412 ? viewport.width - 396 : 16.0;
    final maxTop = viewport.height - menuHeight - 16;
    final menuLeft = position.dx.clamp(16.0, maxLeft).toDouble();
    final menuTop = position.dy.clamp(16.0, maxTop).toDouble();

    final grouped = <String, List<(int, _SlashCommandDef)>>{};
    for (var i = 0; i < commands.length; i++) {
      grouped.putIfAbsent(commands[i].category, () => []);
      grouped[commands[i].category]!.add((i, commands[i]));
    }

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onDismiss,
            ),
          ),
          Positioned(
            left: menuLeft,
            top: menuTop,
            child: Material(
              key: const ValueKey('native-block-command-menu'),
              elevation: 0,
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: 380,
                constraints: BoxConstraints(maxHeight: menuHeight),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E3DE)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x18000000),
                      blurRadius: 24,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final entry in grouped.entries) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                            child: Text(
                              entry.key,
                              style: const TextStyle(
                                color: KaiweColors.mutedInk,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          for (final (index, cmd) in entry.value)
                            _SlashMenuItem(
                              command: cmd,
                              isSelected: index == selectedIndex,
                              onTap: () => onSelected(cmd.command),
                            ),
                        ],
                      ],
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
}

class _SlashMenuItem extends StatefulWidget {
  const _SlashMenuItem({
    required this.command,
    required this.isSelected,
    required this.onTap,
  });

  final _SlashCommandDef command;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_SlashMenuItem> createState() => _SlashMenuItemState();
}

class _SlashMenuItemState extends State<_SlashMenuItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final highlighted = widget.isSelected || _hovered;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: highlighted ? const Color(0xFFF0F0EE) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Icon(
                  widget.command.icon,
                  size: 17,
                  color: KaiweColors.mutedInk,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.command.label,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
              if (widget.command.shortcut != null)
                Text(
                  widget.command.shortcut!,
                  style: const TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
