//! Incoming file transfer receiver — Phone Controller v4.
//!
//! Protocol (client → server):
//!   PKT_FILE_META  (0x05): name_len(1) | name(N) | total_size(4 LE)
//!   PKT_FILE_CHUNK (0x06): chunk_id(2 LE) | data(N)  [max ~1200 bytes per chunk]
//!
//! Protocol (server → client):
//!   PKT_FILE_ACK  (0x07): chunk_id(2 LE) | status(1)
//!   PKT_FILE_DONE (0x08): path_len(1) | saved_path(N)
//!
//! Files are written to `./received_files/` relative to the server's working dir.
//! Filenames are sanitised; transfers exceeding MAX_FILE_BYTES are rejected.

use std::collections::HashMap;
use std::fs;
use std::io::Write;
use std::path::PathBuf;

use tokio::sync::Mutex;
use tracing::{info, warn};

/// 50 MB hard cap per transfer.
const MAX_FILE_BYTES: u32 = 50 * 1024 * 1024;
/// Maximum bytes in a single chunk (enforced server-side for sanity).
const MAX_CHUNK_BYTES: usize = 2048;

const RECV_DIR: &str = "received_files";

/// State for a single in-progress transfer.
struct Transfer {
    name:       String,
    total_size: u32,
    /// chunk_id → raw chunk bytes.
    chunks:     HashMap<u16, Vec<u8>>,
}

impl Transfer {
    /// True when we have received every chunk (contiguous, starting at 0).
    fn is_complete(&self, expected_chunks: u16) -> bool {
        (0..expected_chunks).all(|id| self.chunks.contains_key(&id))
    }
}

/// Per-device file receiver keyed by hex(device_id).
pub struct FileReceiver {
    active: Mutex<HashMap<String, Transfer>>,
}

impl FileReceiver {
    pub fn new() -> Self {
        fs::create_dir_all(RECV_DIR).ok();
        FileReceiver { active: Mutex::new(HashMap::new()) }
    }

    /// Start a new transfer for the given device.
    /// Returns `true` if accepted, `false` if the file is empty or too large.
    pub async fn begin(&self, device_key: &str, name: &str, total_size: u32) -> bool {
        if total_size == 0 {
            warn!("File transfer from {} rejected: zero-byte file", device_key);
            return false;
        }
        if total_size > MAX_FILE_BYTES {
            warn!(
                "File transfer from {} rejected: {} bytes exceeds {} limit",
                device_key, total_size, MAX_FILE_BYTES
            );
            return false;
        }
        let safe_name = sanitise_filename(name);
        info!(
            "File transfer started: '{}' ({} bytes) from {}",
            safe_name, total_size, device_key
        );
        let mut map = self.active.lock().await;
        if map.contains_key(device_key) {
            warn!("Replacing in-progress transfer for {} with new file '{}'", device_key, safe_name);
        }
        map.insert(device_key.to_string(), Transfer {
            name: safe_name,
            total_size,
            chunks: HashMap::new(),
        });
        true
    }

    /// Store a received chunk.
    /// Returns `Some(saved_path)` when the file is complete and has been written.
    /// Returns `None` if more chunks are still expected.
    pub async fn receive_chunk(
        &self,
        device_key: &str,
        chunk_id: u16,
        data: &[u8],
    ) -> Option<String> {
        if data.len() > MAX_CHUNK_BYTES {
            warn!("Chunk {} from {} too large ({}b), dropping", chunk_id, device_key, data.len());
            return None;
        }

        let mut map = self.active.lock().await;
        let transfer = map.get_mut(device_key)?;
        transfer.chunks.insert(chunk_id, data.to_vec());

        // How many chunks are we expecting?
        let expected_chunks = chunk_count(transfer.total_size);
        if !transfer.is_complete(expected_chunks) {
            return None; // still waiting for more
        }

        // All chunks received — assemble and write.
        let mut assembled: Vec<u8> = Vec::with_capacity(transfer.total_size as usize);
        for id in 0..expected_chunks {
            if let Some(chunk) = transfer.chunks.get(&id) {
                assembled.extend_from_slice(chunk);
            } else {
                warn!("Missing chunk {} during assembly for {}", id, device_key);
                return None;
            }
        }
        // Truncate to declared size (last chunk may be padded by client).
        assembled.truncate(transfer.total_size as usize);

        let filename = &transfer.name;
        let path = unique_path(filename);
        match fs::File::create(&path).and_then(|mut f| f.write_all(&assembled)) {
            Ok(_) => {
                info!("File saved: {:?} ({} bytes)", path, assembled.len());
                let path_str = path.to_string_lossy().to_string();
                map.remove(device_key);
                Some(path_str)
            }
            Err(e) => {
                warn!("Failed to write file {:?}: {}", path, e);
                map.remove(device_key);
                None
            }
        }
    }

    /// Abort and discard any in-progress transfer for a device (e.g. on disconnect).
    pub async fn cancel(&self, device_key: &str) {
        let mut map = self.active.lock().await;
        if map.remove(device_key).is_some() {
            info!("File transfer cancelled for {}", device_key);
        }
    }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

/// Max chunk data size used by the client (must match client constant).
const CLIENT_CHUNK_SIZE: u32 = 1200;

fn chunk_count(total_size: u32) -> u16 {
    ((total_size + CLIENT_CHUNK_SIZE - 1) / CLIENT_CHUNK_SIZE)
        .min(u16::MAX as u32) as u16
}

/// Remove path traversal and non-filesystem-safe characters.
fn sanitise_filename(name: &str) -> String {
    let base: String = name
        .chars()
        .filter(|c| c.is_alphanumeric() || matches!(c, '.' | '_' | '-' | ' '))
        .take(128)
        .collect();
    // Collapse leading dots (hide file attempts).
    let trimmed = base.trim_start_matches('.').trim();
    if trimmed.is_empty() { "received_file".to_string() } else { trimmed.to_string() }
}

/// Return a non-colliding path inside RECV_DIR.
fn unique_path(filename: &str) -> PathBuf {
    let base = PathBuf::from(RECV_DIR).join(filename);
    if !base.exists() { return base; }

    // Append a counter: "photo.jpg" → "photo_1.jpg"
    let stem = base.file_stem().and_then(|s| s.to_str()).unwrap_or("file");
    let ext  = base.extension().and_then(|s| s.to_str()).map(|e| format!(".{}", e)).unwrap_or_default();
    for i in 1u32..1000 {
        let candidate = PathBuf::from(RECV_DIR).join(format!("{}_{}{}", stem, i, ext));
        if !candidate.exists() { return candidate; }
    }
    base // fallback (will overwrite)
}
