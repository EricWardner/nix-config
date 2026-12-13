import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io

// A window's icon on its workspace (Glyphs.app): a Nerd Font glyph; or, for
// an app that font has no logo of, the outline in an SVG, filled in the
// bar's colour at the glyphs' size, drawn as a shape (as an Image it was
// rasterised, and came out softer than the glyphs beside it); or the icon
// theme's symbolic icon, in the bar's colour.
Item {
	id: root

	// One of the three
	property string glyph
	property string logo
	property string image

	// The SVG's one path, and its viewBox: x, y, width, height
	readonly property string svg: logo !== "" ? file.text() : ""
	readonly property string outline: svg.match(/\sd="([^"]+)"/)?.[1] ?? ""
	readonly property var box: (svg.match(/viewBox="([^"]+)"/)?.[1] ?? "0 0 1 1").split(" ").map(Number)
	// As tall as Symbols Nerd Font's app icons, and as far under the middle
	// of the line as they sit
	readonly property real size: Theme.fontSize * 0.84
	readonly property real drop: Theme.fontSize * 0.03

	implicitWidth: logo !== "" ? size * box[2] / box[3] : image !== "" ? size : text.implicitWidth
	implicitHeight: text.implicitHeight

	// In the regular weight: the icon font has no bold, and Qt would fake one
	BarText {
		id: text

		text: root.glyph
	}

	FileView {
		id: file

		path: root.logo
		blockLoading: true
	}

	Shape {
		visible: root.outline !== ""
		x: -root.box[0] * scale
		y: (root.height - root.size) / 2 + root.drop - root.box[1] * scale
		scale: root.size / root.box[3]
		transformOrigin: Item.TopLeft
		preferredRendererType: Shape.CurveRenderer

		ShapePath {
			strokeColor: "transparent"
			fillColor: Theme.fg
			// SVG's rule; a ShapePath's own default is odd-even
			fillRule: ShapePath.WindingFill

			PathSvg {
				path: root.outline
			}
		}
	}

	Image {
		id: themed

		visible: false
		y: (root.height - root.size) / 2 + root.drop
		width: root.size
		height: root.size
		sourceSize: Qt.size(width, height)
		source: root.image
	}

	// The bar's colour, whatever the theme drew it in: no contrast leaves
	// every pixel half-bright, the brightness makes it white
	MultiEffect {
		visible: root.image !== ""
		anchors.fill: themed
		source: themed
		contrast: -1
		brightness: 0.5
		colorization: 1
		colorizationColor: Theme.fg
	}
}
