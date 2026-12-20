import 'package:material_ui/material_ui.dart';

import 'wheel/cricket_wheel_widget.dart';
import 'wheel/wheel_engine.dart';
import 'wheel/wheel_models.dart';

void main() {
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: WheelTestScreen(),
    ),
  );
}

class WheelTestScreen extends StatefulWidget {
  const WheelTestScreen({super.key});

  @override
  State<WheelTestScreen> createState() => _WheelTestScreenState();
}

class _WheelTestScreenState extends State<WheelTestScreen> {
  final WheelEngine _engine = WheelEngine();
  WheelPreset _activePreset = WheelPresets.balancedT20;
  WheelSegment? _lastResult;

  void _openConfigSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Select Wheel Preset',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              ...WheelPresets.all.map((preset) {
                final isSelected = preset.type == _activePreset.type;
                return ListTile(
                  title: Text(preset.name),
                  subtitle: Text('${preset.segments.length} slices'),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : null,
                  onTap: () {
                    setState(() {
                      _activePreset = preset;
                      _lastResult = null;
                    });
                    Navigator.pop(context);
                  },
                );
              }),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: const Text('Wheel Test'),
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Header row matching your wireframe's Wheel + Configuration bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Wheel',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.black54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _activePreset.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _openConfigSheet,
                  icon: const Icon(Icons.settings, size: 18),
                  label: const Text('Configuration'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E293B),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),

            const Spacer(),

            // The Wheel
            CricketWheelWidget(
              preset: _activePreset,
              engine: _engine,
              size: 310,
              onSpinComplete: (segment) {
                setState(() {
                  _lastResult = segment;
                });
              },
            ),

            const Spacer(),

            // Result verification banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Text(
                _lastResult == null
                    ? 'Tap SPIN to test'
                    : 'Result: ${_lastResult!.label} (${_lastResult!.outcome.name})',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
