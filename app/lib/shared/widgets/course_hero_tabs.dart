part of 'course_hero_header.dart';

class CourseHeroTabs extends StatelessWidget {
  const CourseHeroTabs({
    required this.tabs,
    required this.activeTab,
    this.onTabSelected,
    super.key,
  });

  final List<CourseHeroTabData> tabs;
  final String activeTab;
  final ValueChanged<String>? onTabSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final tab in tabs)
            _HeroTab(
              id: tab.id,
              label: tab.label,
              icon: tab.icon,
              asset: tab.asset,
              selected: tab.id == activeTab,
              enabled: tab.enabled,
              completed: tab.completed,
              onTap: tab.enabled ? () => onTabSelected?.call(tab.id) : null,
            ),
        ],
      ),
    );
  }
}

class _HeroTab extends StatefulWidget {
  const _HeroTab({
    required this.label,
    required this.id,
    required this.enabled,
    required this.completed,
    this.icon,
    this.asset,
    this.onTap,
    this.selected = false,
  });

  final String label;
  final String id;
  final IconData? icon;
  final String? asset;
  final VoidCallback? onTap;
  final bool selected;
  final bool enabled;
  final bool completed;

  @override
  State<_HeroTab> createState() => _HeroTabState();
}

class _HeroTabState extends State<_HeroTab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.enabled && widget.onTap != null;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.label,
      button: true,
      enabled: interactive,
      selected: widget.selected,
      focusable: interactive,
      focused: interactive ? _focused : false,
      onTap: interactive ? widget.onTap : null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('hero-tab:${widget.id}'),
          onTap: interactive ? widget.onTap : null,
          onFocusChange: (focused) => setState(() => _focused = focused),
          excludeFromSemantics: true,
          focusColor: Colors.transparent,
          child: Stack(
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 104),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: widget.selected
                          ? Colors.white
                          : Colors.transparent,
                      width: 5,
                    ),
                  ),
                ),
                child: Opacity(
                  opacity: widget.enabled ? 1 : .42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        widget.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (widget.completed)
                        _HeroTabCheck(id: widget.id)
                      else if (widget.asset != null)
                        SvgPicture.asset(
                          widget.asset!,
                          width: 18,
                          height: 18,
                          colorFilter: const ColorFilter.mode(
                            Colors.white,
                            BlendMode.srcIn,
                          ),
                        )
                      else
                        Icon(widget.icon, color: Colors.white, size: 18),
                    ],
                  ),
                ),
              ),
              if (_focused)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      key: ValueKey('hero-tab-focus:${widget.id}'),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.white, width: 2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroTabCheck extends StatelessWidget {
  const _HeroTabCheck({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('hero-tab-complete:$id'),
      width: 22,
      height: 22,
      decoration: const BoxDecoration(
        color: Color(0xFF45AC64),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.check, color: Colors.white, size: 15),
    );
  }
}
