#![windows_subsystem = "windows"]

mod bluetooth;
mod file_rx;
mod input;
mod protocol;

use std::sync::Arc;
use anyhow::{Context, Result};
use tracing::{info, warn};
use vigem_client::{Client, TargetId, Xbox360Wired, XButtons, XGamepad};
use windows::Storage::Streams::{DataReader, DataWriter};

use protocol::*;
const INPUT_CHANNEL_CAP: usize = 512;

enum ControlMsg {
    Gamepad(GamepadPayload),
}

#[tokio::main]
async fn main() -> Result<()> {
    // Force working directory to the directory of the executable
    if let Ok(exe_path) = std::env::current_exe() {
        if let Some(exe_dir) = exe_path.parent() {
            let _ = std::env::set_current_dir(exe_dir);
        }
    }

    let log_file = std::env::current_exe()
        .ok()
        .and_then(|p| p.parent().map(|d| d.join("phone-controller-server.log")));

    if let Some(path) = log_file {
        if let Ok(file) = std::fs::OpenOptions::new()
            .create(true)
            .write(true)
            .truncate(true)
            .open(&path)
        {
            let _ = tracing_subscriber::fmt()
                .with_writer(std::sync::Mutex::new(file))
                .with_env_filter(
                    tracing_subscriber::EnvFilter::from_default_env()
                        .add_directive("phone_controller_server=info".parse().unwrap_or_else(|_| "info".parse().unwrap())),
                )
                .try_init();
        }
    }

    std::panic::set_hook(Box::new(|info| {
        let msg = match info.payload().downcast_ref::<&str>() {
            Some(s) => *s,
            None => match info.payload().downcast_ref::<String>() {
                Some(s) => &**s,
                None => "Box<dyn Any>",
            },
        };
        let location = info.location().map(|l| format!("{}:{}:{}", l.file(), l.line(), l.column())).unwrap_or_else(|| "unknown".to_string());
        tracing::error!("PANIC at {}: {}", location, msg);
    }));

    info!("Phone Controller Server v4 (Bluetooth RFCOMM) starting…");

    // ── ViGEmBus ──────────────────────────────────────────────────────────────
    let vigem = match Client::connect() {
        Ok(v) => v,
        Err(e) => {
            tracing::error!("Failed to connect to ViGEmBus driver: {:?}", e);
            return Err(anyhow::anyhow!("Failed to connect to ViGEmBus: {:?}", e));
        }
    };
    let mut pad = Xbox360Wired::new(vigem, TargetId::XBOX360_WIRED);
    if let Err(e) = pad.plugin() {
        tracing::error!("Failed to plug in virtual controller: {:?}", e);
        return Err(anyhow::anyhow!("Failed to plug in controller: {:?}", e));
    }
    if let Err(e) = pad.wait_ready() {
        tracing::error!("Virtual controller did not become ready: {:?}", e);
        return Err(anyhow::anyhow!("Controller not ready: {:?}", e));
    }
    info!("Virtual Xbox 360 controller ready.");

    let active_rumble_tx = Arc::new(std::sync::Mutex::new(None));
    let active_rumble_tx_clone = Arc::clone(&active_rumble_tx);
    let (input_tx, input_rx) = std::sync::mpsc::sync_channel::<ControlMsg>(INPUT_CHANNEL_CAP);
    std::thread::spawn(move || controller_thread(pad, input_rx, active_rumble_tx_clone));

    let file_receiver = Arc::new(file_rx::FileReceiver::new());

    // ── Start Bluetooth Server ────────────────────────────────────────────────
    let (_bt_server, mut incoming) = bluetooth::start_rfcomm_server()
        .await
        .context("Failed to start Bluetooth RFCOMM server. Is Bluetooth enabled?")?;
    info!("Bluetooth RFCOMM Server listening — waiting for phone to connect…");

    // Accept connections using LocalSet to support non-Send WinRT COM types
    let local = tokio::task::LocalSet::new();
    local.run_until(async move {
        while let Some(socket) = incoming.recv().await {
            info!("Client connected via Bluetooth!");
            let input_tx = input_tx.clone();
            let file_receiver = Arc::clone(&file_receiver);
            let active_rumble_tx = Arc::clone(&active_rumble_tx);

            tokio::task::spawn_local(async move {
                if let Err(e) = handle_client(socket, input_tx, file_receiver, active_rumble_tx).await {
                    warn!("Client disconnected: {}", e);
                }
            });
        }
    }).await;

    Ok(())
}

async fn handle_client(
    socket: windows::Networking::Sockets::StreamSocket,
    input_tx: std::sync::mpsc::SyncSender<ControlMsg>,
    file_receiver: Arc<file_rx::FileReceiver>,
    active_rumble_tx: Arc<std::sync::Mutex<Option<tokio::sync::mpsc::UnboundedSender<Vec<u8>>>>>,
) -> Result<()> {
    // socket.Control()?.SetNoDelay(true)?;
    let reader = DataReader::CreateDataReader(&socket.InputStream()?)?;
    let mut mouse_btn_state: u8 = 0;

    // Use the Bluetooth address as a dummy device key for file transfer
    let device_key = match socket.Information() {
        Ok(info) => match info.RemoteAddress() {
            Ok(addr) => match addr.ToString() {
                Ok(s) => s.to_string(),
                Err(_) => "unknown".to_string(),
            },
            Err(_) => "unknown".to_string(),
        },
        Err(_) => "unknown".to_string(),
    };

    info!("Handling client: {}", device_key);

    let mut last_fps_time = std::time::Instant::now();
    let mut packet_count: u8 = 0;
    let mut current_fps: u8 = 60;

    // Create the outbound message channel for stats and rumble
    let (tx_out, mut rx_out) = tokio::sync::mpsc::unbounded_channel::<Vec<u8>>();
    
    // Create the channel for receiving rumble events from ViGEm target
    let (client_rumble_tx, mut client_rumble_rx) = tokio::sync::mpsc::unbounded_channel::<Vec<u8>>();
    
    // Register this client's rumble channel
    if let Ok(mut guard) = active_rumble_tx.lock() {
        *guard = Some(client_rumble_tx);
    }

    // Spawn outbound writer task
    let output_stream = socket.OutputStream()?;
    let writer = DataWriter::CreateDataWriter(&output_stream)?;
    let writer_task = tokio::task::spawn_local(async move {
        while let Some(pkt) = rx_out.recv().await {
            let len = pkt.len() as u16;
            let header = [(len >> 8) as u8, len as u8];
            if writer.WriteBytes(&header).is_ok() && writer.WriteBytes(&pkt).is_ok() {
                if let Ok(store_op) = writer.StoreAsync() {
                    let _ = store_op.await;
                }
            }
        }
        let _ = writer.DetachStream();
    });

    // Forward rumble events to the writer task
    let tx_out_clone = tx_out.clone();
    let rumble_forwarder = tokio::task::spawn_local(async move {
        while let Some(pkt) = client_rumble_rx.recv().await {
            let _ = tx_out_clone.send(pkt);
        }
    });

    let run_loop = async {
        loop {
            // Read 2-byte length header
            let load_result = reader.LoadAsync(2)?.await;
            match load_result {
                Ok(_) | Err(_) => {}
            }
            if reader.UnconsumedBufferLength()? < 2 {
                break; // Connection closed
            }
            let len_buf = [reader.ReadByte()?, reader.ReadByte()?];
            let length = u16::from_be_bytes(len_buf) as usize;

            if length == 0 || length > 65535 {
                continue;
            }

            // Read payload
            reader.LoadAsync(length as u32)?.await?;
            if reader.UnconsumedBufferLength()? < length as u32 {
                break;
            }
            let mut buf = vec![0u8; length];
            reader.ReadBytes(&mut buf)?;

            if buf.is_empty() {
                continue;
            }

            let ptype = buf[0];
            let payload = buf[1..].to_vec();

            match parse_payload(ptype, &payload) {
                Ok(Some(Packet::Stats(timestamp))) => {
                    packet_count = packet_count.saturating_add(1);
                    if last_fps_time.elapsed().as_secs() >= 1 {
                        current_fps = packet_count;
                        packet_count = 0;
                        last_fps_time = std::time::Instant::now();
                    }

                    let mut reply_pkt = vec![PKT_STATS];
                    reply_pkt.extend_from_slice(&timestamp.to_le_bytes());
                    reply_pkt.push(0); // packet loss %
                    reply_pkt.push(current_fps);
                    reply_pkt.push(0); // battery
                    reply_pkt.extend_from_slice(&[0u8; 5]); // reserved
                    
                    let _ = tx_out.send(reply_pkt);
                }
                Ok(Some(Packet::Gamepad(gp))) => {
                    packet_count = packet_count.saturating_add(1);
                    if last_fps_time.elapsed().as_secs() >= 1 {
                        current_fps = packet_count;
                        packet_count = 0;
                        last_fps_time = std::time::Instant::now();
                    }
                    let _ = input_tx.try_send(ControlMsg::Gamepad(gp));
                }
                Ok(Some(Packet::Mouse(mp))) => {
                    packet_count = packet_count.saturating_add(1);
                    if last_fps_time.elapsed().as_secs() >= 1 {
                        current_fps = packet_count;
                        packet_count = 0;
                        last_fps_time = std::time::Instant::now();
                    }
                    if mp.dx != 0 || mp.dy != 0 {
                        input::mouse_move(mp.dx as i32, mp.dy as i32);
                    }
                    input::apply_mouse_buttons(mouse_btn_state, mp.buttons);
                    mouse_btn_state = mp.buttons;
                }
                Ok(Some(Packet::Keyboard(kp))) => {
                    packet_count = packet_count.saturating_add(1);
                    if last_fps_time.elapsed().as_secs() >= 1 {
                        current_fps = packet_count;
                        packet_count = 0;
                        last_fps_time = std::time::Instant::now();
                    }
                    input::key_event(kp.vk_code, kp.action == 1);
                }
                Ok(Some(Packet::Gesture(gp))) => {
                    packet_count = packet_count.saturating_add(1);
                    if last_fps_time.elapsed().as_secs() >= 1 {
                        current_fps = packet_count;
                        packet_count = 0;
                        last_fps_time = std::time::Instant::now();
                    }
                    input::apply_gesture(gp.kind, gp.dx, gp.dy);
                }
                Ok(Some(Packet::Clipboard(cp))) => {
                    input::set_clipboard(&cp.text);
                }
                Ok(Some(Packet::FileMeta(fm))) => {
                    let _accepted = file_receiver
                        .begin(&device_key, &fm.name, fm.total_size)
                        .await;
                }
                Ok(Some(Packet::FileChunk(fc))) => {
                    if let Some(path) =
                        file_receiver.receive_chunk(&device_key, fc.chunk_id, &fc.data).await
                    {
                        info!("File transfer complete: {}", path);
                    }
                }
                Ok(None) => {}
                Err(e) => warn!("Parse error: {e}"),
            }
        }
        Result::<()>::Ok(())
    };

    let res = run_loop.await;

    // Cleanup
    if let Ok(mut guard) = active_rumble_tx.lock() {
        *guard = None;
    }
    rumble_forwarder.abort();
    writer_task.abort();

    res
}

fn controller_thread(
    pad: Xbox360Wired<Client>,
    input_rx: std::sync::mpsc::Receiver<ControlMsg>,
    active_rumble_tx: Arc<std::sync::Mutex<Option<tokio::sync::mpsc::UnboundedSender<Vec<u8>>>>>,
) {
    use std::sync::{Arc, Mutex};

    let mut pad = pad;
    
    // Register for haptic rumble updates if supported by driver
    let notification_req = pad.request_notification().ok();
    if let Some(req) = notification_req {
        let active_tx = Arc::clone(&active_rumble_tx);
        req.spawn_thread(move |_, notif| {
            let pkt = vec![PKT_RUMBLE, notif.large_motor, notif.small_motor];
            if let Ok(guard) = active_tx.lock() {
                if let Some(tx) = &*guard {
                    let _ = tx.send(pkt);
                }
            }
        });
    }

    let pad = Arc::new(Mutex::new(pad));
    let mut gamepad = XGamepad::default();

    loop {
        match input_rx.recv() {
            Ok(ControlMsg::Gamepad(gp)) => {
                gamepad.thumb_lx = gp.lx;
                gamepad.thumb_ly = gp.ly;
                gamepad.thumb_rx = gp.rx;
                gamepad.thumb_ry = gp.ry;
                gamepad.left_trigger = gp.lt;
                gamepad.right_trigger = gp.rt;
                let mut btns = XButtons(gp.buttons);
                if gp.lb { btns.raw |= XButtons::LB; }
                if gp.rb { btns.raw |= XButtons::RB; }
                gamepad.buttons = btns;
            }
            Err(std::sync::mpsc::RecvError) => return,
        }

        loop {
            match input_rx.try_recv() {
                Ok(ControlMsg::Gamepad(gp)) => {
                    gamepad.thumb_lx = gp.lx;
                    gamepad.thumb_ly = gp.ly;
                    gamepad.thumb_rx = gp.rx;
                    gamepad.thumb_ry = gp.ry;
                    gamepad.left_trigger = gp.lt;
                    gamepad.right_trigger = gp.rt;
                    let mut btns = XButtons(gp.buttons);
                    if gp.lb { btns.raw |= XButtons::LB; }
                    if gp.rb { btns.raw |= XButtons::RB; }
                    gamepad.buttons = btns;
                }
                Err(std::sync::mpsc::TryRecvError::Empty) => break,
                Err(std::sync::mpsc::TryRecvError::Disconnected) => return,
            }
        }
        if let Ok(mut p) = pad.lock() {
            if let Err(e) = p.update(&gamepad) {
                tracing::error!("Controller update error: {e}");
                return;
            }
        }
    }
}
