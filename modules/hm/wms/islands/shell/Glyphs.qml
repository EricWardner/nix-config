pragma Singleton

import Quickshell

// The bar's icons. Status icons are SF Symbols, which ship inside SF Pro as
// private-use characters from U+100000, unnamed in the font; these code
// points were found by rendering them. SF Symbols has no logos, so the
// launcher and the workspaces' app icons are Nerd Font glyphs, and where
// that font has no logo either (Gather, Signal, Claude), an SVG in logos/.
Singleton {
	readonly property string sunMin: String.fromCodePoint(0x1001AB)
	readonly property string sunMax: String.fromCodePoint(0x1001AD)
	readonly property string moonFill: String.fromCodePoint(0x1001BA)
	readonly property string battery0: String.fromCodePoint(0x1006EA)
	readonly property string battery25: String.fromCodePoint(0x1006E9)
	readonly property string battery50: String.fromCodePoint(0x100EB6)
	readonly property string battery75: String.fromCodePoint(0x100EB8)
	readonly property string battery100: String.fromCodePoint(0x1006E8)
	readonly property string batteryBolt: String.fromCodePoint(0x10088B)
	readonly property string video: String.fromCodePoint(0x100349)
	readonly property string videoSlash: String.fromCodePoint(0x10034D)
	readonly property string mic: String.fromCodePoint(0x1002B0)
	readonly property string micSlash: String.fromCodePoint(0x1002B2)
	readonly property string micSlashFill: String.fromCodePoint(0x1002B3)
	readonly property string speakerSlash: String.fromCodePoint(0x1002A2)
	readonly property string speakerWave1: String.fromCodePoint(0x1002A4)
	readonly property string speakerWave2: String.fromCodePoint(0x1002A6)
	readonly property string speakerWave3: String.fromCodePoint(0x1002A8)
	readonly property string circle: String.fromCodePoint(0x100000)
	readonly property string recordCircle: String.fromCodePoint(0x10075C)
	readonly property string stopCircle: String.fromCodePoint(0x10072A)
	readonly property string bellSlash: String.fromCodePoint(0x1002DD)
	readonly property string cupHeatWavesFill: String.fromCodePoint(0x1022AD)
	readonly property string terminal: String.fromCodePoint(0x100A7C)
	readonly property string globe: String.fromCodePoint(0x1001AA)
	readonly property string iphone: String.fromCodePoint(0x1007DC)
	readonly property string folder: String.fromCodePoint(0x100215)
	readonly property string chevronRight: String.fromCodePoint(0x100193)
	readonly property string chevronUpChevronDown: String.fromCodePoint(0x10018F)
	readonly property string controlCentre: String.fromCodePoint(0x10070A)
	readonly property string rectangleDashed: String.fromCodePoint(0x100941)
	readonly property string display: String.fromCodePoint(0x1008B9)
	readonly property string rectangleOffgrid: String.fromCodePoint(0x1001F4)
	readonly property string camera: String.fromCodePoint(0x10031E)
	readonly property string textViewfinder: String.fromCodePoint(0x100E43)
	readonly property string eyedropper: String.fromCodePoint(0x100397)
	readonly property string magnifyingGlass: String.fromCodePoint(0x1002AB)
	readonly property string nix: String.fromCodePoint(0xF313)
	readonly property string wifi: String.fromCodePoint(0x100647)
	readonly property string wifiSlash: String.fromCodePoint(0x100648)
	readonly property string calendar: String.fromCodePoint(0x100249)
	readonly property string calendarClock: String.fromCodePoint(0x1009DE)

	// Material Design icons (Nerd Font), where SF Symbols has none (no
	// Bluetooth: it's a trademark) or none whose code point is known yet
	readonly property string bluetooth: String.fromCodePoint(0xF00AF)
	readonly property string bluetoothConnected: String.fromCodePoint(0xF00B1)
	readonly property string bluetoothOff: String.fromCodePoint(0xF00B2)
	readonly property string ethernet: String.fromCodePoint(0xF0200)
	readonly property string lock: String.fromCodePoint(0xF033E)
	readonly property string power: String.fromCodePoint(0xF0425)
	readonly property string sleep: String.fromCodePoint(0xF0904)
	readonly property string restart: String.fromCodePoint(0xF0709)
	readonly property string logOut: String.fromCodePoint(0xF05FD)
	readonly property string checkCircle: String.fromCodePoint(0xF05E1)
	readonly property string xCircle: String.fromCodePoint(0xF015A)
	// Wi-Fi signal, weakest to strongest
	readonly property var wifiStrength: [0xF091F, 0xF0922, 0xF0925, 0xF0928].map(c => String.fromCodePoint(c))

	// Gather's window: Chrome names an --app window's class for the URL it
	// opened (commands.gather in the Hyprland module, the company's address
	// for Gather) and the profile it opened in, which can change
	readonly property var gather: /^chrome-work\.tiberius\.com__/

	// A window's icon on its workspace, by class (the first match wins): a
	// Nerd Font code point, or the name of an SVG in logos/. Nothing for
	// classes not listed
	readonly property var apps: [
		[/google-chrome/, 0xF268],
		[/firefox/, 0xE745],
		[/kitty|com\.mitchellh\.ghostty/, 0xF018D],
		[/^code$/i, 0xF0A1E],
		[/slack/, 0xF04B1],
		[/spotify/, 0xF04C7],
		// By class only: a title rule also caught any window with the word
		// Gather in its title (a terminal, a doc)
		[gather, "gather"],
		[/^signal$/, "signal"],
		[/^com\.anthropic\.Claude$/, "claude"],
	]

	// What AppIcon draws: { glyph } or { logo }, or null
	function app(windowClass: string): var {
		const icon = apps.find(([pattern]) => pattern.test(windowClass))?.[1];
		if (icon === undefined)
			return null;
		return typeof icon === "number" ? {
			"glyph": String.fromCodePoint(icon)
		} : {
			"logo": icon
		};
	}
}
