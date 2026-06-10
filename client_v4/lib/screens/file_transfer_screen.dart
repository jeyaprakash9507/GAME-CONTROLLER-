import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/controller_state.dart';
import '../widgets/connection_overlay.dart';
import '../widgets/perf_dashboard.dart';
import 'discovery_screen.dart';
import 'gamepad_screen.dart';
import 'keyboard_screen.dart';
import 'mouse_screen.dart';
import 'stream_deck_screen.dart';

class FileTransferScreen extends StatelessWidget {
  const FileTransferScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      ConnectionOverlay(child: _FileTransferBody());
}

class _FileTransferBody extends StatefulWidget {
  const _FileTransferBody();
  @override
  State<_FileTransferBody> createState() => _FileTransferBodyState();
}

class _FileTransferBodyState extends State<_FileTransferBody> {
  bool _picking = false;

  Future<void> _pickAndSend(ControllerState state) async {
    if (_picking || state.fileTransfer.status == FileTransferStatus.sending) return;
    setState(() => _picking = true);

    try {
      final result = await FilePicker.platform.pickFiles(
        withData: true,
        allowMultiple: false,
        type: FileType.any,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        _showSnack('Could not read file bytes', isError: true);
        return;
      }
      if (!state.connected) {
        _showSnack('Not connected to server', isError: true);
        return;
      }

      state.resetFileTransfer();
      await state.sendFile(file.name, Uint8List.fromList(bytes));
    } catch (e) {
      _showSnack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? const Color(0xFFFF3D71) : const Color(0xFF00E5FF),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    final ft    = state.fileTransfer;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: SafeArea(
        child: Column(children: [
          _TopBar(state: state),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(children: [

                // ── Encryption badge ─────────────────────────────────────────
                if (state.connected)
                  _badge(
                    icon:  Icons.lock,
                    color: const Color(0xFF00FF88),
                    text:  'All file chunks encrypted end-to-end (SHA-256 keystream + HMAC)',
                  ),
                const SizedBox(height: 24),

                // ── Pick & Send button ────────────────────────────────────────
                _SendButton(
                  picking:  _picking,
                  isSending: ft.status == FileTransferStatus.sending,
                  onTap:    () => _pickAndSend(state),
                ),
                const SizedBox(height: 28),

                // ── Progress / status ─────────────────────────────────────────
                if (ft.status != FileTransferStatus.idle)
                  _TransferCard(ft: ft, onReset: state.resetFileTransfer),

                // ── Limit & instructions ──────────────────────────────────────
                if (ft.status == FileTransferStatus.idle) ...[
                  const SizedBox(height: 8),
                  _InfoSection(),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Send button ─────────────────────────────────────────────────────────────

class _SendButton extends StatelessWidget {
  final bool picking, isSending;
  final VoidCallback onTap;
  const _SendButton({required this.picking, required this.isSending, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final busy = picking || isSending;
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        height: 130,
        decoration: BoxDecoration(
          color:        const Color(0xFF00E5FF).withOpacity(busy ? 0.04 : 0.08),
          border:       Border.all(
              color: busy
                  ? const Color(0xFF00E5FF).withOpacity(0.2)
                  : const Color(0xFF00E5FF).withOpacity(0.5),
              width: 1.5),
          borderRadius: BorderRadius.circular(16),
          boxShadow: busy
              ? []
              : [BoxShadow(color: const Color(0xFF00E5FF).withOpacity(0.12), blurRadius: 20)],
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (busy) ...[
            const SizedBox(
              width: 36, height: 36,
              child: CircularProgressIndicator(
                  strokeWidth: 2.5, color: Color(0xFF00E5FF)),
            ),
            const SizedBox(height: 12),
            Text(
              isSending ? 'Sending…' : 'Picking file…',
              style: const TextStyle(
                  color: Color(0xFF00E5FF), fontSize: 13,
                  fontFamily: 'monospace', letterSpacing: 1),
            ),
          ] else ...[
            const Icon(Icons.upload_file,
                color: Color(0xFF00E5FF), size: 42),
            const SizedBox(height: 10),
            const Text('TAP TO PICK & SEND',
                style: TextStyle(
                    color: Color(0xFF00E5FF), fontSize: 14,
                    fontWeight: FontWeight.w900, letterSpacing: 3,
                    fontFamily: 'monospace')),
            const SizedBox(height: 4),
            const Text('Phone  →  PC   (max 50 MB)',
                style: TextStyle(color: Colors.white24, fontSize: 10)),
          ],
        ]),
      ),
    );
  }
}

// ── Transfer progress card ───────────────────────────────────────────────────

class _TransferCard extends StatelessWidget {
  final FileTransferState ft;
  final VoidCallback onReset;
  const _TransferCard({required this.ft, required this.onReset});

  @override
  Widget build(BuildContext context) {
    final isSending = ft.status == FileTransferStatus.sending;
    final isSuccess = ft.status == FileTransferStatus.success;
    final isError   = ft.status == FileTransferStatus.error;

    final Color accent = isSuccess
        ? const Color(0xFF00FF88)
        : isError
            ? const Color(0xFFFF3D71)
            : const Color(0xFF00E5FF);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color:        accent.withOpacity(0.06),
        border:       Border.all(color: accent.withOpacity(0.3)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header row
        Row(children: [
          Icon(
            isSending ? Icons.upload   :
            isSuccess ? Icons.check_circle :
                        Icons.error_outline,
            color: accent, size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(
            ft.filename ?? 'Unknown file',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
            maxLines: 1, overflow: TextOverflow.ellipsis,
          )),
          GestureDetector(
            onTap: onReset,
            child: Icon(Icons.close, color: Colors.white24, size: 18),
          ),
        ]),
        const SizedBox(height: 14),

        // Progress bar (shown while sending or on success)
        if (isSending || isSuccess) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value:           ft.progress,
              backgroundColor: Colors.white10,
              color:           accent,
              minHeight:       6,
            ),
          ),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(
              isSending
                  ? '${(ft.progress * 100).toStringAsFixed(0)}%'
                  : '100%  ✓',
              style: TextStyle(color: accent, fontSize: 11, fontFamily: 'monospace'),
            ),
            Text(
              '${_fmtBytes(ft.sentBytes)} / ${_fmtBytes(ft.totalBytes)}',
              style: const TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ]),
        ],

        // Success path
        if (isSuccess && ft.savedPath != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF00FF88).withOpacity(0.06),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF00FF88).withOpacity(0.2)),
            ),
            child: Row(children: [
              const Icon(Icons.folder_open, color: Color(0xFF00FF88), size: 15),
              const SizedBox(width: 8),
              Expanded(child: Text(
                'Saved: ${ft.savedPath}',
                style: const TextStyle(
                    color: Color(0xFF00FF88), fontSize: 10, fontFamily: 'monospace'),
                maxLines: 2,
              )),
            ]),
          ),
        ],

        // Error message
        if (isError && ft.errorMessage != null) ...[
          const SizedBox(height: 10),
          Text(ft.errorMessage!,
              style: const TextStyle(color: Color(0xFFFF3D71), fontSize: 11)),
        ],
      ]),
    );
  }

  String _fmtBytes(int b) {
    if (b < 1024)           return '${b} B';
    if (b < 1024 * 1024)   return '${(b / 1024).toStringAsFixed(1)} KB';
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

// ── Info section ──────────────────────────────────────────────────────────────

class _InfoSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const Divider(color: Colors.white10, height: 32),
      const Text('HOW IT WORKS',
          style: TextStyle(color: Colors.white24, fontSize: 10, letterSpacing: 3)),
      const SizedBox(height: 16),
      ..._steps.map((s) => _StepRow(icon: s.icon, color: s.color, text: s.text)),
      const SizedBox(height: 20),
      _badge(
        icon:  Icons.folder,
        color: const Color(0xFFFFD700),
        text:  'Files saved to  received_files/  next to the server binary',
      ),
    ]);
  }
}

class _Step { final IconData icon; final Color color; final String text;
  const _Step(this.icon, this.color, this.text); }

const _steps = [
  _Step(Icons.touch_app,    Color(0xFF00E5FF), 'Tap the button above and pick any file from your phone'),
  _Step(Icons.lock,         Color(0xFF00FF88), 'File is split into 1.2 KB encrypted chunks over UDP'),
  _Step(Icons.check_circle, Color(0xFF00E5FF), 'Server reassembles chunks and saves to disk'),
  _Step(Icons.speed,        Color(0xFFFFD700), 'Typical speed: ~1 MB/s on local Wi-Fi'),
];

class _StepRow extends StatelessWidget {
  final IconData icon; final Color color; final String text;
  const _StepRow({required this.icon, required this.color, required this.text});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color, size: 16),
      const SizedBox(width: 12),
      Expanded(child: Text(text,
          style: const TextStyle(color: Colors.white54, fontSize: 11, height: 1.5))),
    ]),
  );
}

Widget _badge({required IconData icon, required Color color, required String text}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        border: Border.all(color: color.withOpacity(0.25)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 13),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 10, height: 1.5))),
      ]),
    );

// ── Top bar ───────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final ControllerState state;
  const _TopBar({required this.state});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(
          shape: BoxShape.circle,
          color:      state.connected ? const Color(0xFF00FF88) : const Color(0xFFFF3D71),
          boxShadow: [BoxShadow(
            color: (state.connected
                ? const Color(0xFF00FF88) : const Color(0xFFFF3D71)).withOpacity(0.6),
            blurRadius: 5)],
        )),
        const SizedBox(width: 6),
        const Text('FILE TRANSFER',
            style: TextStyle(color: Color(0xFF00E5FF), fontSize: 10,
                fontFamily: 'monospace', letterSpacing: 2, fontWeight: FontWeight.w700)),
        const Spacer(),
        const PerfDashboard(),
        const SizedBox(width: 6),
        _chip(context, 'PAD',
            () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const GamepadScreen()))),
        _chip(context, 'MOUSE',
            () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MouseScreen()))),
        _chip(context, 'KBD',
            () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const KeyboardScreen()))),
        _chip(context, 'DECK',
            () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const StreamDeckScreen()))),
        const SizedBox(width: 4),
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
            child: const Text('DISC',
                style: TextStyle(fontSize: 9, color: Color(0xFFFF3D71), letterSpacing: 1)),
          ),
        ),
      ]),
    );
  }

  Widget _chip(BuildContext ctx, String label, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      margin: const EdgeInsets.only(right: 2),
      decoration: BoxDecoration(
        color:  Colors.white.withOpacity(0.04),
        border: Border.all(color: Colors.white12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label,
          style: const TextStyle(fontSize: 9, color: Colors.white24, letterSpacing: 1)),
    ),
  );
}
