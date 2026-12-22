import QtQuick

// The tray grown from the system jobs' icon: every system job, a row
// each, with how its last run went and when the next is, and under a scan
// that found something, what it found. A click on a row opens that run's
// journal in a terminal. Esc or a click outside closes it.
IslandMode {
	id: root

	// Most found lines a row lists
	readonly property int findingsShown: 5

	function detail(job: var): string {
		switch (job.outcome) {
		case "running":
			return "Running · " + Jobs.clock(SystemJobs.now - job.started);
		case "ok":
			return "Done " + SystemJobs.when(job.ended) + " · took " + Jobs.duration(job.ended - job.started);
		case "found": {
			const count = job.lines?.length ? job.lines.length + (job.lines.length === 1 ? " item" : " items") : "something";
			return "Found " + count + " · " + SystemJobs.when(job.ended);
		}
		case "failed":
			return (job.signal ? "Stopped by signal " + job.signal : "Failed with exit " + job.code) + " · " + SystemJobs.when(job.ended);
		case "none":
			return job.last ? "Last ran " + SystemJobs.when(job.last) : "Hasn't run yet";
		default:
			return "Not on this system";
		}
	}

	priority: 40
	// Over the bar: the islands after the clock keep their places
	floats: true
	cornerRadius: 20
	islandWidth: 420
	islandHeight: column.implicitHeight + 16

	focus: current
	onCurrentChanged: if (current)
		forceActiveFocus()

	Keys.onEscapePressed: Panels.close()

	Column {
		id: column

		x: 12
		y: 8
		width: parent.width - 24

		Repeater {
			model: SystemJobs.jobs

			Item {
				id: row

				required property var modelData
				readonly property var job: modelData
				readonly property var lines: job.lines ?? []

				width: column.width
				height: 50 + (lines.length ? findings.implicitHeight + 6 : 0)

				Rectangle {
					anchors.fill: parent
					radius: 10
					color: Theme.inkTrack
					visible: area.containsMouse && row.job.outcome !== "missing"
				}

				BarText {
					id: icon

					x: 8
					y: 16
					width: 18
					horizontalAlignment: Text.AlignHCenter
					text: ({
							"running": Glyphs.arrowSync,
							"ok": Glyphs.checkCircle,
							"found": Glyphs.warning,
							"failed": Glyphs.xCircle
						})[row.job.outcome] ?? Glyphs.circle
					color: ({
							"running": Theme.inkBlue,
							"ok": Theme.inkGreen,
							"found": Theme.inkOrange,
							"failed": Theme.inkRed
						})[row.job.outcome] ?? Theme.inkDim
					font.pixelSize: 16
				}

				BarText {
					id: name

					anchors.left: icon.right
					anchors.leftMargin: 10
					anchors.right: next.left
					anchors.rightMargin: 12
					y: 7
					text: row.job.name
					textFormat: Text.PlainText
					elide: Text.ElideRight
					color: Theme.ink
					font.pixelSize: 14
				}

				BarText {
					anchors.left: name.left
					anchors.right: parent.right
					anchors.rightMargin: 8
					anchors.top: name.bottom
					anchors.topMargin: 2
					text: root.detail(row.job)
					elide: Text.ElideRight
					color: Theme.inkDim
					font.pixelSize: 12
					font.features: {
						"tnum": 1
					}
				}

				BarText {
					id: next

					anchors.right: parent.right
					anchors.rightMargin: 8
					anchors.baseline: name.baseline
					visible: row.job.next > 0 && row.job.outcome !== "running"
					text: "Next " + SystemJobs.when(row.job.next)
					color: Theme.inkDim
					font.pixelSize: 12
				}

				Column {
					id: findings

					anchors.left: name.left
					anchors.right: parent.right
					anchors.rightMargin: 8
					y: 46
					spacing: 2

					Repeater {
						model: row.lines.length ? SystemJobs.groups(row.job) : []

						Column {
							id: group

							required property var modelData

							width: findings.width
							spacing: 2

							BarText {
								visible: text !== ""
								width: group.width
								text: group.modelData.what
								textFormat: Text.PlainText
								elide: Text.ElideRight
								color: Theme.ink
								font.pixelSize: 12
							}

							// Cut from the start: paths differ at the end
							Repeater {
								model: group.modelData.where.slice(0, root.findingsShown)

								BarText {
									required property string modelData

									width: group.width
									text: modelData
									textFormat: Text.PlainText
									elide: Text.ElideLeft
									color: Theme.inkDim
									font.family: Theme.mono
									font.pixelSize: 11
								}
							}

							BarText {
								visible: group.modelData.where.length > root.findingsShown
								text: "and " + (group.modelData.where.length - root.findingsShown) + " more"
								color: Theme.inkDim
								font.pixelSize: 11
							}
						}
					}
				}

				MouseArea {
					id: area

					anchors.fill: parent
					enabled: row.job.outcome !== "missing"
					hoverEnabled: true
					cursorShape: Qt.PointingHandCursor
					onClicked: {
						Panels.close();
						SystemJobs.showLog(row.job);
					}
				}
			}
		}
	}
}
