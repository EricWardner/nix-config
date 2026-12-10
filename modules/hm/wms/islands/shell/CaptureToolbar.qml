import QtQuick

// The centre island over the frozen bar, grown from the clock into the
// capture toolbar as it grows into the calendar: what to take (an area or
// the screen) and what to do with it (a screenshot, a recording, its text,
// a colour), and under them, how to choose
Item {
	id: root

	// The frozen screen, filling this item, for the island to frost
	property Item backdrop
	property bool open: false
	// While an area is being dragged out, so what's under the island shows
	property bool faded: false

	signal takeScreen

	opacity: faded ? 0.15 : 1

	Behavior on opacity {
		NumberAnimation {
			duration: 120
		}
	}

	// A colour is a pixel, and text is read from an area: neither has a
	// choice of area or screen
	readonly property bool targets: Capture.kind !== "colour" && Capture.kind !== "text"
	readonly property string hint: {
		const kind = Capture.kind;
		if (kind === "share") {
			if (Capture.target === "workspace")
				return "Click, or press Enter, to share this workspace";
			return Capture.target === "screen" ? "Click, or press Enter, to share this screen" : "Drag to share an area, or click a window";
		}
		if (kind === "colour")
			return "Click to pick a colour";
		if (kind === "text")
			return "Drag over the text to copy";
		const doing = kind === "record" ? "record" : "take";
		if (Capture.target === "screen")
			return "Click, or press Enter, to " + doing + " this screen";
		return "Drag to select, or click a window";
	}

	Island {
		id: island

		backdrop: root.backdrop
		anchors.horizontalCenter: parent.horizontalCenter
		y: Theme.barTop + 2
		// Hidden at rest, where the frozen bar under it shows the clock, and
		// shown from the first frame it grows, so it grows out of that clock
		opacity: root.open ? 1 : 0

		Behavior on opacity {
			enabled: !root.open

			NumberAnimation {
				duration: 120
			}
		}

		ClockMode {}

		IslandMode {
			active: root.open
			priority: 10
			islandWidth: column.implicitWidth + 16
			islandHeight: column.implicitHeight + 16
			cornerRadius: 26

			// Clicks on the glass stop here, short of the screen under it
			MouseArea {
				anchors.fill: parent
			}

			Column {
				id: column

				x: 8
				y: 8
				spacing: 6

				Row {
					spacing: 8

					BarText {
						visible: Capture.kind === "share"
						anchors.verticalCenter: parent.verticalCenter
						leftPadding: 8
						text: "Share"
						color: Theme.ink
						font.pixelSize: 13
						font.weight: Font.DemiBold
					}

					Segmented {
						visible: root.targets
						options: {
							const all = {
								"area": ["area", "Area", Glyphs.rectangleDashed],
								"screen": ["screen", "Screen", Glyphs.display],
								"workspace": ["workspace", "Workspace", Glyphs.rectangleOffgrid]
							};
							return Capture.targets.map(target => all[target]);
						}
						chosen: Capture.target
						onPicked: value => Capture.target = value
					}

					Segmented {
						id: kinds

						visible: Capture.kind !== "share"
						iconOnly: true
						options: [["screenshot", "Screenshot", Glyphs.camera], ["record", "Record", Glyphs.circle], ["text", "Text", Glyphs.textViewfinder], ["colour", "Colour", Glyphs.eyedropper]]
						chosen: Capture.kind
						onPicked: value => {
							Capture.kind = value;
							// They read a point or an area, never the whole screen
							if (value === "text" || value === "colour")
								Capture.target = "area";
						}
					}

					PillButton {
						visible: root.targets && Capture.wholeScreen
						anchors.verticalCenter: parent.verticalCenter
						primary: true
						implicitHeight: 34
						text: ({
								"record": "Record",
								"share": "Share"
							})[Capture.kind] ?? "Capture"
						onClicked: root.takeScreen()
					}

					PillButton {
						anchors.verticalCenter: parent.verticalCenter
						implicitWidth: 34
						implicitHeight: 34
						text: "×"
						onClicked: Capture.cancel()
					}
				}

				BarText {
					leftPadding: 8
					rightPadding: 8
					text: [root.hint, root.targets ? "Space: " + Capture.nextTarget() : "", "Esc: cancel"].filter(part => part !== "").join("   ·   ")
					color: Theme.inkDim
					font.pixelSize: 12
				}
			}
		}
	}

	Rectangle {
		readonly property Item segment: kinds.tipFor
		readonly property point at: segment ? segment.mapToItem(root, segment.width / 2, 0) : Qt.point(0, 0)

		visible: segment !== null
		x: at.x - width / 2
		y: island.y + island.height + 8
		width: tipText.implicitWidth + 20
		height: 24
		radius: 12
		color: Qt.rgba(0.13, 0.13, 0.13, 0.85)

		BarText {
			id: tipText

			anchors.centerIn: parent
			text: parent.segment?.modelData[1] ?? ""
			font.pixelSize: 12
			font.weight: Font.DemiBold
		}
	}

	component Segmented: Rectangle {
		id: segmented

		// [value, label, glyph]
		property var options: []
		property string chosen
		// Glyphs alone, the hovered one named in a tip
		property bool iconOnly: false
		property Item tipFor: null

		signal picked(string value)

		width: options.length > 0 ? segments.implicitWidth + 6 : 0
		height: 40
		radius: 18
		color: Theme.alpha(Theme.ink, 0.06)

		Row {
			id: segments

			x: 3
			anchors.verticalCenter: parent.verticalCenter
			spacing: 2

			Repeater {
				model: segmented.options

				Rectangle {
					id: segment

					required property var modelData

					readonly property bool on: segmented.chosen === modelData[0]
					readonly property color tint: on ? Theme.fg : Theme.ink

					width: segmented.iconOnly ? 40 : content.implicitWidth + 24
					height: 34
					radius: 15
					color: on ? Theme.ink : hover.hovered ? Theme.inkTrack : "transparent"

					Row {
						id: content

						anchors.centerIn: parent
						spacing: 6

						BarText {
							id: glyph

							anchors.verticalCenter: parent.verticalCenter
							text: segment.modelData[2]
							color: segment.tint
							font.pixelSize: segmented.iconOnly ? 16 : 14

							// Record's circle gets a red middle
							Rectangle {
								readonly property rect bounds: glyphInk.tightBoundingRect

								visible: segment.modelData[0] === "record"
								width: Math.round(bounds.width * 0.48)
								height: width
								radius: width / 2
								x: bounds.x + (bounds.width - width) / 2
								y: glyph.baselineOffset + bounds.y + (bounds.height - height) / 2
								color: Theme.red
							}

							TextMetrics {
								id: glyphInk

								font: glyph.font
								text: glyph.text
							}
						}

						BarText {
							visible: !segmented.iconOnly
							anchors.verticalCenter: parent.verticalCenter
							text: segment.modelData[1]
							color: segment.tint
							font.pixelSize: 13
							font.weight: segment.on ? Font.DemiBold : Font.Medium
						}
					}

					HoverHandler {
						id: hover

						onHoveredChanged: {
							if (!hovered && segmented.tipFor === segment)
								segmented.tipFor = null;
						}
					}

					Timer {
						interval: 400
						running: segmented.iconOnly && hover.hovered
						onTriggered: segmented.tipFor = segment
					}

					MouseArea {
						anchors.fill: parent
						onClicked: segmented.picked(modelData[0])
					}
				}
			}
		}
	}
}
