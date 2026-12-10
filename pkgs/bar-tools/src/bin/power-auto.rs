//! power-auto: picks the power profile as the power changes (see
//! [`bar_tools::power::decide`]), with a notice saying why. It acts only
//! when what's called for changes (plugged in, unplugged, the battery
//! running low), so a profile picked by hand stays until then. The last one
//! called for is kept in `$XDG_RUNTIME_DIR/power-auto`, so a restart of the
//! service doesn't undo a pick either; a new boot starts afresh.
//!
//! Everything goes over D-Bus: UPower's PropertiesChanged signals wake it,
//! power-profiles-daemon takes the profile (polkit lets the active user
//! switch), and the notice goes to the session's notification server.

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::mpsc;
use std::time::Duration;

use bar_tools::power::{self, Power, Profile};
use zbus::MatchRule;
use zbus::blocking::{Connection, MessageIterator};
use zbus::message::{Message, Type};
use zbus::zvariant::{OwnedValue, Value};

const PROPERTIES: &str = "org.freedesktop.DBus.Properties";
const UPOWER: &str = "org.freedesktop.UPower";
const UPOWER_PATH: &str = "/org/freedesktop/UPower";
const DEVICE: &str = "org.freedesktop.UPower.Device";
/// UPower's battery: all of them as one, as the bar shows it.
const DISPLAY_DEVICE: &str = "/org/freedesktop/UPower/devices/DisplayDevice";
const PROFILES: &str = "org.freedesktop.UPower.PowerProfiles";
const PROFILES_PATH: &str = "/org/freedesktop/UPower/PowerProfiles";
/// UPower updates the charger and the battery one after the other, so a
/// plug or unplug is read this long after its first signal, not halfway.
const SETTLE: Duration = Duration::from_millis(300);
/// A check that failed (a daemon restarting, or not up yet at login) is
/// tried again this often, as a full battery on a charger may send no
/// signal for hours.
const RETRY: Duration = Duration::from_secs(10);
/// After a switch, no other for this long: a charger that can't keep up
/// can flip the battery between charging and discharging every few
/// seconds. The power is checked again once it's over.
const HOLD: Duration = Duration::from_secs(60);

/// Whether a PropertiesChanged signal touches what [`read`] reads. UPower
/// sends plenty that don't: other devices (a mouse's or headphones'
/// batteries) and the battery's rate and time estimates.
fn relevant(signal: &Message) -> bool {
    let header = signal.header();
    let watched = match header.path().map(|p| p.as_str()) {
        Some(DISPLAY_DEVICE) => ["State", "Percentage", "IsPresent"].as_slice(),
        Some(UPOWER_PATH) => ["OnBattery"].as_slice(),
        _ => return false,
    };
    let Ok((_, changed, invalidated)) =
        signal
            .body()
            .deserialize::<(String, HashMap<String, OwnedValue>, Vec<String>)>()
    else {
        return false;
    };
    watched
        .iter()
        .any(|name| changed.contains_key(*name) || invalidated.iter().any(|i| i == name))
}

fn get(
    bus: &Connection,
    service: &str,
    path: &str,
    iface: &str,
    prop: &str,
) -> zbus::Result<OwnedValue> {
    let reply = bus.call_method(Some(service), path, Some(PROPERTIES), "Get", &(iface, prop))?;
    reply.body().deserialize()
}

/// The battery, or None without one (a desktop).
fn read(system: &Connection) -> zbus::Result<Option<Power>> {
    let present: bool = get(system, UPOWER, DISPLAY_DEVICE, DEVICE, "IsPresent")?.try_into()?;
    if !present {
        return Ok(None);
    }
    Ok(Some(Power {
        state: get(system, UPOWER, DISPLAY_DEVICE, DEVICE, "State")?.try_into()?,
        percentage: get(system, UPOWER, DISPLAY_DEVICE, DEVICE, "Percentage")?.try_into()?,
        plugged: !bool::try_from(get(system, UPOWER, UPOWER_PATH, UPOWER, "OnBattery")?)?,
    }))
}

fn active_profile(system: &Connection) -> zbus::Result<Option<Profile>> {
    let name: String =
        get(system, PROFILES, PROFILES_PATH, PROFILES, "ActiveProfile")?.try_into()?;
    Ok(Profile::from_name(&name))
}

fn set_profile(system: &Connection, profile: Profile) -> zbus::Result<()> {
    system.call_method(
        Some(PROFILES),
        PROFILES_PATH,
        Some(PROPERTIES),
        "Set",
        &(PROFILES, "ActiveProfile", Value::from(profile.name())),
    )?;
    Ok(())
}

/// The notice: "Performance", "Plugged in". Its icon, a gauge with the
/// needle where the profile is, is named for the icon theme to find
/// (Papirus has them dark, as the islands bar's light cards want).
fn notify(session: &Connection, profile: Profile, why: &str) -> zbus::Result<()> {
    let icon = format!("power-profile-{}-symbolic", profile.name());
    let hints = HashMap::from([("transient", Value::from(true))]);
    session.call_method(
        Some("org.freedesktop.Notifications"),
        "/org/freedesktop/Notifications",
        Some("org.freedesktop.Notifications"),
        "Notify",
        &(
            "Power",
            0u32,
            icon.as_str(),
            profile.title(),
            why,
            Vec::<&str>::new(),
            hints,
            -1i32,
        ),
    )?;
    Ok(())
}

/// Sends the notice, retrying for a while: at login, or just after the bar
/// restarts, there's a moment before it serves notifications.
fn notify_soon(session: &Connection, profile: Profile, why: &str) {
    const TRIES: u32 = 10;
    for attempt in 1..=TRIES {
        match notify(session, profile, why) {
            Ok(()) => return,
            Err(e) if attempt == TRIES => bar_tools::warn!("can't send the notice: {e}"),
            Err(_) => std::thread::sleep(Duration::from_secs(1)),
        }
    }
}

struct Auto {
    system: Connection,
    session: Option<Connection>,
    /// Where the last profile called for is kept, if there's a runtime dir.
    file: Option<PathBuf>,
    last: Option<Profile>,
}

/// What a check leaves to do next.
enum Next {
    /// Nothing until UPower signals a change.
    Wait,
    /// Check again in [`RETRY`], or at a signal before then.
    Retry,
    /// It switched: check again in [`HOLD`], whatever is signalled meanwhile.
    Hold,
}

impl Auto {
    fn check(&mut self) -> Next {
        let power = match read(&self.system) {
            Ok(Some(power)) => power,
            Ok(None) => return Next::Wait,
            Err(e) => {
                bar_tools::warn!("can't read the battery from UPower: {e}");
                return Next::Retry;
            }
        };
        let (want, why) = power::decide(power);
        if self.last == Some(want) {
            return Next::Wait;
        }
        let next = match active_profile(&self.system) {
            Ok(Some(active)) if active == want => Next::Wait,
            Ok(_) => {
                if let Err(e) = set_profile(&self.system, want) {
                    bar_tools::warn!("can't set the {} profile: {e}", want.name());
                    return Next::Retry;
                }
                if let Some(session) = self.session.clone() {
                    std::thread::spawn(move || notify_soon(&session, want, &why));
                }
                Next::Hold
            }
            Err(e) => {
                bar_tools::warn!("can't read the profile from power-profiles-daemon: {e}");
                return Next::Retry;
            }
        };
        self.last = Some(want);
        if let Some(file) = &self.file
            && let Err(e) = std::fs::write(file, want.name())
        {
            bar_tools::warn!("can't write {}: {e}", file.display());
        }
        next
    }
}

fn main() {
    let system = Connection::system().unwrap_or_else(|e| {
        bar_tools::warn!("can't connect to the system bus: {e}");
        std::process::exit(1);
    });
    // Without a session bus there's no notice, but the profile still follows
    let session = Connection::session()
        .inspect_err(|e| bar_tools::warn!("can't connect to the session bus: {e}"))
        .ok();
    let file = std::env::var_os("XDG_RUNTIME_DIR").map(|dir| PathBuf::from(dir).join("power-auto"));
    let last = file
        .as_ref()
        .and_then(|f| std::fs::read_to_string(f).ok())
        .and_then(|name| Profile::from_name(name.trim()));

    // UPower's property changes, sifted by [`relevant`]. Subscribed before
    // the first check, so nothing between the two is missed.
    let rule = MatchRule::builder()
        .msg_type(Type::Signal)
        .sender(UPOWER)
        .and_then(|b| b.interface(PROPERTIES))
        .and_then(|b| b.member("PropertiesChanged"))
        .map(|b| b.build())
        .unwrap_or_else(|e| panic!("bad match rule: {e}"));
    let signals = MessageIterator::for_match_rule(rule, &system, Some(64)).unwrap_or_else(|e| {
        bar_tools::warn!("can't subscribe to UPower: {e}");
        std::process::exit(1);
    });

    let mut auto = Auto {
        system,
        session,
        file,
        last,
    };
    // Signals are sifted on a thread of their own, so that a burst of them
    // (a plug or unplug) makes one check, once they've settled
    let (wake, woken) = mpsc::channel();
    std::thread::spawn(move || {
        for signal in signals.flatten() {
            if relevant(&signal) && wake.send(()).is_err() {
                return;
            }
        }
        bar_tools::warn!("lost the system bus");
        std::process::exit(1);
    });
    let mut next = auto.check();
    loop {
        match next {
            Next::Wait => {
                if woken.recv().is_err() {
                    return;
                }
                std::thread::sleep(SETTLE);
            }
            Next::Retry => match woken.recv_timeout(RETRY) {
                Ok(()) => std::thread::sleep(SETTLE),
                Err(mpsc::RecvTimeoutError::Timeout) => {}
                Err(mpsc::RecvTimeoutError::Disconnected) => return,
            },
            Next::Hold => std::thread::sleep(HOLD),
        }
        // Whatever was signalled meanwhile, this check reads it
        while woken.try_recv().is_ok() {}
        next = auto.check();
    }
}
