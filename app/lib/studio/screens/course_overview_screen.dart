import '../models/studio_course.dart';
import 'draft_editor_screen.dart' show DraftEditorScreen;

class CourseOverviewScreen extends DraftEditorScreen {
  CourseOverviewScreen({required super.package, super.key})
    : super(
        course: StudioCourse.fromLearnPackage(package),
        initialEditMode: false,
      );
}
