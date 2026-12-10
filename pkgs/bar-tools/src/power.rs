//! Which power profile the power calls for (power-auto): Performance while
//! plugged in, Balanced on battery, Power saver at 30% or less.

/// One of power-profiles-daemon's profiles, by its D-Bus name.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Profile {
    PowerSaver,
    Balanced,
    Performance,
}

impl Profile {
    /// Its name to power-profiles-daemon, and in its icon's name.
    pub fn name(self) -> &'static str {
        match self {
            Profile::PowerSaver => "power-saver",
            Profile::Balanced => "balanced",
            Profile::Performance => "performance",
        }
    }

    pub fn from_name(name: &str) -> Option<Profile> {
        [Profile::PowerSaver, Profile::Balanced, Profile::Performance]
            .into_iter()
            .find(|p| p.name() == name)
    }

    /// Its name to people, the notice's title.
    pub fn title(self) -> &'static str {
        match self {
            Profile::PowerSaver => "Power saver",
            Profile::Balanced => "Balanced",
            Profile::Performance => "Performance",
        }
    }
}

/// UPower's battery state (the `State` of its display device).
pub mod state {
    pub const CHARGING: u32 = 1;
    pub const FULLY_CHARGED: u32 = 4;
    /// The kernel's "Not charging": on a charger, held where it is.
    pub const PENDING_CHARGE: u32 = 5;
}

/// The battery as UPower reports it.
#[derive(Clone, Copy, Debug)]
pub struct Power {
    /// UPower's `State` (see [`state`]).
    pub state: u32,
    /// 0 to 100.
    pub percentage: f64,
    /// A charger is connected (UPower's `OnBattery`, negated).
    pub plugged: bool,
}

/// At or below this, Power saver: the bar's battery turns yellow here too.
pub const LOW: f64 = 30.0;

/// The profile `power` calls for, and why, for the notice.
pub fn decide(power: Power) -> (Profile, String) {
    let plugged_in = (Profile::Performance, "Plugged in".to_owned());
    // The battery's state, not the charger's: some USB-C sources (a
    // monitor's KVM) are online but too weak to charge
    if matches!(
        power.state,
        state::CHARGING | state::FULLY_CHARGED | state::PENDING_CHARGE
    ) {
        return plugged_in;
    }
    // A full battery on a charger reports discharging: the firmware lets it
    // drift to 95% (UPower's history shows exactly that) before charging
    // again. So a charger that can't keep up only counts below 90%, clear
    // of the drift, and a reading a point under it
    if power.plugged && power.percentage >= 90.0 {
        return plugged_in;
    }
    if power.percentage <= LOW {
        return (
            Profile::PowerSaver,
            format!("Battery at {:.0}%", power.percentage),
        );
    }
    let why = if power.plugged {
        "The charger isn't keeping up"
    } else {
        "On battery"
    };
    (Profile::Balanced, why.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    const DISCHARGING: u32 = 2;

    fn decided(state: u32, percentage: f64, plugged: bool) -> (Profile, String) {
        decide(Power {
            state,
            percentage,
            plugged,
        })
    }

    #[test]
    fn charging_full_or_held_is_performance() {
        for state in [state::CHARGING, state::FULLY_CHARGED, state::PENDING_CHARGE] {
            assert_eq!(
                decided(state, 20.0, true),
                (Profile::Performance, "Plugged in".into())
            );
        }
    }

    #[test]
    fn full_but_discharging_on_a_charger_is_performance() {
        assert_eq!(decided(DISCHARGING, 100.0, true).0, Profile::Performance);
        assert_eq!(decided(DISCHARGING, 94.0, true).0, Profile::Performance);
        assert_eq!(decided(DISCHARGING, 90.0, true).0, Profile::Performance);
    }

    #[test]
    fn a_charger_that_cant_keep_up_is_balanced() {
        assert_eq!(
            decided(DISCHARGING, 89.0, true),
            (Profile::Balanced, "The charger isn't keeping up".into())
        );
    }

    #[test]
    fn low_is_power_saver_plugged_or_not() {
        assert_eq!(
            decided(DISCHARGING, 30.0, false),
            (Profile::PowerSaver, "Battery at 30%".into())
        );
        assert_eq!(decided(DISCHARGING, 12.4, true).0, Profile::PowerSaver);
    }

    #[test]
    fn on_battery_is_balanced() {
        assert_eq!(
            decided(DISCHARGING, 31.0, false),
            (Profile::Balanced, "On battery".into())
        );
        assert_eq!(decided(DISCHARGING, 100.0, false).0, Profile::Balanced);
    }

    #[test]
    fn names_round_trip() {
        for p in [Profile::PowerSaver, Profile::Balanced, Profile::Performance] {
            assert_eq!(Profile::from_name(p.name()), Some(p));
        }
        assert_eq!(Profile::from_name("turbo"), None);
    }
}
