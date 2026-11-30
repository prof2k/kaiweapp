import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

class FyreMark extends StatelessWidget {
  const FyreMark({super.key, this.working = false});

  final bool working;

  @override
  Widget build(BuildContext context) {
    final animate = working && !MediaQuery.disableAnimationsOf(context);
    return Lottie.asset(
      'assets/animations/fyre.json',
      key: ValueKey(animate),
      animate: animate,
      repeat: animate,
      width: 30,
      height: 30,
      frameBuilder: (context, child, composition) => composition == null
          ? const Icon(Icons.local_fire_department_outlined, size: 30)
          : child,
    );
  }
}
