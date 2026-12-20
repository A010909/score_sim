enum WheelType {
  balancedT20,
  finisherT20,
  bowlersBatting,
  outWheel,
  pcoWheel,
}

enum WheelOutcome {
  // Delivery outcomes
  dot,
  one,
  two,
  three,
  four,
  six,
  wide,
  noBall,
  out,

  // Dismissal outcomes
  bowled,
  catchOut,
  stumped,
  lbw,
  runOut,

  // PCO (Fielder 1-11)
  fielder1,
  fielder2,
  fielder3,
  fielder4,
  fielder5,
  fielder6,
  fielder7,
  fielder8,
  fielder9,
  fielder10,
  fielder11,
}

class WheelSegment {
  final String label;
  final double weight;
  final WheelOutcome outcome;

  const WheelSegment({
    required this.label,
    required this.weight,
    required this.outcome,
  });
}

class WheelPreset {
  final WheelType type;
  final String name;
  final List<WheelSegment> segments;

  const WheelPreset({
    required this.type,
    required this.name,
    required this.segments,
  });

  double get totalWeight =>
      segments.fold(0.0, (sum, segment) => sum + segment.weight);
}

class WheelPresets {
  static const balancedT20 = WheelPreset(
    type: WheelType.balancedT20,
    name: 'Balanced T20',
    segments: [
      WheelSegment(label: 'Dot', weight: 13.0, outcome: WheelOutcome.dot),
      WheelSegment(label: '6', weight: 6.0, outcome: WheelOutcome.six),
      WheelSegment(label: 'Wide', weight: 1.5, outcome: WheelOutcome.wide),
      WheelSegment(label: 'Out', weight: 2.1, outcome: WheelOutcome.out),
      WheelSegment(label: 'No Ball', weight: 1.0, outcome: WheelOutcome.noBall),
      WheelSegment(label: '4', weight: 8.0, outcome: WheelOutcome.four),
      WheelSegment(label: 'Dot', weight: 10.0, outcome: WheelOutcome.dot),
      WheelSegment(label: '1', weight: 16.5, outcome: WheelOutcome.one),
      WheelSegment(label: 'Out', weight: 2.0, outcome: WheelOutcome.out),
      WheelSegment(label: '1', weight: 13.5, outcome: WheelOutcome.one),
      WheelSegment(label: '3', weight: 1.0, outcome: WheelOutcome.three),
      WheelSegment(label: '2', weight: 9.0, outcome: WheelOutcome.two),
    ],
  );

  static const finisherT20 = WheelPreset(
    type: WheelType.finisherT20,
    name: 'Finisher T20',
    segments: [
      WheelSegment(label: '1', weight: 20.0, outcome: WheelOutcome.one),
      WheelSegment(label: '6', weight: 9.0, outcome: WheelOutcome.six),
      WheelSegment(label: 'No Ball', weight: 1.0, outcome: WheelOutcome.noBall),
      WheelSegment(label: 'Out', weight: 3.0, outcome: WheelOutcome.out),
      WheelSegment(label: 'Wide', weight: 1.5, outcome: WheelOutcome.wide),
      WheelSegment(label: '4', weight: 9.0, outcome: WheelOutcome.four),
      WheelSegment(label: '3', weight: 1.0, outcome: WheelOutcome.three),
      WheelSegment(label: 'Dot', weight: 11.0, outcome: WheelOutcome.dot),
      WheelSegment(label: '2', weight: 10.0, outcome: WheelOutcome.two),
      WheelSegment(label: '6', weight: 9.0, outcome: WheelOutcome.six),
      WheelSegment(label: 'Out', weight: 3.0, outcome: WheelOutcome.out),
      WheelSegment(label: '4', weight: 9.0, outcome: WheelOutcome.four),
    ],
  );

  static const bowlersBatting = WheelPreset(
    type: WheelType.bowlersBatting,
    name: 'Bowlers Batting',
    segments: [
      WheelSegment(label: 'Out', weight: 1.5, outcome: WheelOutcome.out),
      WheelSegment(label: '1', weight: 27.0, outcome: WheelOutcome.one),
      WheelSegment(label: '2', weight: 1.0, outcome: WheelOutcome.two),
      WheelSegment(label: '3', weight: 0.4, outcome: WheelOutcome.three),
      WheelSegment(label: '4', weight: 0.8, outcome: WheelOutcome.four),
      WheelSegment(label: 'Out', weight: 2.0, outcome: WheelOutcome.out),
      WheelSegment(label: '6', weight: 0.7, outcome: WheelOutcome.six),
      WheelSegment(label: 'Wide', weight: 0.5, outcome: WheelOutcome.wide),
      WheelSegment(label: 'No Ball', weight: 0.5, outcome: WheelOutcome.noBall),
      WheelSegment(label: 'Dot', weight: 13.0, outcome: WheelOutcome.dot),
    ],
  );

  static const outWheel = WheelPreset(
    type: WheelType.outWheel,
    name: 'Out Wheel',
    segments: [
      WheelSegment(label: 'Bowled', weight: 13.0, outcome: WheelOutcome.bowled),
      WheelSegment(label: 'Catch', weight: 7.0, outcome: WheelOutcome.catchOut),
      WheelSegment(label: 'Stumped', weight: 6.0, outcome: WheelOutcome.stumped),
      WheelSegment(label: 'LBW', weight: 5.0, outcome: WheelOutcome.lbw),
      WheelSegment(label: 'Run Out', weight: 1.0, outcome: WheelOutcome.runOut),
    ],
  );

  static const pcoWheel = WheelPreset(
    type: WheelType.pcoWheel,
    name: 'PCO Wheel',
    segments: [
      WheelSegment(label: '1', weight: 1.0, outcome: WheelOutcome.fielder1),
      WheelSegment(label: '2', weight: 1.0, outcome: WheelOutcome.fielder2),
      WheelSegment(label: '3', weight: 1.0, outcome: WheelOutcome.fielder3),
      WheelSegment(label: '4', weight: 1.0, outcome: WheelOutcome.fielder4),
      WheelSegment(label: '5', weight: 1.0, outcome: WheelOutcome.fielder5),
      WheelSegment(label: '6', weight: 1.0, outcome: WheelOutcome.fielder6),
      WheelSegment(label: '7', weight: 1.0, outcome: WheelOutcome.fielder7),
      WheelSegment(label: '8', weight: 1.0, outcome: WheelOutcome.fielder8),
      WheelSegment(label: '9', weight: 1.0, outcome: WheelOutcome.fielder9),
      WheelSegment(label: '10', weight: 1.0, outcome: WheelOutcome.fielder10),
      WheelSegment(label: '11', weight: 1.0, outcome: WheelOutcome.fielder11),
    ],
  );

  static const List<WheelPreset> all = [
    balancedT20,
    finisherT20,
    bowlersBatting,
    outWheel,
    pcoWheel,
  ];

  static WheelPreset byType(WheelType type) {
    return all.firstWhere((preset) => preset.type == type);
  }
}