//! Shared pieces of the bar tools: a minimal PulseAudio-protocol client, the
//! watchers' output, and small system utilities.

use std::time::Duration;

use rustix::event::{PollFd, Timespec};

pub mod pa;
pub mod power;
pub mod state;

/// Push-to-talk's shared state, as flag files, each with one writer: the
/// setting in `$XDG_STATE_HOME/ptt`, what pttd has done in
/// `$XDG_RUNTIME_DIR/ptt`. Each directory holds nothing else, so an inotify
/// watch on it fires only for these.
pub mod ptt {
    use std::io;
    use std::os::fd::OwnedFd;
    use std::path::PathBuf;

    use crate::inotify::{self, WatchFlags};

    /// Asked for: micctl toggles it, pttd follows it. It's kept with the
    /// user's state, so push-to-talk armed stays armed across a reboot.
    pub const ARMED: &str = "armed";
    /// Done: pttd sets one of these once the server has confirmed its mutes
    /// (all muted, or all open while the key is held), and clears both on
    /// disarming and whenever it isn't in control. The bar shows only these.
    /// They're kept in the runtime directory, so none outlives the session.
    pub const MUTED: &str = "muted";
    pub const TALKING: &str = "talking";

    fn dir(flag: &str) -> io::Result<PathBuf> {
        let base = if flag == ARMED {
            // $XDG_STATE_HOME if set to an absolute path, as the spec says;
            // otherwise ~/.local/state
            match std::env::var_os("XDG_STATE_HOME").map(PathBuf::from) {
                Some(d) if d.is_absolute() => d,
                _ => std::env::var_os("HOME")
                    .map(|h| PathBuf::from(h).join(".local/state"))
                    .ok_or_else(|| io::Error::other("HOME unset"))?,
            }
        } else {
            std::env::var_os("XDG_RUNTIME_DIR")
                .map(PathBuf::from)
                .ok_or_else(|| io::Error::other("XDG_RUNTIME_DIR unset"))?
        };
        Ok(base.join("ptt"))
    }

    pub fn is_set(flag: &str) -> bool {
        dir(flag).is_ok_and(|d| d.join(flag).exists())
    }

    pub fn set(flag: &str, on: bool) -> io::Result<()> {
        let dir = dir(flag)?;
        if on {
            std::fs::create_dir_all(&dir)?;
            std::fs::File::create(dir.join(flag)).map(drop)
        } else {
            match std::fs::remove_file(dir.join(flag)) {
                Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(()),
                result => result,
            }
        }
    }

    /// A non-blocking inotify fd that turns readable whenever one of `flags`
    /// is set or cleared (or another flag in the same directory).
    pub fn watch(flags: &[&str]) -> io::Result<OwnedFd> {
        let events =
            WatchFlags::CREATE | WatchFlags::DELETE | WatchFlags::MOVED_TO | WatchFlags::MOVED_FROM;
        let fd = inotify::init()?;
        let mut dirs: Vec<PathBuf> = Vec::new();
        for flag in flags {
            let dir = dir(flag)?;
            if !dirs.contains(&dir) {
                std::fs::create_dir_all(&dir)?;
                inotify::add(&fd, &dir, events)?;
                dirs.push(dir);
            }
        }
        Ok(fd)
    }
}

/// inotify for "something changed in this directory": the tools never parse
/// events, any event just means "look again".
pub mod inotify {
    use std::os::fd::OwnedFd;
    use std::path::Path;

    pub use rustix::fs::inotify::WatchFlags;
    use rustix::fs::inotify::{CreateFlags, add_watch};

    /// A non-blocking inotify fd watching nothing yet ([`add`] some).
    pub fn init() -> rustix::io::Result<OwnedFd> {
        rustix::fs::inotify::init(CreateFlags::NONBLOCK | CreateFlags::CLOEXEC)
    }

    /// A non-blocking inotify fd watching the directory `dir`.
    pub fn watch(dir: &Path, flags: WatchFlags) -> rustix::io::Result<OwnedFd> {
        let fd = init()?;
        add(&fd, dir, flags)?;
        Ok(fd)
    }

    /// Also watch the directory `dir` through `fd`.
    pub fn add(fd: &OwnedFd, dir: &Path, flags: WatchFlags) -> rustix::io::Result<()> {
        add_watch(fd, dir, flags | WatchFlags::ONLYDIR).map(drop)
    }

    /// Discard the queued events.
    pub fn drain(fd: &OwnedFd) {
        let mut buf = [0u8; 4096];
        while matches!(rustix::io::read(fd, &mut buf), Ok(n) if n > 0) {}
    }
}

/// Log a line to stderr (the journal under systemd), ignoring failures:
/// `eprintln!` panics on a broken stderr, which would kill the process.
#[macro_export]
macro_rules! warn {
    ($($arg:tt)*) => {{
        use std::io::Write as _;
        let _ = writeln!(std::io::stderr(), $($arg)*);
    }};
}

/// `poll(2)`, retried on EINTR. `None` waits forever. Returns how many fds
/// are ready (0 on timeout).
pub fn poll(fds: &mut [PollFd<'_>], timeout: Option<Duration>) -> rustix::io::Result<usize> {
    // a duration too large for a timespec is as good as forever
    let timeout = timeout.and_then(|d| Timespec::try_from(d).ok());
    loop {
        match rustix::event::poll(fds, timeout.as_ref()) {
            Err(rustix::io::Errno::INTR) => continue,
            result => return result,
        }
    }
}
