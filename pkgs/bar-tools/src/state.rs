//! The watchers' output, read by the islands shell (shell/Watcher.qml): their
//! state as one JSON object per line on stdout, `{"class":"…"}`, whenever it
//! changes.

use std::io::Write;

#[derive(Default)]
pub struct Emitter {
    last: String,
}

impl Emitter {
    /// Prints `{"class":"…"}`. `class` is one of the watcher's fixed names,
    /// so it needs no escaping.
    pub fn emit(&mut self, class: &str) {
        self.emit_line(format!("{{\"class\":\"{class}\"}}"));
    }

    /// Prints a line of JSON, unless it's the last one again. Exits once
    /// stdout is gone: the shell stopped reading, so there's no one left to
    /// tell.
    pub fn emit_line(&mut self, line: String) {
        if line == self.last {
            return;
        }
        let mut out = std::io::stdout().lock();
        if writeln!(out, "{line}").and_then(|()| out.flush()).is_err() {
            std::process::exit(0);
        }
        self.last = line;
    }
}
