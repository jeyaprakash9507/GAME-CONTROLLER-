//! Windows mouse acceleration bypass — Optimization 11
//!
//! Saves and disables Windows "Enhance Pointer Precision" on connect,
//! restores precisely on disconnect, panic, and Ctrl+C.
//!
//! Opt-out: set env var KEEP_MOUSE_ACCEL=1 to skip disabling.

use std::sync::Mutex;
use tracing::{info, warn};

/// Saved mouse acceleration state for restoration.
#[derive(Debug, Clone, Copy)]
struct MouseAccelState {
    mouse_params: [u32; 3],
    mouse_speed: u32,
    was_saved: bool,
}

impl Default for MouseAccelState {
    fn default() -> Self {
        Self {
            mouse_params: [0; 3],
            mouse_speed: 0,
            was_saved: false,
        }
    }
}

/// Global state so panic hooks and Ctrl+C handlers can access it.
static SAVED_STATE: Mutex<MouseAccelState> = Mutex::new(MouseAccelState {
    mouse_params: [0; 3],
    mouse_speed: 0,
    was_saved: false,
});

/// Returns true if mouse acceleration management is opted-out via env var.
fn is_opted_out() -> bool {
    std::env::var("KEEP_MOUSE_ACCEL")
        .map(|v| v == "1" || v.eq_ignore_ascii_case("true"))
        .unwrap_or(false)
}

/// Save current mouse acceleration state and disable it.
/// Sets acceleration params to [0,0,0] and speed to 10 (no scaling).
pub fn disable_mouse_accel() {
    if is_opted_out() {
        info!("Mouse acceleration bypass SKIPPED (KEEP_MOUSE_ACCEL=1)");
        return;
    }

    use windows::Win32::UI::WindowsAndMessaging::*;

    let mut state = MouseAccelState::default();

    unsafe {
        // Save current acceleration state
        let _ = SystemParametersInfoW(
            SPI_GETMOUSE,
            0,
            Some(state.mouse_params.as_mut_ptr() as *mut std::ffi::c_void),
            SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0),
        );

        let _ = SystemParametersInfoW(
            SPI_GETMOUSESPEED,
            0,
            Some(&mut state.mouse_speed as *mut u32 as *mut std::ffi::c_void),
            SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0),
        );

        state.was_saved = true;

        info!(
            "Mouse acceleration disabled — saved params [{}, {}, {}] speed={} — will restore on disconnect",
            state.mouse_params[0], state.mouse_params[1], state.mouse_params[2],
            state.mouse_speed
        );

        // Store in global before modifying system settings
        if let Ok(mut guard) = SAVED_STATE.lock() {
            *guard = state;
        }

        // Disable acceleration: set params to [0, 0, 0]
        let no_accel: [u32; 3] = [0, 0, 0];
        let _ = SystemParametersInfoW(
            SPI_SETMOUSE,
            0,
            Some(no_accel.as_ptr() as *mut std::ffi::c_void),
            SPIF_SENDCHANGE,
        );

        // Set flat speed (10 = no scaling, middle of 1-20 range)
        let _ = SystemParametersInfoW(
            SPI_SETMOUSESPEED,
            0,
            Some(10usize as *mut std::ffi::c_void),
            SPIF_SENDCHANGE,
        );
    }
}

/// Restore the previously saved mouse acceleration state.
/// Safe to call multiple times — only restores if state was actually saved.
pub fn restore_mouse_accel() {
    if is_opted_out() {
        return;
    }

    let state = match SAVED_STATE.lock() {
        Ok(guard) => *guard,
        Err(_) => return, // poisoned mutex in panic — skip
    };

    if !state.was_saved {
        return;
    }

    use windows::Win32::UI::WindowsAndMessaging::*;

    unsafe {
        let _ = SystemParametersInfoW(
            SPI_SETMOUSE,
            0,
            Some(state.mouse_params.as_ptr() as *mut std::ffi::c_void),
            SPIF_SENDCHANGE,
        );

        let _ = SystemParametersInfoW(
            SPI_SETMOUSESPEED,
            0,
            Some(state.mouse_speed as usize as *mut std::ffi::c_void),
            SPIF_SENDCHANGE,
        );
    }

    info!(
        "Mouse acceleration restored — params [{}, {}, {}] speed={}",
        state.mouse_params[0], state.mouse_params[1], state.mouse_params[2],
        state.mouse_speed
    );

    // Mark as no longer needing restore
    if let Ok(mut guard) = SAVED_STATE.lock() {
        guard.was_saved = false;
    }
}

/// Called from panic hook and Ctrl+C handler to perform emergency cleanup.
/// Restores mouse acceleration AND calls timeEndPeriod(1).
pub fn emergency_cleanup() {
    restore_mouse_accel();

    // Also restore timer resolution (Optimization 2)
    unsafe {
        use windows::Win32::Media::timeEndPeriod;
        let _ = timeEndPeriod(1);
    }
}
