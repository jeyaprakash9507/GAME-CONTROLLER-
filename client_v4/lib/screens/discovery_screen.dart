import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../state/controller_state.dart';
import 'gamepad_screen.dart';

class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({super.key});
  @override
  State<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends State<DiscoveryScreen> with TickerProviderStateMixin {
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoConnect();
    });
  }

  Future<void> _autoConnect() async {
    setState(() { _loading = true; _error = null; });
    try {
      // Request runtime Bluetooth permissions for Android 12+ compatibility
      final status = await Permission.bluetoothConnect.request();
      if (status != PermissionStatus.granted) {
        setState(() {
          _error = 'Bluetooth Connection permission denied. Please allow Bluetooth permissions in settings.';
        });
        return;
      }
      
      // Request Bluetooth Scan permission as well
      await Permission.bluetoothScan.request();

      final cs = context.read<ControllerState>();
      await cs.connectAuto();
      if (!mounted) return;

      if (cs.status == ConnectionStatus.connected) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const GamepadScreen()),
        );
      } else {
        setState(() { _error = 'Could not find a Bluetooth server. Ensure the server is running and paired.'; });
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); });
    } finally {
      if (mounted) setState(() { _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0A0A0F), Color(0xFF0C1020), Color(0xFF0A0A0F)],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bluetooth, color: const Color(0xFF00E5FF), size: 64),
              const SizedBox(height: 24),
              const Text(
                'AUTO CONNECTING',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 4,
                ),
              ),
              const SizedBox(height: 16),
              if (_loading)
                const CircularProgressIndicator(color: Color(0xFF00E5FF)),
              if (_error != null) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFFF3D71), fontSize: 14),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _autoConnect,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E5FF),
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('RETRY'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
