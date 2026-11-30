import 'package:flutter/material.dart';

import '../../app/theme/kaiwe_colors.dart';
import 'kaiwe_buttons.dart';
import 'kaiwe_grid_background.dart';
import 'kaiwe_header.dart';

class KaiweCollapsiblePage extends StatelessWidget {
  const KaiweCollapsiblePage({
    required this.title,
    required this.subtitle,
    required this.body,
    this.action,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KaiweColors.paper,
      body: CustomScrollView(
        slivers: [
          SliverPersistentHeader(
            pinned: true,
            delegate: _KaiwePageHeaderDelegate(
              topInset: MediaQuery.paddingOf(context).top,
              title: title,
              subtitle: subtitle,
              action: action,
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              color: KaiweColors.paper,
              padding: const EdgeInsets.fromLTRB(50, 44, 50, 92),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: body,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KaiwePageHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _KaiwePageHeaderDelegate({
    required this.topInset,
    required this.title,
    required this.subtitle,
    this.action,
  });

  final double topInset;
  final String title;
  final String subtitle;
  final Widget? action;

  static const _maxExtent = 292.0;
  static const _minExtent = 150.0;
  static const _contentHorizontalPadding = 50.0;
  static const _maxContentWidth = 1180.0;
  static const _contentWidthFactor = .9;
  static const _backButtonSize = 31.0;

  @override
  double get maxExtent => _maxExtent + topInset;

  @override
  double get minExtent => _minExtent + topInset;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final progress = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final titleTop = topInset + _lerp(168, 103, progress);
    final titleSize = _lerp(42, 24, progress);
    final subtitleOpacity = (1 - progress * 1.6).clamp(0.0, 1.0);

    return KaiweGridBackground(
      color: KaiweColors.yellow,
      child: Stack(
        children: [
          const Positioned(left: 0, right: 0, top: 0, child: KaiweHeader()),
          Positioned.fill(
            top: titleTop,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final pageWidthWithoutPadding =
                    (constraints.maxWidth - _contentHorizontalPadding * 2)
                        .clamp(0.0, double.infinity);
                final contentWidth =
                    (pageWidthWithoutPadding * _contentWidthFactor).clamp(
                      0.0,
                      _maxContentWidth,
                    );
                final contentLeft =
                    _contentHorizontalPadding +
                    (pageWidthWithoutPadding - contentWidth) / 2;
                final backLeft = _contentHorizontalPadding.clamp(
                  0.0,
                  contentLeft - _backButtonSize,
                );

                return Stack(
                  children: [
                    Positioned(
                      left: backLeft,
                      top: 0,
                      child: KaiweRoundIconButton(
                        onTap: () => Navigator.of(context).maybePop(),
                        icon: Icons.arrow_back,
                        size: _backButtonSize,
                      ),
                    ),
                    Positioned(
                      left: contentLeft,
                      width: contentWidth,
                      top: 0,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: titleSize,
                                    height: 1.05,
                                  ),
                                ),
                                if (subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Opacity(
                                    opacity: subtitleOpacity,
                                    child: Text(
                                      subtitle,
                                      style: const TextStyle(
                                        color: KaiweColors.mutedInk,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (action != null) ...[
                            const SizedBox(width: 24),
                            action!,
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  double _lerp(double start, double end, double progress) {
    return start + (end - start) * progress;
  }

  @override
  bool shouldRebuild(covariant _KaiwePageHeaderDelegate oldDelegate) {
    return topInset != oldDelegate.topInset ||
        title != oldDelegate.title ||
        subtitle != oldDelegate.subtitle ||
        action != oldDelegate.action;
  }
}
