pragma Singleton

import Quickshell

// The bar's icons. Status icons are Microsoft's Fluent icons, from the
// Fluent Symbols font: pkgs/fluent-symbols/glyphs.json gives each code
// point here its drawing. Fluent has no logos, so the launcher and the
// workspaces' app icons are Nerd Font glyphs, and where that font has no
// logo either (Signal, Claude), an SVG in logos/.
Singleton {
	readonly property string sunMin: String.fromCodePoint(0x100000)
	readonly property string sunMax: String.fromCodePoint(0x100001)
	readonly property string moonFill: String.fromCodePoint(0x100002)
	// The battery by tenths, empty to full, and the same with a bolt
	readonly property var battery: Array.from({
		length: 11
	}, (_, tenths) => String.fromCodePoint(0x100100 + tenths))
	readonly property var batteryCharging: Array.from({
		length: 11
	}, (_, tenths) => String.fromCodePoint(0x100110 + tenths))
	readonly property string video: String.fromCodePoint(0x100009)
	readonly property string videoSlash: String.fromCodePoint(0x10000A)
	readonly property string mic: String.fromCodePoint(0x10000B)
	readonly property string micSlash: String.fromCodePoint(0x10000C)
	readonly property string micSlashFill: String.fromCodePoint(0x10000D)
	readonly property string speakerMute: String.fromCodePoint(0x10000E)
	readonly property string speakerLow: String.fromCodePoint(0x10000F)
	readonly property string speakerMedium: String.fromCodePoint(0x100010)
	readonly property string speakerHigh: String.fromCodePoint(0x100011)
	readonly property string circle: String.fromCodePoint(0x100012)
	readonly property string recordCircle: String.fromCodePoint(0x100013)
	readonly property string stopCircle: String.fromCodePoint(0x100014)
	readonly property string bellSlash: String.fromCodePoint(0x100015)
	readonly property string cupHeatWavesFill: String.fromCodePoint(0x100016)
	readonly property string terminal: String.fromCodePoint(0x100017)
	readonly property string globe: String.fromCodePoint(0x100018)
	readonly property string folder: String.fromCodePoint(0x100019)
	readonly property string chevronRight: String.fromCodePoint(0x10001A)
	readonly property string chevronUpChevronDown: String.fromCodePoint(0x10001B)
	readonly property string controlCentre: String.fromCodePoint(0x10001C)
	readonly property string rectangleDashed: String.fromCodePoint(0x10001D)
	readonly property string display: String.fromCodePoint(0x10001E)
	readonly property string rectangleOffgrid: String.fromCodePoint(0x10001F)
	readonly property string camera: String.fromCodePoint(0x100020)
	readonly property string textViewfinder: String.fromCodePoint(0x100021)
	readonly property string eyedropper: String.fromCodePoint(0x100022)
	readonly property string magnifyingGlass: String.fromCodePoint(0x100023)
	readonly property string nix: String.fromCodePoint(0xF313)
	readonly property string wifi: String.fromCodePoint(0x100024)
	readonly property string wifiSlash: String.fromCodePoint(0x100025)
	readonly property string calendar: String.fromCodePoint(0x100026)
	readonly property string calendarClock: String.fromCodePoint(0x100027)
	readonly property string arrowSync: String.fromCodePoint(0x100028)
	readonly property string warning: String.fromCodePoint(0x100029)
	readonly property string qrCode: String.fromCodePoint(0x10002A)

	// Material Design icons (Nerd Font)
	readonly property string bluetooth: String.fromCodePoint(0xF00AF)
	readonly property string bluetoothConnected: String.fromCodePoint(0xF00B1)
	readonly property string bluetoothOff: String.fromCodePoint(0xF00B2)
	readonly property string ethernet: String.fromCodePoint(0xF0200)
	readonly property string lock: String.fromCodePoint(0xF033E)
	readonly property string lockClock: String.fromCodePoint(0xF097F)
	readonly property string power: String.fromCodePoint(0xF0425)
	readonly property string sleep: String.fromCodePoint(0xF0904)
	readonly property string restart: String.fromCodePoint(0xF0709)
	readonly property string logOut: String.fromCodePoint(0xF05FD)
	readonly property string checkCircle: String.fromCodePoint(0xF05E1)
	readonly property string xCircle: String.fromCodePoint(0xF015A)
	// Wi-Fi signal, weakest to strongest
	readonly property var wifiStrength: [0xF091F, 0xF0922, 0xF0925, 0xF0928].map(c => String.fromCodePoint(c))

	// A window's icon on its workspace, by class, the first match winning:
	// this machine's (Host.apps), then these, each a Nerd Font code point or
	// an SVG, then the icon theme's symbolic icon for the app's desktop
	// entry, then a plain window
	readonly property var apps: [
		[/google-chrome/, 0xF268],
		[/firefox/, 0xE745],
		[/kitty|com\.mitchellh\.ghostty/, 0xF018D],
		[/^code$/i, 0xF0A1E],
		[/slack/, 0xF04B1],
		[/spotify/, 0xF04C7],
		[/^signal$/, Quickshell.shellPath("logos/signal.svg")],
		[/^com\.anthropic\.Claude$/, Quickshell.shellPath("logos/claude.svg")],
	]
	readonly property string window: String.fromCodePoint(0xF08C6)

	// What AppIcon draws: { glyph }, { logo } (an SVG's path) or { image }
	function app(windowClass: string): var {
		const own = Host.app(windowClass);
		if (own?.glyph)
			return {
				"glyph": own.glyph
			};
		if (own?.logo)
			return {
				"logo": own.logo
			};
		const icon = apps.find(([pattern]) => pattern.test(windowClass))?.[1];
		if (typeof icon === "number")
			return {
				"glyph": String.fromCodePoint(icon)
			};
		if (typeof icon === "string")
			return {
				"logo": icon
			};
		// Read so a binding calling this runs again once the entries are
		// scanned: heuristicLookup alone doesn't tell it
		DesktopEntries.applications.values;
		const entry = DesktopEntries.heuristicLookup(windowClass);
		const name = `${entry?.icon}-symbolic`;
		// Exactly that name: asked for a missing "slack-symbolic", Qt finds the
		// full-colour "slack", which the bar's colour fills in solid
		return entry?.icon && !entry.icon.startsWith("/") && Quickshell.hasThemeIcon(name) ? {
			"image": Quickshell.iconPath(name)
		} : {
			"glyph": window
		};
	}
}
