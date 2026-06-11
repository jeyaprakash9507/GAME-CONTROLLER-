//! Response curve tuning — Optimization 10
//!
//! Tunable power curve with deadzone and outer saturation.
//! All three parameters are hot-reloadable at runtime via environment variables:
//!   - CURVE_DEADZONE  (0.0–0.20, default 0.05)
//!   - CURVE_EXPONENT  (1.0–3.0, default 1.5)
//!   - CURVE_MAX_OUT   (0.1–5.0, default 1.0)

use std::sync::atomic::{AtomicU64, Ordering};

/// Stores response curve parameters as atomic u64 bit patterns for lock-free hot reload.
static DEADZONE_BITS: AtomicU64 = AtomicU64::new(0);
static EXPONENT_BITS: AtomicU64 = AtomicU64::new(0);
static MAX_OUT_BITS: AtomicU64 = AtomicU64::new(0);

/// Response curve configuration.
#[derive(Debug, Clone, Copy)]
pub struct ResponseCurve {
    /// Inner deadzone threshold — below this, output is exactly 0.
    /// Range: 0.0–0.20, default 0.05 (5%)
    pub deadzone: f64,
    /// Power curve exponent — 1.0 = linear, 2.0 = quadratic, 3.0 = cubic.
    /// Range: 1.0–3.0, default 1.5
    pub exponent: f64,
    /// Maximum output multiplier — sensitivity scaling.
    /// Range: 0.1–5.0, default 1.0
    pub max_out: f64,
}

impl Default for ResponseCurve {
    fn default() -> Self {
        Self {
            deadzone: 0.05,
            exponent: 1.5,
            max_out: 1.0,
        }
    }
}

impl ResponseCurve {
    /// Apply the response curve to a raw input value in [-1.0, 1.0].
    ///
    /// Pipeline: deadzone → rescale → power curve → scale to max_out → restore sign.
    pub fn apply(&self, raw: f64) -> f64 {
        let abs = raw.abs();

        // Inner deadzone — below this threshold, output is exactly 0
        if abs < self.deadzone {
            return 0.0;
        }

        // Rescale: deadzone edge maps to 0, raw edge maps to 1
        let normalized = (abs - self.deadzone) / (1.0 - self.deadzone);

        // Apply power curve
        let curved = normalized.powf(self.exponent);

        // Scale to output range and restore sign
        raw.signum() * curved * self.max_out
    }

    /// Load response curve from environment variables, falling back to defaults.
    /// Called periodically for hot-reload support.
    pub fn from_env() -> Self {
        let deadzone = std::env::var("CURVE_DEADZONE")
            .ok()
            .and_then(|s| s.parse::<f64>().ok())
            .map(|v| v.clamp(0.0, 0.20))
            .unwrap_or(0.05);

        let exponent = std::env::var("CURVE_EXPONENT")
            .ok()
            .and_then(|s| s.parse::<f64>().ok())
            .map(|v| v.clamp(1.0, 3.0))
            .unwrap_or(1.5);

        let max_out = std::env::var("CURVE_MAX_OUT")
            .ok()
            .and_then(|s| s.parse::<f64>().ok())
            .map(|v| v.clamp(0.1, 5.0))
            .unwrap_or(1.0);

        Self { deadzone, exponent, max_out }
    }

    /// Store the current curve parameters to atomics for lock-free access.
    pub fn store_global(&self) {
        DEADZONE_BITS.store(self.deadzone.to_bits(), Ordering::Relaxed);
        EXPONENT_BITS.store(self.exponent.to_bits(), Ordering::Relaxed);
        MAX_OUT_BITS.store(self.max_out.to_bits(), Ordering::Relaxed);
    }

    /// Load the current curve parameters from atomics.
    pub fn load_global() -> Self {
        let dz = DEADZONE_BITS.load(Ordering::Relaxed);
        let ex = EXPONENT_BITS.load(Ordering::Relaxed);
        let mo = MAX_OUT_BITS.load(Ordering::Relaxed);

        // If never stored (all zeros), use defaults
        if dz == 0 && ex == 0 && mo == 0 {
            return Self::default();
        }

        Self {
            deadzone: f64::from_bits(dz),
            exponent: f64::from_bits(ex),
            max_out: f64::from_bits(mo),
        }
    }
}
