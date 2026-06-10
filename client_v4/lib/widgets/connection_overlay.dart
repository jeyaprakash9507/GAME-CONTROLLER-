import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/controller_state.dart';
import '../screens/discovery_screen.dart';

class ConnectionOverlay extends StatelessWidget {
  final Widget child;
  const ConnectionOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    if (state.status == ConnectionStatus.disconnected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const DiscoveryScreen()),
          (route) => false,
        );
      });
      return const Scaffold(
        backgroundColor: Color(0xFF0A0A0F),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF00E5FF)),
        ),
      );
    }
    return Stack(
      children: [
        child,
        if (state.status == ConnectionStatus.reconnecting || state.status == ConnectionStatus.rejected)
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.7),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1117),
                    border: Border.all(color: const Color(0xFFFF3D71).withOpacity(0.5)),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.status == ConnectionStatus.reconnecting) ...[
                        const SizedBox(
                          width: 36, height: 36,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Color(0xFFFF3D71),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text('RECONNECTING…',
                            style: TextStyle(
                                color: Color(0xFFFF3D71),
                                fontSize: 13,
                                fontFamily: 'monospace',
                                letterSpacing: 3)),
                      ] else ...[
                        const Icon(Icons.error_outline_rounded, color: Color(0xFFFF3D71), size: 48),
                        const SizedBox(height: 16),
                        const Text('CONNECTION REJECTED',
                            style: TextStyle(
                                color: Color(0xFFFF3D71),
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                                letterSpacing: 2)),
                      ],
                      const SizedBox(height: 20),
                      TextButton(
                        onPressed: () {
                          state.disconnect();
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(builder: (_) => const DiscoveryScreen()),
                          );
                        },
                        child: Text(state.status == ConnectionStatus.reconnecting ? 'Cancel' : 'Go Back', style: const TextStyle(color: Colors.white70)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
