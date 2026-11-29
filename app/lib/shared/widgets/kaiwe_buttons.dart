import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme/kaiwe_colors.dart';

class KaiweRoundIconButton extends StatelessWidget {
  const KaiweRoundIconButton({
    required this.onTap,
    this.icon,
    this.asset,
    this.background = KaiweColors.white,
    this.foreground = KaiweColors.ink,
    this.size = 32,
    this.semanticLabel,
    this.tooltip,
    super.key,
  });

  final VoidCallback onTap;
  final IconData? icon;
  final String? asset;
  final Color background;
  final Color foreground;
  final double size;
  final String? semanticLabel;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final effectiveLabel =
        semanticLabel ?? (icon == Icons.arrow_back ? 'Back' : tooltip);
    final effectiveTooltip = tooltip ?? effectiveLabel;
    Widget button = Material(
      color: background,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: effectiveLabel != null,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: asset != null
                ? SvgPicture.asset(
                    asset!,
                    width: size * .42,
                    colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
                  )
                : Icon(icon, size: size * .56, color: foreground),
          ),
        ),
      ),
    );

    if (effectiveTooltip != null) {
      button = Tooltip(
        message: effectiveTooltip,
        excludeFromSemantics: true,
        child: button,
      );
    }
    if (effectiveLabel != null) {
      button = Semantics(
        label: effectiveLabel,
        button: true,
        enabled: true,
        onTap: onTap,
        child: button,
      );
    }
    return button;
  }
}

class KaiwePillButton extends StatelessWidget {
  const KaiwePillButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.asset,
    this.background = KaiweColors.yellowBright,
    this.foreground = KaiweColors.ink,
    this.horizontalPadding = 28,
    this.verticalPadding = 14,
    this.iconGap = 16,
    this.iconSize = 18,
    this.textStyle,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final String? asset;
  final Color background;
  final Color foreground;
  final double horizontalPadding;
  final double verticalPadding;
  final double iconGap;
  final double iconSize;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(999);

    return Material(
      color: background,
      borderRadius: borderRadius,
      child: InkWell(
        borderRadius: borderRadius,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: verticalPadding,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style:
                    textStyle ??
                    TextStyle(fontSize: 16, height: 1, color: foreground),
              ),
              if (asset != null || icon != null) ...[
                SizedBox(width: iconGap),
                asset != null
                    ? SvgPicture.asset(
                        asset!,
                        width: iconSize,
                        height: iconSize,
                        colorFilter: ColorFilter.mode(
                          foreground,
                          BlendMode.srcIn,
                        ),
                      )
                    : Icon(icon, color: foreground, size: iconSize + 4),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
