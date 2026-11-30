//! micctl: microphone controls for the bar's clicks and keybinds.
//!
//!   micctl ptt    arm or disarm push-to-talk (pttd does the muting)
//!   micctl mute   mute every microphone, or unmute them all if all are
//!                 muted; does nothing while push-to-talk is armed, since
//!                 the mics are pttd's then (and unmuting would open them)

use std::process::ExitCode;

use bar_tools::pa::{self, Conn};
use bar_tools::ptt;

fn main() -> ExitCode {
    let result = match std::env::args().nth(1).as_deref() {
        Some("ptt") => ptt::set(ptt::ARMED, !ptt::is_set(ptt::ARMED))
            .map_err(|e| format!("push-to-talk flag: {e}")),
        Some("mute") if ptt::is_set(ptt::ARMED) => {
            Err("push-to-talk is armed (`micctl ptt` disarms it); leaving the mics alone".into())
        }
        Some("mute") => toggle_mute().map_err(|e| e.to_string()),
        _ => Err("usage: micctl ptt|mute".to_owned()),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            bar_tools::warn!("micctl: {e}");
            ExitCode::FAILURE
        }
    }
}

fn toggle_mute() -> Result<(), pa::Error> {
    let mut conn = Conn::connect("micctl")?;
    let sources = conn.capture_sources()?;
    let mute = sources.iter().any(|s| !s.muted);
    let Some((last, rest)) = sources.split_last() else {
        return Ok(());
    };
    for s in rest {
        conn.queue_source_mute(s.index, mute)?;
    }
    // Replies arrive in order, so once the last one is in, all are applied.
    conn.request_ack(&pa::source_mute(last.index, mute))
}
