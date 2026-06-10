import 'package:flutter/material.dart';
import '../state/controller_state.dart';

class ActionButton extends StatefulWidget {
  final String label;
  final Color color;
  final int mask;
  final void Function(int mask, bool pressed) onButton;

  const ActionButton({
    super.key,
    required this.label,
    required this.color,
    required this.mask,
    required this.onButton,
  });

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _pressed = false;
  int? _pointerId;

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.color;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointerId != null) return;
        _pointerId = e.pointer;
        setState(() => _pressed = true);
        widget.onButton(widget.mask, true);
      },
      onPointerUp: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onButton(widget.mask, false);
      },
      onPointerCancel: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onButton(widget.mask, false);
      },
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _pressed ? activeColor.withOpacity(0.6) : activeColor.withOpacity(0.15),
              border: Border.all(
                color: activeColor,
                width: _pressed ? 3 : 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: activeColor.withOpacity(_pressed ? 0.6 : 0.25),
                  blurRadius: _pressed ? 12 : 8,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              widget.label,
              style: TextStyle(
                color: _pressed ? Colors.white : activeColor,
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ActionButtons extends StatelessWidget {
  final void Function(int mask, bool pressed) onButton;
  const ActionButtons({super.key, required this.onButton});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ActionButton(label: 'Y', color: const Color(0xFFFFD700), mask: XBtn.y, onButton: onButton),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ActionButton(label: 'X', color: const Color(0xFF4FC3F7), mask: XBtn.x, onButton: onButton),
            const SizedBox(width: 48, height: 48),
            ActionButton(label: 'B', color: const Color(0xFFFF3D71), mask: XBtn.b, onButton: onButton),
          ],
        ),
        ActionButton(label: 'A', color: const Color(0xFF00FF88), mask: XBtn.a, onButton: onButton),
      ],
    );
  }
}
