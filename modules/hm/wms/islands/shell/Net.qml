pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking

// Network and Bluetooth state for the status island and the control centre,
// from Quickshell's NetworkManager and BlueZ services
Singleton {
	id: root

	readonly property var devices: Array.from(Networking.devices.values)
	readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) ?? null
	readonly property var wired: devices.find(d => d.type === DeviceType.Wired && d.connected) ?? null
	readonly property var networks: wifi ? Array.from(wifi.networks.values) : []
	// The Wi-Fi network in use, if any
	readonly property var current: networks.find(n => n.connected) ?? null
	readonly property bool wifiOn: Networking.wifiEnabled
	// Online, but behind a login page or without a way out
	readonly property bool limited: portal || Networking.connectivity === NetworkConnectivity.Limited
	// Behind a login page (a captive portal), as at airports and hotels.
	// NetworkManager looks its check page up through the VPN's DNS, which a
	// portal blocks, so it only sees "no internet": on an open network that
	// counts as a portal too.
	readonly property bool portal: Networking.connectivity === NetworkConnectivity.Portal || (current !== null && !secured(current) && [NetworkConnectivity.Limited, NetworkConnectivity.None].includes(Networking.connectivity))

	// TiberiusNix's login window is the only way past the VPN exit node,
	// which carries nothing until the portal lets the tunnel through. Both
	// open NetworkManager's plain-HTTP check page, which the portal answers
	// with its login page.
	function signIn() {
		Desktop.launch(["sh", "-c", "command -v tiberius-portal-login >/dev/null && exec tiberius-portal-login || exec xdg-open http://nmcheck.gnome.org/check_network_status.txt"]);
		recheck.left = 36;
	}

	// Asks once per login page, as a notification whose click opens it. It's
	// transient (gone when its popup is, never in the history), and asking
	// ends with the login page.
	Process {
		running: root.portal
		command: ["notify-send", "--app-name=Wi-Fi", "--transient", "--expire-time=20000", "--action=default=Sign in", "--action=sign-in=Sign in", "--wait", "Sign in to " + (root.current?.name ?? "the network"), "It wants you to log in before it lets you online."]
		stdout: StdioCollector {
			onStreamFinished: if (text.trim() !== "")
				root.signIn()
		}
	}

	// NetworkManager looks again only every 5 minutes: for 3 minutes after
	// opening the login page, ask it every 5 seconds, so the bar clears soon
	// after signing in
	Timer {
		id: recheck

		property int left: 0

		interval: 5000
		repeat: true
		running: root.portal && left > 0
		onTriggered: {
			left--;
			Networking.checkConnectivity();
		}
	}

	readonly property var adapter: Bluetooth.defaultAdapter
	readonly property bool bluetoothOn: adapter?.enabled ?? false
	readonly property var bluetoothDevices: adapter ? Array.from(adapter.devices.values) : []
	readonly property var bluetoothConnected: bluetoothDevices.filter(d => d.connected)

	// 0 to 1
	function strength(network: var): real {
		return network?.signalStrength ?? 0;
	}

	function secured(network: var): bool {
		return network?.security !== WifiSecurityType.Open && network?.security !== WifiSecurityType.Owe;
	}

	// Takes a password (WPA/WPA2/WPA3 personal), which the network list can
	// ask for; enterprise networks need nm-connection-editor
	function takesPassword(network: var): bool {
		return [WifiSecurityType.Wpa2Psk, WifiSecurityType.WpaPsk, WifiSecurityType.Sae].includes(network?.security);
	}

	// Another device can join it with what this one knows
	function shareable(network: var): bool {
		return takesPassword(network) || !secured(network);
	}
}
