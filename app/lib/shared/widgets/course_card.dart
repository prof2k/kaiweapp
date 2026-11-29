import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme/kaiwe_colors.dart';
import '../../studio/models/studio_course.dart';
import '../kaiwe_assets.dart';

class CourseCard extends StatelessWidget {
  const CourseCard({required this.course, required this.onTap, super.key});

  final StudioCourse course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = (constraints.maxWidth / 270).clamp(.92, 1.18);
        final headerColor = _cardHeaderColor(course.color);
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(47 * scale),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: constraints.maxHeight * .45,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: headerColor),
                      Center(
                        child: SvgPicture.asset(
                          course.icon,
                          height: 86 * scale,
                        ),
                      ),
                      if (course.status != null)
                        Positioned(
                          top: 22 * scale,
                          right: 22 * scale,
                          child: _CourseCardStatusBadge(
                            status: course.status!,
                            scale: scale,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      22 * scale,
                      22 * scale,
                      22 * scale,
                      22 * scale,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.subject.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11 * scale,
                            letterSpacing: 6.5 * scale,
                            height: 1,
                          ),
                        ),
                        SizedBox(height: 17 * scale),
                        Text(
                          course.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 20 * scale, height: 1),
                        ),
                        SizedBox(height: 11 * scale),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                course.grade,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15.5 * scale),
                              ),
                            ),
                            if (course.updates != null) ...[
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 9 * scale,
                                ),
                                child: Text(
                                  '•',
                                  style: TextStyle(fontSize: 15 * scale),
                                ),
                              ),
                              SvgPicture.asset(
                                KaiweAssets.updateBell,
                                width: 14 * scale,
                              ),
                              SizedBox(width: 7 * scale),
                              Flexible(
                                child: Text(
                                  course.updates!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 15 * scale),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _cardHeaderColor(Color color) {
    final darkened = KaiweColors.darker(color, .11, minLightness: 0);
    final hsl = HSLColor.fromColor(darkened);
    return hsl
        .withSaturation(hsl.saturation.clamp(.62, .82).toDouble())
        .toColor();
  }
}

class _CourseCardStatusBadge extends StatelessWidget {
  const _CourseCardStatusBadge({required this.status, required this.scale});

  final CourseStatus status;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final (label, background, foreground, icon) = switch (status) {
      CourseStatus.draft => (
        'Draft',
        const Color(0xFFFFDD8F),
        const Color(0xFF724300),
        KaiweAssets.draft,
      ),
      CourseStatus.published => (
        'Published',
        const Color(0xFFB0F4C0),
        const Color(0xFF156E1D),
        KaiweAssets.published,
      ),
      CourseStatus.sample => (
        'Sample',
        const Color(0xFFE8D7FF),
        const Color(0xFF4B2B7D),
        KaiweAssets.published,
      ),
      CourseStatus.inProgress => (
        'In progress',
        const Color(0xFFEAF0FF),
        const Color(0xFF264C9D),
        KaiweAssets.eye,
      ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10 * scale,
        vertical: 8 * scale,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999 * scale),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 11 * scale,
              fontWeight: FontWeight.w500,
              height: 1,
            ),
          ),
          SizedBox(width: 7 * scale),
          SvgPicture.asset(
            icon,
            width: 12 * scale,
            colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
          ),
        ],
      ),
    );
  }
}
