//! Latency telemetry & diagnostics — Optimization 12
//!
//! Built-in latency measurement pipeline that tracks per-frame timing.
//! Gated behind #[cfg(feature = "perf_log")] for zero impact when disabled.
//!
//! Reports avg/p95/p99/max every 5 seconds. Alerts if p99 > 10ms.
//! Exports metrics to perf_log.csv when enabled.

use std::time::Instant;

/// Per-frame timing sample.
#[derive(Debug, Clone, Copy)]
pub struct FrameSample {
    pub frame_id: u64,
    /// Time from frame start to packet received (µs)
    pub packet_recv_us: u64,
    /// Time to parse packet (µs)
    pub parse_us: u64,
    /// Time to call SendInput (µs)
    pub sendinput_us: u64,
    /// Full frame time (µs)
    pub total_us: u64,
}

/// Latency telemetry collector.
/// Pre-allocates sample buffer at startup for zero-allocation hot path.
pub struct PerfTracker {
    samples: Vec<FrameSample>,
    sort_buf: Vec<u64>,
    frame_counter: u64,
    last_report: Instant,
    report_interval_secs: f64,
    packet_drops: u64,
    #[cfg(feature = "perf_log")]
    csv_writer: Option<std::io::BufWriter<std::fs::File>>,
}

impl PerfTracker {
    /// Create a new performance tracker.
    /// Pre-allocates capacity for 10,000 samples.
    pub fn new() -> Self {
        #[cfg(feature = "perf_log")]
        let csv_writer = {
            use std::io::Write;
            match std::fs::File::create("perf_log.csv") {
                Ok(f) => {
                    let mut w = std::io::BufWriter::new(f);
                    let _ = writeln!(w, "frame_id,packet_recv_us,parse_us,sendinput_us,total_us");
                    Some(w)
                }
                Err(e) => {
                    tracing::warn!("Failed to create perf_log.csv: {}", e);
                    None
                }
            }
        };

        Self {
            samples: Vec::with_capacity(10_000),
            sort_buf: Vec::with_capacity(10_000),
            frame_counter: 0,
            last_report: Instant::now(),
            report_interval_secs: 5.0,
            packet_drops: 0,
            #[cfg(feature = "perf_log")]
            csv_writer,
        }
    }

    /// Record a frame sample. Call this at the end of each frame.
    #[inline]
    pub fn record(&mut self, sample: FrameSample) {
        self.samples.push(sample);

        #[cfg(feature = "perf_log")]
        {
            if let Some(ref mut w) = self.csv_writer {
                use std::io::Write;
                let _ = writeln!(
                    w,
                    "{},{},{},{},{}",
                    sample.frame_id,
                    sample.packet_recv_us,
                    sample.parse_us,
                    sample.sendinput_us,
                    sample.total_us,
                );
            }
        }

        // Check if it's time to report
        if self.last_report.elapsed().as_secs_f64() >= self.report_interval_secs {
            self.print_report();
        }
    }

    /// Record a packet drop event.
    #[inline]
    pub fn record_drop(&mut self) {
        self.packet_drops += 1;
    }

    /// Record multiple dropped packets (for sequence gap detection).
    #[inline]
    pub fn record_drops(&mut self, count: u64) {
        self.packet_drops += count;
    }

    /// Get the next frame ID and increment counter.
    #[inline]
    pub fn next_frame_id(&mut self) -> u64 {
        let id = self.frame_counter;
        self.frame_counter += 1;
        id
    }

    /// Print a performance report with avg/p95/p99/max latencies.
    fn print_report(&mut self) {
        if self.samples.is_empty() {
            self.last_report = Instant::now();
            return;
        }

        self.sort_buf.clear();
        for s in &self.samples {
            self.sort_buf.push(s.total_us);
        }
        self.sort_buf.sort_unstable();

        let len = self.sort_buf.len();
        let avg = self.sort_buf.iter().sum::<u64>() / len as u64;
        let p50 = self.sort_buf[(len as f64 * 0.50) as usize];
        let p95 = self.sort_buf[((len as f64 * 0.95) as usize).min(len - 1)];
        let p99 = self.sort_buf[((len as f64 * 0.99) as usize).min(len - 1)];
        let max = *self.sort_buf.last().unwrap();

        tracing::info!(
            "[PERF] frames={} avg={}µs p50={}µs p95={}µs p99={}µs max={}µs drops={}",
            len, avg, p50, p95, p99, max, self.packet_drops
        );

        // Alert if p99 exceeds 10ms
        if p99 > 10_000 {
            tracing::warn!(
                "[PERF ALERT] p99 latency {}µs ({}ms) exceeds 10ms threshold! \
                 Check: timer resolution (timeBeginPeriod), thread priority, \
                 or reduce CONTROLLER_HZ if CPU is overloaded.",
                p99,
                p99 / 1000
            );
        }

        // Flush CSV if enabled
        #[cfg(feature = "perf_log")]
        {
            if let Some(ref mut w) = self.csv_writer {
                use std::io::Write;
                let _ = w.flush();
            }
        }

        self.samples.clear();
        self.packet_drops = 0;
        self.last_report = Instant::now();
    }
}

/// Convenience timer for measuring individual stages within a frame.
pub struct StageTimer {
    start: Instant,
}

impl StageTimer {
    /// Start a new stage timer.
    #[inline]
    pub fn start() -> Self {
        Self { start: Instant::now() }
    }

    /// Stop the timer and return elapsed microseconds.
    #[inline]
    pub fn elapsed_us(&self) -> u64 {
        self.start.elapsed().as_micros() as u64
    }
}
