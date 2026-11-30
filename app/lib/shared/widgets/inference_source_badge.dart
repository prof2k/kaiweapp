import 'package:flutter/material.dart';

import '../../ai/inference/inference_client.dart';
import '../../app/theme/kaiwe_colors.dart';

class InferenceSourceBadge extends StatelessWidget {
  const InferenceSourceBadge({required this.route, super.key});

  final InferenceRoute route;

  @override
  Widget build(BuildContext context) {
    final cloud = route == InferenceRoute.firebaseAI;
    final color = cloud ? KaiweColors.blue : KaiweColors.deepGreen;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cloud ? KaiweColors.blueSoft : KaiweColors.greenSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .24)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          route.label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
