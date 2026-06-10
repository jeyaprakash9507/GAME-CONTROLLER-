import 'package:flutter/material.dart';

class TriggerButton extends StatefulWidget {
  final String label;
  final void Function(double value) onChanged;
  final bool isDigital;
  const TriggerButton({super.key, required this.label, required this.onChanged, required this.isDigital});

  @override
  State<TriggerButton> createState() => _TriggerButtonState();
}

class _TriggerButtonState extends State<TriggerButton> {
  double _value = 0.0;
  bool _pressed = false;
  int? _pointerId;

  void _pointerDown(PointerDownEvent e) {
    if (_pointerId != null) return;
    _pointerId = e.pointer;
    setState(() {
      _pressed = true;
      _value = 1.0;
    });
    widget.onChanged(1.0);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointerId) return;
    if (widget.isDigital) return;
    // Section 3: drag analog value
    setState(() {
      _value = (_value - e.delta.dy / 80).clamp(0.0, 1.0); // drag UP to increase, matching visual fill direction
    });
    widget.onChanged(_value);
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointerId) return;
    _pointerId = null;
    setState(() {
      _pressed = false;
      _value = 0.0;
    });
    widget.onChanged(0.0);
  }

  @override
  Widget build(BuildContext context) {
    final bool active = widget.isDigital ? _pressed : _value > 0.01;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _pointerDown,
      onPointerMove: _pointerMove,
      onPointerUp: _pointerUp,
      onPointerCancel: _pointerUp,
      child: SizedBox(
        width: 60, // Minimum tappable width
        height: 48, // Minimum tappable height (48 logical pixels)
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            width: 56,
            height: 36,
            decoration: BoxDecoration(
              color: active ? const Color(0xFF00E5FF).withOpacity(0.25) : Colors.white.withOpacity(0.07),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: active ? const Color(0xFF00E5FF) : Colors.white24, width: active ? 1.5 : 1),
              boxShadow: active ? [const BoxShadow(color: Color(0x4400E5FF), blurRadius: 8)] : [],
            ),
            alignment: Alignment.center,
            child: !widget.isDigital && _value > 0.01
                ? Stack(children: [
                    Positioned(bottom: 0, left: 0, right: 0, child: Container(height: 36 * _value, decoration: BoxDecoration(color: const Color(0xFF00E5FF).withOpacity(0.2), borderRadius: BorderRadius.circular(5)))),
                    Center(child: Text(widget.label, style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1))),
                  ])
                : Text(widget.label, style: TextStyle(color: active ? const Color(0xFF00E5FF) : Colors.white38, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
          ),
        ),
      ),
    );
  }
}
