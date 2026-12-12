pragma Singleton

import Quickshell
import Quickshell.Io

// The bar's icons. Status icons are SF Symbols, which ship inside SF Pro as
// private-use characters from U+100000, unnamed in the font; these code
// points were found by rendering them. SF Symbols has no logos, so the
// launcher and the workspaces' app icons are Nerd Font glyphs, and where
// that font has no logo either (Signal, Claude), an SVG in logos/.
Singleton {
	id: root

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
	// The names of the symbolic app icons Qt can find (islands-symbolic-icons)
	property var symbolic: new Set()

	// What AppIcon draws: { glyph }, { logo } (an SVG's path) or { image }
	function app(windowClass: string): var {
		const own = Host.app(windowClass);
		const icon = own?.glyph ?? own?.logo ?? apps.find(([pattern]) => pattern.test(windowClass))?.[1];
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
		return symbolic.has(name) ? {
			"image": Quickshell.iconPath(name)
		} : {
			"glyph": window
		};
	}

	Process {
		command: ["islands-symbolic-icons"]
		running: true
		stdout: StdioCollector {
			onStreamFinished: root.symbolic = new Set(text.split("\n").filter(name => name !== ""))
		}
	}
}
