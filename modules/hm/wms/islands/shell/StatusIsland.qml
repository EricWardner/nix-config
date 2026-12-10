import QtQuick
import Quickshell

// The island at the right of the bar: the system's state at rest, and the
// control centre it grows into, leftwards and down
Island {
	id: root

	required property ShellScreen screen
	// Its width at rest, for what sits beside it to stay put as it grows
	readonly property real restWidth: status.islandWidth

	StatusMode {
		id: status

		screen: root.screen
		// No glass at rest: the icons sit straight on the bar. Clear fg, not
		// "transparent" (clear black), so the glass fades in without greying
		restFill: Theme.alpha(Theme.fg, 0)
		restRim: Theme.alpha(Theme.fg, 0)
	}

	ControlMode {
		active: Panels.shows("control", root.screen)
	}
}
