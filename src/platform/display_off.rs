//! Lets Windows go to sleep while a remote user's mouse is still moving.
//!
//! On a Modern Standby PC the screen turns off first, and any mouse input right after that,
//! injected input included, cancels the standby. The hand that clicked "Sleep" remotely rarely
//! stops at once, so remote movement is ignored for a moment after the screen goes off. Clicks
//! and keys still wake the PC, and so does movement once that moment has passed.

use std::time::{Duration, Instant};

const IGNORE_MOVES_FOR: Duration = Duration::from_secs(5);
const DISPLAY_OFF: u32 = 0;

struct DisplayState {
    last: Option<u32>,
    off_since: Option<Instant>,
}

impl DisplayState {
    const fn new() -> Self {
        Self {
            last: None,
            off_since: None,
        }
    }

    fn update(&mut self, state: u32, now: Instant) {
        // Windows reports the current state on registration. A screen that is already off then
        // is not turning off, and the remote user expects the mouse to wake it.
        if state != DISPLAY_OFF {
            self.off_since = None;
        } else if self.last.map_or(false, |last| last != DISPLAY_OFF) {
            self.off_since = Some(now);
        }
        self.last = Some(state);
    }

    fn just_turned_off(&self, now: Instant) -> bool {
        self.off_since.map_or(false, |t| {
            now.saturating_duration_since(t) < IGNORE_MOVES_FOR
        })
    }
}

#[cfg(windows)]
pub use win::just_turned_off;

#[cfg(windows)]
mod win {
    use super::{DisplayState, Instant};
    use hbb_common::log;
    use std::{
        ffi::c_void,
        sync::{Mutex, Once},
    };
    use winapi::shared::guiddef::GUID;

    // winnt.h: GUID_CONSOLE_DISPLAY_STATE
    const CONSOLE_DISPLAY_STATE: GUID = GUID {
        Data1: 0x6fe69556,
        Data2: 0x704a,
        Data3: 0x47a0,
        Data4: [0x8f, 0x24, 0xc2, 0x8d, 0x93, 0x6f, 0xda, 0x47],
    };
    const DEVICE_NOTIFY_CALLBACK: u32 = 2;
    const PBT_POWERSETTINGCHANGE: u32 = 0x8013;

    #[repr(C)]
    struct SubscribeParameters {
        callback: unsafe extern "system" fn(*mut c_void, u32, *mut c_void) -> u32,
        context: *mut c_void,
    }

    // POWERBROADCAST_SETTING, with the DWORD this setting carries.
    #[repr(C)]
    struct DisplayStateSetting {
        power_setting: GUID,
        data_length: u32,
        state: u32,
    }

    #[link(name = "powrprof")]
    extern "system" {
        fn PowerSettingRegisterNotification(
            setting: *const GUID,
            flags: u32,
            recipient: *mut c_void,
            registration: *mut *mut c_void,
        ) -> u32;
    }

    static STATE: Mutex<DisplayState> = Mutex::new(DisplayState::new());
    static REGISTER: Once = Once::new();

    unsafe extern "system" fn on_power_setting(
        _context: *mut c_void,
        event: u32,
        setting: *mut c_void,
    ) -> u32 {
        let setting = setting as *const DisplayStateSetting;
        if event == PBT_POWERSETTINGCHANGE && !setting.is_null() && (*setting).data_length == 4 {
            let state = (*setting).state;
            if let Ok(mut lock) = STATE.lock() {
                lock.update(state, Instant::now());
            }
            log::info!("Display state changed to {state} (0 off, 1 on, 2 dimmed)");
        }
        0
    }

    fn register() {
        // Registered for the life of the process, so neither of these is ever released.
        let params = Box::leak(Box::new(SubscribeParameters {
            callback: on_power_setting,
            context: std::ptr::null_mut(),
        }));
        let mut registration = std::ptr::null_mut();
        let err = unsafe {
            PowerSettingRegisterNotification(
                &CONSOLE_DISPLAY_STATE,
                DEVICE_NOTIFY_CALLBACK,
                params as *mut _ as *mut c_void,
                &mut registration,
            )
        };
        if err != 0 {
            log::warn!("Failed to watch the display state, error code: {err}");
        }
    }

    /// Whether the screen went off a moment ago. The first call starts watching it.
    pub fn just_turned_off() -> bool {
        REGISTER.call_once(register);
        STATE
            .lock()
            .map_or(false, |s| s.just_turned_off(Instant::now()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn moves_are_ignored_only_right_after_the_screen_goes_off() {
        let t = Instant::now();
        let mut s = DisplayState::new();
        s.update(1, t);
        assert!(!s.just_turned_off(t));
        s.update(DISPLAY_OFF, t);
        assert!(s.just_turned_off(t + Duration::from_millis(87)));
        assert!(!s.just_turned_off(t + IGNORE_MOVES_FOR));
        s.update(DISPLAY_OFF, t);
        s.update(1, t);
        assert!(!s.just_turned_off(t));
    }

    #[test]
    fn a_screen_that_was_already_off_can_be_woken_at_once() {
        let t = Instant::now();
        let mut s = DisplayState::new();
        s.update(DISPLAY_OFF, t);
        assert!(!s.just_turned_off(t));
    }
}
