import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// The applets' island, left of the status island, with the system jobs'
// icon while one runs or has a result to see; neither, no island. It grows
// leftwards into the system jobs, which counts as seeing them.
Island {
	id: root

	required property QsWindow window
	required property ShellScreen screen
	readonly property bool open: Panels.shows("system", screen)

	align: Qt.AlignRight
	visible: SystemTray.items.values.length > 0 || SystemJobs.shown.length > 0 || open

	onOpenChanged: if (open)
		SystemJobs.markSeen(SystemJobs.shown)

	TrayMode {
		window: root.window
		screen: root.screen
	}

	SystemJobsMode {
		active: root.open
	}
}
