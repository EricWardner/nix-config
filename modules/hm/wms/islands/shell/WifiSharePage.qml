import QtQuick
import QtQuick.Shapes
import Quickshell.Io

// The Wi-Fi network in use, for someone else to join: a QR code a phone's
// camera reads, and the password, hidden until asked for. Both are read as
// the page opens (islands-wifi-share) and dropped as it closes.
Column {
	id: root

	signal back

	// islands-wifi-share's answer, null until it's in: {name, password, code,
	// size}, or {problem}
	property var shared: null
	property bool revealed: false
	readonly property string problem: shared?.problem ?? ""
	readonly property string password: shared?.password ?? ""

	spacing: 10
	onVisibleChanged: {
		shared = null;
		revealed = false;
		copied.stop();
		if (visible)
			read.running = true;
	}

	// The code is for the network it was opened on
	Connections {
		target: Net
		enabled: root.visible

		function onCurrentChanged() {
			root.back();
		}
	}

	Process {
		id: read

		command: ["islands-wifi-share", "show", Net.wifi?.name ?? ""]
		// Not a StdioCollector, which would hold on to the password
		stdout: SplitParser {
			onRead: line => {
				if (root.visible)
					root.shared = JSON.parse(line);
			}
		}
		onExited: code => {
			if (code !== 0 && root.visible)
				root.shared = {
					"problem": "Couldn't read this network's password."
				};
		}
	}

	Process {
		id: copy

		command: ["islands-wifi-share", "copy", Net.wifi?.name ?? ""]
		onExited: code => {
			if (code === 0 && root.visible)
				copied.restart();
		}
	}

	Timer {
		id: copied

		interval: 2000
	}

	PageHeader {
		width: parent.width
		title: "Share Wi-Fi"
		onBack: root.back()
	}

	Card {
		width: parent.width

		// Black on white whatever the theme, which is what cameras look for.
		// The code brings its own margin.
		Rectangle {
			visible: root.problem === ""
			anchors.horizontalCenter: parent.horizontalCenter
			width: 232
			height: 232
			radius: 12
			color: "white"

			Shape {
				visible: root.shared !== null
				scale: parent.width / (root.shared?.size ?? 1)
				transformOrigin: Item.TopLeft

				ShapePath {
					strokeColor: "transparent"
					fillColor: "black"

					PathSvg {
						path: root.shared?.code ?? ""
					}
				}
			}
		}

		Column {
			width: parent.width
			spacing: 2

			BarText {
				width: parent.width
				horizontalAlignment: Text.AlignHCenter
				text: root.shared?.name ?? Net.current?.name ?? ""
				color: Theme.ink
				font.pixelSize: 14
				font.weight: Font.DemiBold
				elide: Text.ElideRight
			}

			BarText {
				width: parent.width
				horizontalAlignment: Text.AlignHCenter
				text: root.problem || "Scan with a phone's camera to join"
				color: Theme.inkDim
				font.pixelSize: 12
				wrapMode: Text.WordWrap
			}
		}
	}

	Card {
		visible: root.problem === ""
		width: parent.width

		Item {
			width: parent.width
			height: Math.max(buttons.height, words.height)

			Column {
				id: words

				anchors.left: parent.left
				anchors.leftMargin: 2
				anchors.right: buttons.left
				anchors.rightMargin: 10
				anchors.verticalCenter: parent.verticalCenter
				spacing: 2

				BarText {
					text: "Password"
					color: Theme.inkDim
					font.pixelSize: 12
				}

				// Its dots don't give its length away
				BarText {
					width: parent.width
					text: root.shared === null ? "" : root.password === "" ? "None needed" : root.revealed ? root.password : "••••••••"
					color: Theme.ink
					font.family: root.revealed ? Theme.mono : Theme.sans
					font.pixelSize: 13
					wrapMode: Text.WrapAnywhere
				}
			}

			Row {
				id: buttons

				visible: root.password !== ""
				anchors.right: parent.right
				anchors.verticalCenter: parent.verticalCenter
				spacing: 6

				PillButton {
					text: root.revealed ? "Hide" : "Show"
					onClicked: root.revealed = !root.revealed
				}

				PillButton {
					text: copied.running ? "Copied" : "Copy"
					onClicked: copy.running = true
				}
			}
		}
	}
}
