import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../ai/inference/inference_client.dart';
import '../../ai/inference/inference_policy.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/ai_edit.dart';
import '../kaiwe_assets.dart';
import 'fyre_mark.dart';
import 'inference_source_badge.dart';
import 'kaiwe_course_text.dart';

KeyEventResult _handleComposerKey(
  KeyEvent event,
  TextEditingController controller,
  VoidCallback send,
) {
  if (event is! KeyDownEvent ||
      (event.logicalKey != LogicalKeyboardKey.enter &&
          event.logicalKey != LogicalKeyboardKey.numpadEnter)) {
    return KeyEventResult.ignored;
  }
  final value = controller.value;
  if (_isComposing(value)) {
    return KeyEventResult.ignored;
  }
  if (HardwareKeyboard.instance.isShiftPressed) {
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    controller.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, '\n'),
      selection: TextSelection.collapsed(offset: selection.start + 1),
    );
  } else {
    send();
  }
  return KeyEventResult.handled;
}

bool _isComposing(TextEditingValue value) =>
    value.isComposingRangeValid && !value.composing.isCollapsed;

typedef KaiweAiTextSubmit =
    Future<InferenceResponse> Function(
      String instruction,
      InferenceCancellationToken cancellationToken,
      ValueChanged<InferenceProgress> onProgress,
    );

class KaiweAiConversation {
  final _messages = <_AskKaiweAiMessage>[];
}

class AskKaiweAiBar extends StatefulWidget {
  const AskKaiweAiBar({
    this.hintText = 'Ask Fyre anything about this course...',
    this.emptyText =
        'Ask for a rewrite, a clearer objective, or a quick check on this draft.',
    this.onSubmitted,
    this.onClose,
    this.conversation,
    this.panel = false,
    super.key,
  }) : floating = false,
       composerFocusNode = null;

  const AskKaiweAiBar.panel({
    this.hintText = 'Ask Fyre anything about this course...',
    this.emptyText =
        'Ask for a rewrite, a clearer objective, or a quick check on this draft.',
    this.floating = false,
    this.composerFocusNode,
    this.onSubmitted,
    this.onClose,
    this.conversation,
    super.key,
  }) : panel = true;

  final String hintText;
  final String emptyText;
  final KaiweAiTextSubmit? onSubmitted;
  final VoidCallback? onClose;
  final bool panel;
  final bool floating;
  final FocusNode? composerFocusNode;
  final KaiweAiConversation? conversation;

  @override
  State<AskKaiweAiBar> createState() => _AskKaiweAiBarState();
}

class _AskKaiweAiBarState extends State<AskKaiweAiBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowController;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _conversationController = ScrollController();
  final _localConversation = KaiweAiConversation();
  List<_AskKaiweAiMessage> get _messages =>
      (widget.conversation ?? _localConversation)._messages;
  InferenceCancellationToken? _requestToken;
  InferenceRoute? _route;
  bool working = false;
  String? status;
  String? _retryInstruction;
  int? _streamingIndex;
  bool _continuingInCloud = false;
  bool _needsCloud = false;
  bool _followConversation = true;
  bool _scrollScheduled = false;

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
              FyreMark(working: working),
              const SizedBox(width: 12),
              Expanded(
                child: Focus(
                  onKeyEvent: (_, event) =>
                      _handleComposerKey(event, _controller, _sendText),
                  child: TextField(
                    controller: _controller,
                    onTapOutside: (_) => FocusScope.of(context).unfocus(),
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    onEditingComplete: _sendText,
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
              ),
              const SizedBox(width: 12),
              if (working) _stopButton(_stop),
              _sendButton(46),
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
              _AiFailureActions(
                onRetry: _retryLastInstruction,
                needsCloud: _needsCloud,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildPanel() {
    return Container(
      height: widget.floating ? null : double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(widget.floating ? 28 : 34),
      ),
      child: Column(
        mainAxisSize: widget.floating ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: widget.floating
            ? MainAxisAlignment.start
            : MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FyreMark(working: working),
              const SizedBox(width: 10),
              const Text(
                'Fyre',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w400),
              ),
              const Spacer(),
              if (widget.onClose != null)
                IconButton(
                  tooltip: 'Close Fyre',
                  onPressed: () {
                    _stop();
                    widget.onClose!();
                  },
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
          Flexible(
            fit: widget.floating ? FlexFit.loose : FlexFit.tight,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: _messages.isEmpty && !working && status == null
                  ? SingleChildScrollView(
                      child: Text(
                        widget.emptyText,
                        style: const TextStyle(
                          color: KaiweColors.mutedInk,
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                    )
                  : NotificationListener<ScrollNotification>(
                      onNotification: _trackConversationScroll,
                      child: ListView.builder(
                        shrinkWrap: widget.floating,
                        key: const ValueKey('ask-kaiweAi-conversation'),
                        controller: _conversationController,
                        padding: EdgeInsets.zero,
                        itemCount:
                            _messages.length +
                            (_showStreamStatus ? 1 : 0) +
                            (_retryInstruction != null && !working ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index < _messages.length) {
                            return _AskKaiweAiMessageBubble(
                              key: ValueKey('ask-kaiweAi-message:$index'),
                              message: _messages[index],
                            );
                          }
                          if (_showStreamStatus) {
                            return _KaiweAiThinkingBubble(
                              continuingInCloud: _continuingInCloud,
                            );
                          }
                          return _AskKaiweAiFailureBubble(
                            message: status ?? 'Fyre could not finish.',
                            onRetry: _retryLastInstruction,
                            needsCloud: _needsCloud,
                          );
                        },
                      ),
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
                  child: Focus(
                    onKeyEvent: (_, event) =>
                        _handleComposerKey(event, _controller, _sendText),
                    child: TextField(
                      controller: _controller,
                      focusNode: widget.composerFocusNode,
                      onTapOutside: (_) => FocusScope.of(context).unfocus(),
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onEditingComplete: _sendText,
                      style: const TextStyle(fontSize: 14, height: 1.35),
                      decoration: InputDecoration(
                        hintText: widget.hintText,
                        hintStyle: const TextStyle(fontSize: 14),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 11,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (working) _stopButton(_stop),
                _sendButton(42),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool get _showStreamStatus =>
      working && (_streamingIndex == null || _continuingInCloud);

  Widget _sendButton(double size) => Tooltip(
    message: 'Send message',
    child: Material(
      color: KaiweColors.ink,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: _sendText,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: const Icon(Icons.arrow_upward, color: Colors.white),
        ),
      ),
    ),
  );

  void _sendText() {
    if (!working && !_isComposing(_controller.value)) {
      unawaited(_submit(_controller.text));
    }
  }

  Future<void> _submit(String value, {bool addUserMessage = true}) async {
    final instruction = value.trim();
    final submit = widget.onSubmitted;
    if (instruction.isEmpty || submit == null) return;
    if (working) _stop();
    final token = _requestToken = InferenceCancellationToken();
    setState(() {
      working = true;
      _followConversation = true;
      _route = null;
      _retryInstruction = instruction;
      _needsCloud = false;
      status = 'Fyre is thinking…';
      if (addUserMessage) {
        _messages.add(_AskKaiweAiMessage.user(instruction));
        _controller.clear();
      } else if (_messages.lastOrNull?.note != null) {
        _messages.removeLast();
      }
    });
    _scrollConversationToBottom();
    try {
      final result = await submit(
        _instructionWithConversation(instruction),
        token,
        (progress) {
          if (!mounted || _requestToken != token || progress.done) return;
          setState(() {
            _continuingInCloud = progress.continuingInCloud;
            if (_continuingInCloud) {
              if (_streamingIndex == null) _route = progress.route;
              status = continuingInCloudMessage;
            } else {
              _showReply(progress.text, progress.route);
            }
          });
          _scrollConversationToBottom();
        },
      );
      if (!mounted || _requestToken != token) return;
      setState(() {
        _showReply(result.text, result.route);
        working = false;
        _requestToken = null;
        _streamingIndex = null;
        _continuingInCloud = false;
        _retryInstruction = null;
      });
      _scrollConversationToBottom();
    } catch (error) {
      if (!mounted || _requestToken != token) return;
      _finishWithError(inferenceErrorMessage(error), error: error);
    }
  }

  void _showReply(String text, InferenceRoute route) {
    final message = _AskKaiweAiMessage.kaiweAi(text, route);
    if (_streamingIndex case final index?) {
      _messages[index] = message;
    } else {
      _streamingIndex = _messages.length;
      _messages.add(message);
    }
    status = text;
    _route = route;
  }

  void _stop() {
    if (!working) return;
    _requestToken?.cancel();
    _finishWithError('Response stopped.');
  }

  void _finishWithError(String message, {Object? error}) {
    setState(() {
      if (_streamingIndex case final index?) {
        final partial = _messages[index];
        _messages[index] = _AskKaiweAiMessage.kaiweAi(
          partial.text,
          partial.route!,
          note: error == null ? 'Response stopped' : 'Incomplete response',
        );
      }
      _streamingIndex = null;
      _requestToken = null;
      _continuingInCloud = false;
      working = false;
      _needsCloud = error is CloudInferenceRequiredException;
      _route = null;
      status = message;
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
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_messages.lastOrNull case final partial?
                when _retryInstruction != null &&
                    !working &&
                    partial.note != null)
              KaiweCourseText(
                partial.text,
                style: TextStyle(fontSize: fontSize),
              ),
            if (_route != null && !(_streamingIndex == null && working))
              KaiweCourseText(
                _streamingIndex == null
                    ? status!
                    : _messages[_streamingIndex!].text,
                style: TextStyle(fontSize: fontSize),
              )
            else
              _statusText(fontSize: fontSize),
            if (working && _streamingIndex != null && _continuingInCloud)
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
    final recent = priorMessages
        .where((message) => message.note == null)
        .toList()
        .reversed
        .take(8)
        .toList()
        .reversed;
    if (recent.isEmpty) return instruction;
    final transcript = recent
        .map(
          (message) =>
              '${message.role == 'user' ? 'Student' : 'Fyre'}: ${message.text}',
        )
        .join('\n\n');
    return 'Continue this tutoring conversation. Use the earlier turns to '
        'answer the student\'s latest message without repeating what was '
        'already explained.\n\nConversation so far:\n$transcript\n\n'
        'Latest student message:\n$instruction';
  }

  bool _trackConversationScroll(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      _followConversation = notification.metrics.extentAfter < 36;
    } else if (notification is UserScrollNotification) {
      _followConversation = notification.direction == ScrollDirection.forward
          ? false
          : notification.metrics.extentAfter < 36;
    }
    return false;
  }

  void _scrollConversationToBottom() {
    if (!_followConversation || _scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!mounted ||
          !_followConversation ||
          !_conversationController.hasClients) {
        return;
      }
      final position = _conversationController.position;
      if (MediaQuery.disableAnimationsOf(context)) {
        position.jumpTo(position.maxScrollExtent);
      } else if (position.extentAfter > 0) {
        unawaited(
          position.animateTo(
            position.maxScrollExtent,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }
}

class _AskKaiweAiMessage {
  const _AskKaiweAiMessage._({
    required this.role,
    required this.text,
    this.route,
    this.note,
  });

  const _AskKaiweAiMessage.user(String text) : this._(role: 'user', text: text);

  const _AskKaiweAiMessage.kaiweAi(
    String text,
    InferenceRoute route, {
    String? note,
  }) : this._(role: 'assistant', text: text, route: route, note: note);

  final String role;
  final String text;
  final InferenceRoute? route;
  final String? note;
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
                  KaiweCourseText(
                    message.text,
                    style: const TextStyle(
                      color: KaiweColors.ink,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  if (message.note case final note?)
                    Text(note, style: _streamStatusStyle),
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
    required this.needsCloud,
  });

  final String message;
  final VoidCallback onRetry;
  final bool needsCloud;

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
            _AiFailureActions(onRetry: onRetry, needsCloud: needsCloud),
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
      ValueChanged<InferenceProgress> onProgress,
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
    this.allowCloud,
    this.visible = true,
    super.key,
  });

  final KaiweAiEditTarget target;
  final KaiweAiPanelSubmit onSubmitted;
  final VoidCallback onClose;
  final VoidCallback? onWholeLesson;
  final int focusRequest;
  final ValueChanged<bool>? onDocumentUndo;
  final bool Function()? allowCloud;
  final bool visible;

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
  bool _receivingResponse = false;
  bool _showThinking = false;
  bool _recording = false;
  bool _recorderBusy = false;
  int _recordingEpoch = 0;
  int? _streamingIndex;
  bool _continuingInCloud = false;
  bool _needsCloud = false;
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
    if (!widget.visible && oldWidget.visible) {
      _stopResponse();
      _discardRecording();
    }
  }

  @override
  void dispose() {
    _token?.cancel();
    _recordingEpoch++;
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    _releaseRecorder();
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
                    FyreMark(working: _receivingResponse),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Fyre',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close Fyre',
                      onPressed: () {
                        _stopResponse();
                        _discardRecording();
                        widget.onClose();
                      },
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
                        itemCount:
                            _messages.length + (_showStreamStatus ? 1 : 0),
                        itemBuilder: (context, index) =>
                            index == _messages.length
                            ? _KaiweAiThinkingBubble(
                                continuingInCloud: _continuingInCloud,
                              )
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
                      _AiFailureActions(
                        onRetry: _retry == null
                            ? null
                            : () => unawaited(_retry!()),
                        needsCloud: _needsCloud,
                      ),
                    ],
                  ),
                ),
              if (_recording)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    '● Recording voice note…',
                    style: TextStyle(color: Color(0xFF9F2F24), fontSize: 12),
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
              return _handleComposerKey(event, _input, _submitText);
            },
            child: TextField(
              controller: _input,
              focusNode: _focus,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onEditingComplete: _submitText,
              decoration: const InputDecoration(
                hintText: 'Ask Fyre…',
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
              style: const TextStyle(fontSize: 14),
            ),
          ),
        ),
        if (_receivingResponse)
          _stopButton(_stopResponse)
        else
          IconButton(
            tooltip: _recording ? 'Stop recording' : 'Record voice note',
            onPressed: _working || _recorderBusy ? null : _toggleRecording,
            icon: Icon(
              _recording ? Icons.stop_circle_outlined : Icons.mic_none,
              color: _recording ? const Color(0xFF9F2F24) : null,
              size: 19,
            ),
          ),
        IconButton(
          tooltip: 'Send instruction',
          onPressed: _working || _recording || _recorderBusy
              ? null
              : _submitText,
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
          if (message.note case final note?)
            Text(note, style: _streamStatusStyle),
          if ((reply?.response.route ?? message.route) case final route?)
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
    if (_isComposing(_input.value)) return;
    final text = _input.text.trim();
    if (text.isEmpty || _working || _recording || _recorderBusy) return;
    _input.clear();
    unawaited(_submit(text, null));
  }

  Future<void> _submit(String text, String? audioPath) async {
    final target = widget.target;
    final scope = (target.blockId, target.selectedText);
    final scopedMessages = _messages.where(
      (message) => message.scope == scope && message.note == null,
    );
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
      if (_working) return;
      final token = InferenceCancellationToken();
      if (_messages.lastOrNull?.note != null) _messages.removeLast();
      await _perform(
        () async {
          var reply = await submit(text, audioPath, token, history, (progress) {
            if (!mounted || _token != token) return;
            setState(() {
              if (progress.done) {
                _receivingResponse = false;
                _continuingInCloud = false;
                return;
              }
              _continuingInCloud = progress.continuingInCloud;
              if (!_continuingInCloud) {
                _setAssistantMessage(
                  _EditPanelMessage(
                    progress.text,
                    scope: scope,
                    route: progress.route,
                    user: false,
                  ),
                );
              }
            });
            _scrollToLatest();
          });
          token.throwIfCancelled();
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
          if (!mounted || _token != token) return;
          setState(() {
            if (confirmed) previous!.proposalResolved = true;
            _setAssistantMessage(
              _EditPanelMessage(
                reply.response.message,
                scope: scope,
                reply: reply,
                user: false,
              ),
            );
          });
        },
        retry: attempt,
        token: token,
      );
    }

    await attempt();
  }

  bool get _showStreamStatus =>
      _showThinking && (_streamingIndex == null || _continuingInCloud);

  void _setAssistantMessage(_EditPanelMessage message) {
    if (_streamingIndex case final index?) {
      _messages[index] = message;
    } else {
      _streamingIndex = _messages.length;
      _messages.add(message);
    }
  }

  void _stopResponse() {
    final token = _token;
    if (token == null || !_receivingResponse) return;
    token.cancel();
    setState(() {
      _markIncomplete('Response stopped');
      _error = 'Response stopped.';
      _resetResponse();
    });
  }

  void _markIncomplete(String note) {
    if (_streamingIndex case final index?) _messages[index].note = note;
  }

  void _resetResponse() {
    _token = null;
    _streamingIndex = null;
    _continuingInCloud = false;
    _receivingResponse = false;
    _working = false;
    _showThinking = false;
  }

  Future<void> _perform(
    Future<void> Function() operation, {
    Future<void> Function()? retry,
    bool thinking = true,
    InferenceCancellationToken? token,
  }) async {
    if (_working) return;
    setState(() {
      _token = token;
      _receivingResponse = token != null;
      _working = true;
      _showThinking = thinking;
      _error = null;
      _needsCloud = false;
      _retry = retry;
    });
    if (thinking) _scrollToLatest();
    try {
      await operation();
    } catch (error) {
      if (!mounted || (token != null && _token != token)) return;
      setState(() {
        _markIncomplete('Incomplete response');
        _error = error is StateError
            ? error.message
            : inferenceErrorMessage(error);
        _needsCloud = error is CloudInferenceRequiredException;
      });
    } finally {
      if (mounted && (token == null || _token == token)) {
        setState(_resetResponse);
        if (thinking) _scrollToLatest();
      }
    }
  }

  void _requireVoiceCloud() {
    if (widget.allowCloud?.call() == false) {
      throw const CloudInferenceRequiredException(
        'Voice notes need cloud inference. Turn on Allow cloud fallback in Settings and try again.',
      );
    }
  }

  Future<void> _toggleRecording() async {
    if (_recorderBusy || _working) return;
    final epoch = ++_recordingEpoch;
    final stopping = _recording;
    setState(() {
      _recorderBusy = true;
      _error = null;
      _retry = null;
      _needsCloud = false;
    });
    String? path;
    var started = false;
    try {
      if (stopping) {
        path = await _recorder!.stop().timeout(const Duration(seconds: 10));
        _requireVoiceCloud();
        if (path == null) {
          throw StateError('No voice note was saved. Record it again.');
        }
      } else {
        _requireVoiceCloud();
        final recorder = _recorder ??= AudioRecorder();
        if (!await recorder.hasPermission()) {
          throw StateError('Allow microphone access to record a voice note.');
        }
        final directory = await getTemporaryDirectory();
        if (!mounted || epoch != _recordingEpoch) return;
        final outputPath =
            '${directory.path}${Platform.pathSeparator}kaiwe-edit-${DateTime.now().microsecondsSinceEpoch}.m4a';
        await recorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: outputPath,
        );
        started = true;
      }
    } catch (error) {
      if (path != null) unawaited(_deleteVoiceNote(path));
      if (!mounted || epoch != _recordingEpoch) return;
      _releaseRecorder();
      setState(() {
        _error = error is StateError
            ? error.message
            : inferenceErrorMessage(
                error,
                fallback: 'Could not record the voice note. Try again.',
              );
        _needsCloud = error is CloudInferenceRequiredException;
        _retry = _toggleRecording;
      });
      return;
    } finally {
      if (mounted && epoch == _recordingEpoch) {
        setState(() {
          _recording = started;
          _recorderBusy = false;
        });
      }
    }
    if (mounted && epoch == _recordingEpoch && path != null) {
      await _submit('Voice note', path);
    } else if (path != null) {
      unawaited(_deleteVoiceNote(path));
    }
  }

  Future<void> _deleteVoiceNote(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // The recorder may already have removed the file.
    }
  }

  void _discardRecording() {
    if (!_recording && !_recorderBusy) return;
    _recordingEpoch++;
    setState(() {
      _recording = false;
      _recorderBusy = false;
    });
    _releaseRecorder();
  }

  void _releaseRecorder() {
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) unawaited(_disposeRecorder(recorder));
  }

  Future<void> _disposeRecorder(AudioRecorder recorder) async {
    try {
      await recorder.cancel();
    } on Exception {
      // The recorder can already be stopped after a platform error.
    }
    try {
      await recorder.dispose();
    } on Exception {
      // The composer is idle even if the platform recorder is unavailable.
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
  _EditPanelMessage(
    this.text, {
    required this.scope,
    this.reply,
    this.route,
    this.user = true,
  }) : change = reply?.change;

  final String text;
  final (String?, String?) scope;
  final KaiweAiPanelReply? reply;
  final InferenceRoute? route;
  final bool user;
  String? note;
  KaiweAiChange? change;
  bool dismissed = false;
  bool proposalResolved = false;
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
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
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
              fontWeight: FontWeight.w400,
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

const _streamStatusStyle = TextStyle(color: KaiweColors.mutedInk, fontSize: 13);

Widget _stopButton(VoidCallback onStop) => IconButton(
  tooltip: 'Stop response',
  onPressed: onStop,
  icon: const Icon(Icons.stop_rounded, size: 20),
);

class _AiFailureActions extends StatelessWidget {
  const _AiFailureActions({required this.onRetry, required this.needsCloud});

  final VoidCallback? onRetry;
  final bool needsCloud;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        if (onRetry case final callback?) _RetryButton(onTap: callback),
        if (needsCloud)
          TextButton(
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
            child: const Text('Open Settings'),
          ),
      ],
    );
  }
}

class _KaiweAiThinkingBubble extends StatelessWidget {
  const _KaiweAiThinkingBubble({required this.continuingInCloud});

  final bool continuingInCloud;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          continuingInCloud ? continuingInCloudMessage : 'Fyre is thinking…',
          style: _streamStatusStyle,
        ),
      ),
    );
  }
}
