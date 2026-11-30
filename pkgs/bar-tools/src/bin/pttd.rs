//! pttd: push-to-talk. While armed (see [`bar_tools::ptt`] and `micctl
//! ptt`), every microphone stays muted except while Right Alt is held.
//! Arming mutes them all, disarming unmutes them all, and any mic that turns
//! up live while armed and the key is up is muted again: a new device, or
//! one WirePlumber restores unmuted after a replug. The bar shows pttd's
//! `muted` and `talking` flags, set once the server has confirmed the mutes
//! (a USB mic asleep behind a hub takes ~300ms), never micctl's request.
//!
//! Usage: pttd [KEYBOARD]. The key is read straight from that evdev device
//! (default: keyd's virtual keyboard, so real keyboards coming and going
//! never matter), and mutes go to the audio server in one write. Anything
//! that could hide a key release (dropped events, the keyboard vanishing,
//! startup) counts as the key being up: pttd fails muted.

use std::convert::Infallible;
use std::os::fd::OwnedFd;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use bar_tools::inotify::{self, WatchFlags};
use bar_tools::pa::{self, Conn, Frame};
use bar_tools::ptt;
use pulseaudio::protocol::{
    Command, SubscriptionEventFacility, SubscriptionEventType, SubscriptionMask,
};
use rustix::event::{PollFd, PollFlags};
use rustix::fs::{Mode, OFlags};
use rustix::io::Errno;

const DEFAULT_KEYBOARD: &str = "/dev/input/by-id/keyd-virtual-keyboard-event-kbd";
const RECONNECT: Duration = Duration::from_secs(2);
/// Source events come in bursts (a hotplugged device adds several sources,
/// a batch of mutes lands one by one), so the list reloads this long after
/// the first. The wait is the poll timeout: keys are still read meanwhile.
const SETTLE: Duration = Duration::from_millis(15);
/// A source list that fails to decode is retried this often.
const RETRY: Duration = Duration::from_secs(1);

/// `struct input_event` on 64-bit Linux: a timeval, then type, code, value.
const EVENT_SIZE: usize = 24;
const EV_SYN: u16 = 0;
const EV_KEY: u16 = 1;
const SYN_DROPPED: u16 = 3;
const KEY_RIGHTALT: u16 = 100;
const KEY_REPEAT: i32 = 2;

struct Ptt {
    keyboard_path: PathBuf,
    keyboard: Option<OwnedFd>,
    /// Watches the flags' directory (pttd's own flag writes included)
    /// and the keyboard's directory.
    notify: OwnedFd,
    armed: bool,
    key_held: bool,
}

impl Ptt {
    /// Whether the mics should be muted.
    fn muting(&self) -> bool {
        self.armed && !self.key_held
    }

    fn open_keyboard(&mut self) {
        if self.keyboard.is_some() {
            return;
        }
        let flags = OFlags::RDONLY | OFlags::NONBLOCK | OFlags::CLOEXEC;
        match rustix::fs::open(&self.keyboard_path, flags, Mode::empty()) {
            Ok(fd) => {
                bar_tools::warn!("pttd: reading {}", self.keyboard_path.display());
                self.keyboard = Some(fd);
            }
            Err(Errno::NOENT) => {} // inotify says when it appears
            Err(e) => bar_tools::warn!("pttd: {}: {e}", self.keyboard_path.display()),
        }
    }

    /// Apply the queued key events to `key_held`. On losing the keyboard,
    /// treat the key as released and look for the device again.
    fn read_keys(&mut self) {
        let Some(fd) = &self.keyboard else { return };
        let mut buf = [0u8; EVENT_SIZE * 64];
        let gone = loop {
            match rustix::io::read(fd, &mut buf) {
                Ok(0) => break true,
                Ok(n) => {
                    for event in buf[..n].as_chunks::<EVENT_SIZE>().0 {
                        let kind = u16::from_ne_bytes([event[16], event[17]]);
                        let code = u16::from_ne_bytes([event[18], event[19]]);
                        let value =
                            i32::from_ne_bytes([event[20], event[21], event[22], event[23]]);
                        match (kind, code) {
                            (EV_KEY, KEY_RIGHTALT) if value != KEY_REPEAT => {
                                self.key_held = value != 0;
                            }
                            // the kernel dropped events, maybe the release
                            (EV_SYN, SYN_DROPPED) => self.key_held = false,
                            _ => {}
                        }
                    }
                }
                Err(Errno::AGAIN) => break false,
                Err(Errno::INTR) => {}
                Err(_) => break true, // ENODEV: the device went away
            }
        };
        if gone {
            bar_tools::warn!("pttd: lost {}", self.keyboard_path.display());
            self.keyboard = None;
            self.key_held = false;
            self.open_keyboard(); // its replacement may already be there
        }
    }

    /// Show the state the mics are now in: `talking` or `muted` while armed,
    /// neither otherwise.
    fn publish(&self) {
        publish(self.armed && self.key_held, self.muting());
    }
}

/// Set the bar's flags. The one being set goes first, so a switch never
/// shows neither (which would mean "not push-to-talk").
fn publish(talking: bool, muted: bool) {
    let flags = [(ptt::TALKING, talking), (ptt::MUTED, muted)];
    for (flag, on) in flags
        .iter()
        .filter(|f| f.1)
        .chain(flags.iter().filter(|f| !f.1))
    {
        if let Err(e) = ptt::set(flag, *on) {
            bar_tools::warn!("pttd: {flag} flag: {e}");
        }
    }
}

fn main() {
    let keyboard_path = std::env::args_os()
        .nth(1)
        .map_or_else(|| PathBuf::from(DEFAULT_KEYBOARD), PathBuf::from);
    let mut ptt = match setup(keyboard_path) {
        Ok(ptt) => ptt,
        Err(e) => {
            bar_tools::warn!("pttd: {e}");
            std::process::exit(1);
        }
    };
    ptt.open_keyboard();
    loop {
        publish(false, false); // not in control (yet): the bar shows the mics
        let Err(err) = run(&mut ptt);
        bar_tools::warn!("pttd: {err}; reconnecting");
        std::thread::sleep(RECONNECT);
    }
}

fn setup(keyboard_path: PathBuf) -> std::io::Result<Ptt> {
    let notify = ptt::watch()?;
    let keyboard_dir = keyboard_path.parent().unwrap_or(Path::new("/"));
    inotify::add(
        &notify,
        keyboard_dir,
        WatchFlags::CREATE | WatchFlags::MOVED_TO,
    )?;
    Ok(Ptt {
        armed: ptt::is_set(ptt::ARMED),
        keyboard_path,
        keyboard: None,
        notify,
        key_held: false,
    })
}

fn run(ptt: &mut Ptt) -> Result<Infallible, pa::Error> {
    let mut conn = Conn::connect("pttd")?;
    conn.request_ack(&Command::Subscribe(SubscriptionMask::SOURCE))?;

    let mut sources: Vec<u32> = Vec::new();
    // The full list loads now, whenever a source comes or goes or changes
    // while the mics should be muted, and again after a decode error. Each
    // load mutes any mic that is live when it shouldn't be, which also
    // covers a restarted server.
    let mut reload_at = Some(Instant::now());
    let mut failing = false;
    // The flags wait for the server to confirm the mutes behind them.
    let mut unpublished = true;
    loop {
        if reload_at.is_some_and(|t| Instant::now() >= t) {
            match conn.capture_sources() {
                Ok(list) => {
                    sources = list.iter().map(|s| s.index).collect();
                    // sources that changed during the query: look again
                    reload_at = conn.missed_events().then(|| Instant::now() + SETTLE);
                    failing = false;
                    if ptt.muting() {
                        let live = list.iter().filter(|s| !s.muted).map(|s| s.index);
                        set_all(&mut conn, live, true)?;
                    }
                }
                Err(pa::Error::Decode(e)) => {
                    if !std::mem::replace(&mut failing, true) {
                        bar_tools::warn!("pttd: {e}; retrying every {RETRY:?}");
                    }
                    reload_at = Some(Instant::now() + RETRY);
                }
                Err(e) => return Err(e),
            }
        }
        if unpublished && !failing && conn.idle() {
            ptt.publish();
            unpublished = false;
        }

        let timeout = reload_at.map(|t| t.saturating_duration_since(Instant::now()));
        let [audio_ready, notify_ready, keys_ready] = {
            let mut fds = vec![
                PollFd::new(&conn, PollFlags::IN),
                PollFd::new(&ptt.notify, PollFlags::IN),
            ];
            if let Some(fd) = &ptt.keyboard {
                fds.push(PollFd::new(fd, PollFlags::IN));
            }
            bar_tools::poll(&mut fds, timeout)?;
            let ready = |i: usize| fds.get(i).is_some_and(|f| !f.revents().is_empty());
            [ready(0), ready(1), ready(2)]
        };

        let before = (ptt.armed, ptt.muting());
        if keys_ready {
            ptt.read_keys();
        }
        if notify_ready {
            inotify::drain(&ptt.notify);
            ptt.open_keyboard();
            ptt.armed = ptt::is_set(ptt::ARMED);
        }
        if (ptt.armed, ptt.muting()) != before {
            // arming or a release mutes; disarming or a press unmutes
            set_all(&mut conn, sources.iter().copied(), ptt.muting())?;
            unpublished = true;
        }

        if audio_ready {
            match conn.read_frame()? {
                Frame::Event(event)
                    if event.event_facility == SubscriptionEventFacility::Source
                        && (event.event_type != SubscriptionEventType::Changed || ptt.muting()) =>
                {
                    reload_at.get_or_insert_with(|| Instant::now() + SETTLE);
                }
                Frame::Error { seq, error } => {
                    bar_tools::warn!("pttd: request {seq} failed: {error:?}");
                }
                _ => {} // mute acks, and changes that need no action
            }
        }
    }
}

/// Set these microphones' mute in one write. The acks are read later, by the
/// main loop or the next list load; both log failures.
fn set_all(
    conn: &mut Conn,
    sources: impl IntoIterator<Item = u32>,
    mute: bool,
) -> Result<(), pa::Error> {
    for index in sources {
        conn.queue_source_mute(index, mute)?;
    }
    conn.flush()
}
