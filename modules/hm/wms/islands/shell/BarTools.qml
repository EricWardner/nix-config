pragma Singleton

import QtQuick
import Quickshell

// What the status icons show that Quickshell has no service for, from
// bar-tools' watchers (pkgs/bar-tools): one process each, however many
// bars. Without bar-tools both stay empty, and each watcher tries again
// every 5 s.
Singleton {
	id: root

	// Each watcher's `class`: the mic is on, muted, ptt-muted (push-to-talk
	// armed) or ptt-active (talking); the webcam disconnected, muted, in-use
	// or available
	property string mic: ""
	property string webcam: ""
	// The key push-to-talk listens for (pttd), as the shell names it
	readonly property string pttKey: "Right Alt"

	Watcher {
		command: ["mic-watch"]
		onUpdate: state => root.mic = state.class
	}
	Watcher {
		command: ["webcam-watch"]
		onUpdate: state => root.webcam = state.class
	}
}
