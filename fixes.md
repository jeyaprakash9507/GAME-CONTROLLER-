Below are all required fixes and improvements. Treat every single one as mandatory. Analyse the full codebase before changing anything.

---

### 1 — Lockable top bar + Full-screen layout + Complete button customisation

The top bar (PAD · EDIT · Default · latency · battery · mode chips · MOTION · GYRO · settings · clipboard · DISC) occupies permanent screen space and destroys the usable play area.

**Required:**
- Add a small persistent **padlock icon** fixed to the top-left corner that is ALWAYS visible regardless of lock state (this is the only always-on UI element).
- **Locked state**: entire top bar slides up and disappears (or fades out), app enters true full-screen immersive mode. The padlock icon stays as a semi-transparent floating button so the user can unlock.
- **Unlocked state**: top bar reappears exactly as before.
- Lock state must persist across screen changes via `SharedPreferences`.
- Add a full **Layout Editor mode** (accessible from the settings or a long-press on any button while unlocked):
  - Every button/widget on the gamepad screen (LB, LT, RT, RB, D-pad, joysticks, A/B/X/Y, Start, Back, Home, LS, RS, macro bar) must be **individually draggable** to any position on the screen.
  - Every button must be **resizable** (pinch-to-resize or a resize handle in edit mode).
  - Every button must have a **shape selector**: Circle, Rectangle, Square — user can switch any button between these three shapes freely.
  - Layout is saved as JSON in `SharedPreferences` (position as % of screen, size as % of screen, shape enum). On app start the saved layout is applied. A "Reset to Default" option restores the original positions.

---

### 2 — Joystick delay, aim precision, DPI-style sensitivity

The right stick (aim/camera) has severe perceived delay making aiming and focus impossible. Root causes to fix:

**Client-side:**
- Increase the gamepad packet send timer from `16ms (60Hz)` to `8ms (120Hz)`. The timer in `_doConnect` / `_send` must fire every 8ms.
- Remove ALL smoothing/EWMA from the joystick `_onPanUpdate` path. The joystick must send the raw clamped value instantly, zero filtering.
- The joystick must use `d.delta` (frame delta) combined with a velocity multiplier, NOT purely positional mapping, so small fast flicks produce large values.
- Add a **Right Stick Sensitivity** setting (0–100 slider in Settings). Map 0→0.1× multiplier, 50→1.0×, 100→3.0×. Applied to rx/ry values before sending.
- Add a **Left Stick Sensitivity** setting (0–100, same mapping).
- Add a **Smoothness** setting per stick (0–100). 0 = no EWMA (raw), 100 = heavy EWMA alpha=0.95. This is separate from sensitivity. Default smoothness = 0.
- If technically feasible on Android, implement **DPI-style scaling**: at 100 DPI the stick outputs maximum velocity for the smallest physical movement; at 400 DPI it requires wider physical movement for the same output — expose this as a "DPI" label in settings (0–100 maps to this range).

**Server-side:**
- In `controller_thread` in `main.rs`, drain ALL pending `ControlMsg` messages from the channel before calling `pad.update()` once — this ensures the most recent state wins each frame, never stale.
- Increase `INPUT_CHANNEL_CAP` to `512` to prevent drops at 120Hz.

---

### 3 — Mistouch: buttons not registering direct touches

Every interactive element fails to register some direct touches. This is a hit-testing and gesture arena problem.

**Required fixes across all screens:**
- Add `behavior: HitTestBehavior.opaque` to every `GestureDetector` wrapping a button.
- Use `onPanDown` alongside `onTapDown` on buttons that must fire immediately — do not rely solely on `onTapDown` which can lose to the gesture arena.
- Increase every button's minimum tappable area to at least **48×48 logical pixels** (Material Design minimum touch target). Wrap smaller buttons in a `SizedBox` with padding if needed.
- For the D-pad specifically, wrap each arrow in a `Listener` widget using `onPointerDown`/`onPointerUp` instead of `GestureDetector` — this completely bypasses the gesture arena.
- For A/B/X/Y action buttons, same: switch to `Listener`-based `onPointerDown`/`onPointerUp`.
- For LB/RB digital buttons, same approach.
- Add immediate visual feedback (colour flash) on every `onPointerDown` event so the user can verify registration.

---

### 4 — All sensitivity options standardised to 0–100

Every sensitivity/speed control in the entire app must use a unified 0–100 integer slider. Add a dedicated **Sensitivity** tab in the Settings screen with the following sliders:

| Setting | Default | What it controls |
|---|---|---|
| Left Stick Sensitivity | 50 | Left joystick output multiplier |
| Right Stick Sensitivity | 50 | Right joystick output multiplier (aim) |
| Stick Smoothness (L) | 0 | EWMA alpha on left stick |
| Stick Smoothness (R) | 0 | EWMA alpha on right stick |
| Gyro Sensitivity | 50 | Gyroscope output multiplier |
| Gyro Smoothness | 30 | EWMA on gyro data |
| Motion/Tilt Sensitivity | 50 | Accelerometer steering multiplier |
| Touchpad Sensitivity | 50 | Touchpad cursor speed |
| Touchpad Scroll Speed | 50 | Two-finger scroll multiplier |
| Mouse Speed | 50 | Mouse screen cursor speed |

All sliders persist via `SharedPreferences`. All are applied at the point of packet construction, not at display level.

---

### 5 — Touchpad: fix 3-finger gestures + implement ALL Windows trackpad gestures + sensitivity

The current 3-finger detection is broken (fires at PointerUp using stale centroid). 4-finger gestures are missing entirely.

**Fix 3-finger detection:**
- Track a `_gestureStartCentroid` captured at the moment the finger count first reaches 3, distinct from `_lastCentroid`.
- On PointerUp when `_fingerCount` was 3, compute direction from `_gestureStartCentroid` to current centroid, classify by dominant axis and magnitude threshold (>20px).

**Implement all Windows 10/11 precision trackpad gestures:**

| Gesture | Windows action | Key sequence to send |
|---|---|---|
| 1-finger move | Mouse cursor | PKT_MOUSE dx/dy |
| 1-finger tap | Left click | mouse button 0 down+up |
| 1-finger double-tap | Double left click | 2× mouse button 0 |
| 2-finger move | Scroll | PKT_GESTURE SCROLL |
| 2-finger tap | Right click | mouse button 1 down+up |
| 2-finger pinch in/out | Zoom | Ctrl + scroll |
| 3-finger tap | Middle click / search | mouse button 2 down+up |
| 3-finger swipe UP | Task View | Win + Tab |
| 3-finger swipe DOWN | Show Desktop | Win + D |
| 3-finger swipe LEFT | Previous app / snap left | Alt + Left |
| 3-finger swipe RIGHT | Next app / snap right | Alt + Right |
| 4-finger tap | Action Center | Win + A |
| 4-finger swipe UP | Virtual desktop overview | Win + Tab |
| 4-finger swipe DOWN | Minimise all | Win + D |
| 4-finger swipe LEFT | Next virtual desktop | Win + Ctrl + Right |
| 4-finger swipe RIGHT | Previous virtual desktop | Win + Ctrl + Left |

Show gesture hints at the bottom of the touchpad area (small text, updates live as finger count changes).

Apply the **Touchpad Sensitivity** (0–100) slider from §4 to cursor delta and the **Touchpad Scroll Speed** slider to scroll delta.

---

### 6 — Keyboard: fix all broken keys + add FN key + in-game overlay

**Key fixes:**
- F1–F12 keys are not sending. Verify the VK codes (`0x70`–`0x7B`) are correct — they are. The real fix is on the **server side** in `input.rs`: add `KEYEVENTF_SCANCODE` flag to ALL `key_event` calls. Games use raw scan codes, not virtual keys. Map every VK code to its corresponding hardware scan code and send both `wScan` and `KEYEVENTF_SCANCODE`. Provide a full VK→scancode lookup table in `input.rs`.
- Windows key (`0x5B` VK_LWIN): same scan code fix — use scancode `0x5B` with `KEYEVENTF_SCANCODE` (extended key flag may be needed: `KEYEVENTF_EXTENDEDKEY`).
- Add **FN key** between CTRL and WIN in the keyboard layout. FN is a toggle (not held). When active:
  - F1 → Mute (`0xAD`), F2 → Vol Down (`0xAE`), F3 → Vol Up (`0xAF`)
  - F4 → Play/Pause (`0xB3`), F5 → Prev (`0xB1`), F6 → Next (`0xB0`)
  - F7 → Brightness Down, F8 → Brightness Up (if supported)
  - Show FN active state visually (highlight FN key, show media labels on F-row).
- Add missing keys: **Insert** (`0x2D`), **Delete** (`0x2E`), **Home** (`0x24`), **End** (`0x23`), **PgUp** (`0x21`), **PgDn** (`0x22`), **Print Screen** (`0x2C`) — accessible via FN layer or a secondary nav cluster.
- Verify ALL 104 standard keys produce correct output.

**In-game keyboard/trackpad overlay:**
- When in Gamepad mode, add a small **floating keyboard button** (e.g., a tiny `⌨` icon, semi-transparent, draggable) that stays on top of the gamepad layout even in locked full-screen mode.
- Tapping it opens a **compact floating keyboard** as an overlay ON TOP of the gamepad screen — does NOT navigate away from gamepad mode. The gamepad continues sending input simultaneously.
- Same for a **floating touchpad button** (`⬛` icon) — opens a compact floating touchpad overlay.
- These overlays can be dismissed with a swipe-down or a close button.
- Both overlays must continue sending their respective packets while open (keyboard sends key events, touchpad sends mouse/gesture packets, gamepad loop keeps running).

---

### 7 — Latency reduction (all layers)

Target: bring perceived latency from current ~ ("Poor") to  ("Excellent") 
the latency is need to be reduced at maximum as it can ever be.


---

### 8 — Missing controller buttons: LS (L3), RS (R3) + correct full layout

A real Xbox 360 controller has these buttons — ALL must be present and working:

| Button | XButtons constant | Current status |
|---|---|---|
| A | `0x1000` | ✓ Present |
| B | `0x2000` | ✓ Present |
| X | `0x4000` | ✓ Present |
| Y | `0x8000` | ✓ Present |
| LB | `LEFT_SHOULDER` | ✓ Present |
| RB | `RIGHT_SHOULDER` | ✓ Present |
| LT | analog | ✓ Present |
| RT | analog | ✓ Present |
| Start | `0x0010` | ✓ Present |
| Back | `0x0020` | ✓ Present |
| D-pad ↑↓←→ | `0x0001`–`0x0008` | ✓ Present |
| Guide/Home | visual only | Needs to send `XButtons` flag |
| **LS (L3)** | `LEFT_THUMB = 0x0040` | ✗ **MISSING** |
| **RS (R3)** | `RIGHT_THUMB = 0x0080` | ✗ **MISSING** |

**Fix LS/RS:**
- In `joystick.dart`, make the joystick knob **tappable** (a quick tap without drag = stick click). On `onTapDown` fire `buttonDown(XBtn.thumbL)` or `buttonDown(XBtn.thumbR)`, on `onTapUp` fire `buttonUp`. A drag still moves the stick as normal.
- Add a subtle "click" visual indicator (knob briefly turns white/flashes) when LS/RS is pressed.
- Ensure `XButtons::LEFT_THUMB` and `XButtons::RIGHT_THUMB` are correctly OR'd into `gamepad.buttons` in `controller_thread` in `main.rs`. Currently `lb` and `rb` are handled separately but L3/R3 come through the `buttons` bitmask — verify the bitmask passthrough is correct end-to-end.
- In `gamepad_screen.dart`, add small `L3` / `R3` text labels below each joystick to indicate they are clickable.

**Layout improvement:**
- Rearrange the default gamepad layout to match the Xbox Series X reference layout precisely: triggers and bumpers flush to top corners, D-pad lower-left, face buttons lower-right, left stick above-left of D-pad, right stick below-right of face buttons (standard modern layout). This is the industry standard and the most ergonomic.
- Add a thin **vibration indicator bar** (tiny pulse animation) at the top edge of the screen when rumble is active, so the user gets visual confirmation of haptic events on devices where vibration is weak.

---

**General constraints for the fix:**
- All changes must be surgical — do not rewrite files that don't need changing.
- All new settings persist via `SharedPreferences`.
continue until its all fixed .