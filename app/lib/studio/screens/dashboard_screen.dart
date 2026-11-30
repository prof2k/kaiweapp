import 'package:flutter/material.dart';

import '../../app/kaiwe_services.dart';
import '../../app/theme/kaiwe_colors.dart';
import '../../domain/models/learn_package.dart';
import '../../shared/widgets/course_card.dart';
import '../../shared/widgets/kaiwe_grid_background.dart';
import '../../shared/widgets/kaiwe_header.dart';
import '../models/studio_course.dart';
import 'create_course_screen.dart';
import 'draft_editor_screen.dart' show DraftEditorScreen;

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = KaiweScope.of(context).repository;
    void openCreateCourse() {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const CreateCourseScreen()),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          Column(
            children: [
              const KaiweGridBackground(color: KaiweColors.yellow, height: 374),
              Expanded(child: Container(color: KaiweColors.paper)),
            ],
          ),
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: KaiweHeader(mode: KaiweMode.studio),
          ),
          Positioned.fill(
            top: 160,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(50, 0, 50, 96),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final dashboardWidth = (constraints.maxWidth * 0.9).clamp(
                    0.0,
                    1500.0,
                  );

                  return Center(
                    child: SizedBox(
                      width: dashboardWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedBuilder(
                            animation: repository,
                            builder: (context, _) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _DashboardCourseSection(
                                    title: 'Courses',
                                    packages: [
                                      ...repository.userPackages,
                                      ...repository.samplePackages,
                                    ],
                                    emptyText:
                                        'Create a course draft to begin building your own lesson pack.',
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            right: 102,
            bottom: 98,
            child: Semantics(
              label: 'Create course',
              button: true,
              enabled: true,
              onTap: openCreateCourse,
              child: Tooltip(
                message: 'Create course',
                excludeFromSemantics: true,
                child: Material(
                  color: KaiweColors.yellowBright,
                  shape: const CircleBorder(),
                  elevation: 10,
                  shadowColor: Colors.black.withValues(alpha: .25),
                  child: InkWell(
                    onTap: openCreateCourse,
                    excludeFromSemantics: true,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 72,
                      height: 72,
                      child: Center(child: Icon(Icons.add, size: 40)),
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

class _DashboardCourseSection extends StatelessWidget {
  const _DashboardCourseSection({
    required this.title,
    required this.packages,
    required this.emptyText,
  });

  final String title;
  final List<LearnPackage> packages;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 36, height: 1)),
        const SizedBox(height: 56),
        if (packages.isEmpty && emptyText.isNotEmpty)
          Text(
            emptyText,
            style: const TextStyle(color: KaiweColors.mutedInk, fontSize: 16),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 31.0;
              const maxCardSize = 320.0;
              const minCardSize = 230.0;
              final columns =
                  ((constraints.maxWidth + gap) / (minCardSize + gap))
                      .floor()
                      .clamp(1, 6);
              final cardSize =
                  ((constraints.maxWidth - gap * (columns - 1)) / columns)
                      .clamp(minCardSize, maxCardSize);

              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final package in packages)
                    SizedBox(
                      width: cardSize,
                      height: cardSize,
                      child: Builder(
                        builder: (context) {
                          final course = StudioCourse.fromLearnPackage(package);
                          return CourseCard(
                            course: course,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DraftEditorScreen(
                                    course: course,
                                    package: package,
                                    initialEditMode:
                                        course.status == CourseStatus.draft ||
                                        course.status == CourseStatus.sample,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}
