import 'package:flutter/material.dart';
import '../models/profile.dart';

class MacroButton extends StatelessWidget {
  final MacroDef macro;
  final bool running;
  final VoidCallback onTap;

  const MacroButton({
    super.key,
    required this.macro,
    required this.running,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: running ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: running
              ? const Color(0xFFFFD700).withOpacity(0.15)
              : Colors.white.withOpacity(0.07),
          border: Border.all(
            color: running ? const Color(0xFFFFD700) : Colors.white24,
          ),
          borderRadius: BorderRadius.circular(8),
          boxShadow: running
              ? [const BoxShadow(color: Color(0x44FFD700), blurRadius: 8)]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              running ? Icons.flash_on : Icons.flash_auto,
              color: running ? const Color(0xFFFFD700) : Colors.white38,
              size: 14,
            ),
            const SizedBox(width: 6),
            Text(
              macro.label,
              style: TextStyle(
                color: running ? const Color(0xFFFFD700) : Colors.white54,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
