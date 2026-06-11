//! Mouse, keyboard, and gesture emulation via Windows SendInput API.

use windows::Win32::UI::Input::KeyboardAndMouse::{
    SendInput, INPUT, INPUT_0, INPUT_KEYBOARD, INPUT_MOUSE, KEYBDINPUT, KEYBD_EVENT_FLAGS,
    KEYEVENTF_KEYUP, MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP, MOUSEEVENTF_MIDDLEDOWN,
    MOUSEEVENTF_MIDDLEUP, MOUSEEVENTF_MOVE, MOUSEEVENTF_RIGHTDOWN, MOUSEEVENTF_RIGHTUP,
    MOUSEEVENTF_WHEEL, MOUSEEVENTF_HWHEEL,
    MOUSE_EVENT_FLAGS, MOUSEINPUT, VIRTUAL_KEY,
    MapVirtualKeyW, KEYEVENTF_SCANCODE, KEYEVENTF_EXTENDEDKEY,
    MAP_VIRTUAL_KEY_TYPE,
};

static mut ACCUM_X: f64 = 0.0;
static mut ACCUM_Y: f64 = 0.0;

pub fn mouse_move(dx: f64, dy: f64) {
    unsafe {
        ACCUM_X += dx;
        ACCUM_Y += dy;

        let send_x = ACCUM_X as i32;
        let send_y = ACCUM_Y as i32;

        ACCUM_X -= send_x as f64;
        ACCUM_Y -= send_y as f64;

        if send_x != 0 || send_y != 0 {
            let input = INPUT {
                r#type: INPUT_MOUSE,
                Anonymous: INPUT_0 {
                    mi: MOUSEINPUT {
                        dx: send_x,
                        dy: send_y,
                        mouseData: 0,
                        dwFlags: MOUSEEVENTF_MOVE,
                        time: 0,
                        dwExtraInfo: 0,
                    },
                },
            };
            SendInput(&[input], std::mem::size_of::<INPUT>() as i32);
        }
    }
}

pub fn mouse_button(flag: MOUSE_EVENT_FLAGS) {
    let input = INPUT {
        r#type: INPUT_MOUSE,
        Anonymous: INPUT_0 {
            mi: MOUSEINPUT {
                dx: 0, dy: 0,
                mouseData: 0,
                dwFlags: flag,
                time: 0,
                dwExtraInfo: 0,
            },
        },
    };
    unsafe { SendInput(&[input], std::mem::size_of::<INPUT>() as i32); }
}

/// Vertical scroll wheel (positive = up).
pub fn mouse_scroll_v(delta: i32) {
    let input = INPUT {
        r#type: INPUT_MOUSE,
        Anonymous: INPUT_0 {
            mi: MOUSEINPUT {
                dx: 0, dy: 0,
                mouseData: (delta * 120) as u32,
                dwFlags: MOUSEEVENTF_WHEEL,
                time: 0,
                dwExtraInfo: 0,
            },
        },
    };
    unsafe { SendInput(&[input], std::mem::size_of::<INPUT>() as i32); }
}

/// Horizontal scroll wheel (positive = right).
pub fn mouse_scroll_h(delta: i32) {
    let input = INPUT {
        r#type: INPUT_MOUSE,
        Anonymous: INPUT_0 {
            mi: MOUSEINPUT {
                dx: 0, dy: 0,
                mouseData: (delta * 120) as u32,
                dwFlags: MOUSEEVENTF_HWHEEL,
                time: 0,
                dwExtraInfo: 0,
            },
        },
    };
    unsafe { SendInput(&[input], std::mem::size_of::<INPUT>() as i32); }
}

pub fn vk_to_scancode(vk: u8) -> (u16, bool) {
    match vk {
        0x08 => (0x0E, false), // Backspace
        0x09 => (0x0F, false), // Tab
        0x0D => (0x1C, false), // Enter
        0x10 => (0x2A, false), // Shift (Left)
        0x11 => (0x1D, false), // Ctrl (Left)
        0x12 => (0x38, false), // Alt (Left)
        0x14 => (0x3A, false), // Caps Lock
        0x1B => (0x01, false), // Escape
        0x20 => (0x39, false), // Space
        0x21 => (0x49, true),  // Page Up (Extended)
        0x22 => (0x51, true),  // Page Down (Extended)
        0x23 => (0x4F, true),  // End (Extended)
        0x24 => (0x47, true),  // Home (Extended)
        0x25 => (0x4B, true),  // Left Arrow (Extended)
        0x26 => (0x48, true),  // Up Arrow (Extended)
        0x27 => (0x4D, true),  // Right Arrow (Extended)
        0x28 => (0x50, true),  // Down Arrow (Extended)
        0x2C => (0x37, true),  // Print Screen (Extended)
        0x2D => (0x52, true),  // Insert (Extended)
        0x2E => (0x53, true),  // Delete (Extended)
        
        // 0-9
        0x30 => (0x0B, false), // 0
        0x31 => (0x02, false), // 1
        0x32 => (0x03, false), // 2
        0x33 => (0x04, false), // 3
        0x34 => (0x05, false), // 4
        0x35 => (0x06, false), // 5
        0x36 => (0x07, false), // 6
        0x37 => (0x08, false), // 7
        0x38 => (0x09, false), // 8
        0x39 => (0x0A, false), // 9
        
        // A-Z
        0x41 => (0x1E, false), // A
        0x42 => (0x30, false), // B
        0x43 => (0x2E, false), // C
        0x44 => (0x20, false), // D
        0x45 => (0x12, false), // E
        0x46 => (0x21, false), // F
        0x47 => (0x22, false), // G
        0x48 => (0x23, false), // H
        0x49 => (0x17, false), // I
        0x4A => (0x24, false), // J
        0x4B => (0x25, false), // K
        0x4C => (0x26, false), // L
        0x4D => (0x32, false), // M
        0x4E => (0x31, false), // N
        0x4F => (0x18, false), // O
        0x50 => (0x19, false), // P
        0x51 => (0x10, false), // Q
        0x52 => (0x13, false), // R
        0x53 => (0x1F, false), // S
        0x54 => (0x14, false), // T
        0x55 => (0x16, false), // U
        0x56 => (0x2F, false), // V
        0x57 => (0x11, false), // W
        0x58 => (0x2D, false), // X
        0x59 => (0x15, false), // Y
        0x5A => (0x2C, false), // Z
        
        0x5B => (0x5B, true),  // Left Windows Key (Extended)
        0x5C => (0x5C, true),  // Right Windows Key (Extended)
        0x5D => (0x5D, true),  // Applications Key (Extended)
        
        // Numpad
        0x60 => (0x52, false), // Numpad 0
        0x61 => (0x4F, false), // Numpad 1
        0x62 => (0x50, false), // Numpad 2
        0x63 => (0x51, false), // Numpad 3
        0x64 => (0x4B, false), // Numpad 4
        0x65 => (0x4C, false), // Numpad 5
        0x66 => (0x4D, false), // Numpad 6
        0x67 => (0x47, false), // Numpad 7
        0x68 => (0x48, false), // Numpad 8
        0x69 => (0x49, false), // Numpad 9
        0x6A => (0x37, false), // Numpad Multiply
        0x6B => (0x4E, false), // Numpad Add
        0x6D => (0x4A, false), // Numpad Subtract
        0x6E => (0x53, false), // Numpad Decimal
        0x6F => (0x35, true),  // Numpad Divide (Extended)
        
        // F1-F12
        0x70 => (0x3B, false), // F1
        0x71 => (0x3C, false), // F2
        0x72 => (0x3D, false), // F3
        0x73 => (0x3E, false), // F4
        0x74 => (0x3F, false), // F5
        0x75 => (0x40, false), // F6
        0x76 => (0x41, false), // F7
        0x77 => (0x42, false), // F8
        0x78 => (0x43, false), // F9
        0x79 => (0x44, false), // F10
        0x7A => (0x57, false), // F11
        0x7B => (0x58, false), // F12
        
        // Media keys
        0xAD => (0x20, true),  // Volume Mute (Extended)
        0xAE => (0x2E, true),  // Volume Down (Extended)
        0xAF => (0x30, true),  // Volume Up (Extended)
        0xB0 => (0x19, true),  // Next Track (Extended)
        0xB1 => (0x10, true),  // Prev Track (Extended)
        0xB3 => (0x22, true),  // Play/Pause (Extended)
        
        // OEM
        0xBA => (0x27, false), // OEM 1 (Semicolon)
        0xBB => (0x0D, false), // OEM Plus
        0xBC => (0x33, false), // OEM Comma
        0xBD => (0x0C, false), // OEM Minus
        0xBE => (0x34, false), // OEM Period
        0xBF => (0x35, false), // OEM 2 (Slash)
        0xC0 => (0x29, false), // OEM 3 (Tilde)
        0xDB => (0x1A, false), // OEM 4 (Open Bracket)
        0xDC => (0x2B, false), // OEM 5 (Backslash)
        0xDD => (0x1B, false), // OEM 6 (Close Bracket)
        0xDE => (0x28, false), // OEM 7 (Quotes)
        
        _ => (0, false),
    }
}

pub fn key_event(vk: u8, down: bool) {
    let (mut scan_code, is_extended) = vk_to_scancode(vk);
    if scan_code == 0 {
        scan_code = unsafe { MapVirtualKeyW(vk as u32, MAP_VIRTUAL_KEY_TYPE(0)) } as u16;
    }
    
    let mut flags = KEYEVENTF_SCANCODE;
    if !down {
        flags |= KEYEVENTF_KEYUP;
    }
    if is_extended {
        flags |= KEYEVENTF_EXTENDEDKEY;
    }

    let input = INPUT {
        r#type: INPUT_KEYBOARD,
        Anonymous: INPUT_0 {
            ki: KEYBDINPUT {
                wVk: VIRTUAL_KEY(0),
                wScan: scan_code,
                dwFlags: flags,
                time: 0,
                dwExtraInfo: 0,
            },
        },
    };
    unsafe { SendInput(&[input], std::mem::size_of::<INPUT>() as i32); }
}

pub fn apply_mouse_buttons(prev: u8, curr: u8) {
    let changed = prev ^ curr;
    if changed & 0x01 != 0 {
        mouse_button(if curr & 0x01 != 0 { MOUSEEVENTF_LEFTDOWN   } else { MOUSEEVENTF_LEFTUP   });
    }
    if changed & 0x02 != 0 {
        mouse_button(if curr & 0x02 != 0 { MOUSEEVENTF_RIGHTDOWN  } else { MOUSEEVENTF_RIGHTUP  });
    }
    if changed & 0x04 != 0 {
        mouse_button(if curr & 0x04 != 0 { MOUSEEVENTF_MIDDLEDOWN } else { MOUSEEVENTF_MIDDLEUP });
    }
}

/// Handle a gesture packet from the phone.
/// kind 0x01 = 2-finger scroll, 0x02 = 3-finger swipe, 0x03 = pinch
pub fn apply_gesture(kind: u8, dx: i8, dy: i8) {
    use crate::protocol::{GESTURE_SCROLL, GESTURE_SWIPE3, GESTURE_PINCH};
    match kind {
        GESTURE_SCROLL => {
            if dy != 0 { mouse_scroll_v(-(dy as i32)); }
            if dx != 0 { mouse_scroll_h(dx as i32); }
        }
        GESTURE_SWIPE3 => {
            if dx > 20 {
                // Swipe right -> Alt + Tab (Switch App)
                key_event(0x12, true);  // Alt down
                key_event(0x09, true);  // Tab down
                key_event(0x09, false); // Tab up
                key_event(0x12, false); // Alt up
            } else if dx < -20 {
                // Swipe left -> Alt + Shift + Tab (Switch App Prev)
                key_event(0x12, true);  // Alt down
                key_event(0x10, true);  // Shift down
                key_event(0x09, true);  // Tab down
                key_event(0x09, false); // Tab up
                key_event(0x10, false); // Shift up
                key_event(0x12, false); // Alt up
            } else if dy < -20 {
                // Swipe up → Win+Tab (Task View)
                key_event(0x5B, true);  // Win down
                key_event(0x09, true);  // Tab down
                key_event(0x09, false); // Tab up
                key_event(0x5B, false); // Win up
            } else if dy > 20 {
                // Swipe down -> Win+D (Show Desktop)
                key_event(0x5B, true);  // Win down
                key_event(0x44, true);  // D down (VK_D is 0x44)
                key_event(0x44, false); // D up
                key_event(0x5B, false); // Win up
            }
        }
        GESTURE_PINCH => {
            // Pinch → Ctrl+scroll (zoom in/out)
            key_event(0x11, true);      // Ctrl down
            mouse_scroll_v(dx as i32);
            key_event(0x11, false);
        }
        _ => {}
    }
}

/// Set clipboard text on Windows via the Win32 API directly.
///
/// Bug fixed: previous version double-escaped single-quotes incorrectly
/// and relied on PowerShell spawning, which had a race condition and
/// left zombie processes.  This version uses the Windows clipboard API
/// directly through the `windows` crate.
pub fn set_clipboard(text: &str) {
    use windows::Win32::System::DataExchange::{CloseClipboard, EmptyClipboard, OpenClipboard, SetClipboardData};
    use windows::Win32::System::Memory::{GlobalAlloc, GlobalLock, GlobalUnlock, GMEM_MOVEABLE};
    use windows::Win32::Foundation::HANDLE;

    // Encode as UTF-16 with null terminator (CF_UNICODETEXT requires this)
    let mut utf16: Vec<u16> = text.encode_utf16().collect();
    utf16.push(0);
    let byte_count = utf16.len() * 2;

    unsafe {
        if OpenClipboard(None).is_err() { return; }
        let _ = EmptyClipboard();

        let hmem = GlobalAlloc(GMEM_MOVEABLE, byte_count);
        let Ok(hmem) = hmem else { let _ = CloseClipboard(); return; };

        let ptr = GlobalLock(hmem) as *mut u16;
        if ptr.is_null() { let _ = CloseClipboard(); return; }
        std::ptr::copy_nonoverlapping(utf16.as_ptr(), ptr, utf16.len());
        let _ = GlobalUnlock(hmem);

        // CF_UNICODETEXT = 13
        let _ = SetClipboardData(13, HANDLE(hmem.0 as isize));
        let _ = CloseClipboard();
    }
}
