import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme/kaiwe_colors.dart';
import 'course_icon_catalog.dart';

class CourseIconPicker extends StatefulWidget {
  const CourseIconPicker({
    required this.selectedIconId,
    required this.onSelected,
    super.key,
  });

  final String? selectedIconId;
  final ValueChanged<CourseIconData> onSelected;

  @override
  State<CourseIconPicker> createState() => _CourseIconPickerState();
}

class _CourseIconPickerState extends State<CourseIconPicker> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected =
        CourseIconCatalog.byId(widget.selectedIconId) ??
        CourseIconCatalog.icons.first;
    final groups = _filteredGroups();
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 740),
        child: Material(
          color: KaiweColors.paper,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 20, 18),
                child: Row(
                  children: [
                    Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        color: selected.darkAccentColor,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      alignment: Alignment.center,
                      child: SvgPicture.asset(selected.assetPath, height: 45),
                    ),
                    const SizedBox(width: 18),
                    const Expanded(
                      child: Text(
                        'Choose course icon',
                        style: TextStyle(
                          color: KaiweColors.ink,
                          fontSize: 24,
                          height: 1,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() {
                    _query = value.toLowerCase().trim();
                  }),
                  decoration: InputDecoration(
                    hintText: 'Search by subject, topic, or icon name',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                  children: [
                    for (final group in groups) ...[
                      _GroupHeading(group.label),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          for (final icon in group.icons)
                            _CourseIconTile(
                              icon: icon,
                              selected: icon.id == selected.id,
                              onTap: () {
                                widget.onSelected(icon);
                                Navigator.of(context).pop();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 30),
                    ],
                    if (groups.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 42),
                        child: Center(
                          child: Text(
                            'No matching icons',
                            style: TextStyle(
                              color: KaiweColors.projectStone,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_IconGroup> _filteredGroups() {
    final filtered = [
      for (final icon in CourseIconCatalog.icons)
        if (_matches(icon)) icon,
    ];
    final groups = <String, List<CourseIconData>>{};
    for (final icon in filtered) {
      final category = icon.categories.isEmpty ? 'general' : icon.categories[0];
      final label = _labelFor(category);
      groups.putIfAbsent(label, () => []).add(icon);
    }
    return [
      for (final entry in groups.entries)
        _IconGroup(label: entry.key, icons: entry.value),
    ];
  }

  bool _matches(CourseIconData icon) {
    if (_query.isEmpty) return true;
    final text = [
      icon.id,
      icon.filename,
      icon.sourcePack,
      ...icon.categories,
      ...icon.keywords,
    ].join(' ').toLowerCase();
    return text.contains(_query);
  }

  String _labelFor(String category) {
    return switch (category) {
      'math' => 'Mathematics',
      'science' => 'Science',
      'biology' => 'Biology',
      'geography' => 'Geography',
      'english' => 'English and Literature',
      'language' => 'Languages',
      'ict' => 'ICT and Computing',
      'agriculture' => 'Agriculture',
      'home_economics' => 'Home Economics',
      'arts' => 'Creative Arts',
      'business' => 'Business',
      'trade' => 'Trade and Vocational',
      'health' => 'Physical and Health',
      'technical' => 'Technical Studies',
      'history' => 'History and Heritage',
      'religion' => 'Religion and Values',
      'civic' => 'Civic and Social',
      'social' => 'Civic and Social',
      _ => 'General',
    };
  }
}

class _CourseIconTile extends StatelessWidget {
  const _CourseIconTile({
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final CourseIconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: icon.filename.replaceAll('.svg', ''),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('course-icon:${icon.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            width: 86,
            height: 86,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: selected
                  ? Border.all(color: KaiweColors.warmBrown, width: 2)
                  : Border.all(color: const Color(0xFFE9E1D1)),
            ),
            child: Center(child: SvgPicture.asset(icon.assetPath, height: 48)),
          ),
        ),
      ),
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 12,
        letterSpacing: 4,
        height: 1,
        color: KaiweColors.ink,
      ),
    );
  }
}

class _IconGroup {
  const _IconGroup({required this.label, required this.icons});

  final String label;
  final List<CourseIconData> icons;
}
