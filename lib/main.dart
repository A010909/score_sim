import 'package:material_ui/material_ui.dart';

import 'wheel/cricket_wheel_widget.dart';
import 'wheel/wheel_engine.dart';
import 'wheel/wheel_models.dart';
import 'wheel/wheel_selector.dart';

void main() {
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: WheelAutomationTestScreen(),
    ),
  );
}

class WheelAutomationTestScreen extends StatefulWidget {
  const WheelAutomationTestScreen({super.key});

  @override
  State<WheelAutomationTestScreen> createState() =>
      _WheelAutomationTestScreenState();
}

class _WheelAutomationTestScreenState extends State<WheelAutomationTestScreen> {
  final WheelEngine _engine = WheelEngine();
  final WheelSelector _selector = WheelSelector();

  WheelContext _context = const WheelContext(
    format: MatchFormat.t20,
    currentOver: 1,
    strikerRole: BatterRole.balanced,
    strikerRuns: 0,
  );

  String _lastEventText = 'Tap SPIN to test automation';

  void _showStatusDialog(WheelSelection selection) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(selection.preset.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Format: ${_context.format.name.toUpperCase()}'),
            const SizedBox(height: 8),
            Text(
              'Why active:\n${selection.reason}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (_context.isFreeHit) ...[
              const SizedBox(height: 8),
              const Text(
                'FREE HIT ACTIVE',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _handleSpinComplete(WheelSegment landedSegment) {
    final transition = _selector.processSpinOutcome(_context, landedSegment);

    setState(() {
      _lastEventText = transition.summary;
      _context = _context.copyWith(
        phase: transition.nextPhase,
        isFreeHit: transition.nextIsFreeHit,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final selection = _selector.resolveWheel(_context);

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: const Text('T20 Wheel Automation Test'),
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Temporary test controls to simulate match situations
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Over: ${_context.currentOver}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Expanded(
                        child: Slider(
                          value: _context.currentOver.toDouble(),
                          min: 1,
                          max: 20,
                          divisions: 19,
                          label: 'Over ${_context.currentOver}',
                          onChanged: (val) {
                            setState(() {
                              _context = _context.copyWith(
                                currentOver: val.toInt(),
                              );
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SegmentedButton<BatterRole>(
                        segments: const [
                          ButtonSegment(
                            value: BatterRole.balanced,
                            label: Text('Bal'),
                          ),
                          ButtonSegment(
                            value: BatterRole.finisher,
                            label: Text('Fin'),
                          ),
                          ButtonSegment(
                            value: BatterRole.bowler,
                            label: Text('Bowl'),
                          ),
                        ],
                        selected: {_context.strikerRole},
                        onSelectionChanged: (set) {
                          setState(() {
                            _context = _context.copyWith(
                              strikerRole: set.first,
                            );
                          });
                        },
                      ),
                      FilterChip(
                        label: const Text('50+ Runs'),
                        selected: _context.strikerRuns >= 50,
                        onSelected: (selected) {
                          setState(() {
                            _context = _context.copyWith(
                              strikerRuns: selected ? 50 : 0,
                            );
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Wheel Header + Tappable Status Pill (replaces Configuration button)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Wheel',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                InkWell(
                  onTap: () => _showStatusDialog(selection),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _context.isFreeHit
                          ? const Color(0xFFDC2626)
                          : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _context.isFreeHit
                              ? '${selection.preset.name} • FREE HIT'
                              : selection.preset.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.info_outline,
                          color: Colors.white70,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const Spacer(),

            // The Spinning Wheel
            CricketWheelWidget(
              preset: selection.preset,
              engine: _engine,
              size: 290,
              onSpinComplete: _handleSpinComplete,
            ),

            const Spacer(),

            // Result / Event Banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Text(
                _lastEventText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
