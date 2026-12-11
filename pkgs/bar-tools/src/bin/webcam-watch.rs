//! webcam-watch: tells the bar whether cameras are present, enabled (see
//! webcam-toggle) and streaming, whenever that changes.
//!
//! A camera is its USB video interfaces (class 0e), which stay in sysfs
//! while webcam-toggle has them deauthorized.
//!
//! "Streaming" comes from sysfs too: a UVC camera moves its VideoStreaming
//! interface (subclass 02) off alternate setting 0 only while it captures.
//! The kernel sends no notification for that, so it is checked
//! once a second, but only while a camera is enabled. Cameras coming and
//! going (hotplug, webcam-toggle) are seen at once through inotify on /dev.
//! Unplugging a toggled-off camera touches only /dev/bus/usb, so while
//! cameras are off a slow poll notices that. Bulk-transfer cameras stream
//! on alt 0 and never show in use.

use std::fs;
use std::os::fd::OwnedFd;
use std::path::{Path, PathBuf};
use std::time::Duration;

use bar_tools::inotify::{self, WatchFlags};
use bar_tools::state::Emitter;
use rustix::event::{PollFd, PollFlags};

/// How often to look for streaming while a camera is enabled.
const POLL: Duration = Duration::from_secs(1);
/// How often to look for unplugged cameras while they are toggled off.
const OFF_POLL: Duration = Duration::from_secs(10);

#[derive(Clone, Copy)]
enum State {
    NoCamera,
    Off,
    Available,
    InUse,
}

fn main() {
    let mut out = Emitter::default();
    // Any node appearing or disappearing in /dev means "rescan".
    let dev_events = inotify::watch(Path::new("/dev"), WatchFlags::CREATE | WatchFlags::DELETE)
        .inspect_err(|e| {
            bar_tools::warn!("webcam-watch: can't watch /dev ({e}); rescanning every poll");
        })
        .ok();

    let mut interfaces = scan();
    loop {
        // A camera unplugged just as we rescanned can linger in the list:
        // the kernel drops its /dev node before its interfaces.
        if interfaces.iter().any(|i| !i.exists()) {
            interfaces = scan();
        }
        let state = probe(&interfaces);
        render(&mut out, state);

        let timeout = match state {
            State::Available | State::InUse => Some(POLL),
            State::Off => Some(OFF_POLL),
            State::NoCamera => None,
        };
        if wait(dev_events.as_ref(), timeout) {
            interfaces = scan();
        }
    }
}

/// Sleep until /dev changes or `timeout` passes. Returns whether to rescan.
/// Without inotify, rescan every `POLL` instead.
fn wait(dev_events: Option<&OwnedFd>, timeout: Option<Duration>) -> bool {
    let Some(fd) = dev_events else {
        std::thread::sleep(POLL);
        return true;
    };
    let mut fds = [PollFd::new(fd, PollFlags::IN)];
    match bar_tools::poll(&mut fds, timeout) {
        Ok(0) => false,
        Ok(_) => {
            inotify::drain(fd);
            true
        }
        Err(e) => {
            bar_tools::warn!("webcam-watch: poll: {e}");
            std::thread::sleep(POLL);
            true
        }
    }
}

/// Every USB camera's video interfaces (class 0e).
fn scan() -> Vec<PathBuf> {
    let entries = fs::read_dir("/sys/bus/usb/devices").into_iter().flatten();
    entries
        .flatten()
        .map(|e| e.path())
        .filter(|i| attr(i, "bInterfaceClass").as_deref() == Some("0e"))
        .collect()
}

fn probe(interfaces: &[PathBuf]) -> State {
    if interfaces.is_empty() {
        return State::NoCamera;
    }
    // Only VideoControl (subclass 01): the driver binds that one, so it is
    // already switched when the /dev event that wakes us arrives.
    let enabled = |i: &PathBuf| {
        attr(i, "bInterfaceSubClass").as_deref() == Some("01")
            && attr(i, "authorized").as_deref() == Some("1")
    };
    if !interfaces.iter().any(enabled) {
        return State::Off;
    }
    let streaming = interfaces
        .iter()
        .any(|i| attr(i, "bAlternateSetting").is_some_and(|alt| alt != "0"));
    if streaming {
        State::InUse
    } else {
        State::Available
    }
}

/// A sysfs attribute's value, trimmed (`bAlternateSetting` is space-padded).
fn attr(dir: &Path, name: &str) -> Option<String> {
    fs::read_to_string(dir.join(name))
        .ok()
        .map(|s| s.trim().to_owned())
}

fn render(out: &mut Emitter, state: State) {
    out.emit(match state {
        State::NoCamera => "disconnected",
        State::Off => "muted",
        State::InUse => "in-use",
        State::Available => "available",
    });
}
