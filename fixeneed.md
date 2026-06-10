Here are all the issues to fix and features to add:
>
> ---
>
> **FIX 1 — Button Input Reliability**
> Every button on the gamepad layout (A, B, X, Y, LB, LT, RB, RT, LS, RS, L3, R3, D-pad directions, START, BACK, Home/Guide) must fire its correct intended action every single time:
> - Audit and correct all button-to-keycode/gamepad-input mappings so no button triggers a different button's action
> - Fix touch event handling — ensure `onTouchDown` and `onTouchUp` are both properly registered with no missed releases
> - Fix touch hitbox overlaps between nearby buttons (D-pad arrows, face button cluster, LB/LT stack) using non-overlapping touch regions or priority-based event consumption
> - Prevent ghost inputs and accidental multi-touch conflicts by handling each button's touch pointer ID independently
>
> ---
>
> **FIX 2 — DPI Scaling Breaks Joystick**
> When Left or Right Stick DPI is increased in Sensitivity settings, joysticks stop functioning:
> - After applying the DPI multiplier to raw joystick axis values, strictly clamp output to -1.0 to +1.0 before sending — never allow out-of-bounds, NaN, or Infinity values
> - DPI must only scale sensitivity/speed, never corrupt the axis value itself
> - Test at minimum, 250, and maximum DPI to confirm smooth valid output across the full range
>
> ---
>
> **FIX 3 — Inaccurate FPS Display + Duplicate Battery Icon**
> - **FPS:** GAME FPS currently shows the phone's local render rate, not the actual game FPS on the connected PC. Fix it to display the real frame rate received from the host data stream. Show "N/A" if host doesn't send FPS data
> - **Battery:** Battery percentage appears in both the stats popup and the top status bar simultaneously. Remove the duplicate — keep it in one location only
>
> ---
>
> **FIX 4 — Fully Customizable Macro System**
> Replace the preset-only macro system with a full custom macro editor:
> - Add a **"+ Create New Macro"** button in the Macros settings tab
> - Editor must support: naming the macro, adding sequential steps (button press/release + delay in ms), drag reorder, and step deletion
> - Step types: single press, hold (configurable duration), combo (simultaneous buttons), delay-only
> - Allow assigning any macro to any button via long-press or the Controls settings tab
> - Existing presets (Quick A×3, RB Spam, Start+Back) must remain but be editable and deletable
>
> ---
>
> **FIX 5 — Minimize Bluetooth Latency (Currently 60ms / POOR)**
> Reduce Bluetooth latency to the lowest achievable level:
> - Use BLE with `CONNECTION_PRIORITY_HIGH` — call `requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_HIGH)` immediately after GATT connection targeting 7.5ms–15ms connection interval
> - Send only delta/changed states per frame — strip all non-essential data from each packet
> - Increase input polling and send rate to ≥ 125Hz
> - Process incoming packets on the PC receiver side in a dedicated high-priority thread
> - Update latency label thresholds: EXCELLENT ≤ 20ms / GOOD ≤ 35ms / FAIR ≤ 50ms / POOR > 50ms
>
> ---
>
> **FIX 6 — Joystick Camera Rotation Speed**
> Right Stick camera rotation is significantly slower than mouse mode at equivalent input effort:
> - Add a dedicated **"Camera Sensitivity"** slider in Sensitivity settings for Right Stick camera rotation — separate from Right Stick DPI
> - Implement a **non-linear (quadratic) response curve** on the Right Stick: slight tilt = slow precise movement, full tilt = fast rotation matching mouse speed at full swipe
> - Add a **"Match Mouse Speed"** toggle that auto-calibrates joystick camera speed to match the current mouse sensitivity value
> - Left Stick movement speed must be unaffected by this change
>
> ---
>
> **FIX 7 — Gyro + Joystick Hybrid Mode (Mouse-Level Camera Control)**
> Combine the Right Stick joystick and the phone's gyroscope to achieve mouse-level camera control feel — joystick handles big sweeping movements, gyro handles fine precise aim:
>
> - **Hybrid activation:** When Right Stick is within the deadzone (resting/centered), gyroscope is fully active for fine camera control. When Right Stick is tilted beyond 30% of its range, joystick input takes priority and gyro contribution scales down proportionally — full tilt = joystick only
> - **Gyro sensitivity:** Add a dedicated **"Gyro Camera Sensitivity"** slider in Sensitivity settings, independent of joystick sensitivity
> - **Gyro deadzone:** Apply a small gyro input deadzone (configurable, default ~0.5°/s) to eliminate camera drift caused by natural hand tremor while holding the phone
> - **Gyro calibration:** Add a **"Calibrate Gyro"** button in Settings that captures the current phone orientation as the neutral/zero reference point, correcting for any resting tilt offset
> - **Flick Stick mode (optional toggle):** When enabled, a fast full-range Right Stick flick in any direction instantly snaps the camera to face that direction (yaw snap based on flick angle), then returns to gyro for fine-tuning. This replicates the fastest aiming technique used by competitive console players
> - **Gyro ON/OFF trigger:** Add a configurable option to enable gyro only while a specific button is held (e.g., hold L2/LT to activate gyro aim), for players who want gyro only during aiming/scoped moments
> - The existing GYRO mode button in the top bar must remain functional and independent — Fix 7 applies specifically to the PAD mode hybrid behavior
>
> ---
>
> Maintain the existing dark theme UI and all current layout structure. Do not change any visual design unless fixing the duplicate battery display. All fixes must be backward compatible with the existing Bluetooth pairing and connection flow.
