# Ultra-Low Latency Game Controller

A high-performance system that turns an Android smartphone into a zero-compromise wireless gamepad, mouse, and keyboard for a Windows PC. Engineered from the ground up to achieve competitive gaming grade latency (sub-15ms) over standard Bluetooth.

## Features

- **Gamepad Emulation**: Full XInput emulation via ViGEm, including dual-stick, triggers, bumpers, D-Pad, and gyro.
- **Mouse & Keyboard**: Precise sub-pixel mouse tracking and customizable keyboard macros.
- **Stream Deck**: Customizable macro pad interface.
- **Ultra-Low Latency Architecture**:
  - Uses a highly optimized 14-byte binary protocol over Bluetooth RFCOMM.
  - Sub-pixel accumulation to ensure micro-movements are never dropped.
  - 250Hz server-side polling with a precise hybrid spin-wait loop.
  - Windows realtime thread priorities and 1ms multimedia timer enforcement.
  - Server-side adaptive interpolation to smooth out Bluetooth packet delivery jitter.
- **Tunable Response**: Hot-reloadable dead zones, exponential response curves, and sensitivity adjustments.
- **File Transfer**: Built-in LAN/Bluetooth file transfer utility.

## Architecture

This project consists of two distinct components:

### 1. Windows Server (`server_v4`)
Written in Rust, the backend server leverages `tokio` for async network handling, but separates the input pipeline into a zero-allocation, synchronous, time-critical thread. It hooks into the Windows `SendInput` API for mouse/keyboard inputs and uses `vigem-client` to spoof physical Xbox 360 controllers.

**Prerequisites:**
- Rust 1.70+
- [ViGEmBus Driver](https://github.com/nefarius/ViGEmBus) installed on the host PC.

**Build:**
```powershell
cd server_v4
cargo build --release
```

### 2. Android Client (`client_v4`)
Written in Flutter, the client captures touch and gyro sensor data. It requests `THREAD_PRIORITY_URGENT_AUDIO` on Android and bypasses standard Bluetooth packet coalescing to ensure immediate unbuffered flushes.

**Prerequisites:**
- Flutter SDK
- Android Studio / Android SDK

**Build:**
```bash
cd client_v4
flutter build apk
```

## Binary Input Protocol (V4)

The system relies on a minimal 14-byte binary payload structured as follows to ensure the smallest possible transmission window:

| Offset | Size | Description |
|---|---|---|
| 0 | 1 | Packet Type (`0x09` for Binary Input) |
| 1 | 1 | Rolling Sequence Number |
| 2 | 1 | Bitfield Flags (Gyro Active, Mouse Mode, Moved, Button Changes) |
| 3-4 | 2 | Left Stick X (Int16) |
| 5-6 | 2 | Left Stick Y (Int16) |
| 7-8 | 2 | Right Stick / Gyro X (Int16) |
| 9-10 | 2 | Right Stick / Gyro Y (Int16) |
| 11-12 | 2 | XInput Buttons (Bitmask) |
| 13 | 1 | XOR Checksum |

## Usage

1. Start the Rust server executable on your Windows PC.
2. Install the APK on your Android device and pair the device via Bluetooth to your PC.
3. Open the app and connect to the PC.
4. Enjoy wireless low-latency gameplay!
