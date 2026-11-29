import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/gemma_edit.dart';
import '../kaiwe_assets.dart';

typedef GemmaTextSubmit = Future<String?> Function(String instruction);
typedef GemmaContextSubmit =
    Future<GemmaEditResponse> Function(String instruction, String? audioPath);
typedef GemmaActionApply = Future<void> Function(GemmaEditAction action);

const _gemmaRetryCount = 3;

class AskGemmaBar extends StatefulWidget {
  const AskGemmaBar({
    this.hintText = 'Ask Gemma anything about this course...',
    this.emptyText =
        'Ask for a rewrite, a clearer objective, or a quick check on this draft.',
    this.onSubmitted,
    this.onClose,
    this.panel = false,
    super.key,
  });

  const AskGemmaBar.panel({
    this.hintText = 'Ask Gemma anything about this course...',
    this.emptyText =
        'Ask for a rewrite, a clearer objective, or a quick check on this draft.',
    this.onSubmitted,
    this.onClose,
    super.key,
  }) : panel = true;

  final String hintText;
  final String emptyText;
  final GemmaTextSubmit? onSubmitted;
  final VoidCallback? onClose;
  final bool panel;

  @override
  State<AskGemmaBar> createState() => _AskGemmaBarState();
}

class _AskGemmaBarState extends State<AskGemmaBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowController;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _conversationController = ScrollController();
  final List<_AskGemmaMessage> _messages = [];
  Timer? _streamTimer;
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
    _streamTimer?.cancel();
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
              SvgPicture.asset(KaiweAssets.gemma, width: 21, height: 21),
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
              SvgPicture.asset(KaiweAssets.gemma, width: 25, height: 25),
              const SizedBox(width: 10),
              const Text(
                'Gemma',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              if (widget.onClose != null)
                IconButton(
                  tooltip: 'Close Gemma',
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
                      key: const ValueKey('ask-gemma-conversation'),
                      controller: _conversationController,
                      padding: EdgeInsets.zero,
                      itemCount:
                          _messages.length +
                          (working ? 1 : 0) +
                          (_retryInstruction != null && !working ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index < _messages.length) {
                          return _AskGemmaMessageBubble(
                            key: ValueKey('ask-gemma-message:$index'),
                            message: _messages[index],
                          );
                        }
                        if (working && index == _messages.length) {
                          return const _GemmaThinkingBubble();
                        }
                        return _AskGemmaFailureBubble(
                          message: status ?? 'Gemma could not finish.',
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
    _streamTimer?.cancel();
    setState(() {
      working = true;
      _retryInstruction = null;
      status = 'You: $instruction\n\nGemma: thinking...';
      if (addUserMessage) {
        _messages.add(_AskGemmaMessage.user(instruction));
        _controller.clear();
      }
    });
    _scrollConversationToBottom();
    final requestInstruction = _instructionWithConversation(instruction);
    Object? lastError;
    for (var attempt = 0; attempt <= _gemmaRetryCount; attempt++) {
      try {
        final result = await widget.onSubmitted!(requestInstruction);
        if (!mounted) return;
        setState(() => _retryInstruction = null);
        await _streamResponse(instruction, result ?? 'Gemma responded.');
        return;
      } catch (error) {
        lastError = error;
        if (!mounted) return;
        if (attempt < _gemmaRetryCount) {
          setState(() {
            status = 'You: $instruction\n\nGemma: ${_retryText(attempt + 1)}';
          });
          _scrollConversationToBottom();
          await Future<void>.delayed(const Duration(milliseconds: 350));
          if (!mounted) return;
          setState(() {
            status =
                'You: $instruction\n\nGemma: trying again (${attempt + 2}/${_gemmaRetryCount + 1})...';
          });
          continue;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      working = false;
      _retryInstruction = instruction;
      status =
          'Gemma tried again $_gemmaRetryCount times but could not finish.\n\n${lastError ?? 'Please try again.'}';
    });
    _scrollConversationToBottom();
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
      child: SingleChildScrollView(child: _statusText(fontSize: fontSize)),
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

  String _retryText(int retryNumber) {
    return switch (retryNumber) {
      1 => 'I hit a snag. Trying again...',
      2 => 'Still working on it. Trying again...',
      _ => 'One more try...',
    };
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
              '${message.role == 'user' ? 'Student' : 'Gemma'}: ${message.text}',
        )
        .join('\n\n');
    return 'Continue this tutoring conversation. Use the earlier turns to '
        'answer the student\'s latest message without repeating what was '
        'already explained.\n\nConversation so far:\n$transcript\n\n'
        'Latest student message:\n$instruction';
  }

  Future<void> _streamResponse(String instruction, String response) {
    final completer = Completer<void>();
    final prefix = 'You: $instruction\n\nGemma: ';
    final messageIndex = _messages.length;
    var visibleCharacters = 0;

    setState(() {
      status = prefix;
      _messages.add(const _AskGemmaMessage.gemma(''));
    });
    _scrollConversationToBottom();
    _streamTimer = Timer.periodic(const Duration(milliseconds: 9), (timer) {
      if (!mounted) {
        timer.cancel();
        if (!completer.isCompleted) completer.complete();
        return;
      }
      visibleCharacters = (visibleCharacters + 3).clamp(0, response.length);
      final visible = response.substring(0, visibleCharacters);
      setState(() {
        status = prefix + visible;
        _messages[messageIndex] = _AskGemmaMessage.gemma(visible);
      });
      _scrollConversationToBottom();
      if (visibleCharacters >= response.length) {
        timer.cancel();
        _streamTimer = null;
        setState(() => working = false);
        if (!completer.isCompleted) completer.complete();
      }
    });

    return completer.future;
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

class _AskGemmaMessage {
  const _AskGemmaMessage._({required this.role, required this.text});

  const _AskGemmaMessage.user(String text) : this._(role: 'user', text: text);

  const _AskGemmaMessage.gemma(String text) : this._(role: 'gemma', text: text);

  final String role;
  final String text;
}

class _AskGemmaMessageBubble extends StatelessWidget {
  const _AskGemmaMessageBubble({required this.message, super.key});

  final _AskGemmaMessage message;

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
            : GptMarkdown(
                message.text,
                style: const TextStyle(
                  color: KaiweColors.ink,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
      ),
    );
  }
}

class _AskGemmaFailureBubble extends StatelessWidget {
  const _AskGemmaFailureBubble({required this.message, required this.onRetry});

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

class GemmaEditPopup extends StatefulWidget {
  const GemmaEditPopup({
    required this.target,
    required this.onSubmitted,
    this.onApplyAction,
    this.onClose,
    this.emptyText =
        'Ask for a rewrite, a clearer explanation, a stronger example, or feedback before changing anything.',
    super.key,
  }) : panel = false;

  const GemmaEditPopup.panel({
    required this.target,
    required this.onSubmitted,
    this.onApplyAction,
    this.onClose,
    this.emptyText =
        'Ask broad questions about this course, brainstorm improvements, or request course-level edits.',
    super.key,
  }) : panel = true;

  final GemmaEditTarget target;
  final GemmaContextSubmit onSubmitted;
  final GemmaActionApply? onApplyAction;
  final VoidCallback? onClose;
  final String emptyText;
  final bool panel;

  @override
  State<GemmaEditPopup> createState() => _GemmaEditPopupState();
}

class _GemmaEditPopupState extends State<GemmaEditPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowController;
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();
  final _keyboardFocusNode = FocusNode(skipTraversal: true);
  final _scrollController = ScrollController();
  final _recorder = AudioRecorder();
  final List<GemmaEditMessage> _messages = [];
  bool _working = false;
  bool _recording = false;
  String? _error;
  String? _failedSubmitText;
  String? _failedSubmitAudioPath;
  GemmaEditAction? _failedAction;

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
          SvgPicture.asset(KaiweAssets.gemma, width: 25, height: 25),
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
                            'Gemma will use this section as context.')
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
          return const _GemmaThinkingBubble();
        }
        return _GemmaMessageBubble(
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
                  hintText: 'Tell Gemma what to do...',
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
        '${directory.path}${Platform.pathSeparator}kaiwe-gemma-${DateTime.now().microsecondsSinceEpoch}.m4a';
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
          GemmaEditMessage(
            role: 'user',
            text: audioPath == null ? text : 'Voice note',
            audioPath: audioPath,
            timestamp: DateTime.now(),
          ),
        );
      }
    });
    _scrollToBottom();
    Object? lastError;
    for (var attempt = 0; attempt <= _gemmaRetryCount; attempt++) {
      try {
        final response = await widget.onSubmitted(text, audioPath);
        if (!mounted) return;
        setState(() {
          _working = false;
          _failedSubmitText = null;
          _failedSubmitAudioPath = null;
          _messages.add(
            GemmaEditMessage(
              role: 'gemma',
              text: response.message,
              editActions: response.editActions,
              timestamp: DateTime.now(),
            ),
          );
        });
        _scrollToBottom();
        return;
      } catch (error) {
        lastError = error;
        if (!mounted) return;
        if (attempt < _gemmaRetryCount) {
          setState(() {
            _messages.add(
              GemmaEditMessage(
                role: 'gemma',
                text: _retryText(attempt + 1),
                timestamp: DateTime.now(),
              ),
            );
          });
          _scrollToBottom();
          await Future<void>.delayed(const Duration(milliseconds: 350));
          continue;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _working = false;
      _failedSubmitText = text;
      _failedSubmitAudioPath = audioPath;
      _error =
          'Gemma tried again $_gemmaRetryCount times but could not finish. ${lastError ?? 'Please try again.'}';
    });
  }

  Future<void> _applyAction(GemmaEditAction action) async {
    final apply = widget.onApplyAction;
    if (apply == null || _working) return;
    setState(() {
      _working = true;
      _error = null;
      _failedSubmitText = null;
      _failedSubmitAudioPath = null;
      _failedAction = null;
    });
    Object? lastError;
    for (var attempt = 0; attempt <= _gemmaRetryCount; attempt++) {
      try {
        await apply(action);
        if (!mounted) return;
        setState(() {
          _working = false;
          _failedAction = null;
          _messages.add(
            GemmaEditMessage(
              role: 'gemma',
              text:
                  'Applied: ${action.summary.isEmpty ? 'Gemma edit' : action.summary}',
              timestamp: DateTime.now(),
            ),
          );
        });
        _scrollToBottom();
        return;
      } catch (error) {
        lastError = error;
        if (!mounted) return;
        if (attempt < _gemmaRetryCount) {
          setState(() {
            _messages.add(
              GemmaEditMessage(
                role: 'gemma',
                text: _retryText(attempt + 1),
                timestamp: DateTime.now(),
              ),
            );
          });
          _scrollToBottom();
          await Future<void>.delayed(const Duration(milliseconds: 350));
          continue;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _working = false;
      _failedAction = action;
      _error =
          'Gemma tried again $_gemmaRetryCount times but could not apply the edit. ${lastError ?? 'Please try again.'}';
    });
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

  String _retryText(int retryNumber) {
    return switch (retryNumber) {
      1 => 'I hit a snag. Trying again...',
      2 => 'Still working on it. Trying again...',
      _ => 'One more try...',
    };
  }
}

class _GemmaMessageBubble extends StatelessWidget {
  const _GemmaMessageBubble({
    required this.message,
    this.onApplyAction,
    this.onSelectChoice,
  });

  final GemmaEditMessage message;
  final GemmaActionApply? onApplyAction;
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
            if (!user && message.editActions.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final action in message.editActions)
                _GemmaActionCard(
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

class _GemmaActionCard extends StatefulWidget {
  const _GemmaActionCard({
    required this.action,
    this.onApplyAction,
    this.onSelectChoice,
  });

  final GemmaEditAction action;
  final GemmaActionApply? onApplyAction;
  final ValueChanged<String>? onSelectChoice;

  @override
  State<_GemmaActionCard> createState() => _GemmaActionCardState();
}

class _GemmaActionCardState extends State<_GemmaActionCard> {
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
        GemmaEditActionType.askClarifyingQuestion => _questionCard(action),
        GemmaEditActionType.proposeEdit => _proposalCard(action),
        GemmaEditActionType.applyEdit ||
        GemmaEditActionType.insertAfter ||
        GemmaEditActionType.appendToSection ||
        GemmaEditActionType.updateQuiz ||
        GemmaEditActionType.createQuiz => _confirmationCard(action),
        GemmaEditActionType.noAction ||
        GemmaEditActionType.replyToUser => _simpleCard(action),
      },
    );
  }

  Widget _questionCard(GemmaEditAction action) {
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

  Widget _proposalCard(GemmaEditAction action) {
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

  Widget _confirmationCard(GemmaEditAction action) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardTitle(_confirmationTitle(action)),
        const SizedBox(height: 6),
        Text(action.displayText, style: const TextStyle(fontSize: 13)),
      ],
    );
  }

  Widget _simpleCard(GemmaEditAction action) {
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

  String _confirmationTitle(GemmaEditAction action) {
    return switch (action.type) {
      GemmaEditActionType.applyEdit => 'Applied edit',
      GemmaEditActionType.insertAfter => 'Inserted content',
      GemmaEditActionType.appendToSection => 'Added to section',
      GemmaEditActionType.updateQuiz => 'Updated quiz',
      GemmaEditActionType.createQuiz => 'Created quiz',
      _ => 'Gemma',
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

class _GemmaThinkingBubble extends StatelessWidget {
  const _GemmaThinkingBubble();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'Gemma is thinking...',
          style: TextStyle(color: KaiweColors.mutedInk, fontSize: 13),
        ),
      ),
    );
  }
}
