//! units-watch: tells the bar how the system services named on its command
//! line are doing (the background jobs a company config runs: upgrades,
//! virus scans), whenever that changes.
//!
//! One line of JSON, `{"units":[…]}`, with an object per unit in the order
//! given: whether it's `loaded` and `running`; its last run's `started` and
//! `ended` (Unix seconds, 0 for none since boot), and how it ended, by exit
//! `code` or `signal`; its timer's `next` and `last` runs (0 without one;
//! `last` outlives a reboot with a persistent timer).
//!
//! It goes by the exit status, not systemd's Result: a switch to a new
//! configuration resets failed units, which turns a failed run's Result back
//! to success.
//!
//! Everything comes from systemd over the system bus: its PropertiesChanged
//! signals for these units and their timers wake it, and it reads them
//! afresh. A reload can move a timer's next run, so it reads them again then.

use zbus::MatchRule;
use zbus::blocking::{Connection, MessageIterator};
use zbus::message::{Message, Type};
use zbus::zvariant::{OwnedObjectPath, OwnedValue};

use bar_tools::state::Emitter;

const SYSTEMD: &str = "org.freedesktop.systemd1";
const MANAGER_PATH: &str = "/org/freedesktop/systemd1";
const MANAGER: &str = "org.freedesktop.systemd1.Manager";
const UNIT: &str = "org.freedesktop.systemd1.Unit";
const SERVICE: &str = "org.freedesktop.systemd1.Service";
const TIMER: &str = "org.freedesktop.systemd1.Timer";
const PROPERTIES: &str = "org.freedesktop.DBus.Properties";

/// waitid(2)'s si_code, as systemd's ExecMainCode gives it
const CLD_EXITED: i32 = 1;

struct Unit {
    name: String,
    path: OwnedObjectPath,
    timer: Option<OwnedObjectPath>,
}

fn get(
    bus: &Connection,
    path: &OwnedObjectPath,
    iface: &str,
    prop: &str,
) -> zbus::Result<OwnedValue> {
    let reply = bus.call_method(Some(SYSTEMD), path, Some(PROPERTIES), "Get", &(iface, prop))?;
    reply.body().deserialize()
}

fn load(bus: &Connection, name: &str) -> zbus::Result<OwnedObjectPath> {
    bus.call_method(
        Some(SYSTEMD),
        MANAGER_PATH,
        Some(MANAGER),
        "LoadUnit",
        &(name,),
    )?
    .body()
    .deserialize()
}

fn find(bus: &Connection, name: &str) -> zbus::Result<Unit> {
    let path = load(bus, name)?;
    let triggers: Vec<String> = get(bus, &path, UNIT, "TriggeredBy")?.try_into()?;
    let timer = match triggers.iter().find(|t| t.ends_with(".timer")) {
        Some(timer) => Some(load(bus, timer)?),
        None => None,
    };
    Ok(Unit {
        name: name.to_owned(),
        path,
        timer,
    })
}

/// 0 for none: systemd gives "never" as 0 and "not now" (a timer whose
/// job is running) as u64::MAX
fn seconds(usec: u64) -> u64 {
    if usec == u64::MAX {
        0
    } else {
        usec / 1_000_000
    }
}

fn json_string(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            c if c < ' ' => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn describe(bus: &Connection, unit: &Unit) -> zbus::Result<String> {
    let text = |iface, prop| -> zbus::Result<String> {
        Ok(get(bus, &unit.path, iface, prop)?.try_into()?)
    };
    let time = |path, iface, prop| -> zbus::Result<u64> {
        Ok(seconds(get(bus, path, iface, prop)?.try_into()?))
    };
    let number =
        |prop| -> zbus::Result<i32> { Ok(get(bus, &unit.path, SERVICE, prop)?.try_into()?) };

    let loaded = text(UNIT, "LoadState")? == "loaded";
    let active = text(UNIT, "ActiveState")?;
    let running = matches!(
        active.as_str(),
        "activating" | "deactivating" | "reloading" | "refreshing"
    ) || text(UNIT, "SubState")? == "running";
    let (started, ended, how, status) = if loaded {
        (
            time(&unit.path, SERVICE, "ExecMainStartTimestamp")?,
            time(&unit.path, SERVICE, "ExecMainExitTimestamp")?,
            number("ExecMainCode")?,
            number("ExecMainStatus")?,
        )
    } else {
        (0, 0, 0, 0)
    };
    let (code, signal) = if how == CLD_EXITED {
        (status, 0)
    } else if how > 0 {
        (0, status)
    } else {
        (0, 0)
    };
    let (next, last) = match &unit.timer {
        Some(timer) => (
            time(timer, TIMER, "NextElapseUSecRealtime")?,
            time(timer, TIMER, "LastTriggerUSec")?,
        ),
        None => (0, 0),
    };
    Ok(format!(
        "{{\"unit\":{},\"loaded\":{loaded},\"running\":{running},\"started\":{started},\"ended\":{ended},\"code\":{code},\"signal\":{signal},\"next\":{next},\"last\":{last}}}",
        json_string(&unit.name)
    ))
}

fn render(bus: &Connection, units: &[Unit]) -> zbus::Result<String> {
    let objects: zbus::Result<Vec<String>> = units.iter().map(|u| describe(bus, u)).collect();
    Ok(format!("{{\"units\":[{}]}}", objects?.join(",")))
}

/// Whether a signal from systemd can change what [`render`] reads: a change
/// to one of the units or their timers, or a reload finished.
fn relevant(signal: &Message, units: &[Unit]) -> bool {
    let header = signal.header();
    match header.member().map(|m| m.as_str()) {
        Some("PropertiesChanged") => header.path().is_some_and(|path| {
            units
                .iter()
                .any(|u| *path == *u.path || u.timer.as_ref().is_some_and(|t| *path == **t))
        }),
        Some("Reloading") => signal
            .body()
            .deserialize::<bool>()
            .is_ok_and(|starting| !starting),
        _ => false,
    }
}

fn fail(what: &str, e: zbus::Error) -> ! {
    bar_tools::warn!("units-watch: {what}: {e}");
    std::process::exit(1);
}

fn main() {
    let names: Vec<String> = std::env::args().skip(1).collect();
    if names.is_empty() {
        bar_tools::warn!("usage: units-watch UNIT...");
        std::process::exit(2);
    }
    let bus = Connection::system().unwrap_or_else(|e| fail("can't connect to the system bus", e));
    let rule = MatchRule::builder()
        .msg_type(Type::Signal)
        .sender(SYSTEMD)
        .map(|b| b.build())
        .unwrap_or_else(|e| panic!("bad match rule: {e}"));
    // Subscribed before the first read, so nothing between the two is missed
    let signals = MessageIterator::for_match_rule(rule, &bus, Some(64))
        .unwrap_or_else(|e| fail("can't listen to systemd", e));
    // systemd may send its units' signals only while someone has asked
    if let Err(e) = bus.call_method(Some(SYSTEMD), MANAGER_PATH, Some(MANAGER), "Subscribe", &()) {
        bar_tools::warn!("units-watch: can't subscribe to systemd: {e}");
    }
    let units: Vec<Unit> = names
        .iter()
        .map(|name| find(&bus, name).unwrap_or_else(|e| fail(&format!("can't find {name}"), e)))
        .collect();

    let mut out = Emitter::default();
    let emit = |out: &mut Emitter| match render(&bus, &units) {
        Ok(line) => out.emit_line(line),
        Err(e) => fail("can't read the units", e),
    };
    emit(&mut out);
    for signal in signals {
        match signal {
            Ok(signal) if relevant(&signal, &units) => emit(&mut out),
            Ok(_) => {}
            Err(e) => fail("lost the system bus", e),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{json_string, seconds};

    #[test]
    fn an_infinite_time_is_none() {
        assert_eq!(seconds(u64::MAX), 0);
        assert_eq!(seconds(1_797_951_600_000_000), 1_797_951_600);
    }

    #[test]
    fn escapes_a_unit_name_systemd_escaped() {
        assert_eq!(
            json_string(r"systemd-fsck@dev-disk-by\x2dlabel-root.service"),
            r#""systemd-fsck@dev-disk-by\\x2dlabel-root.service""#
        );
    }

    #[test]
    fn escapes_quotes_and_control_characters() {
        assert_eq!(json_string("a\"b\nc"), r#""a\"b\u000ac""#);
    }
}
