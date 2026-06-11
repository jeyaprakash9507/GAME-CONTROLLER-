//! Server-side input interpolation — Optimization 9
//!
//! Smooths irregular Bluetooth packet arrivals using time-stamped linear
//! interpolation between the last two known states. This eliminates visible
//! stuttering caused by bursty packet delivery.
//!
//! Bypassable via env var: DISABLE_INTERPOLATION=1

use std::time::{Duration, Instant};

/// A timestamped input state snapshot.
#[derive(Clone, Copy, Debug)]
pub struct StickState {
    pub x: f64,
    pub y: f64,
    pub timestamp: Instant,
}

impl Default for StickState {
    fn default() -> Self {
        Self {
            x: 0.0,
            y: 0.0,
            timestamp: Instant::now(),
        }
    }
}

/// Interpolates between the last two known input states for smooth output
/// even when Bluetooth packets arrive irregularly.
#[derive(Debug)]
pub struct Interpolator {
    prev: StickState,
    curr: StickState,
    /// Rolling average of packet arrival interval — adapts in real time
    avg_interval: Duration,

    // Separate gyro interpolation state
    gyro_prev: StickState,
    gyro_curr: StickState,
    gyro_avg_interval: Duration,

    /// Whether interpolation is disabled (bypass mode)
    disabled: bool,
}

impl Interpolator {
    /// Create a new interpolator.
    /// Checks DISABLE_INTERPOLATION env var for bypass.
    pub fn new() -> Self {
        let disabled = std::env::var("DISABLE_INTERPOLATION")
            .map(|v| v == "1" || v.eq_ignore_ascii_case("true"))
            .unwrap_or(false);

        if disabled {
            tracing::info!("Input interpolation DISABLED (DISABLE_INTERPOLATION=1)");
        }

        let now = Instant::now();
        let default_state = StickState { x: 0.0, y: 0.0, timestamp: now };
        let default_interval = Duration::from_millis(8); // assume ~125Hz initially

        Self {
            prev: default_state,
            curr: default_state,
            avg_interval: default_interval,
            gyro_prev: default_state,
            gyro_curr: default_state,
            gyro_avg_interval: default_interval,
            disabled,
        }
    }

    /// Sample the interpolated stick position at the current time.
    ///
    /// Returns (x, y) interpolated between prev and curr based on elapsed
    /// time since the last packet relative to the average arrival interval.
    ///
    /// t is clamped to 1.5 max — allows slight extrapolation during packet gaps
    /// which feels more responsive than snapping to the last known state.
    pub fn sample_stick(&self) -> (f64, f64) {
        if self.disabled {
            return (self.curr.x, self.curr.y);
        }
        Self::interpolate(&self.prev, &self.curr, &self.avg_interval)
    }

    /// Sample the interpolated gyro position at the current time.
    pub fn sample_gyro(&self) -> (f64, f64) {
        if self.disabled {
            return (self.gyro_curr.x, self.gyro_curr.y);
        }
        Self::interpolate(&self.gyro_prev, &self.gyro_curr, &self.gyro_avg_interval)
    }

    /// Internal interpolation logic shared by stick and gyro.
    fn interpolate(prev: &StickState, curr: &StickState, avg_interval: &Duration) -> (f64, f64) {
        let elapsed = curr.timestamp.elapsed();
        let interval_secs = avg_interval.as_secs_f64();

        // Avoid division by zero
        if interval_secs < 0.0001 {
            return (curr.x, curr.y);
        }

        // t = 0.0 (just received) → 1.0 (one full interval ago)
        // Clamped to 1.5 to allow slight extrapolation during gaps
        let t = (elapsed.as_secs_f64() / interval_secs).clamp(0.0, 1.5);

        let x = prev.x + (curr.x - prev.x) * t;
        let y = prev.y + (curr.y - prev.y) * t;
        (x, y)
    }

    /// Update stick state with a new packet.
    /// Adapts the rolling average interval using exponential smoothing (0.9/0.1).
    pub fn update_stick(&mut self, x: f64, y: f64) {
        let now = Instant::now();
        let new_state = StickState { x, y, timestamp: now };

        // Update rolling average interval for adaptive interpolation
        let interval = now.duration_since(self.curr.timestamp);
        self.avg_interval = Duration::from_secs_f64(
            self.avg_interval.as_secs_f64() * 0.9 + interval.as_secs_f64() * 0.1,
        );

        self.prev = std::mem::replace(&mut self.curr, new_state);
    }

    /// Update gyro state with a new packet.
    pub fn update_gyro(&mut self, x: f64, y: f64) {
        let now = Instant::now();
        let new_state = StickState { x, y, timestamp: now };

        let interval = now.duration_since(self.gyro_curr.timestamp);
        self.gyro_avg_interval = Duration::from_secs_f64(
            self.gyro_avg_interval.as_secs_f64() * 0.9 + interval.as_secs_f64() * 0.1,
        );

        self.gyro_prev = std::mem::replace(&mut self.gyro_curr, new_state);
    }

    /// Returns true if interpolation is disabled (bypass mode).
    pub fn is_disabled(&self) -> bool {
        self.disabled
    }
}
