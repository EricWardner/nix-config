import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// The tray island: the applets' tray icons. A left click activates an
// applet, a middle click its secondary action, a right click opens its menu.
// First, while a system job runs or has a result to see (SystemJobs), its
// icon: a click opens the system jobs, a right click puts a result away.
IslandMode {
	id: root

	// The bar's window, which the menus open from
	required property QsWindow window
	required property ShellScreen screen
	readonly property var job: SystemJobs.shown[0] ?? null

	// By id: apps register in whatever order they start, so the icons would
	// otherwise move between sessions
	readonly property var sorted: Array.from(SystemTray.items.values).sort((a, b) => a.id.localeCompare(b.id))

	active: true
	resting: true
	cornerRadius: 8
	islandWidth: row.implicitWidth + 20
	islandHeight: Theme.barHeight - 4

	Row {
		id: row

		anchors.centerIn: parent
		// 16px icons 20px apart: the status island's 36px pitch
		spacing: 20

		BarText {
			visible: root.job !== null
			width: 16
			horizontalAlignment: Text.AlignHCenter
			anchors.verticalCenter: parent.verticalCenter
			text: root.job?.outcome === "running" ? Glyphs.arrowSync : Glyphs.warning
			color: ({
					"running": Theme.cyan,
					"found": Theme.orange
				})[root.job?.outcome] ?? Theme.red
			// The glyphs draw larger than their size: 13 fills the icons' 16px
			font.pixelSize: 13

			MouseArea {
				anchors.fill: parent
				acceptedButtons: Qt.LeftButton | Qt.RightButton
				cursorShape: Qt.PointingHandCursor
				onClicked: mouse => {
					if (mouse.button === Qt.LeftButton)
						Panels.toggle("system", root.screen);
					else
						SystemJobs.markSeen([root.job]);
				}
			}
		}

		Repeater {
			model: root.sorted

			Item {
				id: icon

				required property SystemTrayItem modelData

				implicitWidth: 16
				implicitHeight: 16
				anchors.verticalCenter: parent.verticalCenter

				IconImage {
					anchors.fill: parent
					implicitSize: 16
					source: icon.modelData.icon
				}

				MouseArea {
					anchors.fill: parent
					acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
					onClicked: mouse => {
						const item = icon.modelData;
						if (mouse.button === Qt.MiddleButton) {
							item.secondaryActivate();
						} else if (mouse.button === Qt.RightButton || item.onlyMenu) {
							if (item.hasMenu) {
								const at = icon.mapToItem(null, 0, root.height);
								item.display(root.window, at.x, at.y);
							}
						} else {
							item.activate();
						}
					}
					onWheel: wheel => icon.modelData.scroll(wheel.angleDelta.y / 120, false)
				}
			}
		}
	}
}
