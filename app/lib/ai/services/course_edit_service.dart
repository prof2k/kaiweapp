import '../../domain/models/ai_edit_action.dart';
import '../../domain/models/gemma_edit.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/services/ai_context_builder.dart';
import '../inference/inference_client.dart';
import '../inference/inference_router.dart';
import 'gemma_edit_controller.dart';

class CourseEditResult {
  const CourseEditResult({
    required this.response,
    required this.route,
    this.mode = 'fallback_json',
  });

  final GemmaEditResponse response;
  final InferenceRoute route;
  final String mode;

  AiEditAction get action => response.actions.isEmpty
      ? const AiEditAction(type: AiEditActionType.noAction)
      : response.actions.first;
}

class CourseEditService {
  CourseEditService({
    required InferenceRouter router,
    AiContextBuilder contextBuilder = const AiContextBuilder(),
    GemmaEditController? controller,
  }) : _controller =
           controller ??
           GemmaEditController(router: router, contextBuilder: contextBuilder);

  final GemmaEditController _controller;

  Future<CourseEditResult> edit({
    required LearnPackage package,
    required String instruction,
    GemmaEditTarget? target,
    String? audioAssetPath,
  }) async {
    final result = await _controller.edit(
      package: package,
      instruction: instruction,
      target: target,
      audioAssetPath: audioAssetPath,
    );
    return CourseEditResult(
      response: result.response,
      route: result.route,
      mode: result.mode,
    );
  }
}
