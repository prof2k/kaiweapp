import '../../domain/models/ai_edit_action.dart';
import '../../domain/models/ai_edit.dart';
import '../../domain/models/learn_package.dart';
import '../../domain/services/ai_context_builder.dart';
import '../inference/inference_client.dart';
import '../inference/inference_router.dart';
import 'ai_edit_controller.dart';

class CourseEditResult {
  const CourseEditResult({required this.response, required this.route});

  final KaiweAiEditResponse response;
  final InferenceRoute route;

  AiEditAction get action => response.actions.isEmpty
      ? const AiEditAction(type: AiEditActionType.noAction)
      : response.actions.first;
}

class CourseEditService {
  CourseEditService({
    required InferenceRouter router,
    AiContextBuilder contextBuilder = const AiContextBuilder(),
    KaiweAiEditController? controller,
  }) : _controller =
           controller ??
           KaiweAiEditController(
             router: router,
             contextBuilder: contextBuilder,
           );

  final KaiweAiEditController _controller;

  Future<CourseEditResult> edit({
    required LearnPackage package,
    required String instruction,
    KaiweAiEditTarget? target,
    String? audioAssetPath,
    InferenceCancellationToken? cancellationToken,
    List<KaiweAiEditTurn> recentTurns = const [],
    void Function(InferenceProgress)? onProgress,
  }) async {
    final result = await _controller.edit(
      package: package,
      instruction: instruction,
      target: target,
      audioAssetPath: audioAssetPath,
      cancellationToken: cancellationToken,
      recentTurns: recentTurns,
      onProgress: onProgress,
    );
    return CourseEditResult(response: result, route: result.route!);
  }
}
