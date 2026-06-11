# V4 Optimized Binary Input Protocol

This document describes the high-performance binary input protocol (`PKT_BINARY_INPUT = 0x09`) introduced in v4.0 to reduce Bluetooth payload size and parsing latency.

## Packet Structure (14 Bytes Total)

The packet consists of a 1-byte length header (added by the RFCOMM wrapper) and a 13-byte payload. 
The client always sends this structure little-endian.

| Byte Offset | Field | Type | Description |
|---|---|---|---|
| 0 | `Type` | `u8` | Always `0x09` (PKT_BINARY_INPUT) |
| 1 | `Sequence` | `u8` | 0-255 wrapping counter for drop detection |
| 2 | `Flags` | `u8` | Bitfield for state changes (see below) |
| 3-4 | `Stick X` | `i16` | Left stick X (or mapped right stick) [-32768, 32767] |
| 5-6 | `Stick Y` | `i16` | Left stick Y (or mapped right stick) [-32768, 32767] |
| 7-8 | `Gyro X` | `i16` | Gyro X [-32768, 32767] |
| 9-10 | `Gyro Y` | `i16` | Gyro Y [-32768, 32767] |
| 11-12 | `Buttons` | `u16` | XInput buttons bitmask |
| 13 | `Checksum` | `u8` | XOR of bytes 1-12 |

## Flags Bitfield

| Bit | Name | Description |
|---|---|---|
| `0` (0x01) | `GYRO_ACTIVE` | Set if gyro data is present and should be processed |
| `1` (0x02) | `R_STICK_MOUSE` | Set if the right stick maps to mouse movement (client setting) |
| `2` (0x04) | `STICK_MOVED` | Set if sticks are outside the deadzone |
| `3` (0x08) | `BTN_CHANGED` | Set if button states are included |
| `4-7` | `RESERVED` | Reserved for future use (must be 0) |

## Checksum Validation

The server validates the packet by computing the XOR sum of bytes 1 through 12. If the computed sum does not match byte 13 (`Checksum`), the packet is discarded to prevent phantom inputs from corrupted Bluetooth frames.

## Sequence Tracking

The server tracks the `Sequence` byte. If `current_sequence != expected_sequence`, a packet drop is logged and telemetry is updated.
