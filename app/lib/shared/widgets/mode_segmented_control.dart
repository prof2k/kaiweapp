part of 'course_hero_header.dart';

class ModeSegmentedControl extends StatefulWidget {
  const ModeSegmentedControl({
    required this.editMode,
    required this.onChanged,
    required this.selectedForeground,
    super.key,
  });

  final bool editMode;
  final ValueChanged<bool> onChanged;
  final Color selectedForeground;

  @override
  State<ModeSegmentedControl> createState() => _ModeSegmentedControlState();
}

class _ModeSegmentedControlState extends State<ModeSegmentedControl>
    with SingleTickerProviderStateMixin {
  static const _pillAnimationDuration = Duration(milliseconds: 360);

  final _previewKey = GlobalKey();
  final _editKey = GlobalKey();
  Size _previewSize = Size.zero;
  Size _editSize = Size.zero;
  late final AnimationController _pillController;
  Animation<Rect?>? _pillAnimation;
  Rect _pillRect = Rect.zero;

  @override
  void initState() {
    super.initState();
    _pillController = AnimationController(
      vsync: this,
      duration: _pillAnimationDuration,
    )..addListener(_syncPillAnimation);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureItems());
  }

  @override
  void didUpdateWidget(covariant ModeSegmentedControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editMode != oldWidget.editMode) {
      _animatePillTo(widget.editMode);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureItems());
  }

  @override
  void dispose() {
    _pillController
      ..removeListener(_syncPillAnimation)
      ..dispose();
    super.dispose();
  }

  void _measureItems() {
    if (!mounted) return;
    final previewSize = _sizeFor(_previewKey);
    final editSize = _sizeFor(_editKey);
    if (previewSize == _previewSize && editSize == _editSize) return;

    setState(() {
      _previewSize = previewSize;
      _editSize = editSize;
      if (!_pillController.isAnimating) {
        _pillRect = _rectFor(widget.editMode);
      }
    });
  }

  Size _sizeFor(GlobalKey key) {
    final renderBox = key.currentContext?.findRenderObject() as RenderBox?;
    return renderBox?.size ?? Size.zero;
  }

  @override
  Widget build(BuildContext context) {
    const inset = 3.0;
    final measured = _previewSize != Size.zero && _editSize != Size.zero;

    return Container(
      padding: const EdgeInsets.all(inset),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (measured)
            Positioned(
              left: _pillRect.left,
              top: 0,
              width: _pillRect.width,
              height: _pillRect.height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ModeItem(
                key: _previewKey,
                label: 'Preview',
                asset: KaiweAssets.eye,
                selected: !widget.editMode,
                selectedForeground: widget.selectedForeground,
                onTap: () => _setMode(false),
              ),
              _ModeItem(
                key: _editKey,
                label: 'Edit',
                asset: KaiweAssets.editPen,
                selected: widget.editMode,
                selectedForeground: widget.selectedForeground,
                onTap: () => _setMode(true),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _setMode(bool editMode) {
    if (editMode == widget.editMode) return;
    widget.onChanged(editMode);
  }

  void _animatePillTo(bool editMode) {
    final target = _rectFor(editMode);
    _pillAnimation = RectTween(begin: _pillRect, end: target).animate(
      CurvedAnimation(parent: _pillController, curve: Curves.easeOutCubic),
    );
    _pillController.forward(from: 0);
  }

  void _syncPillAnimation() {
    final value = _pillAnimation?.value;
    if (value == null) return;
    setState(() => _pillRect = value);
  }

  Rect _rectFor(bool editMode) {
    final targetSize = editMode ? _editSize : _previewSize;
    final width = targetSize.width > 0 ? targetSize.width : _pillRect.width;
    final height = targetSize.height > 0 ? targetSize.height : _pillRect.height;
    final left = editMode ? _previewSize.width : 0.0;
    return Rect.fromLTWH(left, 0, width, height);
  }
}

class _ModeItem extends StatefulWidget {
  const _ModeItem({
    required this.label,
    required this.asset,
    required this.selected,
    required this.selectedForeground,
    required this.onTap,
    super.key,
  });

  final String label;
  final String asset;
  final bool selected;
  final Color selectedForeground;
  final VoidCallback onTap;

  @override
  State<_ModeItem> createState() => _ModeItemState();
}

class _ModeItemState extends State<_ModeItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final focusColor = widget.selected
        ? widget.selectedForeground
        : Colors.white;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: widget.label,
      button: true,
      enabled: true,
      selected: widget.selected,
      focusable: true,
      focused: _focused,
      onTap: widget.onTap,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (focused) => setState(() => _focused = focused),
          excludeFromSemantics: true,
          borderRadius: BorderRadius.circular(22),
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashColor: Colors.transparent,
          focusColor: Colors.transparent,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.label,
                      style: TextStyle(
                        color: widget.selected
                            ? widget.selectedForeground
                            : Colors.white,
                        fontSize: 14,
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 10),
                    SvgPicture.asset(
                      widget.asset,
                      width: 10,
                      height: 10,
                      colorFilter: ColorFilter.mode(
                        widget.selected
                            ? widget.selectedForeground
                            : Colors.white,
                        BlendMode.srcIn,
                      ),
                    ),
                  ],
                ),
              ),
              if (_focused)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      key: ValueKey('mode-focus:${widget.label}'),
                      decoration: BoxDecoration(
                        border: Border.all(color: focusColor, width: 2),
                        borderRadius: BorderRadius.circular(22),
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
