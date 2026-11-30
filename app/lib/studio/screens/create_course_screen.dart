import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/kaiwe_services.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/course_draft.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/models/mastery_rule.dart';
import '../../domain/services/learn_document.dart';
import '../../shared/kaiwe_identifiers.dart';
import '../../shared/kaiwe_assets.dart';
import '../../shared/course_icons/course_icon_selector.dart';
import '../../shared/widgets/kaiwe_grid_background.dart';
import '../../shared/widgets/kaiwe_header.dart';
import '../models/studio_course.dart';
import 'draft_editor_screen.dart' show DraftEditorScreen;

class CreateCourseScreen extends StatefulWidget {
  const CreateCourseScreen({super.key});

  @override
  State<CreateCourseScreen> createState() => _CreateCourseScreenState();
}

class _SubjectOption {
  const _SubjectOption(this.label);

  final String label;
}

class _CreateCourseScreenState extends State<CreateCourseScreen> {
  final TextEditingController _titleController = TextEditingController();

  String _subject = 'English Studies';
  String _grade = 'Primary 1';
  String _curriculum = 'NERDC (Nigeria)';
  bool _creating = false;

  static const _primaryLowerSubjects = [
    _SubjectOption('English Studies'),
    _SubjectOption('Mathematics'),
    _SubjectOption('Basic Science and Technology'),
    _SubjectOption('Hausa Language'),
    _SubjectOption('Igbo Language'),
    _SubjectOption('Yoruba Language'),
    _SubjectOption('Nigerian History'),
    _SubjectOption('Social and Citizenship Studies'),
    _SubjectOption('Cultural and Creative Arts (CCA)'),
    _SubjectOption('Physical and Health Education'),
    _SubjectOption('Christian Religious Studies (CRS)'),
    _SubjectOption('Islamic Studies (IS)'),
    _SubjectOption('National Values'),
    _SubjectOption('Basic Digital Literacy'),
    _SubjectOption('Arabic Language'),
  ];

  static const _primaryUpperSubjects = [
    _SubjectOption('English Studies'),
    _SubjectOption('Mathematics'),
    _SubjectOption('Basic Science and Technology'),
    _SubjectOption('Hausa Language'),
    _SubjectOption('Igbo Language'),
    _SubjectOption('Yoruba Language'),
    _SubjectOption('Nigerian History'),
    _SubjectOption('Social and Citizenship Studies'),
    _SubjectOption('Cultural and Creative Arts (CCA)'),
    _SubjectOption('Physical and Health Education'),
    _SubjectOption('Christian Religious Studies (CRS)'),
    _SubjectOption('Islamic Studies (IS)'),
    _SubjectOption('National Values'),
    _SubjectOption('Basic Digital Literacy'),
    _SubjectOption('Computer Studies'),
    _SubjectOption('Agriculture'),
    _SubjectOption('Home Economics'),
    _SubjectOption('French Language'),
    _SubjectOption('Arabic Language'),
  ];

  static const _juniorSecondarySubjects = [
    _SubjectOption('English Studies'),
    _SubjectOption('Mathematics'),
    _SubjectOption('Digital Technologies'),
    _SubjectOption('Basic Science'),
    _SubjectOption('Intermediate Science'),
    _SubjectOption('Physical and Health Education'),
    _SubjectOption('Nigerian History'),
    _SubjectOption('Social and Citizenship Studies'),
    _SubjectOption('Cultural and Creative Arts (CCA)'),
    _SubjectOption('Christian Religious Studies (CRS)'),
    _SubjectOption('Islamic Studies (IS)'),
    _SubjectOption('Hausa Language'),
    _SubjectOption('Igbo Language'),
    _SubjectOption('Yoruba Language'),
    _SubjectOption('French'),
    _SubjectOption('Arabic Language'),
    _SubjectOption('Solar Photovoltaic Installation and Maintenance'),
    _SubjectOption('Fashion Design and Garment Making'),
    _SubjectOption('Livestock Farming'),
    _SubjectOption('Beauty and Cosmetology'),
    _SubjectOption('Computer Hardware and GSM Repairs'),
    _SubjectOption('Horticulture and Crop Production'),
  ];

  static const _seniorSecondarySubjects = [
    _SubjectOption('English Language'),
    _SubjectOption('General Mathematics'),
    _SubjectOption('Digital Technologies'),
    _SubjectOption('Citizenship and Heritage Studies'),
    _SubjectOption('Biology'),
    _SubjectOption('Chemistry'),
    _SubjectOption('Physics'),
    _SubjectOption('Agricultural Science'),
    _SubjectOption('Further Mathematics'),
    _SubjectOption('Physical Education'),
    _SubjectOption('Health Education'),
    _SubjectOption('Foods and Nutrition'),
    _SubjectOption('Geography'),
    _SubjectOption('Technical Drawing'),
    _SubjectOption('Nigerian History'),
    _SubjectOption('Government'),
    _SubjectOption('Christian Religious Studies (CRS)'),
    _SubjectOption('Islamic Studies'),
    _SubjectOption('Hausa Language'),
    _SubjectOption('Igbo Language'),
    _SubjectOption('Yoruba Language'),
    _SubjectOption('Literature in English'),
    _SubjectOption('French'),
    _SubjectOption('Arabic'),
    _SubjectOption('Visual Arts'),
    _SubjectOption('Music'),
    _SubjectOption('Home Management'),
    _SubjectOption('Catering Craft'),
    _SubjectOption('Financial Accounting'),
    _SubjectOption('Commerce'),
    _SubjectOption('Marketing'),
    _SubjectOption('Economics'),
    _SubjectOption('Solar Photovoltaic Installation and Maintenance'),
    _SubjectOption('Fashion Design and Garment Making'),
    _SubjectOption('Livestock Farming'),
    _SubjectOption('Beauty and Cosmetology'),
    _SubjectOption('Computer Hardware and GSM Repairs'),
    _SubjectOption('Horticulture and Crop Production'),
  ];

  static const _grades = [
    'Primary 1',
    'Primary 2',
    'Primary 3',
    'Primary 4',
    'Primary 5',
    'Primary 6',
    'JSS 1',
    'JSS 2',
    'JSS 3',
    'SS 1',
    'SS 2',
    'SS 3',
  ];

  static const _curricula = [
    'NERDC (Nigeria)',
    'UBE Basic Education',
    'Lagos State Unified Scheme',
    'UNICEF Foundational Literacy',
    'Cambridge Primary',
    'Ghana NaCCA',
    'Kenya CBC',
    'Custom School Curriculum',
  ];

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subjectOptions = _subjectsForGrade(_grade);
    final VoidCallback? createCourse = _creating ? null : _createCourse;

    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              KaiweGridBackground(
                color: KaiweColors.yellow,
                height: 255,
                child: Stack(
                  children: [
                    const KaiweHeader(mode: KaiweMode.studio),
                    Positioned.fill(
                      top: 144,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          const contentWidth = 538.0;
                          const cancelWidth = 92.0;
                          const cancelGap = 36.0;
                          final contentLeft =
                              (constraints.maxWidth - contentWidth) / 2;
                          final cancelLeft =
                              contentLeft - cancelWidth - cancelGap;

                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: contentLeft,
                                top: 0,
                                width: contentWidth,
                                child: const Text(
                                  'Create Course',
                                  style: TextStyle(fontSize: 20, height: 1),
                                ),
                              ),
                              Positioned(
                                left: cancelLeft.clamp(50.0, double.infinity),
                                top: -5,
                                child: Material(
                                  color: KaiweColors.red,
                                  borderRadius: BorderRadius.circular(18),
                                  child: InkWell(
                                    onTap: () => Navigator.of(context).pop(),
                                    borderRadius: BorderRadius.circular(18),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            'Cancel',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              height: 1,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          SvgPicture.asset(
                                            KaiweAssets.close,
                                            width: 10,
                                            height: 10,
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
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: Container(color: KaiweColors.paper)),
            ],
          ),
          Positioned.fill(
            top: 318,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 80),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 538),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Label('COURSE TITLE'),
                      _LargeUnderlineField(controller: _titleController),
                      const SizedBox(height: 58),
                      Row(
                        children: [
                          Expanded(
                            child: _SelectField(
                              label: 'GRADE (LEVEL)',
                              value: _grade,
                              options: _grades,
                              onChanged: (value) {
                                if (value == null) return;
                                _setGrade(value);
                              },
                            ),
                          ),
                          const SizedBox(width: 28),
                          Expanded(
                            child: _SearchSelectField(
                              label: 'SUBJECT',
                              value: _subject,
                              options: subjectOptions,
                              onChanged: (value) =>
                                  setState(() => _subject = value),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 58),
                      SizedBox(
                        width: 293,
                        child: _SelectField(
                          label: 'CURRICULUM',
                          value: _curriculum,
                          options: _curricula,
                          onChanged: (value) {
                            if (value == null) return;
                            setState(() => _curriculum = value);
                          },
                        ),
                      ),
                      const SizedBox(height: 52),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Semantics(
                          label: 'Create and open course',
                          button: true,
                          enabled: createCourse != null,
                          onTap: createCourse,
                          child: Tooltip(
                            message: 'Create and open course',
                            excludeFromSemantics: true,
                            child: Material(
                              color: KaiweColors.yellowBright,
                              borderRadius: BorderRadius.circular(20),
                              child: InkWell(
                                onTap: createCourse,
                                excludeFromSemantics: true,
                                borderRadius: BorderRadius.circular(20),
                                child: SizedBox(
                                  width: 64,
                                  height: 64,
                                  child: _creating
                                      ? const Padding(
                                          padding: EdgeInsets.all(19),
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: KaiweColors.ink,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.arrow_forward,
                                          size: 30,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createCourse() async {
    setState(() => _creating = true);
    final services = KaiweScope.of(context);
    final title = _titleController.text.trim();
    try {
      final package = _emptyDraftPackage(
        title: title.isEmpty ? 'Untitled Course' : title,
        subject: _subject,
        grade: _grade,
        curriculum: _curriculum,
      );
      await services.repository.addPackage(package);
      if (!mounted) return;
      setState(() => _creating = false);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => DraftEditorScreen(
            course: StudioCourse.fromLearnPackage(package),
            package: package,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString()), showCloseIcon: true),
      );
    }
  }

  List<_SubjectOption> _subjectsForGrade(String grade) {
    if (grade.startsWith('SS')) {
      return _seniorSecondarySubjects;
    }
    if (grade.startsWith('JSS')) {
      return _juniorSecondarySubjects;
    }
    if (grade == 'Primary 1' || grade == 'Primary 2' || grade == 'Primary 3') {
      return _primaryLowerSubjects;
    }
    return _primaryUpperSubjects;
  }

  void _setGrade(String grade) {
    final nextSubjects = _subjectsForGrade(grade);
    setState(() {
      _grade = grade;
      if (!nextSubjects.any((subject) => subject.label == _subject)) {
        _subject = nextSubjects.first.label;
      }
    });
  }

  LearnPackage _emptyDraftPackage({
    required String title,
    required String subject,
    required String grade,
    required String curriculum,
  }) {
    final courseId = KaiweIdentifiers.generate();
    final package = LearnDocument.fromPackage(
      LearnPackage(
        manifest: LearnManifest(
          packageId: courseId,
          version: '1.0.0',
          entrypoint: 'course.json',
          createdBy: 'Kaiwe Studio',
          assets: const [],
        ),
        course: CourseDraft(
          id: courseId,
          title: title,
          subject: subject,
          grade: grade,
          curriculum: curriculum,
          language: 'English',
          overview:
              'No generated lesson notes yet. Use Review Notes to ask Fyre to build the course.',
          objectives: const [],
          lessons: const [],
          masteryRule: const MasteryRule(
            threshold: 0.8,
            requiredCorrectAnswers: 1,
          ),
          tutorGoals: const [],
        ),
      ),
    ).toLearnPackage();
    return CourseIconSelector.applyAutomaticSelection(package);
  }
}

class _Label extends StatelessWidget {
  const _Label(this.value);

  final String value;

  @override
  Widget build(BuildContext context) {
    return Text(
      value,
      style: const TextStyle(
        color: KaiweColors.mutedInk,
        fontSize: 13,
        letterSpacing: 8,
      ),
    );
  }
}

class _LargeUnderlineField extends StatelessWidget {
  const _LargeUnderlineField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 16),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFF5D5D5D), width: 1.5),
        ),
      ),
      child: TextField(
        controller: controller,
        cursorColor: KaiweColors.green,
        style: const TextStyle(fontSize: 47, height: 1),
        decoration: const InputDecoration(
          hintText: 'Course title',
          hintStyle: TextStyle(color: Color(0xFFB7B0A4)),
          isDense: true,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
        ),
      ),
    );
  }
}

class _SearchSelectField extends StatelessWidget {
  const _SearchSelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<_SubjectOption> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        const SizedBox(height: 25),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () async {
              final selected = await showDialog<String>(
                context: context,
                builder: (_) =>
                    _SubjectPickerDialog(value: value, options: options),
              );
              if (selected != null) onChanged(selected);
            },
            child: Container(
              padding: const EdgeInsets.only(bottom: 14),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Color(0xFF5D5D5D), width: 1.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: KaiweColors.ink,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SvgPicture.asset(KaiweAssets.caretDown, width: 14),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SubjectPickerDialog extends StatefulWidget {
  const _SubjectPickerDialog({required this.value, required this.options});

  final String value;
  final List<_SubjectOption> options;

  @override
  State<_SubjectPickerDialog> createState() => _SubjectPickerDialogState();
}

class _SubjectPickerDialogState extends State<_SubjectPickerDialog> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = [
      for (final option in widget.options)
        if (_matches(option)) option,
    ];
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
        child: Material(
          color: KaiweColors.paper,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 20, 18),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Choose subject',
                        style: TextStyle(
                          color: KaiweColors.ink,
                          fontSize: 24,
                          height: 1,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  onChanged: (value) =>
                      setState(() => _query = value.toLowerCase().trim()),
                  decoration: InputDecoration(
                    hintText: 'Search subjects',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 32),
                  children: _subjectTiles(options),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _matches(_SubjectOption option) {
    if (_query.isEmpty) return true;
    return option.label.toLowerCase().contains(_query);
  }

  List<Widget> _subjectTiles(List<_SubjectOption> options) {
    if (options.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 42),
          child: Center(
            child: Text(
              'No matching subjects',
              style: TextStyle(color: KaiweColors.projectStone, fontSize: 16),
            ),
          ),
        ),
      ];
    }

    final children = <Widget>[];
    for (var index = 0; index < options.length; index += 1) {
      final option = options[index];
      if (index > 0) children.add(const SizedBox(height: 12));
      children.add(
        _SubjectOptionTile(
          option: option,
          selected: option.label == widget.value,
          onTap: () => Navigator.of(context).pop(option.label),
        ),
      );
    }
    return children;
  }
}

class _SubjectOptionTile extends StatelessWidget {
  const _SubjectOptionTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _SubjectOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFFFF1BF) : Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('subject:${option.label}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  option.label,
                  style: const TextStyle(
                    color: KaiweColors.ink,
                    fontSize: 16,
                    height: 1.2,
                  ),
                ),
              ),
              if (selected) const Icon(Icons.check, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label),
        const SizedBox(height: 25),
        Container(
          padding: const EdgeInsets.only(bottom: 10),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Color(0xFF5D5D5D), width: 1.5),
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              dropdownColor: KaiweColors.paper,
              borderRadius: BorderRadius.circular(12),
              icon: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: SvgPicture.asset(KaiweAssets.caretDown, width: 14),
              ),
              style: const TextStyle(color: KaiweColors.ink, fontSize: 16),
              selectedItemBuilder: (context) {
                return options.map((option) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      option,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList();
              },
              items: [
                for (final option in options)
                  DropdownMenuItem<String>(
                    value: option,
                    child: Text(option, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
