//! Protocol definitions — Phone Controller v4
//!
//! ── V4 ADDITIONS ────────────────────────────────────────────────────────────
//!
//! QR PAYLOAD (JSON in QR code):
//!   { "ip": "x.x.x.x", "port": 9000, "token": "<base64url-32-bytes>", "ver": 4 }
//!   The "token" is a random 32-byte secret generated fresh at each server start.
//!   Only devices that physically scanned the QR can present this token.
//!
//! HANDSHAKE V4 (token-gated, no manual trust prompt):
//!   Client → Server: b"HELLO4" + [device_id: 32] + [qr_token: 32]   (70 bytes)
//!   Server → Client: b"TOKEN4" + [session_token: 4]                  (10 bytes)
//!   Server → Client: b"REJECT"  (bad token or already rejected)
//!
//! HANDSHAKE V3 (unchanged, still works — manual trust prompt):
//!   Client → Server: b"HELLO3" + [device_id: 32]
//!   Server → Client: b"TOKEN"  + [session_token: 4]  OR  b"REJECT"
//!
//! ENCRYPTED CONTROL PACKETS (V4 sessions only):
//!   session_token(4) | nonce(12) | hmac8(8) | ciphertext(N)
//!   ciphertext decrypts to: type(1) | payload(N)
//!   Key = QR token (32 bytes).
//!   Scheme: CTR-mode SHA-256 keystream + HMAC-SHA-256 authentication tag (first 8 bytes).
//!
//! UNENCRYPTED CONTROL PACKETS (V3 sessions):
//!   session_token(4) | type(1) | payload(N)
//!
//! FILE TRANSFER (NEW in V4):
//!   PKT_FILE_META  0x05: type(1) | name_len(1) | name(N) | total_size(4 LE)
//!   PKT_FILE_CHUNK 0x06: type(1) | chunk_id(2 LE) | data(N)  [max 1200 bytes data]
//!   PKT_FILE_ACK   0x07: (server→client) chunk_id(2 LE) | status(1) [0=ok, 1=err]
//!   PKT_FILE_DONE  0x08: (server→client) path_len(1) | path(N)
//!
//! All file packets from client are encrypted if session uses V4.
//!
//! SERVER→CLIENT packets (unchanged, always unencrypted):
//!   0x10 STATS  — 13 bytes
//!   0x11 RUMBLE — 3 bytes

use anyhow::{bail, Result};

pub const TOKEN_LEN:     usize = 4;
pub const DEVICE_ID_LEN: usize = 32;
pub const QR_TOKEN_LEN:  usize = 32;   // V4

pub const HELLO3_MAGIC:  &[u8] = b"HELLO3";
pub const HELLO4_MAGIC:  &[u8] = b"HELLO4";  // V4
pub const TOKEN_MAGIC:   &[u8] = b"TOKEN";
pub const TOKEN4_MAGIC:  &[u8] = b"TOKEN4";  // V4
pub const TRUST_MAGIC:   &[u8] = b"TRUST?";
pub const REJECT_MAGIC:  &[u8] = b"REJECT";
pub const BEACON_MAGIC:  &[u8] = b"PHONECTRL";

pub const BEACON_PORT:   u16 = 9001;
pub const CONTROL_PORT:  u16 = 9000;

// ── Client→Server packet types ───────────────────────────────────────────────
pub const PKT_GAMEPAD:    u8 = 0x00;
pub const PKT_MOUSE:      u8 = 0x01;
pub const PKT_KEYBOARD:   u8 = 0x02;
pub const PKT_GESTURE:    u8 = 0x03;
pub const PKT_CLIPBOARD:  u8 = 0x04;
pub const PKT_FILE_META:  u8 = 0x05;  // V4
pub const PKT_FILE_CHUNK: u8 = 0x06;  // V4
pub const PKT_BINARY_INPUT: u8 = 0x09; // V4 Optimized Path

// ── Server→Client packet types ───────────────────────────────────────────────
pub const PKT_STATS:     u8 = 0x10;
pub const PKT_RUMBLE:    u8 = 0x11;
pub const PKT_FILE_ACK:  u8 = 0x07;  // V4
pub const PKT_FILE_DONE: u8 = 0x08;  // V4

// Packet structure sizes
pub const PACKET_HEADER:     usize = 5;  // token(4) + type(1)  [unencrypted]
pub const ENC_PACKET_HEADER: usize = 24; // token(4) + nonce(12) + hmac8(8)  [encrypted, header before ciphertext]
pub const GAMEPAD_PAYLOAD:   usize = 17;
pub const MOUSE_PAYLOAD:     usize = 5;
pub const KEYBOARD_PAYLOAD:  usize = 2;
pub const GESTURE_PAYLOAD:   usize = 3;
pub const BINARY_INPUT_PAYLOAD: usize = 23; // 22 data bytes + 1 checksum byte

pub type Token    = [u8; TOKEN_LEN];
pub type DeviceId = [u8; DEVICE_ID_LEN];
pub type QrToken  = [u8; QR_TOKEN_LEN];

// ── Gesture kinds ─────────────────────────────────────────────────────────────
pub const GESTURE_SCROLL: u8 = 0x01;
pub const GESTURE_SWIPE3: u8 = 0x02;
pub const GESTURE_PINCH:  u8 = 0x03;

// ── Inbound payload structs ───────────────────────────────────────────────────
#[derive(Debug, Clone, Copy)]
pub struct GamepadPayload {
    pub lx: i16, pub ly: i16,
    pub rx: i16, pub ry: i16,
    pub lt: u8,  pub rt: u8,
    pub buttons: u16,
    pub lb: bool, pub rb: bool,
    pub r_stick_maps_to_mouse: bool,
    pub joy_r_dpi: u16,
}

#[derive(Debug, Clone, Copy)]
pub struct MousePayload {
    pub dx: i16, pub dy: i16,
    pub buttons: u8,
}

#[derive(Debug, Clone, Copy)]
pub struct KeyboardPayload {
    pub vk_code: u8,
    pub action:  u8,
}

#[derive(Debug, Clone, Copy)]
pub struct GesturePayload {
    pub kind: u8,
    pub dx:   i8,
    pub dy:   i8,
}

#[derive(Debug, Clone)]
pub struct ClipboardPayload {
    pub text: String,
}

#[derive(Debug)]
pub struct FileMetaPayload {
    pub name:       String,
    pub total_size: u32,
}

#[derive(Debug)]
pub struct FileChunkPayload {
    pub chunk_id: u16,
    pub data:     Vec<u8>,
}

#[derive(Debug, Clone, Copy)]
pub struct InputPacket {
    pub sequence:  u8,
    pub flags:     u8,
    pub lx:        i16,
    pub ly:        i16,
    pub rx:        i16,
    pub ry:        i16,
    pub lt:        u8,
    pub rt:        u8,
    pub buttons:   u16,
    pub lb:        bool,
    pub rb:        bool,
    pub joy_r_dpi: u16,
    pub gyro_x:    i16,
    pub gyro_y:    i16,
    pub checksum:  u8,
}

#[derive(Debug)]
pub enum Packet {
    Gamepad(GamepadPayload),
    Mouse(MousePayload),
    Keyboard(KeyboardPayload),
    Gesture(GesturePayload),
    Clipboard(ClipboardPayload),
    FileMeta(FileMetaPayload),
    FileChunk(FileChunkPayload),
    Stats(u64), // Ping timestamp
    BinaryInput(InputPacket),
}

/// Parse a decrypted payload (type byte + payload bytes — NO token prefix).
/// Used after decryption for V4 packets, or after stripping token for V3.
pub fn parse_payload(pkt_type: u8, payload: &[u8]) -> Result<Option<Packet>> {
    match pkt_type {
        PKT_STATS => {
            if payload.len() < 8 { bail!("Stats payload short"); }
            let ts = u64::from_le_bytes([
                payload[0], payload[1], payload[2], payload[3],
                payload[4], payload[5], payload[6], payload[7],
            ]);
            Ok(Some(Packet::Stats(ts)))
        }
        PKT_GAMEPAD => {
            if payload.len() < GAMEPAD_PAYLOAD { bail!("Gamepad payload short"); }
            Ok(Some(Packet::Gamepad(GamepadPayload {
                lx: i16::from_le_bytes([payload[0], payload[1]]),
                ly: i16::from_le_bytes([payload[2], payload[3]]),
                rx: i16::from_le_bytes([payload[4], payload[5]]),
                ry: i16::from_le_bytes([payload[6], payload[7]]),
                lt: payload[8], rt: payload[9],
                buttons: u16::from_le_bytes([payload[10], payload[11]]),
                lb: payload[12] == 1,
                rb: payload[13] == 1,
                r_stick_maps_to_mouse: payload[14] == 1,
                joy_r_dpi: u16::from_le_bytes([payload[15], payload[16]]),
            })))
        }
        PKT_MOUSE => {
            if payload.len() < MOUSE_PAYLOAD { bail!("Mouse payload short"); }
            Ok(Some(Packet::Mouse(MousePayload {
                dx: i16::from_le_bytes([payload[0], payload[1]]),
                dy: i16::from_le_bytes([payload[2], payload[3]]),
                buttons: payload[4],
            })))
        }
        PKT_KEYBOARD => {
            if payload.len() < KEYBOARD_PAYLOAD { bail!("Keyboard payload short"); }
            Ok(Some(Packet::Keyboard(KeyboardPayload {
                vk_code: payload[0],
                action:  payload[1],
            })))
        }
        PKT_GESTURE => {
            if payload.len() < GESTURE_PAYLOAD { bail!("Gesture payload short"); }
            Ok(Some(Packet::Gesture(GesturePayload {
                kind: payload[0],
                dx:   payload[1] as i8,
                dy:   payload[2] as i8,
            })))
        }
        PKT_CLIPBOARD => {
            if payload.len() < 2 { bail!("Clipboard payload short"); }
            let len = u16::from_le_bytes([payload[0], payload[1]]) as usize;
            if payload.len() < 2 + len { bail!("Clipboard text truncated"); }
            let text = String::from_utf8_lossy(&payload[2..2+len]).to_string();
            Ok(Some(Packet::Clipboard(ClipboardPayload { text })))
        }
        PKT_FILE_META => {
            if payload.len() < 6 { bail!("FileMeta payload short"); }
            let name_len = payload[0] as usize;
            if payload.len() < 1 + name_len + 4 { bail!("FileMeta name truncated"); }
            let name = String::from_utf8_lossy(&payload[1..1+name_len]).to_string();
            let size_bytes = [payload[1+name_len], payload[2+name_len],
                              payload[3+name_len], payload[4+name_len]];
            let total_size = u32::from_le_bytes(size_bytes);
            Ok(Some(Packet::FileMeta(FileMetaPayload { name, total_size })))
        }
        PKT_FILE_CHUNK => {
            if payload.len() < 2 { bail!("FileChunk payload short"); }
            let chunk_id = u16::from_le_bytes([payload[0], payload[1]]);
            let data = payload[2..].to_vec();
            Ok(Some(Packet::FileChunk(FileChunkPayload { chunk_id, data })))
        }
        PKT_BINARY_INPUT => {
            if payload.len() < BINARY_INPUT_PAYLOAD {
                bail!("BinaryInput payload short: got {}, need {}", payload.len(), BINARY_INPUT_PAYLOAD);
            }
            // Verify checksum
            let mut checksum: u8 = 0;
            for i in 0..22 {
                checksum ^= payload[i];
            }
            if checksum != payload[22] {
                bail!("BinaryInput checksum mismatch: expected {}, got {}", payload[22], checksum);
            }
            Ok(Some(Packet::BinaryInput(InputPacket {
                sequence:  payload[0],
                flags:     payload[1],
                lx:        i16::from_le_bytes([payload[2],  payload[3]]),
                ly:        i16::from_le_bytes([payload[4],  payload[5]]),
                rx:        i16::from_le_bytes([payload[6],  payload[7]]),
                ry:        i16::from_le_bytes([payload[8],  payload[9]]),
                lt:        payload[10],
                rt:        payload[11],
                buttons:   u16::from_le_bytes([payload[12], payload[13]]),
                lb:        payload[14] == 1,
                rb:        payload[15] == 1,
                joy_r_dpi: u16::from_le_bytes([payload[16], payload[17]]),
                gyro_x:    i16::from_le_bytes([payload[18], payload[19]]),
                gyro_y:    i16::from_le_bytes([payload[20], payload[21]]),
                checksum:  payload[22],
            })))
        }
        _ => bail!("Unknown packet type: 0x{:02X}", pkt_type),
    }
}

/// Parse an unencrypted V3-style authenticated control packet.
pub fn parse_packet(buf: &[u8], expected_token: &Token) -> Result<Option<Packet>> {
    if buf.len() < PACKET_HEADER {
        bail!("Packet too short: {} bytes", buf.len());
    }
    if &buf[..TOKEN_LEN] != expected_token {
        return Ok(None); // token mismatch
    }
    let pkt_type = buf[TOKEN_LEN];
    let payload  = &buf[PACKET_HEADER..];
    parse_payload(pkt_type, payload)
}

/// Build a STATS packet (server → client, no token, no encryption).
pub fn build_stats_packet(latency_us: u32, pkt_loss_pct: u8, fps: u8, battery: u8) -> Vec<u8> {
    let mut pkt = vec![PKT_STATS];
    pkt.extend_from_slice(&latency_us.to_le_bytes());
    pkt.push(pkt_loss_pct);
    pkt.push(fps);
    pkt.push(battery);
    pkt.extend_from_slice(&[0u8; 5]); // reserved
    pkt
}

/// Build a FILE_ACK packet (server → client).
pub fn build_file_ack(chunk_id: u16, ok: bool) -> Vec<u8> {
    vec![PKT_FILE_ACK, chunk_id as u8, (chunk_id >> 8) as u8, if ok { 0 } else { 1 }]
}

/// Build a FILE_DONE packet (server → client).
pub fn build_file_done(saved_path: &str) -> Vec<u8> {
    let bytes = saved_path.as_bytes();
    let len = bytes.len().min(255) as u8;
    let mut pkt = vec![PKT_FILE_DONE, len];
    pkt.extend_from_slice(&bytes[..len as usize]);
    pkt
}
