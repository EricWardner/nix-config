pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// This machine's settings, from the JSON Home Manager writes
// (modules/hm/wms/islands/default.nix), with globs resolved to paths
Singleton {
	id: root

	property var config: ({})

	readonly property string temperatureFile: temperature.path
	readonly property string powerFile: power.path
	readonly property string fanFile: fan.path
	readonly property string backlightDir: backlight.path
	// For the YubiKey touch prompt
	readonly property string attentionSound: config.attentionSound ?? ""
	// Apps, by their windows' class or their processes' names
	// (modules.islands.apps): { name, glyph (as text), logo, icon }, any of
	// them null
	readonly property var apps: (config.apps ?? []).map(app => Object.assign({}, app, {
			"classPattern": app.class === null ? null : new RegExp(app.class),
			"commandPattern": app.command === null ? null : new RegExp(app.command),
			"glyph": typeof app.glyph === "number" ? String.fromCodePoint(app.glyph) : app.glyph
		}))

	function app(windowClass: string): var {
		return apps.find(app => app.classPattern?.test(windowClass)) ?? null;
	}

	function command(name: string): var {
		return apps.find(app => app.commandPattern?.test(name)) ?? null;
	}

	FileView {
		path: Quickshell.env("HOME") + "/.config/islands/config.json"
		watchChanges: true
		onFileChanged: reload()
		onLoaded: {
			try {
				root.config = JSON.parse(text());
			} catch (e) {
				console.warn("islands: can't read config.json:", e);
			}
		}
	}

	Glob {
		id: temperature

		pattern: root.config.temperatureSensor ?? ""
	}

	Glob {
		id: power

		pattern: root.config.powerSensor ?? ""
	}

	Glob {
		id: fan

		pattern: root.config.fanSensor ?? ""
	}

	// The first backlight, as waybar's module took
	Glob {
		id: backlight

		pattern: "/sys/class/backlight/*"
	}
}
