You are a systems performance engineer specializing in real-time input pipelines. 
Perform a complete, uncompromising end-to-end latency and precision overhaul on 
this gaming controller app. The camera rotation feels laggy and imprecise even at 
10,000 DPI. Every microsecond matters. Do NOT skip any optimization. Do NOT 
partially implement anything. Complete every single one fully before moving on.

The full latency stack you are fixing:

    Touch Input         (8–16ms)
    Android Processing  (2–5ms)
    Bluetooth           (15–60ms)  ← primary bottleneck
    Rust Server         (1–3ms)
    SendInput→Windows   (1–2ms)
    Game render frame   (8–16ms)
    ─────────────────────────────
    Total felt latency: 35–100ms → TARGET: 15–25ms

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 1 — SUB-PIXEL ACCUMULATION (PRECISION FIX)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Float-to-integer truncation on every frame silently discards fractional 
movement. At 10,000 DPI, a 0.4px movement is cast to 0 — that input is gone 
forever. This causes the camera to feel sticky, inconsistent, and imprecise 
regardless of DPI setting.

FIX: Persistent sub-pixel accumulator — carry remainders across frames:

    static mut ACCUM_X: f64 = 0.0;
    static mut ACCUM_Y: f64 = 0.0;

    unsafe {
        ACCUM_X += raw_delta_x as f64 * sensitivity_scale;
        ACCUM_Y += raw_delta_y as f64 * sensitivity_scale;

        let send_x = ACCUM_X as i32;
        let send_y = ACCUM_Y as i32;

        ACCUM_X -= send_x as f64;  // preserve remainder for next frame
        ACCUM_Y -= send_y as f64;

        if send_x != 0 || send_y != 0 {
            mouse_move(send_x, send_y);
        }
    }

REQUIREMENTS:
- Use f64 (not f32) — f32 loses precision above ~16M, f64 is accurate to 15 digits
- Apply sensitivity scaling BEFORE accumulation, not after
- Only call mouse_move when there is actual integer movement to send
- This must wrap ALL mouse movement calls in the codebase — no exceptions
- Verify: at 10,000 DPI with slow stick movement, movement must be smooth 
  with no dead frames

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 2 — RUST SERVER THREAD & PROCESS PRIORITY
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Windows scheduler treats the server as a normal background process. 
The input thread can be preempted and delayed by 10–15ms at any moment, adding 
random jitter that feels like lag spikes.

FIX: Elevate the process and input thread to real-time priority at startup:

    use windows::Win32::System::Threading::*;
    use windows::Win32::Media::timeBeginPeriod;

    unsafe {
        // Elevate process class to real-time
        SetPriorityClass(GetCurrentProcess(), REALTIME_PRIORITY_CLASS);

        // Elevate the input thread specifically
        SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL);

        // Force Windows multimedia timer to 1ms resolution
        // Default is 15.6ms — this alone removes 15ms of potential jitter
        timeBeginPeriod(1);
    }

    // On shutdown, always restore:
    unsafe { timeEndPeriod(1); }

REQUIREMENTS:
- timeBeginPeriod(1) must be called before the input loop starts, not inside it
- Store the result of timeBeginPeriod and call timeEndPeriod with the same value 
  on every exit path (normal exit, panic, Ctrl+C signal handler)
- Add a check: if SetPriorityClass fails, log a warning but continue — do not crash
- The network receive thread and the SendInput thread should both be 
  THREAD_PRIORITY_TIME_CRITICAL, not just one of them

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 3 — HYBRID SPIN-WAIT LOOP (ELIMINATE SLEEP JITTER)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: thread::sleep() on Windows has ±10ms jitter even with timeBeginPeriod(1) 
active. Using it in the input hot path means timing is fundamentally unreliable.

FIX: Hybrid sleep — use OS sleep for the bulk of the wait, spin for the final 
2ms to land precisely on target:

    fn precise_sleep(duration: Duration) {
        if duration.is_zero() { return; }
        let deadline = Instant::now() + duration;

        // Sleep conservatively — wake up 2ms early to begin spinning
        let sleep_until = deadline.saturating_sub(Duration::from_millis(2));
        let now = Instant::now();
        if now < sleep_until {
            thread::sleep(sleep_until - now);
        }

        // Spin-wait the final 2ms — CPU burns but timing is exact
        while Instant::now() < deadline {
            std::hint::spin_loop();  // emits PAUSE instruction, reduces power/heat
        }
    }

REQUIREMENTS:
- Replace every thread::sleep() call in the input hot path with precise_sleep()
- The 2ms spin budget is tunable — expose as a const SPIN_BUDGET_MS = 2
- Document clearly in comments that this trades ~2ms of CPU time per cycle for 
  timing precision — this is intentional and expected
- Do NOT use this for non-hot-path sleeps (startup delays, error recovery, etc.) 
  — regular sleep is fine there

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 4 — INPUT LOOP RATE: 60Hz → 250Hz+
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: A 60Hz input loop introduces up to 16.7ms of polling latency regardless 
of how fast Bluetooth delivers data. The pipeline is bottlenecked at the server 
even when the phone sends packets faster.

FIX: Retarget the main input loop to 250Hz (4ms interval):

    const TARGET_HZ: u64 = 250;
    const TARGET_INTERVAL: Duration = Duration::from_micros(1_000_000 / TARGET_HZ);

    loop {
        let frame_start = Instant::now();

        // All input processing happens here
        if let Some(packet) = try_receive_packet() {
            process_packet_and_send_input(&packet);
        }

        // Maintain precise loop timing
        let elapsed = frame_start.elapsed();
        if elapsed < TARGET_INTERVAL {
            precise_sleep(TARGET_INTERVAL - elapsed);
        }
        // If elapsed > TARGET_INTERVAL, skip sleep and catch up immediately
    }

REQUIREMENTS:
- Make TARGET_HZ a runtime-configurable value (CLI arg or config file), not 
  just a compile-time constant
- Add a frame time monitor: if any frame takes >2x TARGET_INTERVAL, log a 
  warning with the actual elapsed time — this catches scheduling problems
- Test at 125Hz, 250Hz, and 500Hz — document CPU usage at each rate
- 500Hz is achievable on modern hardware; expose it as an "Ultra" option

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 5 — ZERO-ALLOCATION HOT PATH
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Any heap allocation inside the input loop (Vec::new, Box, String, 
format!, .to_string(), .clone() on heap types) causes unpredictable microsecond 
spikes when the allocator blocks or the GC runs.

FIX: Pre-allocate everything at startup, reuse inside the loop:

    // ── Startup: allocate once ────────────────────────────────────────
    let mut packet_buf = vec![0u8; MAX_PACKET_SIZE];       // network receive buf
    let mut input_events = [INPUT::default(); 2];          // mouse + optional key
    let mut perf_log: Vec<FrameSample> = 
        Vec::with_capacity(10_000);                        // pre-size perf buffer

    // ── Hot loop: zero allocations ────────────────────────────────────
    loop {
        socket.read_exact(&mut packet_buf)?;               // reuse buffer
        let packet = parse_packet(&packet_buf);            // returns stack struct
        fill_input_event(&packet, &mut input_events[0]);   // write into existing
        unsafe {
            SendInput(&input_events[..1], 
                      size_of::<INPUT>() as i32);
        }
    }

REQUIREMENTS:
- Audit every function called inside the hot loop — if it allocates, fix it
- parse_packet() must return a stack-allocated struct, not a Box or Vec
- Add a debug mode that tracks allocation count per frame using a custom 
  allocator wrapper — must show 0 allocations per frame in release mode
- error paths (log messages etc.) may allocate — that's acceptable since 
  they're not on the hot path

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 6 — MINIMUM BINARY PACKET PROTOCOL
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Text or JSON protocols waste Bluetooth bandwidth and parsing time. 
Every extra byte transmitted is extra latency. Every string parse is wasted CPU.

FIX: Fixed-size 12-byte binary packet with delta compression:

    #[repr(C, packed)]
    struct InputPacket {
        sequence:  u8,    // 1 byte  — rolling frame counter for drop detection
        flags:     u8,    // 1 byte  — bit0: gyro active, bit1: mouse mode, 
                          //           bit2: stick moved, bit3: buttons changed
        stick_x:   i16,   // 2 bytes — right stick X (-32768 to 32767)
        stick_y:   i16,   // 2 bytes — right stick Y
        gyro_x:    i16,   // 2 bytes — gyro X (0 if gyro inactive)
        gyro_y:    i16,   // 2 bytes — gyro Y
        buttons:   u16,   // 2 bytes — 16 buttons as bitmask
        checksum:  u8,    // 1 byte  — XOR of all preceding bytes
    }
    // Total: 13 bytes

Delta compression rules:
- If flags.bit2 is 0 (stick hasn't moved), skip the mouse_move call entirely
- If flags.bit3 is 0 (buttons unchanged), skip button processing entirely
- On the Android side, only set these bits when values actually changed from 
  the previous frame

REQUIREMENTS:
- Server must validate checksum on every packet — drop and log corrupted packets
- Track packet drop rate via the sequence counter — log if >1% drop rate
- Provide a migration path: detect protocol version in the first byte, 
  support old protocol for 2 versions before removing it
- Document the full protocol in a PROTOCOL.md file with bit-field diagrams

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 7 — ANDROID BLUETOOTH: DISABLE PACKET COALESCING
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Android's Bluetooth stack coalesces small packets to save power, 
adding 10–30ms of artificial buffering delay. This is the single largest 
source of perceived lag after Bluetooth transmission time itself.

FIX: Force high-priority, unbuffered, immediate-flush connection:

    // After socket is established:
    bluetoothGatt.requestConnectionPriority(
        BluetoothGatt.CONNECTION_PRIORITY_HIGH  // 7.5–15ms interval vs 30–100ms
    )

    // Disable output buffering — flush on every write
    val outputStream = bluetoothSocket.outputStream
    // Wrap with explicit flush after each packet:
    fun sendPacket(data: ByteArray) {
        outputStream.write(data)
        outputStream.flush()   // critical — forces immediate transmission
    }

    // Android 8+: request lowest latency audio path (also affects BT scheduling)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        bluetoothSocket.setSocketOpt(BLUETOOTH_SOCKET_OPT_SNDBUF, 1)
    }

    // Run as foreground service to prevent throttling:
    startForeground(NOTIFICATION_ID, buildPersistentNotification())

REQUIREMENTS:
- requestConnectionPriority must be called after every reconnection, not just 
  the first connection
- The foreground service notification must clearly say "Controller active" — 
  do not use a blank or hidden notification (violates Android policy)
- Test and document the measured latency difference with and without 
  CONNECTION_PRIORITY_HIGH using a stopwatch app or oscilloscope

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 8 — ANDROID INPUT THREAD PRIORITY
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Android's default thread priority lets the input loop get preempted 
by background work, adding random spikes of 5–20ms.

FIX: Elevate the input thread to the highest non-root priority:

    class InputService : Service() {
        override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
            startForeground(NOTIF_ID, buildNotification())

            thread(name = "InputHotLoop") {
                // URGENT_AUDIO = highest priority available without root
                Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
                
                // Lock CPU to prevent frequency scaling during input loop
                val wakeLock = (getSystemService(POWER_SERVICE) as PowerManager)
                    .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Controller:Input")
                wakeLock.acquire()

                try {
                    inputLoop()
                } finally {
                    wakeLock.release()
                }
            }
            return START_STICKY  // restart if killed
        }
    }

REQUIREMENTS:
- Use START_STICKY so Android restarts the service after process death
- The WakeLock must be released in a finally block — never leak it
- Add a watchdog: if inputLoop() hasn't sent a packet in >500ms, log an error 
  and attempt reconnection
- Declare the foreground service type in AndroidManifest.xml — required on 
  Android 14+

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 9 — SERVER-SIDE INPUT INTERPOLATION
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Bluetooth packets arrive in irregular bursts — sometimes two arrive 
close together, then nothing for 20ms. At 250Hz server rate, this creates 
visible stuttering even when average latency is acceptable.

FIX: Time-stamped interpolation between the last two known states:

    struct StickState {
        x: f64,
        y: f64,
        timestamp: Instant,
    }

    struct Interpolator {
        prev: StickState,
        curr: StickState,
        avg_interval: Duration,  // rolling average of packet arrival interval
    }

    impl Interpolator {
        fn sample(&self) -> (f64, f64) {
            let elapsed = self.curr.timestamp.elapsed();
            // t = 0.0 (just received) → 1.0 (one full interval ago)
            let t = (elapsed.as_secs_f64() / 
                     self.avg_interval.as_secs_f64()).clamp(0.0, 1.5);
            
            let x = self.prev.x + (self.curr.x - self.prev.x) * t;
            let y = self.prev.y + (self.curr.y - self.prev.y) * t;
            (x, y)
        }

        fn update(&mut self, new_state: StickState) {
            // Update rolling average interval for adaptive interpolation
            let interval = new_state.timestamp
                .duration_since(self.curr.timestamp);
            self.avg_interval = Duration::from_secs_f64(
                self.avg_interval.as_secs_f64() * 0.9 
                + interval.as_secs_f64() * 0.1
            );
            self.prev = std::mem::replace(&mut self.curr, new_state);
        }
    }

REQUIREMENTS:
- Clamp t to 1.5 max (not 1.0) — allows slight extrapolation during packet gaps 
  which feels more responsive than snapping to the last known state
- The rolling average interval must adapt in real time — hardcoding 4ms will 
  break when Bluetooth is stressed
- Interpolation must be bypassable via a config flag for testing/comparison
- Gyro data (if present) must be interpolated separately from stick data

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 10 — RESPONSE CURVE TUNING
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: A pure quadratic curve (x²) makes small deflections feel unresponsive 
and large deflections feel disconnected from intent. It also doesn't match 
how professional controllers (Xbox, DualSense) tune their curves.

FIX: Tunable power curve with deadzone and outer saturation:

    fn apply_curve(raw: f64, deadzone: f64, exponent: f64, max_out: f64) -> f64 {
        let abs = raw.abs();
        
        // Inner deadzone — below this threshold, output is exactly 0
        if abs < deadzone { return 0.0; }
        
        // Rescale: deadzone edge maps to 0, raw edge maps to 1
        let normalized = (abs - deadzone) / (1.0 - deadzone);
        
        // Apply power curve
        let curved = normalized.powf(exponent);
        
        // Scale to output range and restore sign
        raw.signum() * curved * max_out
    }

Recommended defaults:
    deadzone:  0.05   // 5% — eliminates stick drift without feeling dead
    exponent:  1.5    // between linear(1.0) and quadratic(2.0) — best all-around
    max_out:   1.0    // normalized; multiply by sensitivity before accumulator

Expose all three as sliders in UI:
    - "Dead Zone"       → 0.00 to 0.20
    - "Response Curve"  → 1.0 (Linear) to 3.0 (Cubic)  
    - "Max Speed"       → 0.1x to 5.0x sensitivity multiplier

REQUIREMENTS:
- All three parameters must be hot-reloadable at runtime without reconnecting
- Add a real-time curve preview graph in settings — show the input/output 
  relationship as the user adjusts sliders
- Save per-game profiles (identify game by window title) 
- Default profile must feel good in an FPS with no tuning required

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 11 — WINDOWS MOUSE ACCELERATION BYPASS
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Windows "Enhance Pointer Precision" applies a variable acceleration 
curve on top of raw SendInput values. At high DPI this becomes severe and 
unpredictable — the same stick movement produces wildly different camera 
speeds depending on velocity.

FIX: Save and disable on connect, restore precisely on disconnect:

    struct MouseAccelState {
        mouse_params: [u32; 3],
        mouse_speed: u32,
    }

    fn disable_mouse_accel() -> MouseAccelState {
        let mut state = MouseAccelState { 
            mouse_params: [0; 3], 
            mouse_speed: 0 
        };
        unsafe {
            // Save current state
            SystemParametersInfoW(
                SPI_GETMOUSE, 0, 
                Some(state.mouse_params.as_mut_ptr() as _), 
                SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0)
            );
            SystemParametersInfoW(
                SPI_GETMOUSESPEED, 0,
                Some(&mut state.mouse_speed as *mut u32 as _),
                SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0)
            );

            // Disable acceleration, set flat speed (10 = no scaling)
            let no_accel: [u32; 3] = [0, 0, 0];
            SystemParametersInfoW(
                SPI_SETMOUSE, 0,
                Some(no_accel.as_ptr() as _),
                SPIF_SENDCHANGE
            );
            SystemParametersInfoW(
                SPI_SETMOUSESPEED, 0,
                Some(10u32 as _),
                SPIF_SENDCHANGE
            );
        }
        state
    }

    fn restore_mouse_accel(state: &MouseAccelState) {
        unsafe {
            SystemParametersInfoW(
                SPI_SETMOUSE, 0,
                Some(state.mouse_params.as_ptr() as _),
                SPIF_SENDCHANGE
            );
            SystemParametersInfoW(
                SPI_SETMOUSESPEED, 0,
                Some(state.mouse_speed as _),
                SPIF_SENDCHANGE
            );
        }
    }

REQUIREMENTS:
- restore_mouse_accel must be called on every exit path: normal disconnect, 
  crash (via panic hook), Ctrl+C (via ctrlc crate signal handler), and process kill
- Install a panic hook with std::panic::set_hook that calls restore before unwinding
- Log a clear message when disabling and re-enabling: "Mouse acceleration 
  disabled — will restore on disconnect"
- Make this opt-out via config for users who intentionally use acceleration

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
OPTIMIZATION 12 — LATENCY TELEMETRY & DIAGNOSTICS (NEW)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

PROBLEM: Without measurement, you cannot know if optimizations are working 
or identify which layer regresses after a code change.

FIX: Built-in latency measurement pipeline:

    struct FrameSample {
        frame_id:         u64,
        packet_recv_us:   u64,   // time from loop start to packet received
        parse_us:         u64,   // time to parse packet
        sendinput_us:     u64,   // time to call SendInput
        total_us:         u64,   // full frame time
    }

    // Every 5 seconds, print a latency report:
    // [PERF] avg=2.1ms  p95=3.8ms  p99=6.2ms  max=11.4ms  drops=0
    fn print_perf_report(samples: &[FrameSample]) {
        let mut totals: Vec<u64> = samples.iter()
            .map(|s| s.total_us).collect();
        totals.sort_unstable();
        let avg = totals.iter().sum::<u64>() / totals.len() as u64;
        let p95 = totals[(totals.len() as f64 * 0.95) as usize];
        let p99 = totals[(totals.len() as f64 * 0.99) as usize];
        println!("[PERF] avg={}µs  p95={}µs  p99={}µs  max={}µs",
                 avg, p95, p99, totals.last().unwrap());
    }

REQUIREMENTS:
- Use Instant::now() with microsecond resolution — do not use SystemTime 
  (it has lower resolution on Windows)
- The perf logging must have zero impact when disabled — use a compile-time 
  feature flag: #[cfg(feature = "perf_log")]
- Export metrics in a format compatible with a real-time graph 
  (CSV or simple JSON lines to a file)
- Add an alert: if p99 latency exceeds 10ms, print a warning suggesting 
  which optimization may need tuning

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
TASK CHECKLIST — COMPLETE ALL BEFORE FINISHING
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Before marking this task done, confirm each item is fully implemented:

[x] 1.  Sub-pixel accumulator wraps ALL mouse_move calls — zero truncation anywhere
[x] 2.  timeBeginPeriod(1) called at startup, timeEndPeriod on all exit paths
[x] 3.  precise_sleep() replaces thread::sleep() in the entire hot path
[x] 4.  Input loop retargeted to 250Hz with runtime-configurable rate
[x] 5.  Zero heap allocations inside the hot loop — verified in debug mode
[x] 6.  Binary packet protocol fully implemented with checksum + sequence tracking
[x] 7.  Android CONNECTION_PRIORITY_HIGH set on every connection
[x] 8.  Android input thread on THREAD_PRIORITY_URGENT_AUDIO with WakeLock
[x] 9.  Server-side interpolator with adaptive interval running at 250Hz
[x] 10. Response curve with deadzone, exponent, max_out — all hot-reloadable
[x] 11. Mouse acceleration saved + disabled on connect, restored on ALL exits
[x] 12. Latency telemetry logging p50/p95/p99 every 5 seconds

Report results in this format after completing all tasks:

    OPTIMIZATION RESULTS
    ─────────────────────────────────────────────────────
    Input loop rate:     60Hz → 250Hz
    Avg frame latency:   3ms → 1.2ms
    p99 frame latency:   15ms → 3ms
    Packet drop rate:    0.0%
    Allocations/frame:   0
    All checklist items: PASS

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
TARGET BENCHMARKS
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    Metric                Before    Target     Stretch
    ─────────────────────────────────────────────────────
    Bluetooth latency     60ms      10–15ms    <8ms
    Input loop rate       60Hz      250Hz      500Hz
    Total felt latency    80–100ms  15–25ms    <15ms
    Frame time p99        —         <5ms       <3ms
    Allocations/frame     unknown   0          0
    Camera feel           Jerky     Smooth     Indistinguishable
                                               from wired mouse