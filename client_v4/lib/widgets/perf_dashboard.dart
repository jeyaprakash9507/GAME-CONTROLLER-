import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/controller_state.dart';

/// Collapsible performance overlay — shown in top-right of any control screen.
class PerfDashboard extends StatelessWidget {
  const PerfDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    if (!state.showDashboard) {
      return GestureDetector(
        onTap: state.toggleDashboard,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white12),
          ),
          child: Text(
            '${state.perfStats.latencyMs}ms · ${state.perfStats.quality}',
            style: const TextStyle(color: Colors.white38, fontSize: 9, fontFamily: 'monospace'),
          ),
        ),
      );
    }

    final stats = state.perfStats;
    final qualityColor = _qualityColor(stats.quality);

    return GestureDetector(
      onTap: state.toggleDashboard,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0A0F).withOpacity(0.92),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: qualityColor.withOpacity(0.5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 6, height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: qualityColor,
                boxShadow: [BoxShadow(color: qualityColor.withOpacity(0.8), blurRadius: 4)],
              ),
            ),
            const SizedBox(width: 6),
            Text(stats.quality.toUpperCase(),
                style: TextStyle(color: qualityColor, fontSize: 10,
                    fontFamily: 'monospace', fontWeight: FontWeight.w700, letterSpacing: 1)),
          ]),
          const SizedBox(height: 6),
          _Row('LATENCY', '${stats.latencyMs} ms',       qualityColor),
          _Row('PKT LOSS', '${stats.pktLossPct}%',        Colors.white54),
          _Row('GAME FPS', '${stats.fps}',                Colors.white54),
          _Row('BATTERY',  '${state.batteryLevel}%',       Colors.white54),
        ]),
      ),
    );
  }

  Color _qualityColor(String q) {
    switch (q) {
      case 'Excellent': return const Color(0xFF00FF88);
      case 'Good':      return const Color(0xFF00E5FF);
      case 'Fair':      return Colors.orange;
      default:          return const Color(0xFFFF3D71);
    }
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  const _Row(this.label, this.value, this.valueColor);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(children: [
        SizedBox(
          width: 68,
          child: Text(label,
              style: const TextStyle(color: Colors.white24, fontSize: 9,
                  fontFamily: 'monospace', letterSpacing: 1)),
        ),
        Text(value,
            style: TextStyle(color: valueColor, fontSize: 9,
                fontFamily: 'monospace', fontWeight: FontWeight.w700)),
      ]),
    );
  }
}
