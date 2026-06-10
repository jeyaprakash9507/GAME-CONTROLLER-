import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/controller_state.dart';
import '../widgets/touchpad.dart';
import '../widgets/battery_widget.dart';
import '../widgets/connection_overlay.dart';
import 'gamepad_screen.dart';
import 'keyboard_screen.dart';
import 'discovery_screen.dart';

class MouseScreen extends StatelessWidget {
  const MouseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ConnectionOverlay(child: _MouseBody());
  }
}

class _MouseBody extends StatelessWidget {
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
              child: Row(
                children: [
                  // ── Left sidebar ─────────────────────────────────────────
                  Container(
                    width: 76,
                    margin: const EdgeInsets.only(left: 6, top: 6, bottom: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.02),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // SCR↑ — FIX: uses sendScroll, not sendMouseMove
                        _ScrollBtn(
                          label: 'SCR↑',
                          icon: Icons.keyboard_arrow_up_rounded,
                          onDown: () => context.read<ControllerState>().sendScroll(0, -3),
                          onUp: () {},
                        ),
                        const SizedBox(height: 8),
                        // Middle mouse button
                        _ScrollBtn(
                          label: 'MID',
                          icon: Icons.mouse,
                          onDown: () => context.read<ControllerState>().mouseButtonDown(2),
                          onUp: () => context.read<ControllerState>().mouseButtonUp(2),
                        ),
                        const SizedBox(height: 8),
                        // SCR↓ — FIX: uses sendScroll, not sendMouseMove
                        _ScrollBtn(
                          label: 'SCR↓',
                          icon: Icons.keyboard_arrow_down_rounded,
                          onDown: () => context.read<ControllerState>().sendScroll(0, 3),
                          onUp: () {},
                        ),
                        const SizedBox(height: 20),
                        // Speed label
                        const Text(
                          'SPD',
                          style: TextStyle(
                            color: Colors.white24,
                            fontSize: 8,
                            letterSpacing: 1.5,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 4),
                        // Speed value badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E5FF).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.3)),
                          ),
                          child: Text(
                            state.mouseSpeed.toString(),
                            style: const TextStyle(
                              color: Color(0xFF00E5FF),
                              fontSize: 9,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Vertical speed slider
                        RotatedBox(
                          quarterTurns: 3,
                          child: SizedBox(
                            width: 64,
                            child: SliderTheme(
                              data: SliderThemeData(
                                trackHeight: 2,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                                activeTrackColor: const Color(0xFF00E5FF),
                                inactiveTrackColor: Colors.white10,
                                thumbColor: const Color(0xFF00E5FF),
                                overlayColor: const Color(0xFF00E5FF).withOpacity(0.2),
                              ),
                              child: Slider(
                                value: state.mouseSpeed.toDouble(),
                                min: 0.0,
                                max: 100.0,
                                onChanged: (v) =>
                                    context.read<ControllerState>().setMouseSpeed(v.round()),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ── Touchpad center ──────────────────────────────────────
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          // Touchpad surface
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF00E5FF).withOpacity(0.06),
                                    blurRadius: 20,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: Touchpad(
                                height: double.infinity,
                                state: state,
                                onDelta: (dx, dy) =>
                                    context.read<ControllerState>().sendMouseMove(dx, dy),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          // Left / Right click buttons
                          Row(
                            children: [
                              Expanded(
                                child: _BigMouseBtn(
                                  label: 'LEFT CLICK',
                                  icon: Icons.touch_app,
                                  onDown: () =>
                                      context.read<ControllerState>().mouseButtonDown(0),
                                  onUp: () =>
                                      context.read<ControllerState>().mouseButtonUp(0),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _BigMouseBtn(
                                  label: 'RIGHT CLICK',
                                  icon: Icons.ads_click,
                                  onDown: () =>
                                      context.read<ControllerState>().mouseButtonDown(1),
                                  onUp: () =>
                                      context.read<ControllerState>().mouseButtonUp(1),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Top bar ──────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final ControllerState state;
  const _TopBar({required this.state});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Row(
        children: [
          // Status dot with glow
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: state.connected
                  ? const Color(0xFF00FF88)
                  : const Color(0xFFFF3D71),
              boxShadow: [
                BoxShadow(
                  color: (state.connected
                          ? const Color(0xFF00FF88)
                          : const Color(0xFFFF3D71))
                      .withOpacity(0.7),
                  blurRadius: 6,
                )
              ],
            ),
          ),
          const SizedBox(width: 7),
          const Text(
            'MOUSE',
            style: TextStyle(
              color: Color(0xFF00E5FF),
              fontSize: 10,
              fontFamily: 'monospace',
              letterSpacing: 2.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          const BatteryWidget(),
          const SizedBox(width: 8),
          _NavChip(
            label: 'PAD',
            onTap: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const GamepadScreen())),
          ),
          const SizedBox(width: 4),
          _NavChip(
            label: 'KBD',
            onTap: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const KeyboardScreen())),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              context.read<ControllerState>().disconnect();
              Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const DiscoveryScreen()));
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFF3D71).withOpacity(0.1),
                border: Border.all(color: const Color(0xFFFF3D71).withOpacity(0.4)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'DISC',
                style: TextStyle(fontSize: 9, color: Color(0xFFFF3D71), letterSpacing: 1),
              ),
            ),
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          border: Border.all(color: Colors.white12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: Colors.white54,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}

// ── Scroll / side button ──────────────────────────────────────────────────────

class _ScrollBtn extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onDown;
  final VoidCallback onUp;
  const _ScrollBtn({
    required this.label,
    required this.icon,
    required this.onDown,
    required this.onUp,
  });

  @override
  State<_ScrollBtn> createState() => _ScrollBtnState();
}

class _ScrollBtnState extends State<_ScrollBtn> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _pressed = true);
        widget.onDown();
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onUp();
      },
      onTapCancel: () {
        setState(() => _pressed = false);
        widget.onUp();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: 54,
        height: 40,
        decoration: BoxDecoration(
          color: _pressed
              ? const Color(0xFF00E5FF).withOpacity(0.18)
              : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _pressed
                ? const Color(0xFF00E5FF).withOpacity(0.8)
                : Colors.white12,
          ),
          boxShadow: _pressed
              ? [const BoxShadow(color: Color(0x3300E5FF), blurRadius: 12)]
              : [],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              widget.icon,
              size: 16,
              color: _pressed ? const Color(0xFF00E5FF) : Colors.white38,
            ),
            Text(
              widget.label,
              style: TextStyle(
                color: _pressed ? const Color(0xFF00E5FF) : Colors.white24,
                fontSize: 7,
                letterSpacing: 0.5,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Big click buttons ─────────────────────────────────────────────────────────

class _BigMouseBtn extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onDown;
  final VoidCallback onUp;
  const _BigMouseBtn({
    required this.label,
    required this.icon,
    required this.onDown,
    required this.onUp,
  });

  @override
  State<_BigMouseBtn> createState() => _BigMouseBtnState();
}

class _BigMouseBtnState extends State<_BigMouseBtn> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        setState(() => _pressed = true);
        widget.onDown();
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onUp();
      },
      onTapCancel: () {
        setState(() => _pressed = false);
        widget.onUp();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        height: 52,
        decoration: BoxDecoration(
          gradient: _pressed
              ? const LinearGradient(
                  colors: [Color(0x3000E5FF), Color(0x1800E5FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: _pressed ? null : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _pressed
                ? const Color(0xFF00E5FF)
                : Colors.white.withOpacity(0.12),
            width: _pressed ? 1.5 : 1.0,
          ),
          boxShadow: _pressed
              ? [
                  const BoxShadow(
                    color: Color(0x3300E5FF),
                    blurRadius: 14,
                    spreadRadius: 1,
                  )
                ]
              : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              widget.icon,
              size: 16,
              color: _pressed ? const Color(0xFF00E5FF) : Colors.white38,
            ),
            const SizedBox(width: 6),
            Text(
              widget.label,
              style: TextStyle(
                color: _pressed ? const Color(0xFF00E5FF) : Colors.white38,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
