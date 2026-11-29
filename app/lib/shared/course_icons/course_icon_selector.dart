import 'package:flutter/material.dart';

import '../../domain/models/course_draft.dart';
import '../../domain/models/learn_package.dart';
import 'course_icon_catalog.dart';

class CourseIconSelection {
  const CourseIconSelection({
    required this.id,
    required this.assetPath,
    required this.accentColor,
    required this.darkAccentColor,
    required this.manualOverride,
  });

  final String id;
  final String assetPath;
  final Color accentColor;
  final Color darkAccentColor;
  final bool manualOverride;
}

class CourseIconSelector {
  const CourseIconSelector._();

  static CourseIconSelection resolve(CourseDraft course) {
    final persisted = _persistedSelection(course);
    if (persisted != null && persisted.manualOverride) return persisted;
    return selectForCourse(course);
  }

  static CourseIconSelection selectForCourse(CourseDraft course) {
    final haystack = _metadataText(course);
    final topicText = _topicText(course);
    if (topicText.isEmpty) {
      return _fromIcon(_defaultIcon, manualOverride: false);
    }
    final directIcon = _directIconFor(topicText);
    if (directIcon != null) return _fromIcon(directIcon, manualOverride: false);
    final priorityCategories = _desiredCategories(
      _normalize('${course.title} ${course.subject}'),
    );
    final desiredCategories = _desiredCategories(haystack);
    final weightedTerms = _weightedTerms(haystack);

    CourseIconData? best;
    var bestScore = -1;
    for (final icon in CourseIconCatalog.icons) {
      var score = 0;
      for (final category in icon.categories) {
        if (priorityCategories.contains(category)) score += 42;
        if (desiredCategories.contains(category)) score += 18;
      }
      for (final keyword in icon.keywords) {
        final normalized = _normalize(keyword);
        if (normalized.isEmpty) continue;
        if (haystack.contains(normalized)) score += 9;
        for (final entry in weightedTerms.entries) {
          if (normalized == entry.key || normalized.contains(entry.key)) {
            score += entry.value;
          }
        }
      }
      if (score > bestScore) {
        best = icon;
        bestScore = score;
      }
    }

    best ??= _defaultIcon;
    return _fromIcon(best, manualOverride: false);
  }

  static LearnPackage applyAutomaticSelection(LearnPackage package) {
    if (package.course.iconManualOverride) return package;
    final selection = selectForCourse(package.course);
    return package.copyWith(
      course: applySelection(package.course, selection, manualOverride: false),
    );
  }

  static CourseDraft applySelection(
    CourseDraft course,
    CourseIconSelection selection, {
    required bool manualOverride,
  }) {
    return course.copyWith(
      iconId: selection.id,
      iconAssetPath: selection.assetPath,
      accentColorHex: _hexFromColor(selection.accentColor),
      darkAccentColorHex: _hexFromColor(selection.darkAccentColor),
      iconManualOverride: manualOverride,
    );
  }

  static CourseIconSelection fromIcon(
    CourseIconData icon, {
    required bool manualOverride,
  }) {
    return _fromIcon(icon, manualOverride: manualOverride);
  }

  static CourseIconSelection? _persistedSelection(CourseDraft course) {
    final icon = CourseIconCatalog.byId(course.iconId);
    if (icon != null) {
      return CourseIconSelection(
        id: icon.id,
        assetPath: course.iconAssetPath ?? icon.assetPath,
        accentColor: _displayAccentColorFor(
          icon,
          preferred: _colorFromHex(course.accentColorHex),
        ),
        darkAccentColor: _displayDarkColorFor(
          icon,
          preferred: _colorFromHex(course.darkAccentColorHex),
        ),
        manualOverride: course.iconManualOverride,
      );
    }
    final assetPath = course.iconAssetPath;
    if (assetPath == null || assetPath.trim().isEmpty) return null;
    return CourseIconSelection(
      id: course.iconId ?? assetPath,
      assetPath: assetPath,
      accentColor:
          _colorFromHex(course.accentColorHex) ??
          _displayAccentColorFor(_defaultIcon),
      darkAccentColor: _displayDarkFallback(
        _colorFromHex(course.darkAccentColorHex),
      ),
      manualOverride: course.iconManualOverride,
    );
  }

  static CourseIconSelection _fromIcon(
    CourseIconData icon, {
    required bool manualOverride,
  }) {
    return CourseIconSelection(
      id: icon.id,
      assetPath: icon.assetPath,
      accentColor: _displayAccentColorFor(icon),
      darkAccentColor: _displayDarkColorFor(icon),
      manualOverride: manualOverride,
    );
  }

  static Color _displayAccentColorFor(CourseIconData icon, {Color? preferred}) {
    final source = preferred ?? icon.accentColor;
    final hsl = HSLColor.fromColor(source);
    final saturation = hsl.saturation.clamp(.42, .88).toDouble();
    final lightness = hsl.lightness.clamp(.48, .68).toDouble();
    return hsl.withSaturation(saturation).withLightness(lightness).toColor();
  }

  static Color _displayDarkColorFor(CourseIconData icon, {Color? preferred}) {
    final raw = preferred ?? icon.darkAccentColor;
    final override = _displayColorById[icon.id];
    if (override != null) return _warmForYellow(override);
    if (!_isConfidentCardColor(raw)) {
      return _warmForYellow(_categoryColorFor(icon));
    }
    return _warmForYellow(raw);
  }

  static Color _displayDarkFallback(Color? preferred) {
    if (preferred == null) {
      return _warmForYellow(_displayColorById[_defaultIcon.id]!);
    }
    if (!_isConfidentCardColor(preferred)) {
      return _warmForYellow(_displayColorById[_defaultIcon.id]!);
    }
    return _warmForYellow(preferred);
  }

  static Color _categoryColorFor(CourseIconData icon) {
    for (final category in icon.categories) {
      final color = _displayColorByCategory[category];
      if (color != null) return color;
    }
    return _displayColorById[_defaultIcon.id]!;
  }

  static bool _isConfidentCardColor(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.saturation >= .28 &&
        hsl.lightness >= .16 &&
        hsl.lightness <= .48 &&
        color.computeLuminance() <= .23;
  }

  static Color _warmForYellow(Color color) {
    final hsl = HSLColor.fromColor(color);
    final saturation = hsl.saturation.clamp(.58, .72).toDouble();
    final lightness = hsl.lightness.clamp(.28, .40).toDouble();
    return hsl.withSaturation(saturation).withLightness(lightness).toColor();
  }

  static const _displayColorById = <String, Color>{
    'english_book': Color(0xFF4D4038),
    'english_dictionary': Color(0xFF3A5D82),
    'english_discussion': Color(0xFF6A1B2A),
    'english_language': Color(0xFF7A1746),
    'english_notebook': Color(0xFF4E536E),
    'english_pencil': Color(0xFF4D4038),
    'english_translation': Color(0xFF304376),
    'french_mandala': Color(0xFF65131D),
    'arabic_language': Color(0xFF385A74),
    'nigerian_language': Color(0xFF7A3F66),
    'math_abacus': Color(0xFF205A38),
    'math_algebra': Color(0xFF205A38),
    'math_calculator': Color(0xFF205A38),
    'math_fraction': Color(0xFF205A38),
    'math_geometry': Color(0xFF08708A),
    'geometry_angle': Color(0xFF2E5368),
    'geometry_compass': Color(0xFF263042),
    'primary_basic_science_tech': Color(0xFF245C3C),
    'science_atom': Color(0xFF2D7047),
    'science_chemistry': Color(0xFF7A2740),
    'science_flasks': Color(0xFF584036),
    'science_microscope': Color(0xFF2D4D79),
    'science_physics': Color(0xFF385D86),
    'biology_brain': Color(0xFF7A2740),
    'biology_cell': Color(0xFF8B3452),
    'biology_dna': Color(0xFF7C3D61),
    'geography_globe': Color(0xFF315B78),
    'geography_earth_globe': Color(0xFF5D4A3B),
    'geography_map_location': Color(0xFF8A3E3E),
    'geography_mountain': Color(0xFF56683F),
    'space_earth': Color(0xFF514A91),
    'weather_cloud': Color(0xFF2F647B),
    'weather_rainy': Color(0xFF386A93),
    'visual_arts': Color(0xFF6F4A9B),
    'creative_arts_crayon': Color(0xFF6F4A9B),
    'creative_arts_palette': Color(0xFF5E261E),
    'music_subject': Color(0xFF7B3E70),
    'social_globalization': Color(0xFF68499A),
    'citizenship_podium': Color(0xFF62303B),
    'civic_government': Color(0xFF62303B),
    'history_library': Color(0xFF54353D),
    'religion_open_book': Color(0xFF745122),
    'home_economics_cooking': Color(0xFF6F4A22),
    'home_economics_rolling_pin': Color(0xFF6F4A22),
    'home_economics_salad': Color(0xFF0F6F61),
    'home_management': Color(0xFF27784D),
    'foods_nutrition': Color(0xFF6F4A22),
    'catering_craft': Color(0xFF6F4A22),
    'business_economics': Color(0xFF24523D),
    'commerce_cart': Color(0xFF365C83),
    'financial_accounting': Color(0xFF74541D),
    'marketing_megaphone': Color(0xFF7C4A20),
    'ict_binary': Color(0xFF33476F),
    'ict_computing': Color(0xFF2C3D46),
    'ict_cpu': Color(0xFF66591D),
    'ict_monitor': Color(0xFF304376),
    'ict_programming': Color(0xFF745B11),
    'basic_technology': Color(0xFF2E6C72),
    'technical_drawing': Color(0xFF744424),
    'hardware_repairs': Color(0xFF236AA6),
    'solar_panel': Color(0xFF3F5B78),
    'trade_vocational': Color(0xFF57506F),
    'fashion_garment': Color(0xFF4E743F),
    'livestock_barn': Color(0xFF6C4A29),
    'agriculture_harvest': Color(0xFF6A4B2D),
    'agriculture_plants': Color(0xFF315F34),
    'agriculture_smart_farming': Color(0xFF315F34),
    'horticulture_greenhouse': Color(0xFF2F6A59),
    'beauty_cosmetology': Color(0xFF8A3452),
    'physical_health': Color(0xFF35635F),
    'health_first_aid': Color(0xFF8A2E35),
  };

  static const _displayColorByCategory = <String, Color>{
    'agriculture': Color(0xFF315F34),
    'arts': Color(0xFF6F4A9B),
    'biology': Color(0xFF7A2740),
    'business': Color(0xFF24523D),
    'chemistry': Color(0xFF7A2740),
    'civic': Color(0xFF62303B),
    'english': Color(0xFF4D4038),
    'geography': Color(0xFF315B78),
    'health': Color(0xFF8A2E35),
    'history': Color(0xFF54353D),
    'home_economics': Color(0xFF6F4A22),
    'ict': Color(0xFF304376),
    'language': Color(0xFF65131D),
    'math': Color(0xFF205A38),
    'physical': Color(0xFF35635F),
    'physics': Color(0xFF385D86),
    'religion': Color(0xFF745122),
    'science': Color(0xFF245C3C),
    'social': Color(0xFF68499A),
    'space': Color(0xFF514A91),
    'technical': Color(0xFF344F68),
    'technology': Color(0xFF344F68),
    'trade': Color(0xFF57506F),
    'weather': Color(0xFF2F647B),
  };

  static CourseIconData get _defaultIcon =>
      CourseIconCatalog.byId('english_discussion') ??
      CourseIconCatalog.icons.first;

  static CourseIconData? _directIconFor(String text) {
    const rules = <(List<String>, String)>[
      (['solar photovoltaic', 'solar'], 'solar_panel'),
      (['fashion design', 'garment'], 'fashion_garment'),
      (['livestock'], 'livestock_barn'),
      (['beauty', 'cosmetology'], 'beauty_cosmetology'),
      (['gsm', 'hardware repair', 'computer hardware'], 'hardware_repairs'),
      (['horticulture', 'crop production'], 'horticulture_greenhouse'),
      (['financial accounting', 'accounting'], 'financial_accounting'),
      (['marketing'], 'marketing_megaphone'),
      (['commerce'], 'commerce_cart'),
      (['economics'], 'business_economics'),
      (['technical drawing'], 'technical_drawing'),
      (['physical and health', 'physical education'], 'physical_health'),
      (['health education', 'first aid'], 'health_first_aid'),
      (['foods and nutrition', 'food nutrition'], 'foods_nutrition'),
      (['catering'], 'catering_craft'),
      (['home management'], 'home_management'),
      (
        ['visual arts', 'creative arts', 'cultural and creative'],
        'visual_arts',
      ),
      (['music'], 'music_subject'),
      (
        ['christian religious', 'islamic studies', 'religious'],
        'religion_open_book',
      ),
      (['citizenship', 'civic', 'government'], 'citizenship_podium'),
      (['history', 'heritage'], 'history_library'),
      (['geography', 'map', 'earth'], 'geography_globe'),
      (['weather', 'climate'], 'weather_cloud'),
      (['biology', 'microscope'], 'science_microscope'),
      (['chemistry'], 'science_chemistry'),
      (['physics'], 'science_physics'),
      (['basic science', 'intermediate science'], 'primary_basic_science_tech'),
      (
        ['digital technologies', 'digital literacy'],
        'primary_basic_science_tech',
      ),
      (
        ['computer studies', 'ict', 'programming', 'data processing'],
        'ict_programming',
      ),
      (['literature'], 'english_book'),
      (
        ['english studies', 'english language', 'grammar', 'speech'],
        'english_discussion',
      ),
      (['arabic'], 'arabic_language'),
      (['french'], 'french_mandala'),
      (['yoruba', 'hausa', 'igbo', 'nigerian language'], 'nigerian_language'),
      (['general mathematics', 'mathematics'], 'math_calculator'),
      (['fraction'], 'math_fraction'),
      (['algebra'], 'math_algebra'),
      (['geometry'], 'math_geometry'),
      (['agriculture'], 'agriculture_plants'),
      (['trade', 'vocational', 'entrepreneurship'], 'trade_vocational'),
    ];

    for (final rule in rules) {
      if (rule.$1.any(text.contains)) {
        final icon = CourseIconCatalog.byId(rule.$2);
        if (icon != null) return icon;
      }
    }
    return null;
  }

  static String _metadataText(CourseDraft course) {
    return _normalize(
      [
        course.title,
        course.subject,
        course.grade,
        course.curriculum,
        course.language,
        course.overview,
        for (final lesson in course.lessons) lesson.title,
        for (final source in course.sourceMaterials) source.name,
      ].join(' '),
    );
  }

  static String _topicText(CourseDraft course) {
    return _normalize(
      [
        course.title,
        course.subject,
        course.overview,
        for (final lesson in course.lessons) lesson.title,
        for (final source in course.sourceMaterials) source.name,
      ].join(' '),
    );
  }

  static Set<String> _desiredCategories(String text) {
    final categories = <String>{};
    void addIf(Iterable<String> terms, String category) {
      if (terms.any(text.contains)) categories.add(category);
    }

    addIf(const [
      'number work',
      'math',
      'mathematics',
      'general mathematics',
      'fraction',
      'fractions',
      'decimal',
      'percentage',
      'algebra',
      'geometry',
      'mensuration',
      'trigonometry',
      'calculus',
      'statistics',
      'probability',
      'number',
      'equation',
      'money',
      'measurement',
      'commercial math',
      'further mathematics',
    ], 'math');
    addIf(const [
      'basic science and technology',
      'basic intermediate science',
      'intermediate science',
      'biology',
      'basic science',
      'science',
      'chemistry',
      'physics',
      'cell',
      'dna',
      'organ',
      'body',
      'living things',
      'non living',
      'matter',
      'electricity',
      'magnetism',
      'water cycle',
      'ecology',
    ], 'science');
    addIf(const [
      'biology',
      'cell',
      'dna',
      'organ',
      'body',
      'plant',
      'growth',
      'photosynthesis',
      'genetics',
      'heredity',
      'ecology',
      'animal',
      'plants',
    ], 'biology');
    addIf(const [
      'geography',
      'earth',
      'map',
      'weather',
      'climate',
      'location',
      'landform',
      'space',
      'environment',
      'climate',
      'desertification',
    ], 'geography');
    addIf(const [
      'english studies',
      'english language',
      'english',
      'literature',
      'literature in english',
      'language',
      'phonics',
      'grammar',
      'reading',
      'writing',
      'composition',
      'comprehension',
      'oral english',
      'speech',
      'yoruba',
      'french',
      'arabic',
      'hausa',
      'igbo',
    ], 'english');
    addIf(const [
      'language',
      'languages',
      'nigerian language',
      'nigerian languages',
      'yoruba',
      'hausa',
      'igbo',
      'french',
      'arabic',
    ], 'language');
    addIf(const [
      'ict',
      'computer',
      'computing',
      'programming',
      'technology',
      'coding',
      'digital',
      'digital technologies',
      'digital literacy',
      'data processing',
      'operating systems',
      'internet',
      'database',
      'networking',
      'computer graphics',
    ], 'ict');
    addIf(const [
      'agriculture',
      'agricultural',
      'farm',
      'crop',
      'plant',
      'plants',
      'harvest',
      'horticulture',
      'livestock',
      'animal rearing',
      'animal husbandry',
      'poultry',
      'fishery',
      'soil',
    ], 'agriculture');
    addIf(const [
      'home economics',
      'home management',
      'food',
      'foods',
      'nutrition',
      'cooking',
      'catering',
      'kitchen',
      'balanced diet',
      'meal planning',
      'clothing and textiles',
    ], 'home_economics');
    addIf(const [
      'creative art',
      'creative arts',
      'cultural and creative arts',
      'visual arts',
      'art',
      'drawing',
      'painting',
      'music',
      'cca',
    ], 'arts');
    addIf(const [
      'business',
      'business studies',
      'commerce',
      'economics',
      'bookkeeping',
      'cash book',
      'ledger',
      'accounting',
      'financial accounting',
      'marketing',
      'banking',
      'insurance',
    ], 'business');
    addIf(const [
      'civic',
      'government',
      'citizenship',
      'citizenship and heritage',
      'social studies',
      'social and citizenship',
      'national values',
      'democracy',
      'constitution',
      'human rights',
      'public service',
    ], 'civic');
    addIf(const [
      'social studies',
      'social and citizenship',
      'globalization',
      'history',
      'heritage',
      'family',
      'culture',
      'transportation',
      'security',
    ], 'social');
    addIf(const [
      'history',
      'nigerian history',
      'heritage',
      'political history',
    ], 'history');
    addIf(const [
      'religion',
      'religious',
      'religious and national values',
      'christian religious studies',
      'crs',
      'islamic studies',
      'is',
    ], 'religion');
    addIf(const [
      'trade',
      'vocational',
      'entrepreneurship',
      'solar',
      'photovoltaic',
      'fashion',
      'garment',
      'livestock',
      'beauty',
      'cosmetology',
      'gsm',
      'repairs',
      'horticulture',
      'crop production',
    ], 'trade');
    addIf(const [
      'physical',
      'health',
      'physical and health education',
      'physical education',
      'health education',
      'phe',
      'sports',
      'athletics',
      'first aid',
      'hygiene',
    ], 'health');
    addIf(const [
      'technical',
      'technical drawing',
      'basic technology',
      'workshop',
      'woodwork',
      'metalwork',
      'isometric',
      'orthographic',
      'blueprint',
      'mechanical drawing',
      'building drawing',
    ], 'technical');
    return categories;
  }

  static Map<String, int> _weightedTerms(String text) {
    const terms = {
      'fraction': 14,
      'fractions': 14,
      'money': 10,
      'measurement': 10,
      'algebra': 14,
      'geometry': 14,
      'trigonometry': 14,
      'calculus': 14,
      'statistics': 12,
      'probability': 12,
      'calculator': 10,
      'basic science and technology': 16,
      'basic intermediate science': 16,
      'biology': 14,
      'microscope': 14,
      'cell': 12,
      'dna': 12,
      'photosynthesis': 12,
      'genetics': 12,
      'chemistry': 14,
      'physics': 14,
      'electricity': 12,
      'magnetism': 12,
      'geography': 14,
      'globe': 12,
      'map': 12,
      'earth': 12,
      'weather': 10,
      'english': 12,
      'english studies': 16,
      'literature': 14,
      'phonics': 12,
      'grammar': 12,
      'composition': 12,
      'dictionary': 12,
      'language': 10,
      'translation': 10,
      'speech': 10,
      'ict': 14,
      'digital technologies': 16,
      'digital literacy': 14,
      'data processing': 14,
      'computer': 14,
      'programming': 12,
      'computing': 12,
      'agriculture': 12,
      'horticulture': 14,
      'livestock': 14,
      'harvest': 10,
      'plant': 10,
      'crop': 10,
      'economics': 10,
      'commerce': 12,
      'accounting': 12,
      'marketing': 12,
      'government': 10,
      'civic': 10,
      'citizenship': 12,
      'history': 12,
      'religion': 12,
      'crs': 12,
      'islamic': 12,
      'solar': 14,
      'fashion': 14,
      'garment': 12,
      'beauty': 12,
      'cosmetology': 12,
      'gsm': 14,
      'hardware': 12,
      'technical drawing': 14,
      'health': 12,
      'physical': 10,
      'nutrition': 12,
      'catering': 12,
      'music': 12,
      'art': 10,
    };
    return {
      for (final entry in terms.entries)
        if (text.contains(entry.key)) entry.key: entry.value,
    };
  }

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Color? _colorFromHex(String? value) {
    final raw = value?.trim();
    if (raw == null || raw.isEmpty) return null;
    final hex = raw.startsWith('#') ? raw.substring(1) : raw;
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return Color(int.parse('FF$hex', radix: 16));
  }

  static String _hexFromColor(Color color) {
    final value = color.toARGB32() & 0xFFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}
