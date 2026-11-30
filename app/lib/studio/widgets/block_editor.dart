part of '../screens/draft_editor_screen.dart';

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
// _BlockEditor — typed GUI lesson editor used by the active editor shell
// ---------------------------------------------------------------------------

class _BlockEditor extends StatefulWidget {
  const _BlockEditor({
    required this.lesson,
    required this.onSaved,
    required this.onOpenAi,
    required this.onShowAiBlock,
    required this.onEditorClosed,
    super.key,
  });

  final LessonDraft lesson;
  final Future<void> Function(LessonDraft lesson) onSaved;
  final _OpenStudioAi onOpenAi;
  final _ShowStudioAiBlock onShowAiBlock;
  final ValueChanged<_BlockEditorState> onEditorClosed;

  @override
  State<_BlockEditor> createState() => _BlockEditorState();
}

class _BlockEditorState extends State<_BlockEditor> {
  static const gutterWidth = 76.0;
  late final _ai = _StudioAiEditing(this);
  final _blockIds = LearnEditIdAllocator();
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
  String? _slashBlockId;
  bool get _slashMenuActive => _slashBlockId != null;
  Timer? _saveDebounce;
  int _editRevision = 0;
  int _savedRevision = 0;
  Future<void>? _saveOperation;
  final _undoStack = <LessonDraft>[];
  final _redoStack = <LessonDraft>[];
  late LessonDraft _historyHead;
  String? _typingBlockId;
  String? _hoveredBlockId;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.lesson.title);
    _titleFocusNode = FocusNode();
    _syncFromLesson(widget.lesson);
    _historyHead = _snapshot();
  }

  @override
  void didUpdateWidget(covariant _BlockEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ai._savingAiEdit || _ownsLiveEditingState) return;
    if (_lessonSignature(widget.lesson) !=
        _lessonSignature(_lessonFromControllers())) {
      _titleController.text = widget.lesson.title;
      _syncFromLesson(widget.lesson);
      _historyHead = _snapshot();
    }
  }

  @override
  void dispose() {
    _ai.dispose();
    widget.onEditorClosed(this);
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
    return ExcludeFocus(
      excluding: _ai._savingAiEdit,
      child: AbsorbPointer(
        absorbing: _ai._savingAiEdit,
        child: Focus(
          onKeyEvent: (_, event) => _handleHistoryKey(event),
          child: Container(
            key: const ValueKey('lesson-document'),
            padding: const EdgeInsets.fromLTRB(12, 24, 24, 36),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: gutterWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            widget.onOpenAi(this, _ai.wholeLessonTarget),
                        icon: const Icon(Icons.auto_awesome, size: 15),
                        label: const Text('Edit with Kaiwe AI'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _titleController,
                        focusNode: _titleFocusNode,
                        style: const TextStyle(
                          fontSize: 34,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          hintText: 'Lesson title',
                        ),
                        onChanged: (_) => _recordEdit(typingBlockId: 'title'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  shrinkWrap: true,
                  primary: false,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _blocks.length,
                  onReorderStart: (_) {
                    _dismissSlashMenu();
                    _ai.stopAnimation();
                  },
                  onReorder: (from, to) {
                    final index = to > from ? to - 1 : to;
                    if (index == from) return;
                    setState(
                      () => _blocks.insert(index, _blocks.removeAt(from)),
                    );
                    _recordEdit();
                  },
                  proxyDecorator: (_, index, _) {
                    final block = _blockFromControllers(_blocks[index]);
                    return Material(
                      color: KaiweColors.paper,
                      borderRadius: BorderRadius.circular(6),
                      elevation: 2,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: gutterWidth,
                          top: 4,
                          right: 12,
                        ),
                        child: Text(
                          _plainAiTitle(_aiBlockText(block)),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, height: 1.55),
                        ),
                      ),
                    );
                  },
                  itemBuilder: (context, index) => Column(
                    key: ValueKey(_blocks[index].id),
                    children: [
                      ..._ai.removedBefore(_blocks[index].id),
                      _buildBlock(index),
                    ],
                  ),
                ),
                ..._ai.removedBefore(null),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBlock(int index) {
    final block = _blocks[index];
    final id = block.id;
    final active = _focusedBlockId == id;
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredBlockId = id),
      onExit: (_) {
        if (_hoveredBlockId == id) setState(() => _hoveredBlockId = null);
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: gutterWidth,
            child: active || _hoveredBlockId == id
                ? Row(
                    children: [
                      Builder(
                        builder: (context) => _RoundEditorIconButton(
                          key: ValueKey('native-insert-block-${index + 1}'),
                          icon: Icons.add,
                          tooltip: 'Insert block below',
                          onTap: () {
                            final box =
                                context.findRenderObject()! as RenderBox;
                            _showInsertionMenu(
                              index + 1,
                              box.localToGlobal(Offset.zero) & box.size,
                            );
                          },
                        ),
                      ),
                      if (_blocks.length > 1)
                        ReorderableDragStartListener(
                          index: index,
                          child: const Tooltip(
                            message: 'Drag to reorder',
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: SizedBox(
                                width: 24,
                                height: 26,
                                child: Icon(
                                  Icons.drag_indicator,
                                  size: 17,
                                  color: KaiweColors.mutedInk,
                                ),
                              ),
                            ),
                          ),
                        ),
                      _RoundEditorIconButton(
                        icon: Icons.more_horiz,
                        tooltip: 'Block actions',
                        onTap: () => _showBlockActions(id),
                      ),
                    ],
                  )
                : null,
          ),
          Expanded(
            child: _AiDocumentBlock(
              diff: _ai._diffs[id],
              animating: _ai._animating && !active,
              child: _EditorBlockRow(
                key: _blockKeys[id],
                block: block,
                isFocused: active,
                focusNode: _focusNodes[id]!,
                primaryController: _primaryControllers[id],
                secondaryController: _secondaryControllers[id],
                promptController: _promptControllers[id],
                quizController: _quizControllers[id],
                onTap: () => _requestFocusOn(id),
                onChanged: () => _handleTextChanged(id),
                onKeyEvent: (event) => _handleBlockKey(id, index, event),
                onEditSelection: (selection) => _ai.openBlock(block, selection),
                aiDiff: _ai._diffs[id],
                animatingAiDiff: _ai._animating,
                listStart: _numberedListStart(index),
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _numberedListStart(int index) {
    if (_blocks[index].type != LessonBlockType.numberedList) return 0;
    var start = 0;
    for (var i = index - 1; i >= 0; i--) {
      final previous = _blocks[i];
      if (previous.type != LessonBlockType.numberedList) break;
      final text = _primaryControllers[previous.id]?.text ?? '';
      start += text.split('\n').where((line) => line.trim().isNotEmpty).length;
    }
    return start;
  }

  Future<void> _showBlockActions(String id) async {
    final box =
        _blockKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final position = box.localToGlobal(Offset.zero, ancestor: overlay);
    final controller = _primaryControllers[id];
    final selection = controller?.selection;
    final hasSelection =
        selection != null &&
        selection.isValid &&
        !selection.isCollapsed &&
        selection.end <= controller!.text.length;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromSize(position & Size.zero, overlay.size),
      items: [
        const PopupMenuItem(value: 'ai', child: Text('Edit with Kaiwe AI')),
        if (hasSelection)
          const PopupMenuItem(
            value: 'selection',
            child: Text('Edit selection with Kaiwe AI'),
          ),
        if (_blocks.length > 1)
          const PopupMenuItem(value: 'delete', child: Text('Delete block')),
      ],
    );
    if (!mounted || action == null) return;
    final index = _blocks.indexWhere((block) => block.id == id);
    if (index < 0) return;
    if (action == 'delete') {
      _removeBlockAt(index);
    } else {
      _ai.openBlock(_blocks[index], action == 'selection' ? selection : null);
    }
  }

  // ---------------------------------------------------------------------------
  // Focus management
  // ---------------------------------------------------------------------------

  void _requestFocusOn(String blockId, {int? offset}) {
    if (_focusedBlockId != blockId) {
      _typingBlockId = null;
      setState(() => _focusedBlockId = blockId);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focusedBlockId != blockId) return;
      final controller =
          _primaryControllers[blockId] ?? _promptControllers[blockId];
      EditableText? field;
      void findField(Element element) {
        final widget = element.widget;
        if (widget is EditableText) {
          field ??= widget;
          if (widget.controller == controller) field = widget;
          return;
        }
        element.visitChildElements(findField);
      }

      _blockKeys[blockId]?.currentContext?.visitChildElements(findField);
      (field?.focusNode ?? _focusNodes[blockId])?.requestFocus();
      if (controller != null && offset != null) {
        controller.selection = TextSelection.collapsed(
          offset: offset.clamp(0, controller.text.length),
        );
      }
    });
  }

  void _handleFocusChange(String blockId, bool hasFocus) {
    if (hasFocus) {
      setState(() => _focusedBlockId = blockId);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_focusNodes[blockId]?.hasFocus != true &&
            _focusedBlockId == blockId) {
          _dismissSlashMenu();
          setState(() => _focusedBlockId = null);
          _typingBlockId = null;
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

    final controller = _primaryControllers[blockId];
    if (controller == null || !_isFlowText(block.type)) {
      return KeyEventResult.ignored;
    }
    final selection = controller.selection;
    final keyboard = HardwareKeyboard.instance;
    if (!selection.isValid ||
        (!controller.value.composing.isCollapsed) ||
        keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }

    final text = controller.text;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_isList(block.type)) {
        final start = selection.start == 0
            ? 0
            : text.lastIndexOf('\n', selection.start - 1) + 1;
        final nextBreak = text.indexOf('\n', selection.end);
        final end = nextBreak == -1 ? text.length : nextBreak;
        if (selection.isCollapsed &&
            text.substring(start, end).trim().isEmpty) {
          final before = start == 0 ? '' : text.substring(0, start - 1);
          final after = end == text.length ? '' : text.substring(end + 1);
          final paragraph = _createBlock(_EditorCommand.paragraph);
          if (start == 0) {
            _replaceBlockAt(index, paragraph, record: false);
          } else {
            controller.text = before;
            _insertBlockAt(index + 1, paragraph, record: false);
          }
          if (after.isNotEmpty) {
            final tail = _createBlock(
              block.type == LessonBlockType.bulletList
                  ? _EditorCommand.bulletList
                  : _EditorCommand.numberedList,
            );
            _primaryControllers[tail.id]!.text = after;
            _insertBlockAt(
              start == 0 ? index + 1 : index + 2,
              tail,
              focus: false,
              record: false,
            );
          }
          _recordEdit();
        } else {
          controller.value = TextEditingValue(
            text: text.replaceRange(selection.start, selection.end, '\n'),
            selection: TextSelection.collapsed(offset: selection.start + 1),
          );
          _recordEdit();
        }
      } else {
        controller.text = text.substring(0, selection.start);
        final paragraph = _createBlock(_EditorCommand.paragraph);
        _primaryControllers[paragraph.id]!.text = text.substring(selection.end);
        _insertBlockAt(index + 1, paragraph);
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.backspace &&
        selection.isCollapsed &&
        selection.start == 0 &&
        index > 0) {
      final previous = _blocks[index - 1];
      final previousController = _primaryControllers[previous.id];
      if (text.isEmpty && (block.title ?? '').isEmpty) {
        _removeBlockAt(index);
        return KeyEventResult.handled;
      }
      if (_isFlowText(previous.type) &&
          (_isHeading(block.type) || (block.title ?? '').isEmpty)) {
        final offset = previousController!.text.length;
        previousController.text += text;
        _removeBlockAt(index, selectionOffset: offset);
        return KeyEventResult.handled;
      }
    }

    if (selection.isCollapsed &&
        (key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      final movingUp = key == LogicalKeyboardKey.arrowUp;
      final nextIndex = index + (movingUp ? -1 : 1);
      if (nextIndex >= 0 &&
          nextIndex < _blocks.length &&
          _atEdgeLine(blockId, selection.start, text.length, movingUp)) {
        final id = _blocks[nextIndex].id;
        _requestFocusOn(
          id,
          offset: movingUp ? _primaryControllers[id]?.text.length : 0,
        );
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  bool _atEdgeLine(String id, int caret, int length, bool first) {
    final editable = _blockKeys[id]?.currentContext
        ?.findRenderObject()
        ?.getDescendantEditable();
    if (editable == null) return caret == (first ? 0 : length);
    final current = editable.getLocalRectForCaret(TextPosition(offset: caret));
    final edge = editable.getLocalRectForCaret(
      TextPosition(offset: first ? 0 : length),
    );
    return (current.top - edge.top).abs() < 1;
  }

  bool _isHeading(LessonBlockType type) =>
      type == LessonBlockType.heading ||
      type == LessonBlockType.heading2 ||
      type == LessonBlockType.heading3;

  bool _isList(LessonBlockType type) =>
      type == LessonBlockType.bulletList ||
      type == LessonBlockType.numberedList;

  bool _isFlowText(LessonBlockType type) =>
      _isHeading(type) || _isList(type) || type == LessonBlockType.paragraph;

  KeyEventResult _handleHistoryKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyZ ||
        !(keyboard.isMetaPressed || keyboard.isControlPressed)) {
      return KeyEventResult.ignored;
    }
    _restoreFromHistory(keyboard.isShiftPressed);
    return KeyEventResult.handled;
  }

  void _restoreFromHistory(bool redo) {
    final from = redo ? _redoStack : _undoStack;
    final to = redo ? _undoStack : _redoStack;
    if (from.isNotEmpty) {
      _ai.clearMarkers();
      final id = _focusedBlockId;
      final index = _blocks.indexWhere((block) => block.id == id);
      to.add(_snapshot());
      final next = from.removeLast();
      _titleController.text = next.title;
      _syncFromLesson(next, markSaved: false);
      _historyHead = _snapshot();
      _typingBlockId = null;
      _save();
      if (index >= 0) {
        final focused = _blocks.firstWhere(
          (block) => block.id == id,
          orElse: () => _blocks[index.clamp(0, _blocks.length - 1)],
        );
        _requestFocusOn(
          focused.id,
          offset: _primaryControllers[focused.id]?.text.length,
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Slash command system
  // ---------------------------------------------------------------------------

  void _handleTextChanged(String blockId) {
    final controller = _primaryControllers[blockId];
    if (controller != null) {
      final text = controller.text;
      final block = _blocks.firstWhere((block) => block.id == blockId);
      if (block.type == LessonBlockType.paragraph &&
          (block.title ?? '').isEmpty &&
          controller.value.composing.isCollapsed) {
        final marker = RegExp(r'^(#{1,3}|[-*]|1\.|>) ').firstMatch(text);
        if (marker != null) {
          final command = switch (marker.group(1)) {
            '#' => _EditorCommand.h1,
            '##' => _EditorCommand.h2,
            '###' => _EditorCommand.h3,
            '-' || '*' => _EditorCommand.bulletList,
            '1.' => _EditorCommand.numberedList,
            _ => _EditorCommand.highlight,
          };
          final index = _blocks.indexOf(block);
          final next = _createBlock(command);
          final nextController = _primaryControllers[next.id]!;
          nextController.text = text.substring(marker.end);
          _replaceBlockAt(index, next, offset: nextController.text.length);
          return;
        }
      }
      final previousText = _historyHead.blocks
          .where((block) => block.id == blockId)
          .firstOrNull
          ?.text;
      if (block.type == LessonBlockType.paragraph &&
          (block.title ?? '').isEmpty &&
          RegExp(r'^/[^\n]*$').hasMatch(text) &&
          (_slashBlockId == blockId || (previousText ?? '').isEmpty)) {
        _slashFilter = text.substring(1).toLowerCase();
        _slashMenuSelection = 0;
        if (_slashBlockId == blockId) {
          _rebuildSlashOverlay();
        } else {
          _showSlashMenu(blockId);
        }
      } else if (_slashMenuActive) {
        _dismissSlashMenu();
      }
    }
    _recordEdit(typingBlockId: blockId);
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

    _slashBlockId = blockId;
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
    _slashBlockId = null;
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
    _replaceBlockAt(index, newBlock);
  }

  void _executeInsertionCommand(int index, _EditorCommand command) {
    _dismissSlashMenu();
    final newBlock = _createBlock(command);
    _editorDebugLog(
      'insert selected command=$command index=$index newType=${newBlock.type}',
    );
    _insertBlockAt(index, newBlock);
  }

  // ---------------------------------------------------------------------------
  // Block creation
  // ---------------------------------------------------------------------------

  LessonBlock _createBlock(_EditorCommand command) {
    final prefix = switch (command) {
      _EditorCommand.h1 ||
      _EditorCommand.h2 ||
      _EditorCommand.h3 => LearnEditIdAllocator.headingPrefix,
      _EditorCommand.paragraph => LearnEditIdAllocator.paragraphPrefix,
      _EditorCommand.bulletList ||
      _EditorCommand.numberedList => LearnEditIdAllocator.listPrefix,
      _EditorCommand.highlight => LearnEditIdAllocator.calloutPrefix,
      _EditorCommand.definitions => LearnEditIdAllocator.definitionPrefix,
      _EditorCommand.quiz => LearnEditIdAllocator.quizPrefix,
      _EditorCommand.exercise => LearnEditIdAllocator.textInputPrefix,
      _EditorCommand.audio => LearnEditIdAllocator.audioInputPrefix,
      _EditorCommand.image => LearnEditIdAllocator.imageInputPrefix,
    };
    final id = _blockIds.next(prefix);
    final block = switch (command) {
      _EditorCommand.h1 => LessonBlock(
        id: id,
        type: LessonBlockType.heading,
        title: '',
        text: '',
      ),
      _EditorCommand.h2 => LessonBlock(
        id: id,
        type: LessonBlockType.heading2,
        title: '',
        text: '',
      ),
      _EditorCommand.h3 => LessonBlock(
        id: id,
        type: LessonBlockType.heading3,
        title: '',
        text: '',
      ),
      _EditorCommand.paragraph => LessonBlock(
        id: id,
        type: LessonBlockType.paragraph,
        text: '',
      ),
      _EditorCommand.bulletList => LessonBlock(
        id: id,
        type: LessonBlockType.bulletList,
        text: '',
      ),
      _EditorCommand.numberedList => LessonBlock(
        id: id,
        type: LessonBlockType.numberedList,
        text: '',
      ),
      _EditorCommand.highlight => LessonBlock(
        id: id,
        type: LessonBlockType.highlight,
        title: 'Highlight',
        text: '',
      ),
      _EditorCommand.definitions => LessonBlock(
        id: id,
        type: LessonBlockType.definitions,
        title: 'Key Definitions/Summary',
        items: const {},
      ),
      _EditorCommand.quiz => LessonBlock(
        id: id,
        type: LessonBlockType.multipleChoice,
        question: QuestionBlock(
          id: _blockIds.next(LearnEditIdAllocator.questionPrefix),
          question: 'What should learners understand next?',
          options: const [
            'Correct answer',
            'Common misconception',
            'Distractor',
          ],
          optionIds: [
            for (var i = 0; i < 3; i++)
              _blockIds.next(LearnEditIdAllocator.optionPrefix),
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
        id: id,
        type: LessonBlockType.textInput,
        prompt: 'Ask learners to explain the idea in their own words.',
      ),
      _EditorCommand.audio => LessonBlock(
        id: id,
        type: LessonBlockType.audioResponse,
        prompt: 'Ask learners to say their answer aloud.',
      ),
      _EditorCommand.image => LessonBlock(
        id: id,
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
    _blockIds.reserve(block.id);
    if (block.question case final question?) {
      _blockIds.reserve(question.id);
      for (final id in question.optionIds) {
        _blockIds.reserve(id);
      }
    }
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

  void _syncFromLesson(LessonDraft lesson, {bool markSaved = true}) {
    _dismissSlashMenu();
    _focusedBlockId = null;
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
    if (markSaved) _savedRevision = _editRevision;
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

  LessonDraft _snapshot() => widget.lesson.copyWith(
    title: _titleController.text,
    blocks: [for (final block in _blocks) _blockFromControllers(block)],
  );

  void _updateAi(VoidCallback callback) => setState(callback);

  void _installAiLesson(LessonDraft lesson) {
    final before = _snapshot();
    _titleController.text = lesson.title;
    _syncFromLesson(lesson);
    _undoStack.add(before);
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _redoStack.clear();
    _typingBlockId = null;
    _historyHead = _snapshot();
  }

  void _recordEdit({String? typingBlockId}) {
    _ai.onHumanEdit();
    final next = _snapshot();
    if (_lessonSignature(_historyHead) != _lessonSignature(next)) {
      if (typingBlockId == null ||
          _typingBlockId != typingBlockId ||
          _saveDebounce == null) {
        _undoStack.add(_historyHead);
        if (_undoStack.length > 100) _undoStack.removeAt(0);
      }
      _historyHead = next;
      _redoStack.clear();
      _typingBlockId = typingBlockId;
    }
    _save();
  }

  void _insertBlockAt(
    int index,
    LessonBlock block, {
    bool focus = true,
    bool record = true,
  }) {
    setState(() => _blocks.insert(index, block));
    if (record) _recordEdit();
    if (focus) _requestFocusOn(block.id, offset: 0);
  }

  void _replaceBlockAt(
    int index,
    LessonBlock block, {
    int offset = 0,
    bool record = true,
  }) {
    final oldId = _blocks[index].id;
    setState(() => _blocks[index] = block);
    _retireBlock(oldId);
    if (record) _recordEdit();
    _requestFocusOn(block.id, offset: offset);
  }

  void _removeBlockAt(int index, {int? selectionOffset}) {
    if (_blocks.length <= 1) return;
    final id = _blocks[index].id;
    setState(() => _blocks.removeAt(index));
    _retireBlock(id);
    _recordEdit();
    final previousId = _blocks[(index - 1).clamp(0, _blocks.length - 1)].id;
    _requestFocusOn(
      previousId,
      offset: selectionOffset ?? _primaryControllers[previousId]?.text.length,
    );
  }

  void _retireBlock(String id) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_blocks.any((block) => block.id == id)) {
        _removeBlockState(id);
      }
    });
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

class _RoundEditorIconButton extends StatelessWidget {
  const _RoundEditorIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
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
        child: SizedBox(
          width: 24,
          height: 26,
          child: Icon(icon, size: 17, color: KaiweColors.mutedInk),
        ),
      ),
    );
  }
}

class _EditorBlockRow extends StatelessWidget {
  const _EditorBlockRow({
    required this.block,
    required this.isFocused,
    required this.focusNode,
    required this.onTap,
    required this.onChanged,
    required this.onKeyEvent,
    required this.onEditSelection,
    this.aiDiff,
    this.animatingAiDiff = false,
    this.listStart = 0,
    this.primaryController,
    this.secondaryController,
    this.promptController,
    this.quizController,
    super.key,
  });

  final LessonBlock block;
  final bool isFocused;
  final FocusNode focusNode;
  final TextEditingController? primaryController;
  final TextEditingController? secondaryController;
  final TextEditingController? promptController;
  final _QuizQuestionControllers? quizController;
  final VoidCallback onTap;
  final VoidCallback onChanged;
  final KeyEventResult Function(KeyEvent) onKeyEvent;
  final ValueChanged<TextSelection> onEditSelection;
  final _StudioBlockDiff? aiDiff;
  final bool animatingAiDiff;
  final int listStart;

  Widget _selectionMenu(BuildContext context, EditableTextState editable) {
    final selection = editable.textEditingValue.selection;
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editable.contextMenuAnchors,
      buttonItems: [
        ...editable.contextMenuButtonItems,
        if (selection.isValid && !selection.isCollapsed)
          ContextMenuButtonItem(
            label: 'Edit selection with Kaiwe AI',
            onPressed: () {
              editable.hideToolbar();
              onEditSelection(selection);
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isFocused ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: _buildBlock(),
      ),
    );
  }

  Widget _buildBlock() {
    return switch (block.type) {
      LessonBlockType.heading => _headingBlock(27, 18),
      LessonBlockType.heading2 => _headingBlock(23, 14),
      LessonBlockType.heading3 => _headingBlock(18, 10),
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
    final text = _plainAiTitle(block.title ?? block.text ?? '');
    return _wrapFocus(
      child: Padding(
        padding: EdgeInsets.only(top: topPad),
        child: isFocused
            ? TextField(
                key: ValueKey('native-block-input-${block.id}'),
                contextMenuBuilder: _selectionMenu,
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
                text.isEmpty ? 'Heading' : text,
                inlineOnly: true,
                style: TextStyle(
                  color: text.isEmpty ? KaiweColors.mutedInk : null,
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
    return _wrapFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: 3),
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
                contextMenuBuilder: _selectionMenu,
                controller: primaryController,
                autofocus: true,
                maxLines: null,
                style: const TextStyle(fontSize: 15, height: 1.55),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  hintText: 'Type / for blocks',
                  hintStyle: TextStyle(
                    color: KaiweColors.mutedInk.withValues(alpha: .4),
                  ),
                ),
                onChanged: (_) => onChanged(),
              )
            else
              KaiweCourseText(
                text.isEmpty ? 'Type / for blocks' : text,
                style: TextStyle(
                  color: text.isEmpty ? KaiweColors.mutedInk : null,
                  fontSize: 15,
                  height: 1.55,
                ),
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
    final items = (block.text ?? '').split('\n');
    final isBullet = block.type == LessonBlockType.bulletList;
    return _wrapFocus(
      child: isFocused
          ? Stack(
              children: [
                Positioned.fill(
                  child: _EditableListMarkers(
                    controller: primaryController!,
                    marker: (index) =>
                        _listMarker(isBullet: isBullet, index: index),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 26),
                  child: TextField(
                    key: ValueKey('native-block-input-${block.id}'),
                    contextMenuBuilder: _selectionMenu,
                    controller: primaryController,
                    autofocus: true,
                    maxLines: null,
                    style: const TextStyle(fontSize: 15, height: 1.55),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      hintText: 'List item',
                    ),
                    onChanged: (_) => onChanged(),
                  ),
                ),
              ],
            )
          : Column(
              children: aiDiff == null
                  ? [
                      for (var i = 0; i < items.length; i++)
                        _listLine(items[i], i, isBullet),
                    ]
                  : [
                      for (final item in _listItemDiffs(
                        aiDiff!.before?.text,
                        block.text ?? '',
                      ))
                        if (!item.removed || animatingAiDiff)
                          _diffListLine(item, isBullet),
                    ],
            ),
    );
  }

  Widget _listLine(
    String text,
    int index,
    bool isBullet, {
    bool newText = false,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _listMarker(isBullet: isBullet, index: index),
      Expanded(
        child: KaiweCourseText(
          text.isEmpty ? 'List item' : text,
          style: TextStyle(
            color: text.isEmpty
                ? KaiweColors.mutedInk
                : newText
                ? const Color(0xFF285F46)
                : null,
            fontSize: 15,
            height: 1.55,
          ),
        ),
      ),
    ],
  );

  Widget _diffListLine(_AiListItemDiff item, bool isBullet) {
    if (item.removed) {
      return _AiDiffMotion(
        removed: true,
        child: Padding(
          padding: const EdgeInsets.only(left: 26),
          child: _removedText(item.before!),
        ),
      );
    }
    if (!item.edited && !item.added) {
      return _listLine(item.after!, item.index, isBullet);
    }
    final marked = DecoratedBox(
      key: ValueKey(
        'ai-${item.added ? 'added' : 'edited'}-item-${block.id}-${item.index}',
      ),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        color: animatingAiDiff ? _aiAddedColor.withValues(alpha: .10) : null,
        border: Border(
          left: BorderSide(
            color: item.added ? _aiAddedColor : _aiEditedColor,
            width: 2,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (animatingAiDiff && item.edited)
            Padding(
              padding: const EdgeInsets.only(left: 26),
              child: _removedText(item.before!),
            ),
          _listLine(
            item.after!,
            item.index,
            isBullet,
            newText: animatingAiDiff,
          ),
        ],
      ),
    );
    return animatingAiDiff && item.added
        ? _AiDiffMotion(child: marked)
        : marked;
  }

  Widget _listMarker({required bool isBullet, required int index}) {
    return SizedBox(
      width: 26,
      child: isBullet
          ? const Padding(
              padding: EdgeInsets.only(top: 9, left: 6),
              child: Align(
                alignment: Alignment.topLeft,
                child: CircleAvatar(
                  radius: 3,
                  backgroundColor: KaiweColors.ink,
                ),
              ),
            )
          : Text(
              '${listStart + index + 1}.',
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
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: KaiweColors.blueSoft,
            borderRadius: BorderRadius.circular(10),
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
              hintText: 'Type / for blocks',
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
        'Type / for blocks',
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

extension on RenderObject {
  RenderEditable? getDescendantEditable() {
    if (this is RenderEditable) return this as RenderEditable;
    RenderEditable? result;
    visitChildren((child) => result ??= child.getDescendantEditable());
    return result;
  }
}

class _EditableListMarkers extends StatelessWidget {
  const _EditableListMarkers({required this.controller, required this.marker});

  final TextEditingController controller;
  final Widget Function(int) marker;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final items = value.text.split('\n');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < items.length; i++)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    marker(i),
                    Expanded(
                      child: Text(
                        items[i].isEmpty ? ' ' : items[i],
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.55,
                          color: Colors.transparent,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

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
