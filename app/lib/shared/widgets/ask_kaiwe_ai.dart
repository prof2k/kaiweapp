import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../ai/inference/inference_client.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/ai_edit.dart';
import '../kaiwe_assets.dart';
import 'inference_source_badge.dart';
import 'kaiwe_course_text.dart';

typedef KaiweAiTextSubmit =
    Future<InferenceResponse> Function(
      String instruction,
      InferenceCancellationToken cancellationToken,
    );

class AskKaiweAiBar extends StatefulWidget {
  const AskKaiweAiBar({
    this.hintText = 'Ask Kaiwe AI anything about this course...',
    this.emptyText =
        'Ask for a rewrite, a clearer objective, or a quick check on this draft.',
    this.onSubmitted,
    this.onClose,
    this.panel = false,
    super.key,
  });

  const AskKaiweAiBar.panel({
    this.hintText = 'Ask Kaiwe AI anything about this course...',
    this.emptyText =
        'Ask for a rewrite, a clearer objective, or a quick check on this draft.',
    this.onSubmitted,
    this.onClose,
    super.key,
  }) : panel = true;

  final String hintText;
  final String emptyText;
  final KaiweAiTextSubmit? onSubmitted;
  final VoidCallback? onClose;
  final bool panel;

  @override
  State<AskKaiweAiBar> createState() => _AskKaiweAiBarState();
}

class _AskKaiweAiBarState extends State<AskKaiweAiBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowController;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _conversationController = ScrollController();
  final List<_AskKaiweAiMessage> _messages = [];
  InferenceCancellationToken? _requestToken;
  InferenceRoute? _route;
  bool working = false;
  String? status;
  String? _retryInstruction;

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _requestToken?.cancel();
    _glowController.dispose();
    _controller.dispose();
    _conversationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.panel) return _buildPanel();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      constraints: BoxConstraints(minHeight: status == null ? 78 : 138),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(38),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome,
                size: 21,
                color: KaiweColors.projectPurple,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 3,
                  onSubmitted: _submit,
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    filled: true,
                    fillColor: const Color(0xFFF5F6F4),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 15,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Material(
                color: KaiweColors.ink,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: working ? null : () => _submit(_controller.text),
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: working
                        ? const Padding(
                            padding: EdgeInsets.all(13),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.arrow_upward, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          AnimatedBuilder(
            animation: _glowController,
            builder: (context, _) {
              return Container(
                height: 5,
                margin: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  image: DecorationImage(
                    image: const AssetImage(KaiweAssets.aiGradient),
                    fit: BoxFit.cover,
                    alignment: Alignment(-1 + _glowController.value * 2, 0),
                  ),
                ),
              );
            },
          ),
          if (status != null) ...[
            const SizedBox(height: 10),
            _buildStatusText(fontSize: 12, maxHeight: 70),
            if (_retryInstruction != null && !working) ...[
              const SizedBox(height: 10),
              _RetryButton(onTap: _retryLastInstruction),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildPanel() {
    return Container(
      height: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(34),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome,
                size: 25,
                color: KaiweColors.projectPurple,
              ),
              const SizedBox(width: 10),
              const Text(
                'Kaiwe AI',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (widget.onClose != null)
                IconButton(
                  tooltip: 'Close Kaiwe AI',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close, size: 20),
                ),
            ],
          ),
          AnimatedBuilder(
            animation: _glowController,
            builder: (context, _) {
              return Container(
                height: 5,
                margin: const EdgeInsets.only(top: 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  image: DecorationImage(
                    image: const AssetImage(KaiweAssets.aiGradient),
                    fit: BoxFit.cover,
                    alignment: Alignment(-1 + _glowController.value * 2, 0),
                  ),
                ),
              );
            },
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: _messages.isEmpty && !working && status == null
                  ? Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        widget.emptyText,
                        style: const TextStyle(
                          color: KaiweColors.mutedInk,
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                    )
                  : ListView.builder(
                      key: const ValueKey('ask-kaiweAi-conversation'),
                      controller: _conversationController,
                      padding: EdgeInsets.zero,
                      itemCount:
                          _messages.length +
                          (working ? 1 : 0) +
                          (_retryInstruction != null && !working ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index < _messages.length) {
                          return _AskKaiweAiMessageBubble(
                            key: ValueKey('ask-kaiweAi-message:$index'),
                            message: _messages[index],
                          );
                        }
                        if (working && index == _messages.length) {
                          return const _KaiweAiThinkingBubble();
                        }
                        return _AskKaiweAiFailureBubble(
                          message: status ?? 'Kaiwe AI could not finish.',
                          onRetry: _retryLastInstruction,
                        );
                      },
                    ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6F4),
              borderRadius: BorderRadius.circular(28),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    minLines: 1,
                    maxLines: 3,
                    onSubmitted: _submit,
                    style: const TextStyle(fontSize: 14, height: 1.35),
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      hintStyle: const TextStyle(fontSize: 14),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: KaiweColors.ink,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: working ? null : () => _submit(_controller.text),
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: working
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.arrow_upward, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit(String value, {bool addUserMessage = true}) async {
    final instruction = value.trim();
    if (instruction.isEmpty || widget.onSubmitted == null) return;
    if (working) return;
    final token = _requestToken = InferenceCancellationToken();
    setState(() {
      working = true;
      _route = null;
      _retryInstruction = null;
      status = 'Kaiwe AI is thinking…';
      if (addUserMessage) {
        _messages.add(_AskKaiweAiMessage.user(instruction));
        _controller.clear();
      }
    });
    _scrollConversationToBottom();
    try {
      final result = await widget.onSubmitted!(
        _instructionWithConversation(instruction),
        token,
      );
      if (!mounted) return;
      setState(() {
        _route = result.route;
        status = result.text;
        _messages.add(_AskKaiweAiMessage.kaiweAi(result.text, result.route));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _retryInstruction = instruction;
        status = inferenceErrorMessage(error);
      });
    } finally {
      _requestToken = null;
      if (mounted) {
        setState(() => working = false);
        _scrollConversationToBottom();
      }
    }
  }

  void _retryLastInstruction() {
    final instruction = _retryInstruction;
    if (instruction == null || working) return;
    unawaited(_submit(instruction, addUserMessage: false));
  }

  Widget _buildStatusText({
    required double fontSize,
    required double maxHeight,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _statusText(fontSize: fontSize),
            if (_route case final route?) ...[
              const SizedBox(height: 6),
              InferenceSourceBadge(route: route),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusText({required double fontSize}) {
    return Text(
      status!,
      style: TextStyle(
        color: KaiweColors.ink,
        fontSize: fontSize,
        height: 1.45,
      ),
    );
  }

  String _instructionWithConversation(String instruction) {
    final priorMessages =
        _messages.isNotEmpty &&
            _messages.last.role == 'user' &&
            _messages.last.text == instruction
        ? _messages.take(_messages.length - 1)
        : _messages;
    final recent = priorMessages.toList().reversed.take(8).toList().reversed;
    if (recent.isEmpty) return instruction;
    final transcript = recent
        .map(
          (message) =>
              '${message.role == 'user' ? 'Student' : 'Kaiwe AI'}: ${message.text}',
        )
        .join('\n\n');
    return 'Continue this tutoring conversation. Use the earlier turns to '
        'answer the student\'s latest message without repeating what was '
        'already explained.\n\nConversation so far:\n$transcript\n\n'
        'Latest student message:\n$instruction';
  }

  void _scrollConversationToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_conversationController.hasClients) return;
      _conversationController.animateTo(
        _conversationController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }
}

class _AskKaiweAiMessage {
  const _AskKaiweAiMessage._({
    required this.role,
    required this.text,
    this.route,
  });

  const _AskKaiweAiMessage.user(String text) : this._(role: 'user', text: text);

  const _AskKaiweAiMessage.kaiweAi(String text, InferenceRoute route)
    : this._(role: 'assistant', text: text, route: route);

  final String role;
  final String text;
  final InferenceRoute? route;
}

class _AskKaiweAiMessageBubble extends StatelessWidget {
  const _AskKaiweAiMessageBubble({required this.message, super.key});

  final _AskKaiweAiMessage message;

  @override
  Widget build(BuildContext context) {
    final user = message.role == 'user';
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: user ? KaiweColors.ink : const Color(0xFFF5F6F4),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(user ? 18 : 6),
            bottomRight: Radius.circular(user ? 6 : 18),
          ),
        ),
        child: user
            ? Text(
                message.text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.45,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GptMarkdown(
                    message.text,
                    style: const TextStyle(
                      color: KaiweColors.ink,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  if (message.route case final route?) ...[
                    const SizedBox(height: 6),
                    InferenceSourceBadge(route: route),
                  ],
                ],
              ),
      ),
    );
  }
}

class _AskKaiweAiFailureBubble extends StatelessWidget {
  const _AskKaiweAiFailureBubble({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: KaiweColors.red.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: KaiweColors.red.withValues(alpha: .28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: const TextStyle(
                color: KaiweColors.ink,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            _RetryButton(onTap: onRetry),
          ],
        ),
      ),
    );
  }
}

typedef KaiweAiPanelSubmit =
    Future<KaiweAiPanelReply> Function(
      String instruction,
      String? audioPath,
      InferenceCancellationToken cancellationToken,
      List<KaiweAiEditTurn> history,
    );

class KaiweAiPanelReply {
  const KaiweAiPanelReply({
    required this.response,
    this.change,
    this.proposalText,
    this.proposalTarget,
    this.onApply,
  });

  final KaiweAiEditResponse response;
  final KaiweAiChange? change;
  final String? proposalText;
  final String? proposalTarget;
  final Future<KaiweAiChange> Function()? onApply;
}

class KaiweAiChange {
  const KaiweAiChange({
    required this.summary,
    required this.onShow,
    required this.onUndo,
    required this.onAccept,
    this.before,
    this.after,
  });

  final String summary;
  final String? before;
  final String? after;
  final Future<void> Function() onShow;
  final Future<void> Function() onUndo;
  final VoidCallback onAccept;
}

class KaiweAiEditPanel extends StatefulWidget {
  const KaiweAiEditPanel({
    required this.target,
    required this.onSubmitted,
    required this.onClose,
    this.onWholeLesson,
    this.focusRequest = 0,
    this.onDocumentUndo,
    super.key,
  });

  final KaiweAiEditTarget target;
  final KaiweAiPanelSubmit onSubmitted;
  final VoidCallback onClose;
  final VoidCallback? onWholeLesson;
  final int focusRequest;
  final ValueChanged<bool>? onDocumentUndo;

  @override
  State<KaiweAiEditPanel> createState() => _KaiweAiEditPanelState();
}

class _KaiweAiEditPanelState extends State<KaiweAiEditPanel> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  AudioRecorder? _recorder;
  final _messages = <_EditPanelMessage>[];
  InferenceCancellationToken? _token;
  bool _working = false;
  bool _showThinking = false;
  bool _recording = false;
  String? _error;
  Future<void> Function()? _retry;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  @override
  void didUpdateWidget(covariant KaiweAiEditPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusRequest != oldWidget.focusRequest) _focus.requestFocus();
  }

  @override
  void dispose() {
    _token?.cancel();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    if (_recorder case final recorder?) unawaited(recorder.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targeted = widget.target.blockId != null;
    final label = widget.target.label.replaceFirst(
      RegExp(r'^\s*#{1,6}\s+'),
      '',
    );
    return Material(
      key: const ValueKey('kaiwe-ai-edit-dock'),
      color: Colors.white,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: Color(0xFFE8E9E5))),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
                child: Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      size: 17,
                      color: KaiweColors.projectPurple,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Kaiwe AI',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close Kaiwe AI',
                      onPressed: widget.onClose,
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text(
                      targeted ? 'Editing: $label' : 'Whole lesson',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    deleteButtonTooltipMessage: 'Switch to whole lesson',
                    onDeleted: _working ? null : widget.onWholeLesson,
                    labelStyle: const TextStyle(fontSize: 12),
                    side: BorderSide.none,
                    backgroundColor: const Color(0xFFF1F0F5),
                  ),
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE8E9E5)),
              Expanded(
                child: _messages.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Ask for a clearer explanation, an example, or a quiz question.',
                          style: TextStyle(
                            color: KaiweColors.mutedInk,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                        itemCount: _messages.length + (_showThinking ? 1 : 0),
                        itemBuilder: (context, index) =>
                            index == _messages.length
                            ? const _KaiweAiThinkingBubble()
                            : _buildMessage(_messages[index]),
                      ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        error,
                        style: const TextStyle(
                          color: Color(0xFF9F2F24),
                          fontSize: 12,
                        ),
                      ),
                      if (_retry case final retry?)
                        _RetryButton(onTap: () => unawaited(retry())),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: _buildComposer(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposer() => Container(
    decoration: BoxDecoration(
      color: const Color(0xFFF4F5F2),
      borderRadius: BorderRadius.circular(12),
    ),
    padding: const EdgeInsets.fromLTRB(12, 3, 4, 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Focus(
            onKeyEvent: (_, event) {
              final keyboard = HardwareKeyboard.instance;
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.keyZ &&
                  (keyboard.isMetaPressed || keyboard.isControlPressed) &&
                  _input.text.isEmpty &&
                  widget.onDocumentUndo != null &&
                  !_working) {
                widget.onDocumentUndo!(keyboard.isShiftPressed);
                return KeyEventResult.handled;
              }
              if (event is! KeyDownEvent ||
                  event.logicalKey != LogicalKeyboardKey.enter ||
                  HardwareKeyboard.instance.isShiftPressed) {
                return KeyEventResult.ignored;
              }
              if (_input.value.composing.isCollapsed) _submitText();
              return KeyEventResult.handled;
            },
            child: TextField(
              controller: _input,
              focusNode: _focus,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Ask Kaiwe AI…',
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ),
        IconButton(
          tooltip: _recording ? 'Stop recording' : 'Record voice note',
          onPressed: _working ? null : _toggleRecording,
          icon: Icon(
            _recording ? Icons.stop_circle_outlined : Icons.mic_none,
            size: 19,
          ),
        ),
        IconButton(
          tooltip: 'Send instruction',
          onPressed: _working || _recording ? null : _submitText,
          icon: const Icon(Icons.arrow_upward_rounded, size: 20),
        ),
      ],
    ),
  );

  Widget _buildMessage(_EditPanelMessage message) {
    final reply = message.reply;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: message.user
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: message.user
                  ? const Color(0xFFF0EDF7)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: message.user
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 9)
                  : EdgeInsets.zero,
              child: Text(
                message.text,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
          ),
          if (reply?.response.route case final route?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: InferenceSourceBadge(route: route),
            ),
          if (message.change case final change?)
            if (!message.dismissed)
              _KaiweAiChangeCard(
                change: change,
                enabled: !_working,
                onShow: () => _perform(change.onShow, thinking: false),
                onUndo: () => _perform(() async {
                  await change.onUndo();
                  if (mounted) setState(() => message.dismissed = true);
                }, thinking: false),
                onAccept: () {
                  change.onAccept();
                  setState(() => message.dismissed = true);
                },
              )
            else
              const SizedBox.shrink()
          else if (!message.proposalResolved && reply?.onApply != null)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (reply?.proposalText case final text?) _editPreview(text),
                  TextButton(
                    onPressed: _working
                        ? null
                        : () => _perform(() async {
                            final change = await reply!.onApply!();
                            if (mounted) {
                              setState(() => message.change = change);
                            }
                          }),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            )
          else if (reply != null)
            Wrap(
              spacing: 6,
              children: [
                for (final action in reply.response.editActions)
                  if (action.type ==
                      KaiweAiEditActionType.askClarifyingQuestion)
                    for (final choice in action.choices)
                      ActionChip(
                        label: Text(choice),
                        onPressed: _working
                            ? null
                            : () => _submit(choice, null),
                      ),
              ],
            ),
        ],
      ),
    );
  }

  void _submitText() {
    final text = _input.text.trim();
    if (text.isEmpty || _working || _recording) return;
    _input.clear();
    unawaited(_submit(text, null));
  }

  Future<void> _submit(String text, String? audioPath) async {
    final target = widget.target;
    final scope = (target.blockId, target.selectedText);
    final scopedMessages = _messages.where((message) => message.scope == scope);
    final previous = scopedMessages
        .where((message) => !message.user)
        .lastOrNull;
    final confirmed =
        audioPath == null &&
        RegExp(
          r'^(yes|yes go ahead|go ahead|please go ahead|yes please|apply it|do it)$',
        ).hasMatch(
          text.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), '').trim(),
        ) &&
        previous?.proposalResolved == false &&
        previous?.change == null &&
        previous?.reply?.onApply != null;
    final history = [
      for (final message in scopedMessages)
        KaiweAiEditTurn(
          message.user ? 'user' : 'assistant',
          message.reply?.proposalText != null &&
                  message.change == null &&
                  !message.proposalResolved
              ? '${message.text}\nPending proposal content: ${message.reply!.proposalText}'
                    '\nProposal target: ${message.reply!.proposalTarget ?? ''}'
              : message.text,
        ),
    ];
    setState(() => _messages.add(_EditPanelMessage(text, scope: scope)));
    final submit = widget.onSubmitted;
    Future<void> attempt() async {
      final token = _token = InferenceCancellationToken();
      try {
        var reply = await submit(text, audioPath, token, history);
        if (!mounted) return;
        if (confirmed && reply.change == null) {
          final change = await previous!.reply!.onApply!();
          reply = KaiweAiPanelReply(
            response: KaiweAiEditResponse(
              message: 'I applied the proposed edit.',
              route: reply.response.route,
            ),
            change: change,
          );
        }
        if (!mounted) return;
        setState(() {
          if (confirmed) previous!.proposalResolved = true;
          _messages.add(
            _EditPanelMessage(
              reply.response.message,
              scope: scope,
              reply: reply,
            ),
          );
        });
      } finally {
        _token = null;
      }
    }

    await _perform(attempt, retry: () => _perform(attempt));
  }

  Future<void> _perform(
    Future<void> Function() operation, {
    Future<void> Function()? retry,
    bool thinking = true,
  }) async {
    if (_working) return;
    setState(() {
      _working = true;
      _showThinking = thinking;
      _error = null;
      _retry = null;
    });
    if (thinking) _scrollToLatest();
    try {
      await operation();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is StateError
            ? error.message
            : inferenceErrorMessage(error);
        _retry = retry;
      });
    } finally {
      if (mounted) {
        setState(() {
          _working = false;
          _showThinking = false;
        });
        if (thinking) _scrollToLatest();
      }
    }
  }

  Future<void> _toggleRecording() async {
    try {
      final recorder = _recorder ??= AudioRecorder();
      if (_recording) {
        final path = await recorder.stop();
        if (!mounted) return;
        setState(() => _recording = false);
        if (path != null) await _submit('Voice note', path);
        return;
      }
      if (!await recorder.hasPermission()) {
        throw StateError('Allow microphone access to record a voice note.');
      }
      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}${Platform.pathSeparator}kaiwe-edit-${DateTime.now().microsecondsSinceEpoch}.m4a';
      await recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) setState(() => _error = inferenceErrorMessage(error));
    }
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || !mounted) return;
      final end = _scroll.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(end);
      } else {
        unawaited(
          _scroll.animateTo(
            end,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }
}

class _EditPanelMessage {
  _EditPanelMessage(this.text, {required this.scope, this.reply})
    : change = reply?.change;

  final String text;
  final (String?, String?) scope;
  final KaiweAiPanelReply? reply;
  KaiweAiChange? change;
  bool dismissed = false;
  bool proposalResolved = false;

  bool get user => reply == null;
}

Widget _editPreview(String text, {bool removed = false}) => KaiweCourseText(
  text.split('\n').take(5).join('\n').characters.take(360).toString(),
  maxLines: 5,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
    fontSize: 12,
    height: 1.45,
    color: removed ? const Color(0xFF8C4848) : KaiweColors.ink,
    decoration: removed ? TextDecoration.lineThrough : null,
  ),
);

class _KaiweAiChangeCard extends StatelessWidget {
  const _KaiweAiChangeCard({
    required this.change,
    required this.enabled,
    required this.onShow,
    required this.onUndo,
    required this.onAccept,
  });

  final KaiweAiChange change;
  final bool enabled;
  final VoidCallback onShow;
  final VoidCallback onUndo;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('kaiwe-ai-change-card'),
    width: double.infinity,
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.fromLTRB(11, 10, 8, 4),
    decoration: BoxDecoration(
      color: const Color(0xFFF4F5F2),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          change.summary,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 5),
        if (change.before case final before?)
          _editPreview(before, removed: true),
        if (change.after case final after?) _editPreview(after),
        Wrap(
          children: [
            TextButton(
              onPressed: enabled ? onShow : null,
              child: const Text('Show'),
            ),
            TextButton(
              onPressed: enabled ? onUndo : null,
              child: const Text('Undo'),
            ),
            TextButton(
              onPressed: enabled ? onAccept : null,
              child: const Text('Accept'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _SmallActionButton extends StatelessWidget {
  const _SmallActionButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF3F4EF),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: KaiweColors.ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _RetryButton extends StatelessWidget {
  const _RetryButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _SmallActionButton(label: 'Retry', onTap: onTap);
  }
}

class _KaiweAiThinkingBubble extends StatelessWidget {
  const _KaiweAiThinkingBubble();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'Kaiwe AI is thinking...',
          style: TextStyle(color: KaiweColors.mutedInk, fontSize: 13),
        ),
      ),
    );
  }
}
