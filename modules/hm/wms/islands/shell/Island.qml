import QtQuick
import QtQuick.Effects

// An island on the bar and everything it grows into: the modes declared
// inside it (IslandMode). It shows the active mode with the highest
// priority, grown to that mode's size, in light glass with dark ink unless
// the mode rests in the bar's faint glass. It grows away from the edge it's
// anchored by, and downwards, so nothing beside it moves.
Item {
	id: root

	default property alias modes: stage.data
	// The edge it's pinned by: Qt.AlignRight if it grows leftwards,
	// Qt.AlignLeft if rightwards. Its modes keep to that edge, so the one
	// at rest doesn't slide (and, eased by half pixels, jitter) as it morphs.
	property int align: Qt.AlignHCenter
	// Over the capture overlay's frozen screen, which Hyprland can't blur
	// behind, the island frosts it itself; it must fill the island's parent
	property Item backdrop: null

	readonly property var modeList: Array.from(stage.children).filter(child => child.isMode)
	readonly property IslandMode current: modeList.length === 0 ? null : modeList.reduce((best, mode) => mode.active && mode.priority > best.priority ? mode : best, modeList[0])
	readonly property bool resting: current?.resting ?? true
	// Its width without the modes that float over the bar
	// (IslandMode.floats), for what's beside it to keep its place by
	readonly property IslandMode base: modeList.reduce((best, mode) => mode.active && !mode.floats && (best === null || mode.priority > best.priority) ? mode : best, null)
	readonly property real baseWidth: base?.islandWidth ?? 0
	readonly property bool baseResting: base?.resting ?? true
	// Where Hyprland may blur behind it: a little past the glass, which (by
	// its alpha) trims the blur to its own smooth edge
	readonly property Item blurArea: blurArea
	// The grown mode's own fill, if it has one, and the last there was:
	// it fades out over the glass after the mode has gone
	readonly property var paint: !resting ? current?.fill ?? null : null
	property var painted: null

	onPaintChanged: if (paint)
		painted = paint

	function syncCurrent() {
		for (const mode of modeList)
			mode.current = mode === current;
	}

	onCurrentChanged: syncCurrent()
	onModeListChanged: syncCurrent()

	width: current?.islandWidth ?? 0
	height: current?.islandHeight ?? 0

	Behavior on width {
		Morph {}
	}
	Behavior on height {
		Morph {}
	}

	RectangularShadow {
		anchors.fill: glass
		radius: glass.radius
		offset.y: 2
		blur: 6
		color: Qt.rgba(0, 0, 0, 0.25)
		opacity: root.resting ? 0 : 1

		Behavior on opacity {
			NumberAnimation {
				duration: 300
			}
		}
	}

	Loader {
		anchors.fill: parent
		active: root.backdrop !== null

		sourceComponent: Item {
			MultiEffect {
				anchors.fill: parent
				source: ShaderEffectSource {
					sourceItem: root.backdrop
					sourceRect: Qt.rect(root.x, root.y, root.width, root.height)
				}
				autoPaddingEnabled: false
				blurEnabled: true
				blur: 1
				blurMax: 32
				maskEnabled: true
				maskSource: shape
				maskThresholdMin: 0.5
				maskSpreadAtMin: 1
			}

			Rectangle {
				id: shape

				anchors.fill: parent
				radius: glass.radius
				visible: false
				layer.enabled: true
			}
		}
	}

	Item {
		id: blurArea

		anchors.fill: parent
		anchors.margins: -2
	}

	Rectangle {
		id: glass

		anchors.fill: parent
		// From the height the island is growing to, not the one it has on
		// the way: following that, the morph below started again on every
		// frame, and ran on for as long again after the island had settled
		radius: root.current && root.current.cornerRadius >= 0 ? root.current.cornerRadius : Math.min((root.current?.islandHeight ?? 0) / 2, 24)
		color: root.resting ? (root.current?.restFill ?? Theme.islandFill) : Theme.grownFill
		border.width: 1
		border.color: root.resting ? (root.current?.restRim ?? Theme.islandRim) : root.current.rim

		Behavior on radius {
			Morph {}
		}
		Behavior on color {
			ColorAnimation {
				duration: 300
			}
		}
		Behavior on border.color {
			ColorAnimation {
				duration: 300
			}
		}
	}

	Rectangle {
		anchors.fill: glass
		radius: glass.radius
		color: "transparent"
		gradient: root.painted
		border.width: 1
		border.color: glass.border.color
		opacity: root.paint ? 1 : 0
		visible: opacity > 0

		Behavior on opacity {
			NumberAnimation {
				duration: 300
			}
		}
	}

	// Clicks that miss a grown island's controls stop here, short of the
	// bar beneath (which closes the panel) and the faded-out tray
	MouseArea {
		anchors.fill: parent
		enabled: !root.resting
	}

	Item {
		id: stage

		readonly property int align: root.align

		anchors.fill: parent
		clip: true
	}
}
