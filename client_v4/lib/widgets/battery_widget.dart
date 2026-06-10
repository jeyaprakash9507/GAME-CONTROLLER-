import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/controller_state.dart';

class BatteryWidget extends StatelessWidget {
  const BatteryWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    final level = state.batteryLevel;
    final bState = state.batteryState;

    if (level < 0) return const SizedBox.shrink();

    Color color;
    if (bState == BatteryState.charging) {
      color = const Color(0xFF00E5FF);
    } else if (level <= 20) {
      color = const Color(0xFFFF3D71);
    } else if (level <= 40) {
      color = const Color(0xFFFFD700);
    } else {
      color = const Color(0xFF00FF88);
    }

    IconData icon;
    if (bState == BatteryState.charging) {
      icon = Icons.battery_charging_full;
    } else if (level <= 10) {
      icon = Icons.battery_alert;
    } else if (level <= 20) {
      icon = Icons.battery_1_bar;
    } else if (level <= 40) {
      icon = Icons.battery_2_bar;
    } else if (level <= 60) {
      icon = Icons.battery_4_bar;
    } else if (level <= 80) {
      icon = Icons.battery_5_bar;
    } else {
      icon = Icons.battery_full;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 2),
        Text('$level%',
            style: TextStyle(
                color: color, fontSize: 10, fontFamily: 'monospace', letterSpacing: 1)),
      ],
    );
  }
}
