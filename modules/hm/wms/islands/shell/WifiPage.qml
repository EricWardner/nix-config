import QtQuick
import Quickshell.Io
import Quickshell.Networking

// Wi-Fi: on or off, the network in use, and the others in range (known
// ones first, then the strongest). A click joins a network; one that needs
// a password it doesn't have asks for it in its row first, and asks again
// if it was wrong. It scans while it shows.
Column {
	id: root

	signal back
	signal share

	// The network whose row is asking for a password, and what went wrong
	property var asking: null
	property string error: ""

	readonly property var others: Net.networks.filter(n => !n.connected).sort((a, b) => (b.known - a.known) || (Net.strength(b) - Net.strength(a)))

	function join(network: var) {
		error = "";
		if (Net.takesPassword(network) && !network.known)
			asking = network;
		else
			network.connect();
	}

	// One of four Wi-Fi icons, by the network's signal
	function strengthGlyph(network: var): string {
		return Glyphs.wifiStrength[Math.min(3, Math.floor(Net.strength(network) * 4))];
	}

	spacing: 10
	onVisibleChanged: {
		if (!visible) {
			asking = null;
			error = "";
		}
	}

	Binding {
		when: Net.wifi !== null
		target: Net.wifi
		property: "scannerEnabled"
		value: root.visible && Net.wifiOn
	}

	PageHeader {
		width: parent.width
		title: "Wi-Fi"
		hasSwitch: true
		on: Net.wifiOn
		onBack: root.back()
		onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
	}

	// The network in use; the chevron shows its details
	Rectangle {
		id: card

		property bool expanded: false
		// [[label, value]]: from nmcli, as Quickshell has none of them
		property var details: []

		function parse(text: string): var {
			const ipv4 = [], gateway = [], dns = [], ipv6 = [];
			let link = null;
			for (const line of text.split("\n")) {
				const field = line.match(/^([^:]*):(.*)$/);
				if (!field)
					continue;
				const [, key, rest] = field;
				// Without the prefix length; nmcli escapes IPv6's colons
				const value = rest.replace(/\\:/g, ":").replace(/\/\d+$/, "");
				if (key.startsWith("IP4.ADDRESS"))
					ipv4.push(value);
				else if (key === "IP4.GATEWAY" && value !== "")
					gateway.push(value);
				else if (key.startsWith("IP4.DNS"))
					dns.push(value);
				else if (key.startsWith("IP6.ADDRESS") && !value.startsWith("fe80"))
					ipv6.push(value);
				else if (key === "*")
					link = rest.split(":"); // SIGNAL, RATE, CHAN, FREQ
			}
			const band = mhz => mhz < 3000 ? "2.4 GHz" : mhz < 5925 ? "5 GHz" : "6 GHz";
			const rows = [];
			if (link) {
				rows.push(["Signal", link[0] + "%"], ["Speed", link[1]]);
				rows.push(["Channel", link[2] + " · " + band(parseInt(link[3]))]);
			}
			// The first IPv6 address: the others are temporary ones. The public
			// one is the weather's lookup (Weather.publicIp), there once found.
			const publicIp = Weather.publicIp ? [Weather.publicIp] : [];
			for (const [label, values] of [["IPv4", ipv4], ["Public IP", publicIp], ["Gateway", gateway], ["DNS", dns], ["IPv6", ipv6.slice(0, 1)]]) {
				if (values.length > 0)
					rows.push([label, values.join(", ")]);
			}
			return rows;
		}

		visible: Net.current !== null
		width: parent.width
		height: cardColumn.implicitHeight
		radius: 16
		color: Theme.alpha(Theme.ink, 0.06)

		// Read on expanding, and again as the page opens, or it shows the
		// last network's
		Timer {
			interval: 5000
			repeat: true
			triggeredOnStart: true
			running: card.expanded && root.visible
			onTriggered: read.running = true
		}

		Process {
			id: read

			command: ["sh", "-c", "nmcli -t -f IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS device show \"$1\"; nmcli -t -f IN-USE,SIGNAL,RATE,CHAN,FREQ device wifi list ifname \"$1\" --rescan no", "sh", Net.wifi?.name ?? ""]
			stdout: StdioCollector {
				onStreamFinished: card.details = card.parse(text)
			}
		}

		Column {
			id: cardColumn

			width: parent.width

			Item {
				width: parent.width
				height: 52

				Rectangle {
					id: badge

					x: 10
					anchors.verticalCenter: parent.verticalCenter
					width: 32
					height: 32
					radius: 16
					color: Theme.accent

					BarText {
						anchors.centerIn: parent
						text: Glyphs.wifi
						color: Theme.ink
						font.pixelSize: 15
					}
				}

				Column {
					anchors.left: badge.right
					anchors.leftMargin: 10
					anchors.right: share.visible ? share.left : chevron.left
					anchors.rightMargin: 4
					anchors.verticalCenter: parent.verticalCenter

					BarText {
						width: parent.width
						text: Net.current?.name ?? ""
						color: Theme.ink
						font.pixelSize: 13
						font.weight: Font.DemiBold
						elide: Text.ElideRight
					}

					BarText {
						width: parent.width
						text: Net.portal ? "Sign in required" : Net.limited ? "Connected · No internet" : "Connected"
						color: Net.limited ? Theme.alpha(Theme.ink, 0.9) : Theme.inkDim
						font.pixelSize: 12
						elide: Text.ElideRight
					}
				}

				Rectangle {
					id: share

					visible: Net.shareable(Net.current)
					anchors.right: chevron.left
					anchors.rightMargin: 2
					anchors.verticalCenter: parent.verticalCenter
					width: 26
					height: 26
					radius: 13
					color: shareHover.hovered ? Theme.inkTrack : "transparent"

					BarText {
						anchors.centerIn: parent
						text: Glyphs.qrCode
						color: Theme.ink
						font.pixelSize: 13
					}

					HoverHandler {
						id: shareHover
					}

					MouseArea {
						anchors.fill: parent
						onClicked: root.share()
					}
				}

				Rectangle {
					id: chevron

					anchors.right: Net.portal ? signIn.left : disconnect.left
					anchors.rightMargin: 6
					anchors.verticalCenter: parent.verticalCenter
					width: 26
					height: 26
					radius: 13
					color: chevronHover.hovered ? Theme.inkTrack : "transparent"

					BarText {
						anchors.centerIn: parent
						text: Glyphs.chevronRight
						rotation: card.expanded ? -90 : 90
						color: Theme.ink
						font.pixelSize: 12

						Behavior on rotation {
							Morph {}
						}
					}

					HoverHandler {
						id: chevronHover
					}

					MouseArea {
						anchors.fill: parent
						onClicked: card.expanded = !card.expanded
					}
				}

				// In Disconnect's place behind a login page: the one thing to do
				PillButton {
					id: signIn

					visible: Net.portal
					anchors.right: parent.right
					anchors.rightMargin: 10
					anchors.verticalCenter: parent.verticalCenter
					height: 26
					primary: true
					text: "Sign in"
					onClicked: {
						Panels.close();
						Net.signIn();
					}
				}

				Rectangle {
					id: disconnect

					visible: !Net.portal
					anchors.right: parent.right
					anchors.rightMargin: 10
					anchors.verticalCenter: parent.verticalCenter
					width: disconnectText.implicitWidth + 20
					height: 26
					radius: 13
					color: disconnectHover.hovered ? Theme.inkTrack : "transparent"
					border.width: 1
					border.color: Theme.alpha(Theme.ink, 0.18)

					BarText {
						id: disconnectText

						anchors.centerIn: parent
						text: "Disconnect"
						color: Theme.ink
						font.pixelSize: 12
					}

					HoverHandler {
						id: disconnectHover
					}

					MouseArea {
						anchors.fill: parent
						onClicked: Net.current?.disconnect()
					}
				}
			}

			Column {
				visible: card.expanded
				x: 14
				width: parent.width - 28
				bottomPadding: 12
				spacing: 4

				Repeater {
					model: card.details

					Row {
						required property var modelData

						spacing: 10

						BarText {
							width: 64
							text: modelData[0]
							color: Theme.inkDim
							font.pixelSize: 12
						}

						BarText {
							width: card.width - 28 - 74
							text: modelData[1]
							color: Theme.ink
							font.pixelSize: 12
							font.features: {
								"tnum": 1
							}
							elide: Text.ElideMiddle
						}
					}
				}
			}
		}
	}

	// The networks in reach
	Card {
		visible: Net.wifiOn
		width: parent.width

		Column {
			width: parent.width
			spacing: 6

			Row {
				x: 2
				spacing: 8

				BarText {
					text: "Other networks"
					color: Theme.inkDim
					font.pixelSize: 12
					font.weight: Font.DemiBold
				}

				Searching {
					anchors.verticalCenter: parent.verticalCenter
					running: Net.wifi?.scannerEnabled ?? false
				}
			}

			ListView {
				id: list

				x: -6
				width: parent.width + 12
				height: Math.min(contentHeight, 250)
				clip: true
				spacing: 2
				boundsBehavior: Flickable.StopAtBounds
				model: root.others

				delegate: Column {
					id: entry

					required property var modelData
					readonly property bool askingHere: root.asking === modelData

					width: ListView.view.width
					spacing: 6

					Connections {
						target: entry.modelData

						function onConnectionFailed(reason) {
							if (reason === ConnectionFailReason.NoSecrets && Net.takesPassword(entry.modelData)) {
								root.asking = entry.modelData;
								root.error = entry.modelData.known ? "The saved password didn't work." : "";
							} else {
								root.error = "Couldn't join " + entry.modelData.name + ".";
							}
						}
					}

					ListRow {
						width: parent.width
						glyph: root.strengthGlyph(entry.modelData)
						title: entry.modelData.name
						subtitle: entry.modelData.stateChanging ? "Connecting…" : entry.modelData.known ? "Saved" : ""
						trailing: Net.secured(entry.modelData) ? Glyphs.lock : ""
						chosen: entry.askingHere
						onClicked: root.join(entry.modelData)
					}

					// Its password, asked for in place
					Rectangle {
						visible: entry.askingHere
						width: parent.width
						height: passwordColumn.implicitHeight + 20
						radius: 12
						color: Theme.alpha(Theme.ink, 0.06)

						function join() {
							if (password.text.length < 8)
								return;
							root.error = "";
							entry.modelData.connectWithPsk(password.text);
							password.text = "";
							root.asking = null;
						}

						onVisibleChanged: if (visible)
							password.focusField()

						Column {
							id: passwordColumn

							x: 10
							y: 10
							width: parent.width - 20
							spacing: 8

							BarText {
								text: root.error || "Password for " + entry.modelData.name
								color: Theme.inkDim
								font.pixelSize: 12
							}

							Field {
								id: password

								width: parent.width
								password: true
								placeholder: "Password"
								onAccepted: parent.parent.join()
								Keys.onEscapePressed: root.asking = null
							}

							Row {
								anchors.right: parent.right
								spacing: 6

								PillButton {
									text: "Cancel"
									onClicked: root.asking = null
								}

								PillButton {
									primary: true
									text: "Join"
									enabled: password.text.length >= 8
									onClicked: passwordColumn.parent.join()
								}
							}
						}
					}
				}
			}

			BarText {
				visible: root.error !== "" && root.asking === null
				x: 2
				text: root.error
				color: Theme.inkDim
				font.pixelSize: 12
			}
		}
	}

	// Apart from the cards, as it leaves the page, and in line with their rows
	ListRow {
		x: 6
		width: parent.width - 12
		glyph: "⚙"
		title: "Network settings…"
		onClicked: {
			Panels.close();
			Desktop.launch(["nm-connection-editor"]);
		}
	}
}
