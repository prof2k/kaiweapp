import 'package:flutter/material.dart';

import '../../app/theme/kaiwe_colors.dart';

class KaiweGridBackground extends StatelessWidget {
  const KaiweGridBackground({
    required this.color,
    this.height,
    this.child,
    super.key,
  });

  final Color color;
  final double? height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final content = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: color),
        CustomPaint(
          painter: _KaiweGridPainter(
            lineColor: color.computeLuminance() < .35
                ? Colors.white
                : Colors.black,
            opacityScale: color == KaiweColors.yellow ? .38 : .30,
          ),
        ),
        ?child,
      ],
    );

    if (height == null) {
      return content;
    }

    return SizedBox(height: height, width: double.infinity, child: content);
  }
}

class _KaiweGridPainter extends CustomPainter {
  const _KaiweGridPainter({
    required this.lineColor,
    required this.opacityScale,
  });

  final Color lineColor;
  final double opacityScale;

  static const _cellSize = 50.0;
  static const _majorLineEvery = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final minorPaint = Paint()
      ..color = lineColor.withValues(alpha: .15 * .45 * opacityScale)
      ..strokeWidth = 1;
    final majorPaint = Paint()
      ..color = lineColor.withValues(alpha: .15 * opacityScale)
      ..strokeWidth = 1;

    final columnCount = (size.width / _cellSize).ceil();
    for (var column = 0; column <= columnCount; column++) {
      final x = column * _cellSize;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        column % _majorLineEvery == 1 ? majorPaint : minorPaint,
      );
    }

    final rowCount = (size.height / _cellSize).ceil();
    for (var row = 0; row <= rowCount; row++) {
      final y = row * _cellSize;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        row % _majorLineEvery == 1 ? majorPaint : minorPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _KaiweGridPainter oldDelegate) {
    return opacityScale != oldDelegate.opacityScale ||
        lineColor != oldDelegate.lineColor;
  }
}
