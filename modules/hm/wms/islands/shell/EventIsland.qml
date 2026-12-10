import QtQuick
import Quickshell

// The next meeting, in an island of its own after the clock, from half an
// hour before it starts until it ends: "Team sync · in 12m". Short of room
// the title is cut short, then goes, leaving "in 12m". A click joins it, if
// it has a link, or opens the notification centre and today's list.
Island {
	id: root

	required property ShellScreen screen
	readonly property var event: Events.next
	readonly property bool soon: event !== null && event.start - Events.now <= 30 * 60 * 1000
	// The most it may be wide (Bar). Past it the title is cut short, and
	// once it would show only a few letters it goes, with its dot.
	property real room: Infinity
	readonly property string title: {
		if (!event)
			return "";
		const title = Events.title(event);
		return title.length > 28 ? title.slice(0, 27) + "…" : title;
	}
	// Its width with no title, which no room makes narrower, and the room
	// that leaves the title and its dot
	readonly property real minWidth: 24 + icon.implicitWidth + row.spacing + bare.advanceWidth
	readonly property real titleRoom: room - minWidth - dot.advanceWidth
	readonly property bool titled: title !== "" && titleRoom >= Math.min(48, full.advanceWidth)

	TextMetrics {
		id: full

		font: when.font
		text: root.title
	}

	TextMetrics {
		id: bare

		font: when.font
		text: root.event ? Events.until(root.event) : ""
	}

	// The title cut to its room, measured so the dot follows the cut text
	// (an elided Text keeps its full width, leaving a gap)
	TextMetrics {
		id: cut

		font: when.font
		text: root.title
		elide: Text.ElideRight
		elideWidth: Math.max(0, root.titleRoom)
	}

	TextMetrics {
		id: dot

		font: when.font
		text: " · "
	}

	IslandMode {
		active: true
		resting: true
		islandWidth: row.implicitWidth + 24
		islandHeight: Theme.barHeight - 4

		Row {
			id: row

			anchors.centerIn: parent
			spacing: 8

			BarText {
				id: icon

				anchors.verticalCenter: parent.verticalCenter
				text: root.event?.start > Events.now ? Glyphs.calendarClock : Glyphs.calendar
				font.pixelSize: 14
			}

			// The title and the time, a space and a dot apart, not the row's
			// 8px
			Row {
				anchors.verticalCenter: parent.verticalCenter

				BarText {
					id: name

					visible: root.titled
					text: cut.elidedText
					textFormat: Text.PlainText
					font.pixelSize: 14
				}

				BarText {
					id: when

					text: (root.titled ? dot.text : "") + bare.text
					textFormat: Text.PlainText
					font.pixelSize: 14
				}
			}
		}

		MouseArea {
			anchors.fill: parent
			cursorShape: Qt.PointingHandCursor
			onClicked: {
				if (root.event?.join)
					Events.join(root.event);
				else
					Panels.toggle("centre", root.screen);
			}
		}
	}
}
