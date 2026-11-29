import '../models/course_draft.dart';
import '../models/learn_package.dart';
import '../models/lesson_block.dart';
import '../models/mastery_rule.dart';
import '../models/tutor_goal.dart';

final flagshipSamplePackages = List<LearnPackage>.unmodifiable(
  buildFlagshipSamplePackages(),
);

List<LearnPackage> buildFlagshipSamplePackages() {
  return [_livingEarth(), _dataSense(), _informationTravels()];
}

LearnPackage _samplePackage({
  required String id,
  required String title,
  required String subject,
  required String audience,
  required String overview,
  required String iconId,
  required String accentColorHex,
  required String darkAccentColorHex,
  required List<String> objectives,
  required List<LessonDraft> lessons,
  required List<TutorGoal> tutorGoals,
}) {
  final course = CourseDraft(
    id: id,
    title: title,
    subject: subject,
    grade: audience,
    curriculum: 'Kaiwe Open Learning',
    language: 'English',
    overview: overview,
    iconId: iconId,
    iconAssetPath: 'assets/course_icons/$iconId.svg',
    accentColorHex: accentColorHex,
    darkAccentColorHex: darkAccentColorHex,
    iconManualOverride: true,
    objectives: objectives,
    lessons: lessons,
    masteryRule: const MasteryRule(threshold: .8, requiredCorrectAnswers: 4),
    tutorGoals: tutorGoals,
  );

  return LearnPackage(
    manifest: LearnManifest(
      packageId: id,
      version: '2.0.0',
      entrypoint: 'course.json',
      createdBy: 'Kaiwe Sample Library',
      assets: const [],
      status: LearnPackageStatus.sample,
    ),
    course: course,
  );
}

LessonDraft _lesson({
  required String token,
  required String title,
  required String opening,
  required List<LessonBlock> blocks,
  required LessonBlock quiz,
}) {
  return LessonDraft(
    id: 's-$token',
    title: title,
    blocks: [_paragraph('${token}A', opening), ...blocks, quiz],
  );
}

LessonBlock _subheading(String token, String title) {
  return LessonBlock(
    id: 'h-$token',
    type: LessonBlockType.heading2,
    title: title,
    text: title,
  );
}

LessonBlock _paragraph(String token, String text, {String? title}) {
  return LessonBlock(
    id: 'p-$token',
    type: LessonBlockType.paragraph,
    title: title,
    text: text,
  );
}

LessonBlock _highlight(String token, String title, String text) {
  return LessonBlock(
    id: 'k-$token',
    type: LessonBlockType.highlight,
    title: title,
    text: text,
  );
}

LessonBlock _definitions(
  String token,
  String title,
  Map<String, String> items,
) {
  return LessonBlock(
    id: 'd-$token',
    type: LessonBlockType.definitions,
    title: title,
    items: items,
  );
}

LessonBlock _bullets(String token, List<String> items) {
  return LessonBlock(
    id: 'l-$token',
    type: LessonBlockType.bulletList,
    text: items.join('\n'),
  );
}

LessonBlock _steps(String token, List<String> items) {
  return LessonBlock(
    id: 'l-$token',
    type: LessonBlockType.numberedList,
    text: items.join('\n'),
  );
}

LessonBlock _quiz({
  required String token,
  required String question,
  required List<String> options,
  required int correctIndex,
  required String hint,
  required List<String> explanations,
}) {
  return LessonBlock(
    id: 'q-$token',
    type: LessonBlockType.multipleChoice,
    question: QuestionBlock(
      id: 'x-$token',
      question: question,
      options: options,
      optionIds: [
        for (var index = 0; index < options.length; index++)
          'o-$token${String.fromCharCode(65 + index)}',
      ],
      correctIndex: correctIndex,
      hint: hint,
      explanations: {
        for (var index = 0; index < explanations.length; index++)
          index: explanations[index],
      },
    ),
  );
}

TutorGoal _goal(String token, String description, String successCriteria) {
  return TutorGoal(
    id: 'g-$token',
    description: description,
    successCriteria: successCriteria,
  );
}

LearnPackage _livingEarth() {
  return _samplePackage(
    id: 'c-LIVINGEARTH',
    title: 'The Living Earth: A Field Guide to Our Planet',
    subject: 'Earth and Environmental Science',
    audience: 'Ages 11+',
    iconId: 'geography_earth_globe',
    accentColorHex: '#3A9D72',
    darkAccentColorHex: '#174C3A',
    overview:
        'A clear, connected introduction to the planet beneath our feet and '
        'around us. Learners follow rock, water, air, and life as parts of one '
        'dynamic system, then use that systems view to understand hazards, '
        'climate, ecosystems, and responsible choices.',
    objectives: const [
      'Describe Earth as a set of interacting rock, water, air, and life systems.',
      'Explain how plate motion slowly reshapes the surface of the planet.',
      'Trace water through reservoirs and phase changes in the water cycle.',
      'Distinguish short-term weather from long-term climate evidence.',
      'Explain how energy flows and matter cycles through ecosystems.',
      'Use risk, scale, evidence, and feedback to reason about environmental choices.',
    ],
    tutorGoals: [
      _goal(
        'EARTHA',
        'Keep the learner connecting Earth processes instead of memorizing isolated labels.',
        'The learner can trace at least one cause-and-effect chain across two Earth systems.',
      ),
      _goal(
        'EARTHB',
        'Make large scales of time and space understandable through comparisons.',
        'The learner distinguishes a slow process from a weak or unimportant one.',
      ),
      _goal(
        'EARTHC',
        'Separate scientific evidence from fear or certainty when discussing environmental risk.',
        'The learner can name the hazard, exposure, vulnerability, and evidence in a scenario.',
      ),
    ],
    lessons: [
      _lesson(
        token: 'EARTH1',
        title: 'One Planet, Four Connected Systems',
        opening:
            'Earth is not a collection of separate chapters. Rock holds water, '
            'water shapes rock, air moves water, and living things change all '
            'three. Scientists organize this complexity into systems so they can '
            'study the parts without forgetting the connections.',
        blocks: [
          _definitions('EARTH1B', 'The Four Spheres', const {
            'Geosphere':
                'The solid Earth: rocks, soil, landforms, and the deep interior.',
            'Hydrosphere':
                'Water in oceans, ice, rivers, lakes, soil, air, and living things.',
            'Atmosphere':
                'The envelope of gases surrounding Earth, where weather occurs.',
            'Biosphere':
                'All living organisms and the places where life is found.',
          }),
          _paragraph(
            'EARTH1C',
            'Consider rain falling on a wooded slope. Water moves from the '
                'atmosphere to the hydrosphere. Roots in the biosphere hold particles '
                'of the geosphere in place. If the trees are removed, runoff may '
                'increase and carry more soil downhill. One change can travel through '
                'the whole system.',
            title: 'A connection you can see',
          ),
          _highlight(
            'EARTH1D',
            'Systems Lens',
            'Ask: What enters? What leaves? What is stored? What changes? These '
                'four questions turn a complicated scene into a workable model.',
          ),
          _steps('EARTH1E', const [
            'Choose an event, such as a storm, drought, eruption, or new road.',
            'Name the Earth systems directly involved.',
            'Trace one immediate effect and one later effect.',
            'Look for a feedback that could strengthen or weaken the change.',
          ]),
        ],
        quiz: _quiz(
          token: 'EARTH1Q',
          question:
              'Tree roots reduce soil erosion during heavy rain. Which connection is most direct?',
          options: [
            'Biosphere to geosphere',
            'Atmosphere to outer space',
            'Geosphere to the Sun',
            'Hydrosphere to Earth’s core',
          ],
          correctIndex: 0,
          hint: 'Identify what the roots are and what material they hold.',
          explanations: [
            'Correct. Living roots are part of the biosphere, and the soil they hold is part of the geosphere.',
            'Rain involves the atmosphere, but the roots-to-soil connection is more direct.',
            'Neither the Sun nor outer space explains roots holding soil.',
            'Rainwater is involved, but Earth’s core is not part of this process.',
          ],
        ),
      ),
      _lesson(
        token: 'EARTH2',
        title: 'The Restless Ground',
        opening:
            'A continent may look still during a human lifetime, yet precise '
            'measurements show that tectonic plates move by centimeters each '
            'year. Over millions of years, that steady motion opens oceans, '
            'raises mountains, and rearranges the map.',
        blocks: [
          _definitions('EARTH2B', 'Layers and Motion', const {
            'Lithosphere':
                'The rigid outer shell, broken into moving tectonic plates.',
            'Asthenosphere':
                'Hot, slowly deforming upper mantle beneath the lithosphere.',
            'Plate boundary':
                'A region where two tectonic plates meet and interact.',
          }),
          _subheading('EARTH2C', 'Three ways plates meet'),
          _bullets('EARTH2D', const [
            'Divergent boundaries move apart; new crust can form between them.',
            'Convergent boundaries move together; one plate may sink or both may crumple.',
            'Transform boundaries slide past; locked sections can release as earthquakes.',
          ]),
          _paragraph(
            'EARTH2E',
            'The case for plate tectonics comes from many lines of evidence: '
                'matching fossils and rock belts across oceans, the age pattern of '
                'seafloor rocks, chains of volcanoes and earthquakes, and direct '
                'satellite measurements. A strong scientific explanation brings '
                'independent observations together.',
            title: 'How do we know?',
          ),
          _highlight(
            'EARTH2F',
            'Scale Check',
            'Slow does not mean unimportant. A small yearly motion repeated over '
                'geologic time produces enormous change.',
          ),
        ],
        quiz: _quiz(
          token: 'EARTH2Q',
          question:
              'What is most likely to happen where two tectonic plates move apart beneath an ocean?',
          options: [
            'New seafloor forms',
            'A continent instantly disappears',
            'All earthquakes stop',
            'The atmosphere escapes',
          ],
          correctIndex: 0,
          hint: 'At a divergent boundary, material can rise into the opening.',
          explanations: [
            'Correct. Rising material cools and adds new oceanic crust at many divergent boundaries.',
            'Plate processes act over long periods; continents do not vanish instantly.',
            'Divergent boundaries can produce earthquakes, so motion does not end them.',
            'Plate motion reshapes the crust but does not cause the atmosphere to escape.',
          ],
        ),
      ),
      _lesson(
        token: 'EARTH3',
        title: 'Water’s Continuous Journey',
        opening:
            'The water you drink is part of an ancient planetary circulation. '
            'Water moves among ocean, air, ice, soil, rock, rivers, and living '
            'things. It may travel quickly through a storm or remain stored for '
            'centuries in ice or deep groundwater.',
        blocks: [
          _definitions('EARTH3B', 'Movements and Changes', const {
            'Evaporation': 'Liquid water gains energy and becomes water vapor.',
            'Condensation':
                'Water vapor loses energy and forms liquid droplets or ice.',
            'Precipitation':
                'Water falls from clouds as rain, snow, sleet, or hail.',
            'Infiltration': 'Water soaks into soil and may enter groundwater.',
            'Transpiration': 'Plants release water vapor through their leaves.',
          }),
          _paragraph(
            'EARTH3C',
            'Two drivers keep the cycle moving. Energy from the Sun powers '
                'evaporation and helps move air. Gravity pulls precipitation down '
                'and draws runoff and groundwater toward lower places. The water '
                'cycle is therefore a network of pathways, not a neat circle.',
            title: 'Energy lifts; gravity pulls',
          ),
          _highlight(
            'EARTH3D',
            'Matter Is Reused',
            'Water changes location and state, but the water molecules are not '
                'used up by evaporation or created by condensation.',
          ),
          _bullets('EARTH3E', const [
            'Paved surfaces reduce infiltration and often increase rapid runoff.',
            'Wetlands can slow water, store it, and trap some sediment.',
            'Removing groundwater faster than it is replenished lowers the stored supply.',
            'Pollution can travel with water across boundaries on a map.',
          ]),
        ],
        quiz: _quiz(
          token: 'EARTH3Q',
          question:
              'A puddle becomes smaller on a warm, dry afternoon without draining away. What best explains the change?',
          options: [
            'Evaporation moved liquid water into the atmosphere',
            'Condensation turned vapor into liquid',
            'Precipitation moved water out of a cloud',
            'The water molecules were destroyed by sunlight',
          ],
          correctIndex: 0,
          hint: 'Follow the water; do not assume it stopped existing.',
          explanations: [
            'Correct. Some liquid molecules gained enough energy to enter the air as vapor.',
            'Condensation would add liquid droplets rather than explain the shrinking puddle.',
            'Precipitation brings water toward the ground.',
            'Sunlight supplies energy, but ordinary evaporation does not destroy water molecules.',
          ],
        ),
      ),
      _lesson(
        token: 'EARTH4',
        title: 'Weather, Climate, and Evidence',
        opening:
            'Weather describes the atmosphere at a particular place and time. '
            'Climate describes patterns and ranges observed over many years. A '
            'single hot day is weather; a long record showing changing seasonal '
            'temperatures is climate evidence.',
        blocks: [
          _definitions('EARTH4B', 'Reading the Atmosphere', const {
            'Weather':
                'Short-term atmospheric conditions such as temperature, rain, wind, and cloud.',
            'Climate':
                'Long-term patterns, averages, ranges, and extremes for a region or the planet.',
            'Forecast':
                'A testable estimate of future conditions based on observations and models.',
            'Greenhouse effect':
                'Warming that occurs because certain gases absorb and re-emit outgoing infrared energy.',
          }),
          _paragraph(
            'EARTH4C',
            'Forecasts begin with measurements from ground stations, balloons, '
                'radar, ships, aircraft, and satellites. Computer models apply '
                'physical rules to those observations. Because the atmosphere is '
                'complex and measurements are never complete, forecasts express '
                'probability rather than perfect certainty.',
            title: 'A forecast is evidence-based, not magical',
          ),
          _highlight(
            'EARTH4D',
            'Do Not Confuse Timescales',
            'A cold week does not disprove a long-term warming trend, just as one '
                'hot week cannot establish the trend by itself. Climate claims '
                'require long records and many locations.',
          ),
          _steps('EARTH4E', const [
            'Check the time period: hours, seasons, decades, or centuries.',
            'Check the area: one station, a region, or the whole planet.',
            'Look at the full record, not only a dramatic point.',
            'Ask whether multiple measurements support the same conclusion.',
          ]),
        ],
        quiz: _quiz(
          token: 'EARTH4Q',
          question: 'Which observation is strongest evidence about climate?',
          options: [
            'It rained heavily this afternoon',
            'One winter day was unusually cold',
            'Thirty years of records show a shift in average seasonal temperature',
            'A friend remembers summers feeling warmer',
          ],
          correctIndex: 2,
          hint: 'Climate needs a pattern across a long, systematic record.',
          explanations: [
            'This is useful weather evidence for one place and time.',
            'One unusual day does not establish a long-term pattern.',
            'Correct. A multi-decade record can reveal a climate pattern and its variability.',
            'Personal memory can suggest a question, but it is not a consistent long-term measurement.',
          ],
        ),
      ),
      _lesson(
        token: 'EARTH5',
        title: 'The Web of Life',
        opening:
            'An ecosystem includes organisms and the nonliving environment with '
            'which they interact. A fallen leaf, a fungus, soil moisture, a '
            'beetle, and sunlight belong to the same story: energy moves through '
            'the system while matter is continually rearranged and reused.',
        blocks: [
          _definitions('EARTH5B', 'Roles in an Ecosystem', const {
            'Producer':
                'An organism that builds energy-rich molecules, usually using sunlight.',
            'Consumer':
                'An organism that gets energy and matter by eating other organisms.',
            'Decomposer':
                'An organism that breaks down dead material and returns nutrients to the environment.',
            'Biodiversity':
                'The variety of genes, species, and ecosystems in a place.',
          }),
          _paragraph(
            'EARTH5C',
            'Energy enters most ecosystems as sunlight and leaves gradually as '
                'heat. Matter behaves differently: carbon, nitrogen, water, and '
                'other materials pass among organisms, air, water, and soil. This is '
                'why ecologists say energy flows but matter cycles.',
            title: 'Flow is not the same as cycling',
          ),
          _highlight(
            'EARTH5D',
            'A Web, Not a Chain',
            'Most organisms have several food sources and several predators. A '
                'food web represents these overlapping relationships better than '
                'one straight food chain.',
          ),
          _bullets('EARTH5E', const [
            'A limiting factor, such as water or nesting space, can restrict population growth.',
            'A disturbance can remove organisms, change habitat, or open space for new growth.',
            'Greater biodiversity can provide multiple pathways for some ecosystem functions.',
            'Resilience means recovering or reorganizing while retaining important functions.',
          ]),
        ],
        quiz: _quiz(
          token: 'EARTH5Q',
          question:
              'Which statement correctly compares energy and matter in an ecosystem?',
          options: [
            'Both are created from nothing by consumers',
            'Energy flows through; matter is recycled through many pathways',
            'Matter disappears when an organism dies',
            'Energy cycles forever without leaving as heat',
          ],
          correctIndex: 1,
          hint:
              'Think about sunlight and heat, then think about nutrients in a dead leaf.',
          explanations: [
            'Consumers transform existing energy and matter; they do not create either from nothing.',
            'Correct. Energy moves through and dissipates as heat, while atoms are reused.',
            'Decomposers and physical processes return matter to other parts of the system.',
            'Some energy becomes less available and leaves the ecosystem as heat.',
          ],
        ),
      ),
      _lesson(
        token: 'EARTH6',
        title: 'Living Wisely on a Dynamic Planet',
        opening:
            'Earth processes become human problems when they meet exposed and '
            'vulnerable communities. A strong storm over an uninhabited ocean is '
            'a hazard; the same storm can become a disaster where people, homes, '
            'and services are unable to withstand it.',
        blocks: [
          _definitions('EARTH6B', 'From Hazard to Decision', const {
            'Hazard': 'A process or event with the potential to cause harm.',
            'Exposure':
                'People, buildings, or ecosystems located where harm may occur.',
            'Vulnerability':
                'Conditions that make exposed people or systems more likely to be harmed.',
            'Mitigation': 'Action that reduces a cause or lowers future risk.',
            'Adaptation':
                'Adjustment that reduces harm from effects that occur or are expected.',
          }),
          _paragraph(
            'EARTH6C',
            'Risk can often be reduced even when a hazard cannot be removed. '
                'Accurate warnings, safer buildings, protected wetlands, evacuation '
                'plans, and fair access to resources can lower exposure or '
                'vulnerability. Good solutions fit the local place and the people '
                'who live there.',
            title: 'Risk is not fate',
          ),
          _highlight(
            'EARTH6D',
            'Think Across Scales',
            'A useful choice works today without quietly transferring large costs '
                'to another community, ecosystem, or generation.',
          ),
          _steps('EARTH6E', const [
            'Define the problem and the scale on which it occurs.',
            'Map the Earth systems and people affected.',
            'Compare benefits, costs, uncertainties, and who carries each one.',
            'Choose an action, measure the result, and revise when evidence changes.',
          ]),
        ],
        quiz: _quiz(
          token: 'EARTH6Q',
          question:
              'A coastal town restores wetlands that absorb storm water. What part of risk is the project mainly trying to reduce?',
          options: [
            'The existence of all storms on Earth',
            'The town’s vulnerability to flooding',
            'The distance between Earth and the Sun',
            'The motion of tectonic plates',
          ],
          correctIndex: 1,
          hint:
              'The project changes how strongly the town is affected, not whether storms can exist.',
          explanations: [
            'Wetlands cannot prevent all storms from forming.',
            'Correct. Storing and slowing storm water can reduce the town’s susceptibility to flood damage.',
            'The project has no meaningful effect on Earth’s orbit.',
            'Wetland restoration does not control plate motion.',
          ],
        ),
      ),
    ],
  );
}

LearnPackage _dataSense() {
  return _samplePackage(
    id: 'c-DATASENSE',
    title: 'Data Sense: How Numbers Help Us Decide',
    subject: 'Mathematics and Data Literacy',
    audience: 'Ages 12+',
    iconId: 'math_calculator',
    accentColorHex: '#E18A35',
    darkAccentColorHex: '#6D3C16',
    overview:
        'An everyday guide to asking measurable questions, summarizing data, '
        'reading charts, reasoning about chance, and judging claims. The course '
        'uses simple mathematics to build a habit more valuable than calculation '
        'alone: knowing what a number can and cannot tell you.',
    objectives: const [
      'Turn a broad curiosity into a clear, measurable question.',
      'Distinguish populations, samples, variables, and observations.',
      'Choose and interpret useful summaries of center and spread.',
      'Read charts critically, including axes, units, and denominators.',
      'Reason about probability without expecting short runs to look perfectly balanced.',
      'Separate association from causation and make evidence-calibrated decisions.',
    ],
    tutorGoals: [
      _goal(
        'DATAA',
        'Ask what was measured and how before accepting a numerical claim.',
        'The learner can identify the population, sample, variable, and unit in a short example.',
      ),
      _goal(
        'DATAB',
        'Connect each summary or chart to the question it is meant to answer.',
        'The learner can justify a choice of median, mean, table, or chart.',
      ),
      _goal(
        'DATAC',
        'Use uncertainty as information rather than treating it as failure.',
        'The learner states conclusions with strength proportional to the evidence.',
      ),
    ],
    lessons: [
      _lesson(
        token: 'DATA1',
        title: 'Begin with a Question',
        opening:
            'Data are recorded observations used to answer questions. A list of '
            'numbers is not automatically useful: its meaning depends on what '
            'was observed, how it was measured, who or what was included, and '
            'what question we are trying to answer.',
        blocks: [
          _definitions('DATA1B', 'The Parts of a Data Question', const {
            'Population': 'The complete group we want to understand.',
            'Sample':
                'The smaller group from which data are actually collected.',
            'Variable':
                'A characteristic that can take different values, such as height or travel time.',
            'Observation': 'The recorded value or values for one case.',
          }),
          _paragraph(
            'DATA1C',
            '“Do students sleep enough?” is a useful concern but not yet a '
                'measurement plan. A clearer question is: “During a normal school '
                'week, how many hours do students in this school sleep on a typical '
                'night?” This version identifies a group, a variable, a period, and '
                'a unit.',
            title: 'From curiosity to measurement',
          ),
          _highlight(
            'DATA1D',
            'Quality Before Quantity',
            'A thousand biased or ambiguous observations can answer a question '
                'worse than a smaller, carefully chosen sample.',
          ),
          _steps('DATA1E', const [
            'State the population you want to understand.',
            'Name the variable and its unit or categories.',
            'Choose a sample that does not systematically leave important groups out.',
            'Use a consistent measurement and record missing data honestly.',
          ]),
        ],
        quiz: _quiz(
          token: 'DATA1Q',
          question:
              'A school wants to estimate student travel time. It asks only students who arrive by bicycle. What is the main problem?',
          options: [
            'The sample leaves out other travel methods',
            'Travel time cannot be measured in minutes',
            'Every student must have the same travel time',
            'A sample must always include exactly 100 people',
          ],
          correctIndex: 0,
          hint: 'Compare the group questioned with the full group of interest.',
          explanations: [
            'Correct. Bicycle riders may have systematically different travel times from walkers, drivers, or bus riders.',
            'Minutes are a sensible unit for travel time.',
            'Variation is expected; the goal is to describe it.',
            'There is no universal correct sample size of 100.',
          ],
        ),
      ),
      _lesson(
        token: 'DATA2',
        title: 'Typical Is Not Just One Number',
        opening:
            'A summary makes a dataset easier to grasp, but every summary leaves '
            'details behind. The mean, median, and mode describe different ideas '
            'of “typical,” while measures of spread describe how far values vary.',
        blocks: [
          _definitions('DATA2B', 'Center and Spread', const {
            'Mean': 'The sum of the values divided by the number of values.',
            'Median': 'The middle value after the data are ordered.',
            'Mode': 'The value or category that occurs most often.',
            'Range': 'The maximum value minus the minimum value.',
            'Outlier': 'A value unusually far from the main body of the data.',
          }),
          _paragraph(
            'DATA2C',
            'For the values 2, 3, 3, 4, and 18, the mean is 6 while the median '
                'is 3. The value 18 pulls the mean upward. Neither answer is false; '
                'they describe different features. In a skewed dataset, the median '
                'often better represents a central case.',
            title: 'What an outlier changes',
          ),
          _highlight(
            'DATA2D',
            'Always Pair Center with Spread',
            'Two groups can have the same mean and very different consistency. A '
                'center without spread can hide the pattern that matters most.',
          ),
          _bullets('DATA2E', const [
            'Use the mean when every numerical value should influence the balance point.',
            'Use the median when extreme values would distort the idea of a typical case.',
            'Use the mode for the most common value, including categories such as shoe size.',
            'Inspect the actual distribution before choosing any single summary.',
          ]),
        ],
        quiz: _quiz(
          token: 'DATA2Q',
          question:
              'Four homes cost 80, 90, 100, and 930 units. Which value best describes the price of a typical home in this tiny set?',
          options: [
            'The median, 95',
            'The mean, 300',
            'The range, 850',
            'The maximum, 930',
          ],
          correctIndex: 0,
          hint: 'One price is much larger than the others.',
          explanations: [
            'Correct. The median lies among the three clustered prices and resists the extreme value.',
            'The mean is correctly calculated but is pulled far above three of the four prices.',
            'The range describes spread, not a typical price.',
            'The maximum is an extreme, not a summary of the center.',
          ],
        ),
      ),
      _lesson(
        token: 'DATA3',
        title: 'Pictures That Tell the Truth',
        opening:
            'A good chart lets the eye compare values quickly while preserving '
            'the meaning of the data. A poor chart can confuse categories, hide '
            'the denominator, distort scale, or decorate the picture until the '
            'evidence becomes hard to see.',
        blocks: [
          _definitions('DATA3B', 'Chart Vocabulary', const {
            'Axis': 'A reference line that shows a scale or categories.',
            'Scale': 'The sequence and spacing of values shown on an axis.',
            'Denominator':
                'The total or comparison base behind a fraction, rate, or percentage.',
            'Distribution':
                'The way values are spread across their possible range.',
          }),
          _bullets('DATA3C', const [
            'Bar charts compare amounts across categories.',
            'Line charts show ordered change, especially over time.',
            'Histograms show the distribution of numerical values in intervals.',
            'Scatterplots reveal how two numerical variables vary together.',
          ]),
          _paragraph(
            'DATA3D',
            'Suppose a rate rises from 20% to 30%. That is an increase of 10 '
                'percentage points, and it is also a 50% increase relative to the '
                'starting value. Both descriptions can be correct. A careful reader '
                'checks which comparison the chart or headline is using.',
            title: 'Percent of what?',
          ),
          _highlight(
            'DATA3E',
            'The Truncated-Axis Trap',
            'Starting a bar chart far above zero can make a modest difference '
                'look enormous. Zoomed axes can be useful, but they must be clear '
                'and appropriate to the question.',
          ),
          _steps('DATA3F', const [
            'Read the title, source, date, and population.',
            'Inspect both axes, units, scale, and any missing intervals.',
            'Check whether values are counts, rates, or percentages.',
            'Restate the visible pattern in a plain sentence before interpreting it.',
          ]),
        ],
        quiz: _quiz(
          token: 'DATA3Q',
          question:
              'A bar chart compares scores of 78 and 82, but its vertical axis begins at 77. What should a reader notice?',
          options: [
            'The visual gap may exaggerate the four-point difference',
            'The two scores are actually identical',
            'All axes must begin at 100',
            'A score cannot be shown in a bar chart',
          ],
          correctIndex: 0,
          hint:
              'Compare the apparent height difference with the numerical difference.',
          explanations: [
            'Correct. The narrow axis range makes a modest numerical gap occupy most of the chart.',
            'The scores differ by four points even if the visual treatment is misleading.',
            'Bar-chart baselines commonly begin at zero, not 100.',
            'Scores can be compared in bars when the design and scale are suitable.',
          ],
        ),
      ),
      _lesson(
        token: 'DATA4',
        title: 'Chance Has a Pattern, Not a Schedule',
        opening:
            'Probability describes uncertainty before an outcome is known. A '
            'probability of 0 means impossible in the model; 1 means certain. '
            'Values between them describe degrees of chance, not a timetable '
            'promising exactly when an event must occur.',
        blocks: [
          _definitions('DATA4B', 'Reasoning About Chance', const {
            'Outcome': 'One possible result of a chance process.',
            'Probability':
                'A number from 0 to 1 describing how likely an outcome is in a model.',
            'Independent events':
                'Events for which one result does not change the probability of the other.',
            'Expected value':
                'The long-run average result of a repeated chance process.',
          }),
          _paragraph(
            'DATA4C',
            'A fair coin has probability 1/2 of heads on each toss. Five heads '
                'in a row do not make tails “due” on the sixth toss; the coin has no '
                'memory. Short sequences can be uneven. Over many independent tosses, '
                'the proportion of heads tends to settle nearer one half.',
            title: 'Random does not mean alternating',
          ),
          _highlight(
            'DATA4D',
            'Possible Is Not the Same as Likely',
            'A rare event can happen, and a likely event can fail to happen once. '
                'Judge the probability model over repeated opportunities, not by '
                'whether one surprising result occurred.',
          ),
          _steps('DATA4E', const [
            'List the possible outcomes and define the event of interest.',
            'Decide whether outcomes are equally likely or need other evidence.',
            'Check whether earlier events change later probabilities.',
            'Compare the theoretical probability with enough observed trials.',
          ]),
        ],
        quiz: _quiz(
          token: 'DATA4Q',
          question:
              'A fair coin lands heads four times in a row. What is the probability of heads on the next toss?',
          options: ['1/2', '0', '1/4', '1'],
          correctIndex: 0,
          hint: 'Ask whether one fair toss changes the mechanism of the next.',
          explanations: [
            'Correct. Independent fair tosses keep the same one-half probability each time.',
            'A run of heads does not make another head impossible.',
            'The number of previous heads does not divide the next-toss probability.',
            'Another head is possible but not certain.',
          ],
        ),
      ),
      _lesson(
        token: 'DATA5',
        title: 'Together Does Not Always Mean Because',
        opening:
            'When two variables change together, they are associated or '
            'correlated. The pattern may be useful, but it does not by itself '
            'show that changing one variable will cause the other to change. '
            'Causal claims need a stronger explanation and stronger evidence.',
        blocks: [
          _definitions('DATA5B', 'From Association to Cause', const {
            'Correlation': 'A pattern in which two variables vary together.',
            'Causation':
                'A relationship in which changing one factor produces a change in another.',
            'Confounder':
                'A third factor related to both variables that may help explain their association.',
            'Controlled comparison':
                'A comparison designed to keep competing explanations as similar as possible.',
          }),
          _paragraph(
            'DATA5C',
            'Ice-cream sales and sunburn cases may rise together. Buying ice '
                'cream does not cause sunburn. Hot, sunny weather is a third factor '
                'that increases both. Finding a plausible confounder does not prove '
                'the full story, but it shows why correlation alone is insufficient.',
            title: 'Look for the third factor',
          ),
          _highlight(
            'DATA5D',
            'A Fair Test',
            'Random assignment in a well-run experiment helps balance known and '
                'unknown differences between groups. When experiments are '
                'impossible or unethical, researchers combine careful observation, '
                'mechanisms, timing, and repeated evidence.',
          ),
          _bullets('DATA5E', const [
            'Cause must come before effect.',
            'A plausible mechanism should connect the two.',
            'Alternative explanations should be tested, not ignored.',
            'A result repeated by independent studies is more trustworthy than one isolated finding.',
          ]),
        ],
        quiz: _quiz(
          token: 'DATA5Q',
          question:
              'Students who carry more books tend to read at a higher level. What is the safest conclusion?',
          options: [
            'Carrying books definitely causes reading skill',
            'The variables are associated, but age or grade may explain part of the pattern',
            'Reading skill causes every student to carry exactly the same books',
            'The observation contains no information at all',
          ],
          correctIndex: 1,
          hint:
              'Older students may both read more advanced texts and carry more books.',
          explanations: [
            'The observation does not isolate book-carrying as a cause.',
            'Correct. The association is real in the description, but a third variable could explain it.',
            'The pattern does not imply identical behavior or reverse causation.',
            'The observation suggests an association; it simply does not settle the cause.',
          ],
        ),
      ),
      _lesson(
        token: 'DATA6',
        title: 'From Evidence to a Decision',
        opening:
            'Decisions combine evidence with goals, costs, values, and '
            'constraints. Data can clarify the likely consequences of a choice, '
            'but they cannot decide what matters to us. Good reasoning makes '
            'both the evidence and the value judgment visible.',
        blocks: [
          _definitions('DATA6B', 'Decision Vocabulary', const {
            'Base rate':
                'How common an outcome is before considering new information.',
            'Absolute risk':
                'The probability that an outcome occurs in a group.',
            'Relative risk':
                'A comparison of risk between two groups or conditions.',
            'Uncertainty':
                'The range of plausible values or outcomes not resolved by current evidence.',
          }),
          _paragraph(
            'DATA6C',
            'Suppose a risk changes from 2 in 10,000 to 1 in 10,000. Calling '
                'that a “50% reduction” is mathematically correct, but the absolute '
                'change is also important: one fewer case per 10,000. Reporting both '
                'forms gives a reader the scale needed to decide.',
            title: 'Relative and absolute views',
          ),
          _highlight(
            'DATA6D',
            'Uncertainty Is Part of the Answer',
            'A range, confidence level, or carefully worded limitation is not a '
                'weakness. It prevents the evidence from claiming more precision '
                'than the study earned.',
          ),
          _steps('DATA6E', const [
            'Define the decision and the outcomes that matter.',
            'Check the source, measurement, comparison group, and base rate.',
            'Compare absolute benefits, harms, costs, and uncertainty.',
            'Choose, then identify what new evidence would make you reconsider.',
          ]),
        ],
        quiz: _quiz(
          token: 'DATA6Q',
          question:
              'A headline says a product “doubles the risk,” from 1 case per million to 2. What information best adds perspective?',
          options: [
            'The absolute increase is 1 case per million',
            'The word “double” can never be correct',
            'Percentages should never appear in evidence',
            'A small base rate guarantees zero risk',
          ],
          correctIndex: 0,
          hint: 'Keep the relative comparison and add the original scale.',
          explanations: [
            'Correct. The relative risk doubled, while the absolute increase remained one per million.',
            '“Double” correctly describes the relative change from one to two.',
            'Percentages are useful when the denominator and absolute scale are also clear.',
            'A small risk is not the same as no risk.',
          ],
        ),
      ),
    ],
  );
}

LearnPackage _informationTravels() {
  return _samplePackage(
    id: 'c-INFOTRAVELS',
    title: 'How Information Travels: From Conversation to the Internet',
    subject: 'Communication and Digital Literacy',
    audience: 'Ages 11+',
    iconId: 'ict_binary',
    accentColorHex: '#6E66D8',
    darkAccentColorHex: '#302A73',
    overview:
        'A plain-language tour of communication: how people turn ideas into '
        'messages, preserve knowledge, encode sound and images as bits, move '
        'packets across the internet, find information through search, and '
        'decide what deserves trust before sharing it.',
    objectives: const [
      'Use sender, message, medium, receiver, context, and noise to analyze communication.',
      'Explain how writing, copying, printing, and libraries preserve shared memory.',
      'Distinguish analog signals from digital representations made of bits.',
      'Describe the internet as connected networks that exchange packets by shared protocols.',
      'Explain at a high level how search and recommendation systems rank information.',
      'Verify claims through provenance, corroboration, and lateral reading before sharing.',
    ],
    tutorGoals: [
      _goal(
        'INFOA',
        'Connect technical vocabulary to familiar acts of speaking, listening, searching, and sharing.',
        'The learner can explain a communication system using a concrete everyday example.',
      ),
      _goal(
        'INFOB',
        'Keep the internet model accurate without burying the learner in engineering detail.',
        'The learner can trace a request through names, addresses, packets, and a destination service.',
      ),
      _goal(
        'INFOC',
        'Treat verification as a repeatable method rather than a feeling about a source.',
        'The learner checks origin, evidence, context, and independent coverage before sharing a claim.',
      ),
    ],
    lessons: [
      _lesson(
        token: 'INFO1',
        title: 'Message, Medium, Meaning',
        opening:
            'Communication begins when someone gives an idea a form that can '
            'travel. Speech uses pressure waves, writing uses visible marks, and '
            'a gesture uses movement. The receiver does not receive the original '
            'thought; they interpret a signal in context.',
        blocks: [
          _definitions('INFO1B', 'A Communication Model', const {
            'Sender': 'The person or system that produces a message.',
            'Message': 'The information or meaning being represented.',
            'Medium':
                'The material or channel through which the signal travels.',
            'Receiver': 'The person or system that interprets the signal.',
            'Noise':
                'Anything that interferes with accurate transmission or interpretation.',
          }),
          _paragraph(
            'INFO1C',
            'Noise is broader than unwanted sound. A blurry image, unfamiliar '
                'word, missing caption, damaged cable, cultural mismatch, or strong '
                'assumption can all alter what the receiver understands. Feedback '
                'helps the sender discover whether the message arrived as intended.',
            title: 'Noise can enter anywhere',
          ),
          _highlight(
            'INFO1D',
            'Meaning Needs Context',
            'The same words can function as a joke, warning, quotation, or '
                'instruction. Accurate decoding uses the message and the '
                'situation around it.',
          ),
          _steps('INFO1E', const [
            'Identify the sender, intended audience, and purpose.',
            'Name the message and the medium carrying it.',
            'Look for physical, linguistic, or social noise.',
            'Check what feedback could confirm understanding.',
          ]),
        ],
        quiz: _quiz(
          token: 'INFO1Q',
          question:
              'A safety announcement uses a technical word that most listeners do not know. In the communication model, what is the word acting as?',
          options: ['Noise', 'Feedback', 'The receiver', 'A second sender'],
          correctIndex: 0,
          hint:
              'The word interferes with interpretation even if the sound is clear.',
          explanations: [
            'Correct. Unfamiliar language can create semantic noise between a clear signal and its meaning.',
            'Feedback would be the listeners’ response showing whether they understood.',
            'The listeners, not the word, are the receivers.',
            'The word is part of the message rather than a new source.',
          ],
        ),
      ),
      _lesson(
        token: 'INFO2',
        title: 'How Societies Remember',
        opening:
            'Human memory can preserve stories and skills across a lifetime, but '
            'shared knowledge becomes more durable when it can exist outside one '
            'person. Speech, writing, copying, printing, libraries, and archives '
            'are not simply older technologies; each changes who can preserve, '
            'compare, and distribute information.',
        blocks: [
          _definitions('INFO2B', 'Preserving Knowledge', const {
            'Oral tradition':
                'Knowledge maintained and transmitted through speech, performance, and memory.',
            'Writing system':
                'A conventional set of visible marks that represents language or meaning.',
            'Archive':
                'An organized collection preserved because of its continuing value or evidence.',
            'Metadata':
                'Information about an item, such as creator, date, subject, or format.',
          }),
          _paragraph(
            'INFO2C',
            'Every preservation method has strengths and limits. Oral traditions '
                'can retain performance, relationship, and living interpretation. '
                'Written records can be compared across distance and time. Printing '
                'makes consistent copies inexpensive at scale. Digital copies are '
                'fast to reproduce but still depend on storage, formats, and care.',
            title: 'No medium is permanent by itself',
          ),
          _highlight(
            'INFO2D',
            'Copies Need Provenance',
            'A perfect-looking copy can lose its meaning if we do not know who '
                'created it, when, why, or whether it was altered.',
          ),
          _bullets('INFO2E', const [
            'Catalogs and indexes help people discover what a collection contains.',
            'Multiple copies in different places protect against a single loss.',
            'Open formats and planned migration help digital records survive changing software.',
            'Selection matters: what a society preserves shapes what later people can know.',
          ]),
        ],
        quiz: _quiz(
          token: 'INFO2Q',
          question: 'Why is metadata important for a historical photograph?',
          options: [
            'It supplies context such as creator, place, and date',
            'It makes the image physically indestructible',
            'It guarantees every caption is unbiased',
            'It removes the need to preserve the photograph',
          ],
          correctIndex: 0,
          hint: 'A picture shows a scene but may not identify its origin.',
          explanations: [
            'Correct. Contextual records make the photograph easier to interpret, find, and verify.',
            'Metadata cannot protect an object from every form of damage.',
            'Descriptive records can contain mistakes or bias and still require evaluation.',
            'Metadata complements preservation; it does not replace the item.',
          ],
        ),
      ),
      _lesson(
        token: 'INFO3',
        title: 'From Waves to Bits',
        opening:
            'Sound in air varies continuously as pressure waves. A microphone '
            'turns those variations into an electrical signal. A digital system '
            'then represents measurements of that signal with numbers, allowing '
            'the information to be stored, copied, processed, and transmitted.',
        blocks: [
          _definitions('INFO3B', 'Encoding a Signal', const {
            'Analog signal':
                'A signal that varies continuously in relation to what it represents.',
            'Digital representation':
                'Information encoded as a finite sequence of discrete values.',
            'Bit':
                'A binary digit with one of two values, usually written 0 or 1.',
            'Byte':
                'A group of eight bits used as a common unit of digital storage.',
            'Sampling':
                'Measuring a continuous signal at a sequence of moments.',
          }),
          _paragraph(
            'INFO3C',
            'Bits are symbols, not tiny pieces of the original sound or picture. '
                'A code gives the bit patterns meaning. The same physical storage can '
                'represent text, color, music, or instructions because software '
                'interprets each sequence according to an agreed format.',
            title: 'Bits need an agreed code',
          ),
          _highlight(
            'INFO3D',
            'Compression Is a Tradeoff',
            'Lossless compression saves space while preserving every encoded '
                'detail. Lossy compression saves more by discarding details a '
                'design considers less important. The best choice depends on use.',
          ),
          _bullets('INFO3E', const [
            'More frequent samples can represent faster changes in a signal.',
            'More levels can represent each measurement with finer precision.',
            'Error-detection codes help a receiver notice data changed in transit.',
            'Digital copying can reproduce the encoded pattern without adding gradual generational noise.',
          ]),
        ],
        quiz: _quiz(
          token: 'INFO3Q',
          question: 'What gives a sequence of bits meaning as text or sound?',
          options: [
            'An agreed encoding and file format',
            'The bits knowing what they represent',
            'The color of the storage device',
            'A rule that every byte must be a photograph',
          ],
          correctIndex: 0,
          hint:
              'The same symbols can be interpreted in different ways under different rules.',
          explanations: [
            'Correct. Systems need shared conventions for interpreting bit patterns.',
            'Bits are physical or logical states; they do not understand their meaning.',
            'Device color has no role in decoding the information.',
            'Bytes can encode many kinds of information, not only images.',
          ],
        ),
      ),
      _lesson(
        token: 'INFO4',
        title: 'A Network of Networks',
        opening:
            'The internet is global infrastructure that connects many independent '
            'networks. It is not one giant computer and it is not the same thing '
            'as the web. The web is one service that uses the internet, alongside '
            'email, messaging, voice calls, games, and many others.',
        blocks: [
          _definitions('INFO4B', 'How Data Finds a Path', const {
            'Packet':
                'A formatted unit carrying part of a message plus control information.',
            'Router':
                'A device or system that forwards packets between networks.',
            'Protocol':
                'A shared set of rules for formatting and exchanging information.',
            'IP address':
                'A numerical address used to identify an interface on an internet network.',
            'Domain Name System':
                'A distributed system that helps translate names into network information such as IP addresses.',
          }),
          _paragraph(
            'INFO4C',
            'When you request a webpage, the device first needs network '
                'information for the site’s name. It then sends packets through '
                'routers toward a server. Packets may take different paths. Protocols '
                'help the endpoints order data, detect loss, and interpret the request '
                'and response.',
            title: 'A simplified journey',
          ),
          _highlight(
            'INFO4D',
            'Shared Rules Enable Diversity',
            'Networks and devices can be owned, built, and operated differently '
                'yet still communicate because they implement common protocols.',
          ),
          _steps('INFO4E', const [
            'A human-readable name is resolved to useful network information.',
            'The message is divided and wrapped into packets.',
            'Routers forward packets across connected networks.',
            'The destination and sender use protocols to reconstruct a meaningful exchange.',
          ]),
        ],
        quiz: _quiz(
          token: 'INFO4Q',
          question: 'What is the main job of a router?',
          options: [
            'Forward packets between networks',
            'Write the content of every webpage',
            'Decide whether every online claim is true',
            'Turn all digital files into paper',
          ],
          correctIndex: 0,
          hint: 'Focus on moving data toward a destination.',
          explanations: [
            'Correct. Routers inspect network information and forward packets along possible paths.',
            'Web authors and servers provide content; routers transport packets.',
            'Network delivery does not verify the truth of the information carried.',
            'Routers move digital traffic rather than printing files.',
          ],
        ),
      ),
      _lesson(
        token: 'INFO5',
        title: 'How Search and Recommendations Choose',
        opening:
            'The open web contains far more pages than anyone could read. Search '
            'engines build indexes so they can retrieve possible matches quickly, '
            'then rank those matches. Recommendation systems rank items too, but '
            'often predict what a particular person is likely to watch, read, or do next.',
        blocks: [
          _definitions('INFO5B', 'Finding and Ranking', const {
            'Index':
                'An organized representation that supports fast retrieval.',
            'Query':
                'The words or other input a person uses to request information.',
            'Ranking':
                'Ordering possible results according to selected signals and goals.',
            'Personalization':
                'Adapting results using information about a person or similar users.',
          }),
          _paragraph(
            'INFO5C',
            'A ranking system may consider words on a page, links, freshness, '
                'location, language, quality signals, and behavior. The exact mix '
                'depends on the system and changes over time. A top result is not a '
                'certificate of truth; it is the output of a ranking process.',
            title: 'Ranked is not the same as verified',
          ),
          _highlight(
            'INFO5D',
            'Every Ranking Has an Objective',
            'A system optimized for relevance, watch time, sales, safety, or '
                'novelty will make different choices. Ask what behavior the '
                'ranking rewards.',
          ),
          _bullets('INFO5E', const [
            'Use specific nouns and phrases when a broad query returns noise.',
            'Open promising sources and evaluate them beyond the result snippet.',
            'Change the query to seek disagreement, evidence, or the original document.',
            'Separate “interesting to me” from “reliable for this claim.”',
          ]),
        ],
        quiz: _quiz(
          token: 'INFO5Q',
          question:
              'A page appears first in search results. What can you safely conclude from rank alone?',
          options: [
            'The system ranked it highly for this query and context',
            'Every factual statement on the page is true',
            'No other source is worth opening',
            'The page has no commercial motive',
          ],
          correctIndex: 0,
          hint:
              'Ranking retrieves and orders; verification is a separate task.',
          explanations: [
            'Correct. High rank describes the system’s output, not a complete evaluation of truth or motive.',
            'Search position cannot certify every statement on a page.',
            'Comparison across sources is often essential.',
            'Commercial and noncommercial pages can both rank highly.',
          ],
        ),
      ),
      _lesson(
        token: 'INFO6',
        title: 'Check Before You Share',
        opening:
            'Online information often reaches us without the context that once '
            'surrounded it. A cropped image, old video, confident caption, or '
            'screenshot of a headline can travel farther than its source. '
            'Verification restores the missing chain from claim to evidence.',
        blocks: [
          _definitions('INFO6B', 'A Verification Toolkit', const {
            'Claim': 'A statement presented as true and open to evaluation.',
            'Evidence':
                'Information that supports, weakens, or helps test a claim.',
            'Provenance':
                'The origin and history of an item or piece of information.',
            'Corroboration':
                'Independent evidence that supports the same account.',
            'Lateral reading':
                'Leaving a page to investigate its source and claim elsewhere.',
          }),
          _paragraph(
            'INFO6C',
            'A source can be expert in one field and unreliable in another. '
                'Instead of asking whether a person or site is “good” in general, '
                'ask whether this source is in a position to know this claim, shows '
                'its evidence, represents it fairly, and can be checked independently.',
            title: 'Authority is claim-specific',
          ),
          _highlight(
            'INFO6D',
            'Pause Is a Powerful Tool',
            'Strong emotion and urgency make sharing feel useful before checking. '
                'A short pause protects your attention, privacy, and reputation—and '
                'slows false information at the moment it needs speed.',
          ),
          _steps('INFO6E', const [
            'State the exact claim instead of reacting to the whole post.',
            'Trace the item to its earliest available source and original context.',
            'Investigate who made it, their expertise, evidence, date, and incentives.',
            'Check independent, relevant sources and revise your confidence.',
            'Share with context, or do not share when verification remains weak.',
          ]),
        ],
        quiz: _quiz(
          token: 'INFO6Q',
          question:
              'A dramatic image is said to show an event happening today. What is the best first verification move?',
          options: [
            'Trace the image and caption toward their original source and date',
            'Share quickly so other people can decide',
            'Trust it because the image looks professional',
            'Reject it only because it is dramatic',
          ],
          correctIndex: 0,
          hint: 'Recover provenance before deciding what the image proves.',
          explanations: [
            'Correct. The original source, date, and context can reveal whether the image matches the claim.',
            'Rapid sharing spreads the claim before its evidence has been checked.',
            'Visual polish does not establish when, where, or why an image was made.',
            'Strong emotion is a reason to pause, not proof that a claim is false.',
          ],
        ),
      ),
    ],
  );
}
