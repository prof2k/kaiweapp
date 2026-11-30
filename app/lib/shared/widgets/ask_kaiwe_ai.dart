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

typedef KaiweAiTextSubmit =
    Future<InferenceResponse> Function(
      String instruction,
      InferenceCancellationToken cancellationToken,
    );
typedef KaiweAiContextSubmit =
    Future<KaiweAiEditResponse> Function(
      String instruction,
      String? audioPath,
      InferenceCancellationToken cancellationToken,
    );
typedef KaiweAiActionApply = Future<void> Function(KaiweAiEditAction action);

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

class KaiweAiEditPopup extends StatefulWidget {
  const KaiweAiEditPopup({
    required this.target,
    required this.onSubmitted,
    this.onApplyAction,
    this.onClose,
    this.emptyText =
        'Ask for a rewrite, a clearer explanation, a stronger example, or feedback before changing anything.',
    super.key,
  }) : panel = false;

  const KaiweAiEditPopup.panel({
    required this.target,
    required this.onSubmitted,
    this.onApplyAction,
    this.onClose,
    this.emptyText =
        'Ask broad questions about this course, brainstorm improvements, or request course-level edits.',
    super.key,
  }) : panel = true;

  final KaiweAiEditTarget target;
  final KaiweAiContextSubmit onSubmitted;
  final KaiweAiActionApply? onApplyAction;
  final VoidCallback? onClose;
  final String emptyText;
  final bool panel;

  @override
  State<KaiweAiEditPopup> createState() => _KaiweAiEditPopupState();
}

class _KaiweAiEditPopupState extends State<KaiweAiEditPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowController;
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();
  final _keyboardFocusNode = FocusNode(skipTraversal: true);
  final _scrollController = ScrollController();
  final _recorder = AudioRecorder();
  final List<KaiweAiEditMessage> _messages = [];
  bool _working = false;
  InferenceCancellationToken? _requestToken;
  bool _recording = false;
  String? _error;
  String? _failedSubmitText;
  String? _failedSubmitAudioPath;
  KaiweAiEditAction? _failedAction;

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
    _inputController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _requestToken?.cancel();
    _glowController.dispose();
    _inputController.dispose();
    _inputFocusNode.dispose();
    _keyboardFocusNode.dispose();
    _scrollController.dispose();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _inputController.text.trim().isNotEmpty;
    final content = Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(widget.panel ? 34 : 28),
        boxShadow: widget.panel
            ? null
            : const [
                BoxShadow(
                  color: Color(0x24000000),
                  blurRadius: 30,
                  offset: Offset(0, 18),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context),
          AnimatedBuilder(
            animation: _glowController,
            builder: (context, _) {
              return Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  image: DecorationImage(
                    image: const AssetImage(KaiweAssets.aiGradient),
                    fit: BoxFit.cover,
                    alignment: Alignment(-1 + _glowController.value * 2, 0),
                  ),
                ),
              );
            },
          ),
          Expanded(child: _buildConversation()),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
              child: _buildErrorMessage(),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: _buildInput(hasText),
          ),
        ],
      ),
    );
    if (widget.panel) return content;
    return Dialog(
      alignment: Alignment.center,
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 660),
        child: content,
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final selected = widget.target.selectedText?.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 20, 14, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome, size: 25, color: KaiweColors.projectPurple),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.target.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: KaiweColors.ink,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  selected == null || selected.isEmpty
                      ? (widget.target.context ??
                            'Kaiwe AI will use this section as context.')
                      : selected,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: KaiweColors.mutedInk,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed:
                widget.onClose ??
                (widget.panel ? null : () => Navigator.of(context).pop()),
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildConversation() {
    if (_messages.isEmpty && !_working) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Align(
          alignment: Alignment.topLeft,
          child: Text(
            widget.emptyText,
            style: const TextStyle(color: KaiweColors.mutedInk, height: 1.5),
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      itemCount: _messages.length + (_working ? 1 : 0),
      itemBuilder: (context, index) {
        if (_working && index == _messages.length) {
          return const _KaiweAiThinkingBubble();
        }
        return _KaiweAiMessageBubble(
          message: _messages[index],
          onApplyAction: widget.onApplyAction == null
              ? null
              : (action) => _applyAction(action),
          onSelectChoice: _working ? null : (choice) => _submit(choice, null),
        );
      },
    );
  }

  Widget _buildInput(bool hasText) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6F4),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: KeyboardListener(
              focusNode: _keyboardFocusNode,
              onKeyEvent: (event) {
                if (event is! KeyDownEvent ||
                    event.logicalKey != LogicalKeyboardKey.enter ||
                    HardwareKeyboard.instance.isShiftPressed) {
                  return;
                }
                _submitText();
              },
              child: TextField(
                controller: _inputController,
                focusNode: _inputFocusNode,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  hintText: 'Tell Kaiwe AI what to do...',
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: _recording ? const Color(0xFFB93D2F) : KaiweColors.ink,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: _working
                  ? null
                  : hasText
                  ? _submitText
                  : _toggleRecording,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 42,
                height: 42,
                child: Icon(
                  hasText
                      ? Icons.near_me
                      : _recording
                      ? Icons.stop
                      : Icons.mic,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitText() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _working) return;
    _inputController.clear();
    await _submit(text, null);
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null) {
        await _submit('Voice note', path);
      }
      return;
    }
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      setState(
        () =>
            _error = 'Microphone permission is required to send a voice note.',
      );
      return;
    }
    final directory = await getTemporaryDirectory();
    final path =
        '${directory.path}${Platform.pathSeparator}kaiwe-kaiweAi-${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path,
    );
    if (mounted) {
      setState(() {
        _recording = true;
        _error = null;
        _failedSubmitText = null;
        _failedSubmitAudioPath = null;
        _failedAction = null;
      });
    }
  }

  Future<void> _submit(
    String text,
    String? audioPath, {
    bool addUserMessage = true,
  }) async {
    setState(() {
      _working = true;
      _error = null;
      _failedSubmitText = null;
      _failedSubmitAudioPath = null;
      _failedAction = null;
      if (addUserMessage) {
        _messages.add(
          KaiweAiEditMessage(
            role: 'user',
            text: audioPath == null ? text : 'Voice note',
            audioPath: audioPath,
            timestamp: DateTime.now(),
          ),
        );
      }
    });
    _scrollToBottom();
    final token = _requestToken = InferenceCancellationToken();
    try {
      final response = await widget.onSubmitted(text, audioPath, token);
      if (!mounted) return;
      setState(() {
        _messages.add(
          KaiweAiEditMessage(
            role: 'assistant',
            text: response.message,
            editActions: response.editActions,
            route: response.route,
            timestamp: DateTime.now(),
          ),
        );
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _failedSubmitText = text;
        _failedSubmitAudioPath = audioPath;
        _error = inferenceErrorMessage(error);
      });
    } finally {
      _requestToken = null;
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _applyAction(KaiweAiEditAction action) async {
    final apply = widget.onApplyAction;
    if (apply == null || _working) return;
    setState(() {
      _working = true;
      _error = null;
      _failedSubmitText = null;
      _failedSubmitAudioPath = null;
      _failedAction = null;
    });
    try {
      await apply(action);
      if (!mounted) return;
      setState(() {
        _messages.add(
          KaiweAiEditMessage(
            role: 'assistant',
            text:
                'Applied: ${action.summary.isEmpty ? 'Kaiwe AI edit' : action.summary}',
            timestamp: DateTime.now(),
          ),
        );
      });
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _failedAction = action;
        _error = inferenceErrorMessage(
          error,
          fallback: 'Could not apply this edit. Try again.',
        );
      });
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _buildErrorMessage() {
    final canRetry =
        !_working && (_failedSubmitText != null || _failedAction != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _error!,
          style: const TextStyle(
            color: Color(0xFF9F2F24),
            fontSize: 12,
            height: 1.4,
          ),
        ),
        if (canRetry) ...[
          const SizedBox(height: 10),
          _RetryButton(onTap: _retryFailedOperation),
        ],
      ],
    );
  }

  void _retryFailedOperation() {
    if (_working) return;
    final action = _failedAction;
    if (action != null) {
      unawaited(_applyAction(action));
      return;
    }
    final text = _failedSubmitText;
    if (text == null) return;
    unawaited(_submit(text, _failedSubmitAudioPath, addUserMessage: false));
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }
}

class _KaiweAiMessageBubble extends StatelessWidget {
  const _KaiweAiMessageBubble({
    required this.message,
    this.onApplyAction,
    this.onSelectChoice,
  });

  final KaiweAiEditMessage message;
  final KaiweAiActionApply? onApplyAction;
  final ValueChanged<String>? onSelectChoice;

  @override
  Widget build(BuildContext context) {
    final user = message.role == 'user';
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: user ? KaiweColors.ink : const Color(0xFFF5F6F4),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.audioPath == null ? message.text : '${message.text} sent',
              style: TextStyle(
                color: user ? Colors.white : KaiweColors.ink,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            if (message.route case final route?) ...[
              const SizedBox(height: 6),
              InferenceSourceBadge(route: route),
            ],
            if (!user && message.editActions.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final action in message.editActions)
                _KaiweAiActionCard(
                  action: action,
                  onApplyAction: onApplyAction,
                  onSelectChoice: onSelectChoice,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KaiweAiActionCard extends StatefulWidget {
  const _KaiweAiActionCard({
    required this.action,
    this.onApplyAction,
    this.onSelectChoice,
  });

  final KaiweAiEditAction action;
  final KaiweAiActionApply? onApplyAction;
  final ValueChanged<String>? onSelectChoice;

  @override
  State<_KaiweAiActionCard> createState() => _KaiweAiActionCardState();
}

class _KaiweAiActionCardState extends State<_KaiweAiActionCard> {
  bool _rejected = false;

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    if (_rejected) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          'Rejected',
          style: TextStyle(color: KaiweColors.mutedInk, fontSize: 12),
        ),
      );
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE4E5DE)),
      ),
      child: switch (action.type) {
        KaiweAiEditActionType.askClarifyingQuestion => _questionCard(action),
        KaiweAiEditActionType.proposeEdit => _proposalCard(action),
        KaiweAiEditActionType.applyEdit ||
        KaiweAiEditActionType.insertAfter ||
        KaiweAiEditActionType.appendToSection ||
        KaiweAiEditActionType.updateQuiz ||
        KaiweAiEditActionType.createQuiz => _confirmationCard(action),
        KaiweAiEditActionType.noAction ||
        KaiweAiEditActionType.replyToUser => _simpleCard(action),
      },
    );
  }

  Widget _questionCard(KaiweAiEditAction action) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle('Question'),
        const SizedBox(height: 6),
        Text(
          action.question,
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        if (action.choices.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final choice in action.choices)
                ActionChip(
                  label: Text(choice),
                  onPressed: widget.onSelectChoice == null
                      ? null
                      : () => widget.onSelectChoice!(choice),
                  backgroundColor: const Color(0xFFF3F4EF),
                  side: BorderSide.none,
                  labelStyle: const TextStyle(
                    color: KaiweColors.ink,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _proposalCard(KaiweAiEditAction action) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle('Proposed edit'),
        if (action.summary.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(action.summary, style: const TextStyle(fontSize: 13)),
        ],
        const SizedBox(height: 10),
        _diffPanel('Before', action.originalText),
        const SizedBox(height: 8),
        _diffPanel('After', action.proposedText),
        const SizedBox(height: 12),
        Row(
          children: [
            _SmallActionButton(
              label: 'Apply',
              dark: true,
              onTap: widget.onApplyAction == null
                  ? null
                  : () => widget.onApplyAction!(action),
            ),
            const SizedBox(width: 8),
            _SmallActionButton(
              label: 'Reject',
              onTap: () => setState(() => _rejected = true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _confirmationCard(KaiweAiEditAction action) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle(_confirmationTitle(action)),
        const SizedBox(height: 6),
        Text(action.displayText, style: const TextStyle(fontSize: 13)),
      ],
    );
  }

  Widget _simpleCard(KaiweAiEditAction action) {
    return Text(action.displayText, style: const TextStyle(fontSize: 13));
  }

  Widget _cardTitle(String value) {
    return Text(
      value,
      style: const TextStyle(
        color: KaiweColors.ink,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _diffPanel(String label, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F7F2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: KaiweColors.mutedInk, fontSize: 11),
          ),
          const SizedBox(height: 5),
          Text(
            text.trim().isEmpty ? 'No text provided.' : text.trim(),
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, height: 1.35),
          ),
        ],
      ),
    );
  }

  String _confirmationTitle(KaiweAiEditAction action) {
    return switch (action.type) {
      KaiweAiEditActionType.applyEdit => 'Applied edit',
      KaiweAiEditActionType.insertAfter => 'Inserted content',
      KaiweAiEditActionType.appendToSection => 'Added to section',
      KaiweAiEditActionType.updateQuiz => 'Updated quiz',
      KaiweAiEditActionType.createQuiz => 'Created quiz',
      _ => 'Kaiwe AI',
    };
  }
}

class _SmallActionButton extends StatelessWidget {
  const _SmallActionButton({
    required this.label,
    required this.onTap,
    this.dark = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: dark ? KaiweColors.ink : const Color(0xFFF3F4EF),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: dark ? Colors.white : KaiweColors.ink,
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
