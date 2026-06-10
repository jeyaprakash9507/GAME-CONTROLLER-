import 'package:flutter/material.dart';
import '../state/controller_state.dart';

class DPad extends StatelessWidget {
  final void Function(int mask, bool pressed) onDirectionChanged;
  const DPad({super.key, required this.onDirectionChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DPadArrow(icon: Icons.keyboard_arrow_up, mask: XBtn.dpadUp, onDirectionChanged: onDirectionChanged),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DPadArrow(icon: Icons.keyboard_arrow_left, mask: XBtn.dpadLeft, onDirectionChanged: onDirectionChanged),
            const SizedBox(width: 48, height: 48),
            DPadArrow(icon: Icons.keyboard_arrow_right, mask: XBtn.dpadRight, onDirectionChanged: onDirectionChanged),
          ],
        ),
        DPadArrow(icon: Icons.keyboard_arrow_down, mask: XBtn.dpadDown, onDirectionChanged: onDirectionChanged),
      ],
    );
  }
}

class DPadArrow extends StatefulWidget {
  final IconData icon;
  final int mask;
  final void Function(int mask, bool pressed) onDirectionChanged;

  const DPadArrow({
    super.key,
    required this.icon,
    required this.mask,
    required this.onDirectionChanged,
  });

  @override
  State<DPadArrow> createState() => _DPadArrowState();
}

class _DPadArrowState extends State<DPadArrow> {
  bool _pressed = false;
  int? _pointerId;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointerId != null) return;
        _pointerId = e.pointer;
        setState(() => _pressed = true);
        widget.onDirectionChanged(widget.mask, true);
      },
      onPointerUp: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onDirectionChanged(widget.mask, false);
      },
      onPointerCancel: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onDirectionChanged(widget.mask, false);
      },
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _pressed ? const Color(0xFF00E5FF).withOpacity(0.3) : Colors.white.withOpacity(0.07),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: _pressed ? const Color(0xFF00E5FF) : Colors.white12,
              ),
            ),
            child: Icon(widget.icon, color: _pressed ? const Color(0xFF00E5FF) : Colors.white70, size: 20),
          ),
        ),
      ),
    );
  }
}
