//! Shared pieces of the bar tools: a minimal PulseAudio-protocol client, the
//! watchers' output, and small system utilities.

use std::time::Duration;

use rustix::event::{PollFd, Timespec};

pub mod pa;
pub mod state;

/// Push-to-talk's shared state, as flag files in `$XDG_RUNTIME_DIR/ptt`,
/// each with one writer. The directory holds nothing else, so an inotify
/// watch on it fires only for these.
pub mod ptt {
    use std::io;
    use std::os::fd::OwnedFd;
    use std::path::PathBuf;

    use crate::inotify::{self, WatchFlags};

    /// Asked for: micctl toggles it, pttd follows it.
    pub const ARMED: &str = "armed";
    /// Done: pttd sets one of these once the server has confirmed its mutes
    /// (all muted, or all open while the key is held), and clears both on
    /// disarming and whenever it isn't in control. The bar shows only these.
    pub const MUTED: &str = "muted";
    pub const TALKING: &str = "talking";

    fn dir() -> io::Result<PathBuf> {
        std::env::var_os("XDG_RUNTIME_DIR")
            .map(|d| PathBuf::from(d).join("ptt"))
            .ok_or_else(|| io::Error::other("XDG_RUNTIME_DIR unset"))
    }

    pub fn is_set(flag: &str) -> bool {
        dir().is_ok_and(|d| d.join(flag).exists())
    }

    pub fn set(flag: &str, on: bool) -> io::Result<()> {
        let dir = dir()?;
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

    /// A non-blocking inotify fd that turns readable whenever a flag is set
    /// or cleared.
    pub fn watch() -> io::Result<OwnedFd> {
        let dir = dir()?;
        std::fs::create_dir_all(&dir)?;
        let flags =
            WatchFlags::CREATE | WatchFlags::DELETE | WatchFlags::MOVED_TO | WatchFlags::MOVED_FROM;
        Ok(inotify::watch(&dir, flags)?)
    }
}

/// inotify for "something changed in this directory": the tools never parse
/// events, any event just means "look again".
pub mod inotify {
    use std::os::fd::OwnedFd;
    use std::path::Path;

    pub use rustix::fs::inotify::WatchFlags;
    use rustix::fs::inotify::{CreateFlags, add_watch, init};

    /// A non-blocking inotify fd watching the directory `dir`.
    pub fn watch(dir: &Path, flags: WatchFlags) -> rustix::io::Result<OwnedFd> {
        let fd = init(CreateFlags::NONBLOCK | CreateFlags::CLOEXEC)?;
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
