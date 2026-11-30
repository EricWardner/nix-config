//! mic-watch: tells the bar whether the microphones are live and whether
//! push-to-talk is armed, whenever either changes. "Muted" means every
//! capture source is muted: apps can pin their stream to a non-default
//! source, so the default's state alone can lie. While armed, pttd's flags
//! say whether the mics are open: mute states land too late to show it.

use std::convert::Infallible;
use std::os::fd::OwnedFd;
use std::time::{Duration, Instant};

use bar_tools::inotify;
use bar_tools::pa::{self, Conn, Frame};
use bar_tools::ptt;
use bar_tools::state::Emitter;
use pulseaudio::protocol::{Command, SubscriptionMask};
use rustix::event::{PollFd, PollFlags};

/// An event burst ends after this much quiet, or after `SETTLE_MAX`.
const SETTLE: Duration = Duration::from_millis(15);
const SETTLE_MAX: Duration = Duration::from_millis(100);
/// Disarming waits longer for quiet. The unmutes pttd sends show up as
/// events only after the server has written each mic's hardware mixer
/// (~15ms, ~300ms with a USB mic asleep), and rendering before then would
/// flash "muted".
const DISARM_SETTLE: Duration = Duration::from_millis(150);
const DISARM_SETTLE_MAX: Duration = Duration::from_millis(400);
/// A source list that fails to decode is retried this often.
const RETRY: Duration = Duration::from_secs(1);
const RECONNECT: Duration = Duration::from_secs(2);

fn main() {
    let mut out = Emitter::default();
    let flags = ptt::watch()
        .inspect_err(|e| bar_tools::warn!("mic-watch: can't watch push-to-talk: {e}"))
        .ok();
    loop {
        let Err(err) = run(&mut out, flags.as_ref());
        bar_tools::warn!("mic-watch: {err}; reconnecting");
        out.emit("muted");
        std::thread::sleep(RECONNECT);
    }
}

fn run(out: &mut Emitter, flags: Option<&OwnedFd>) -> Result<Infallible, pa::Error> {
    let mut conn = Conn::connect("mic-watch")?;
    conn.request_ack(&Command::Subscribe(SubscriptionMask::SOURCE))?;

    // whether any mic is live, once the list has loaded
    let mut live: Option<bool> = None;
    let mut retry_at: Option<Instant> = None;
    let mut dirty = true;
    let mut armed = ptt::is_set(ptt::ARMED);
    let mut disarming = false;
    loop {
        while dirty {
            if std::mem::take(&mut disarming) {
                conn.drain_burst(DISARM_SETTLE, DISARM_SETTLE_MAX)?;
            } else {
                conn.drain_burst(SETTLE, SETTLE_MAX)?;
            }
            match conn.capture_sources() {
                Ok(sources) => {
                    live = Some(sources.iter().any(|s| !s.muted));
                    retry_at = None;
                }
                Err(pa::Error::Decode(e)) => {
                    if retry_at.is_none() {
                        bar_tools::warn!("mic-watch: {e}; retrying every {RETRY:?}");
                    }
                    retry_at = Some(Instant::now() + RETRY);
                }
                Err(e) => return Err(e),
            }
            dirty = conn.missed_events();
            if let Some(live) = live {
                render(out, live, armed);
            }
        }

        let timeout = retry_at.map(|t| t.saturating_duration_since(Instant::now()));
        let [audio_ready, flags_changed] = {
            let mut fds = vec![PollFd::new(&conn, PollFlags::IN)];
            if let Some(fd) = flags {
                fds.push(PollFd::new(fd, PollFlags::IN));
            }
            bar_tools::poll(&mut fds, timeout)?;
            let ready = |i: usize| fds.get(i).is_some_and(|f| !f.revents().is_empty());
            [ready(0), ready(1)]
        };
        if flags_changed && let Some(fd) = flags {
            inotify::drain(fd);
            let was = std::mem::replace(&mut armed, ptt::is_set(ptt::ARMED));
            if was && !armed {
                // show "on" once pttd's unmutes have landed
                dirty = true;
                disarming = true;
            } else if let Some(live) = live {
                render(out, live, armed); // armed states need only the flags
            }
        }
        if audio_ready && matches!(conn.read_frame()?, Frame::Event(_)) {
            dirty = true;
        }
        if retry_at.is_some_and(|t| Instant::now() >= t) {
            dirty = true;
        }
    }
}

fn render(out: &mut Emitter, live: bool, armed: bool) {
    out.emit(match (armed, live) {
        (true, _) if ptt::is_set(ptt::TALKING) => "ptt-active",
        (true, _) => "ptt-muted",
        (false, true) => "on",
        (false, false) => "muted",
    });
}
