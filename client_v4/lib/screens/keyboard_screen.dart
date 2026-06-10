import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/controller_state.dart';
import '../widgets/battery_widget.dart';
import '../widgets/connection_overlay.dart';
import 'gamepad_screen.dart';
import 'mouse_screen.dart';
import 'discovery_screen.dart';

/// Key definition for rendering the keyboard layout.
class _Key {
  final String label;
  final int vk;
  final double flex;
  const _Key(this.label, this.vk, {this.flex = 1.0});
}

class KeyboardScreen extends StatelessWidget {
  const KeyboardScreen({super.key});

  static const List<List<_Key>> _rows = [
    // Row 1: Esc + F-keys
    [
      _Key('ESC', 0x1B, flex: 1.2),
      _Key('F1', 0x70), _Key('F2', 0x71), _Key('F3', 0x72), _Key('F4', 0x73),
      _Key('F5', 0x74), _Key('F6', 0x75), _Key('F7', 0x76), _Key('F8', 0x77),
      _Key('F9', 0x78), _Key('F10', 0x79), _Key('F11', 0x7A), _Key('F12', 0x7B),
    ],
    // Row 2: numbers
    [
      _Key('`', 0xC0), _Key('1', 0x31), _Key('2', 0x32), _Key('3', 0x33),
      _Key('4', 0x34), _Key('5', 0x35), _Key('6', 0x36), _Key('7', 0x37),
      _Key('8', 0x38), _Key('9', 0x39), _Key('0', 0x30),
      _Key('-', 0xBD), _Key('=', 0xBB), _Key('⌫', 0x08, flex: 1.8),
    ],
    // Row 3: QWERTY
    [
      _Key('TAB', 0x09, flex: 1.5), _Key('Q', 0x51), _Key('W', 0x57), _Key('E', 0x45),
      _Key('R', 0x52), _Key('T', 0x54), _Key('Y', 0x59), _Key('U', 0x55),
      _Key('I', 0x49), _Key('O', 0x4F), _Key('P', 0x50),
      _Key('[', 0xDB), _Key(']', 0xDD), _Key('\\', 0xDC, flex: 1.5),
    ],
    // Row 4: ASDF
    [
      _Key('CAPS', 0x14, flex: 1.8), _Key('A', 0x41), _Key('S', 0x53), _Key('D', 0x44),
      _Key('F', 0x46), _Key('G', 0x47), _Key('H', 0x48), _Key('J', 0x4A),
      _Key('K', 0x4B), _Key('L', 0x4C),
      _Key(';', 0xBA), _Key('\'', 0xDE), _Key('ENTER', 0x0D, flex: 2.2),
    ],
    // Row 5: ZXCV
    [
      _Key('SHIFT', 0x10, flex: 2.2), _Key('Z', 0x5A), _Key('X', 0x58), _Key('C', 0x43),
      _Key('V', 0x56), _Key('B', 0x42), _Key('N', 0x4E), _Key('M', 0x4D),
      _Key(',', 0xBC), _Key('.', 0xBE), _Key('/', 0xBF), _Key('SHIFT', 0x10, flex: 2.2),
    ],
    // Row 6: bottom (FN key added between CTRL and WIN)
    [
      _Key('CTRL', 0x11, flex: 1.4), _Key('FN', 0xFF, flex: 1.1), _Key('WIN', 0x5B, flex: 1.1), _Key('ALT', 0x12, flex: 1.1),
      _Key('SPACE', 0x20, flex: 5.0),
      _Key('ALT', 0x12, flex: 1.1), _Key('CTRL', 0x11, flex: 1.4),
      _Key('◀', 0x25), _Key('▲', 0x26), _Key('▼', 0x28), _Key('▶', 0x27),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return ConnectionOverlay(child: _KeyboardBody());
  }
}

class _KeyboardBody extends StatefulWidget {
  @override
  State<_KeyboardBody> createState() => _KeyboardBodyState();
}

class _KeyboardBodyState extends State<_KeyboardBody> {
  final Set<int> _pressed = {};
  bool _fnActive = false;

  void _down(int vk) {
    if (vk == 0xFF) {
      setState(() => _fnActive = !_fnActive);
      return;
    }
    final actualVk = _getVk(vk);
    setState(() => _pressed.add(actualVk));
    context.read<ControllerState>().keyDown(actualVk);
  }

  void _up(int vk) {
    if (vk == 0xFF) return;
    final actualVk = _getVk(vk);
    setState(() => _pressed.remove(actualVk));
    context.read<ControllerState>().keyUp(actualVk);
  }

  String _getLabel(_Key key) {
    if (!_fnActive) return key.label;
    switch (key.vk) {
      case 0x70: return 'MUTE';
      case 0x71: return 'VOL-';
      case 0x72: return 'VOL+';
      case 0x73: return 'PLAY';
      case 0x74: return 'PREV';
      case 0x75: return 'NEXT';
      case 0x76: return 'BR-';
      case 0x77: return 'BR+';
      case 0x78: return 'INS';
      case 0x79: return 'DEL';
      case 0x7A: return 'PRTSC';
      case 0x7B: return 'PAUSE';
      case 0x25: return 'HOME';
      case 0x26: return 'PGUP';
      case 0x28: return 'PGDN';
      case 0x27: return 'END';
      default: return key.label;
    }
  }

  int _getVk(int vk) {
    if (!_fnActive) return vk;
    switch (vk) {
      case 0x70: return 0xAD; // Mute
      case 0x71: return 0xAE; // Vol Down
      case 0x72: return 0xAF; // Vol Up
      case 0x73: return 0xB3; // Play/Pause
      case 0x74: return 0xB1; // Prev
      case 0x75: return 0xB0; // Next
      case 0x76: return 0xF5; // Brightness Down
      case 0x77: return 0xF6; // Brightness Up
      case 0x78: return 0x2D; // Insert
      case 0x79: return 0x2E; // Delete
      case 0x7A: return 0x2C; // Print Screen
      case 0x7B: return 0x13; // Pause/Break
      case 0x25: return 0x24; // Home
      case 0x26: return 0x21; // Page Up
      case 0x28: return 0x22; // Page Down
      case 0x27: return 0x23; // End
      default: return vk;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(state: state),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  children: KeyboardScreen._rows.map((row) {
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: row.map((key) {
                            final isFnKey = key.vk == 0xFF;
                            final activeVk = _getVk(key.vk);
                            final isActive = isFnKey ? _fnActive : _pressed.contains(activeVk);
                            
                            return Expanded(
                              flex: (key.flex * 10).round(),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                                child: GestureDetector(
                                  onTapDown: (_) => _down(key.vk),
                                  onTapUp: (_) => _up(key.vk),
                                  onTapCancel: () => _up(key.vk),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 60),
                                    decoration: BoxDecoration(
                                      gradient: isActive
                                          ? const LinearGradient(
                                              colors: [Color(0x3000E5FF), Color(0x1500E5FF)],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            )
                                          : LinearGradient(
                                              colors: [Colors.white.withOpacity(0.08), Colors.white.withOpacity(0.03)],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            ),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isActive ? const Color(0xFF00E5FF) : Colors.white.withOpacity(0.05),
                                        width: isActive ? 1.5 : 1.0,
                                      ),
                                      boxShadow: [
                                        if (isActive)
                                          const BoxShadow(color: Color(0x4400E5FF), blurRadius: 12, spreadRadius: 1)
                                        else
                                          BoxShadow(color: Colors.black.withOpacity(0.4), offset: const Offset(0, 2), blurRadius: 2),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _getLabel(key),
                                        style: TextStyle(
                                          color: isActive ? const Color(0xFF00E5FF) : Colors.white54,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final ControllerState state;
  const _TopBar({required this.state});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: state.connected ? const Color(0xFF00FF88) : const Color(0xFFFF3D71))),
          const SizedBox(width: 6),
          const Text('KEYBOARD MODE', style: TextStyle(color: Color(0xFF00E5FF), fontSize: 10, fontFamily: 'monospace', letterSpacing: 2)),
          const Spacer(),
          const BatteryWidget(),
          const SizedBox(width: 8),
          _NavChip(label: 'GAMEPAD', onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const GamepadScreen()))),
          const SizedBox(width: 4),
          _NavChip(label: 'MOUSE', onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MouseScreen()))),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () { context.read<ControllerState>().disconnect(); Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const DiscoveryScreen())); },
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFF3D71).withOpacity(0.1), border: Border.all(color: const Color(0xFFFF3D71).withOpacity(0.4)), borderRadius: BorderRadius.circular(6)), child: const Text('DISC', style: TextStyle(fontSize: 9, color: Color(0xFFFF3D71), letterSpacing: 1))),
          ),
        ],
      ),
    );
  }
}

class _NavChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _NavChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: Colors.white.withOpacity(0.04), border: Border.all(color: Colors.white12), borderRadius: BorderRadius.circular(4)),
        child: Text(label, style: const TextStyle(fontSize: 9, color: Colors.white38, letterSpacing: 1)),
      ),
    );
  }
}
