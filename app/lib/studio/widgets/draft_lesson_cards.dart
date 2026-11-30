part of '../screens/draft_editor_screen.dart';

class _LessonSummaryCard extends StatelessWidget {
  const _LessonSummaryCard({
    required this.title,
    required this.lesson,
    this.compact = false,
    this.complete = true,
    this.errorText,
    this.route,
    this.onReview,
    this.reviewKey,
  });

  final String title;
  final String lesson;
  final bool compact;
  final bool complete;
  final String? errorText;
  final InferenceRoute? route;
  final VoidCallback? onReview;
  final Key? reviewKey;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      constraints: compact ? const BoxConstraints(minHeight: 144) : null,
      padding: const EdgeInsets.fromLTRB(40, 26, 40, 26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      lesson.toUpperCase(),
                      style: const TextStyle(letterSpacing: 8, fontSize: 11),
                    ),
                    if (route case final source?)
                      InferenceSourceBadge(route: source),
                  ],
                ),
                const SizedBox(height: 18),
                KaiweCourseText(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Slippery Trial',
                    fontSize: 31,
                    height: 1.1,
                  ),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    errorText!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF9F2F24),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (errorText != null)
            _RetryPill(onTap: onReview)
          else
            _ReviewDropdown(key: reviewKey, onTap: onReview),
          const SizedBox(width: 18),
          if (complete) const _CheckBubble(),
        ],
      ),
    );
    return card;
  }
}

class _RetryPill extends StatelessWidget {
  const _RetryPill({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFE7E1),
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.refresh, color: Color(0xFF9F2F24), size: 17),
              SizedBox(width: 10),
              Text(
                'Retry',
                style: TextStyle(color: Color(0xFF9F2F24), fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Old editing widgets (_EditableLessonContentCard, _BlockInsertBar, etc.)
// replaced by _BlockEditor in block_editor.dart

class _SoftTextField extends StatelessWidget {
  const _SoftTextField({
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.prefixIcon,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback onChanged;
  final IconData? prefixIcon;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: null,
      onChanged: (_) => onChanged(),
      style: const TextStyle(fontSize: 15, height: 1.55),
      decoration: InputDecoration(
        border: InputBorder.none,
        hintText: hintText,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 6),
        icon: prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 18, color: KaiweColors.mutedInk),
      ),
    );
  }
}

class _EditableQuestionBlock extends StatefulWidget {
  const _EditableQuestionBlock({
    required this.number,
    required this.controllers,
    required this.onChanged,
    required this.onRemove,
  });

  final int number;
  final _QuizQuestionControllers controllers;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  State<_EditableQuestionBlock> createState() => _EditableQuestionBlockState();
}

class _EditableQuestionBlockState extends State<_EditableQuestionBlock> {
  void _addAnswer() {
    if (widget.controllers.options.length >= 6) return;
    setState(widget.controllers.addOption);
    widget.onChanged();
  }

  void _removeAnswer(int index) {
    if (widget.controllers.options.length <= 2) return;
    setState(() => widget.controllers.removeOption(index));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
            color: KaiweColors.ink,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            '${widget.number}',
            style: const TextStyle(color: Colors.white),
          ),
        ),
        const SizedBox(width: 42),
        Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SoftTextField(
                      controller: widget.controllers.question,
                      hintText: 'Question',
                      onChanged: widget.onChanged,
                    ),
                  ),
                  IconButton(
                    onPressed: widget.onRemove,
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remove question',
                  ),
                ],
              ),
              const SizedBox(height: 18),
              for (
                var index = 0;
                index < widget.controllers.options.length;
                index++
              )
                _EditableAnswerOption(
                  letter: String.fromCharCode(65 + index),
                  selected: widget.controllers.correctIndex == index,
                  optionController: widget.controllers.options[index],
                  explanationController: widget.controllers.explanations[index],
                  onSelect: () {
                    setState(() => widget.controllers.correctIndex = index);
                    widget.onChanged();
                  },
                  onChanged: widget.onChanged,
                  onRemove: widget.controllers.options.length <= 2
                      ? null
                      : () => _removeAnswer(index),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: widget.controllers.options.length >= 6
                      ? null
                      : _addAnswer,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add answer'),
                ),
              ),
              const SizedBox(height: 10),
              _SoftTextField(
                controller: widget.controllers.hint,
                hintText: 'Hint',
                prefixIcon: Icons.lightbulb_outline,
                onChanged: widget.onChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditableAnswerOption extends StatelessWidget {
  const _EditableAnswerOption({
    required this.letter,
    required this.selected,
    required this.optionController,
    required this.explanationController,
    required this.onSelect,
    required this.onChanged,
    this.onRemove,
  });

  final String letter;
  final bool selected;
  final TextEditingController optionController;
  final TextEditingController explanationController;
  final VoidCallback onSelect;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: selected ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? const Color(0xFFD8DFD7) : Colors.transparent,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: onSelect,
                borderRadius: BorderRadius.circular(18),
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: selected
                      ? const Color(0xFF5BBE78)
                      : Colors.white,
                  child: Text(
                    letter,
                    style: TextStyle(
                      color: selected ? Colors.white : KaiweColors.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  controller: optionController,
                  onChanged: (_) => onChanged(),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Answer option',
                  ),
                  style: TextStyle(
                    color: selected ? KaiweColors.green : KaiweColors.ink,
                  ),
                ),
              ),
              if (onRemove != null)
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Remove answer',
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 46),
            child: TextField(
              controller: explanationController,
              minLines: 1,
              maxLines: 3,
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(
                border: InputBorder.none,
                hintText: 'Feedback shown after this option',
              ),
              style: const TextStyle(fontSize: 13, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuizQuestionControllers {
  _QuizQuestionControllers({
    required this.id,
    required this.question,
    required this.options,
    required this.optionIds,
    required this.hint,
    required this.explanations,
    required this.correctIndex,
  });

  final String id;
  final TextEditingController question;
  final List<TextEditingController> options;
  final List<String> optionIds;
  final TextEditingController hint;
  final List<TextEditingController> explanations;
  int correctIndex;

  factory _QuizQuestionControllers.fromQuestion(QuestionBlock question) {
    final options = question.options.isEmpty
        ? const ['Correct answer', 'Option B', 'Option C']
        : question.options;
    return _QuizQuestionControllers(
      id: question.id,
      question: TextEditingController(text: question.question),
      options: [
        for (final option in options.take(6))
          TextEditingController(text: option),
      ],
      optionIds: question.optionIds.take(6).toList(),
      hint: TextEditingController(text: question.hint),
      explanations: [
        for (var index = 0; index < options.take(6).length; index++)
          TextEditingController(text: question.explanations[index] ?? ''),
      ],
      correctIndex: question.correctIndex.clamp(0, options.length - 1),
    );
  }

  void addOption() {
    options.add(TextEditingController());
    explanations.add(TextEditingController());
    optionIds.add('');
  }

  void removeOption(int index) {
    if (index < 0 || index >= options.length || options.length <= 2) return;
    options.removeAt(index).dispose();
    explanations.removeAt(index).dispose();
    if (index < optionIds.length) optionIds.removeAt(index);
    if (correctIndex == index) {
      correctIndex = 0;
    } else if (correctIndex > index) {
      correctIndex--;
    }
  }

  QuestionBlock toQuestion(String id) {
    final nextOptions = [
      for (final controller in options)
        controller.text.trim().isEmpty
            ? 'Answer option'
            : controller.text.trim(),
    ];
    return QuestionBlock(
      id: this.id == id || this.id.trim().isEmpty ? '$id-question' : this.id,
      question: question.text.trim().isEmpty
          ? 'Untitled question'
          : question.text.trim(),
      options: nextOptions,
      optionIds: [
        for (var index = 0; index < nextOptions.length; index++)
          if (index < optionIds.length && optionIds[index].trim().isNotEmpty)
            optionIds[index]
          else
            '$id-question-option-${index + 1}',
      ],
      correctIndex: correctIndex.clamp(0, nextOptions.length - 1),
      hint: hint.text.trim(),
      explanations: {
        for (var index = 0; index < explanations.length; index++)
          if (explanations[index].text.trim().isNotEmpty)
            index: explanations[index].text.trim(),
      },
    );
  }

  void dispose() {
    question.dispose();
    for (final controller in options) {
      controller.dispose();
    }
    hint.dispose();
    for (final controller in explanations) {
      controller.dispose();
    }
  }
}

class _QuizPanel extends StatelessWidget {
  const _QuizPanel({required this.blocks, this.onEdit});

  final List<LessonBlock> blocks;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(40, 30, 40, 40),
      decoration: BoxDecoration(
        color: KaiweColors.cream,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0xFFE1E1E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Quiz',
              style: KaiweLessonTypography.section.copyWith(
                height: 1,
                color: KaiweColors.ink,
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 723),
              child: Column(
                children: [
                  for (var index = 0; index < blocks.length; index++)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: index == 0
                            ? null
                            : const Border(
                                top: BorderSide(color: Color(0xFFD4D4D4)),
                              ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 50),
                        child: _QuestionBlock(
                          number: index + 1,
                          question: blocks[index].question!,
                          onEdit: onEdit,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionBlock extends StatelessWidget {
  const _QuestionBlock({
    required this.number,
    required this.question,
    this.onEdit,
  });

  final int number;
  final QuestionBlock question;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: KaiweColors.ink.withValues(alpha: .9),
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: Text(
              '$number',
              style: KaiweLessonTypography.body.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                height: 1,
              ),
            ),
          ),
          SizedBox(width: constraints.maxWidth >= 601 ? 96 : 12),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 475),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: KaiweLessonTypography.gap,
                children: [
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: Row(
                          spacing: 10,
                          children: [
                            Flexible(
                              child: KaiweCourseText(
                                question.question,
                                inlineOnly: true,
                                style: KaiweLessonTypography.subheading
                                    .copyWith(
                                      height: 1,
                                      color: KaiweColors.ink,
                                    ),
                              ),
                            ),
                            if (onEdit != null)
                              GestureDetector(
                                onTap: onEdit,
                                child: Semantics(
                                  button: true,
                                  label: 'Edit quiz in lesson',
                                  child: SvgPicture.asset(
                                    KaiweAssets.editPen,
                                    width: 11,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(
                        width: 13.5,
                        height: 17,
                        child: FittedBox(child: Icon(Icons.auto_awesome)),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var index = 0;
                        index < question.options.length;
                        index++
                      ) ...[
                        if (index > 0)
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: Color(0xFFE1E1E1),
                          ),
                        _AnswerOption(
                          letter: String.fromCharCode(65 + index),
                          text: question.options[index],
                          selected: index == question.correctIndex,
                          description: question.explanations[index],
                        ),
                      ],
                    ],
                  ),
                  if (question.hint.trim().isNotEmpty)
                    _HintSection(text: question.hint),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LessonBlockView extends StatelessWidget {
  const _LessonBlockView({required this.block});

  final LessonBlock block;

  @override
  Widget build(BuildContext context) {
    return switch (block.type) {
      LessonBlockType.textInput ||
      LessonBlockType.audioResponse ||
      LessonBlockType.imageResponse => _ResponsePrompt(block: block),
      _ => KaiweLessonContent(block: block),
    };
  }
}

class _ResponsePrompt extends StatelessWidget {
  const _ResponsePrompt({required this.block});

  final LessonBlock block;

  @override
  Widget build(BuildContext context) {
    final icon = switch (block.type) {
      LessonBlockType.audioResponse => Icons.mic,
      LessonBlockType.imageResponse => Icons.camera_alt_outlined,
      _ => Icons.short_text,
    };
    return Container(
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
            child: KaiweCourseText(
              block.prompt ?? 'Respond in your own words.',
            ),
          ),
        ],
      ),
    );
  }
}

class _AnswerOption extends StatelessWidget {
  const _AnswerOption({
    required this.letter,
    required this.text,
    required this.selected,
    this.description,
  });

  final String letter;
  final String text;
  final bool selected;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
            15,
            15,
            15,
            selected || (description?.trim().isEmpty ?? true) ? 15 : 0,
          ),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            spacing: 20,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? const Color(0xFF45AC64).withValues(alpha: .9)
                      : null,
                  border: selected ? null : Border.all(color: KaiweColors.ink),
                ),
                child: Text(
                  letter,
                  style: KaiweLessonTypography.body.copyWith(
                    height: 1,
                    color: selected ? Colors.white : KaiweColors.ink,
                  ),
                ),
              ),
              Expanded(
                child: KaiweCourseText(
                  text,
                  style: KaiweLessonTypography.body.copyWith(
                    height: selected ? 1.2 : 2.1,
                    fontWeight: FontWeight.w500,
                    color: selected ? const Color(0xFF197836) : KaiweColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (description case final explanation?
            when explanation.trim().isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(63, selected ? 15 : 0, 30, 15),
            child: KaiweCourseText(
              explanation,
              style: _previewExplanationStyle,
            ),
          ),
      ],
    );
  }
}

const _previewExplanationStyle = TextStyle(
  fontFamily: 'DM Sans',
  fontSize: 13,
  letterSpacing: -.26,
  color: Color(0xFF404040),
  height: 1.4,
);
