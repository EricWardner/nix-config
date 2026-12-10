pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// What only the compositor can say about a screen. The islands know the
// monitor they're on as Quickshell's ShellScreen, which any compositor has;
// this is where one is matched to Hyprland's monitor.
Singleton {
	// The screen the focus is on
	readonly property ShellScreen focusedScreen: {
		const name = Hyprland.focusedMonitor?.name ?? "";
		return Quickshell.screens.find(screen => screen.name === name) ?? null;
	}

	// No windows on the screen's workspace, so Sky shows there
	function workspaceEmpty(screen: ShellScreen): bool {
		const monitor = screen ? Hyprland.monitorFor(screen) : null;
		return monitor !== null && !Hyprland.toplevels.values.some(t => t.workspace === monitor.activeWorkspace);
	}

	// Some of what the islands read is only in the IPC objects, which
	// Quickshell fetches on request, not on Hyprland's events; they're
	// fetched here, once for every bar:
	// - a window's focus history and class (FocusedApp, WorkspaceButton),
	//   as the focus changes
	// - the special workspace a monitor shows (WorkspaceButton, FocusedApp,
	//   ShareFrame), which a toggle changes; opening one on another monitor
	//   moves it there without a moveworkspacev2, so its monitor (which bar
	//   lists it) needs the workspaces fetched too
	// Capture and Sharing fetch window places themselves, when they need them.
	Connections {
		target: Hyprland

		function onActiveToplevelChanged() {
			Hyprland.refreshToplevels();
		}

		function onRawEvent(event: HyprlandEvent) {
			if (event.name === "activespecial") {
				Hyprland.refreshMonitors();
				Hyprland.refreshWorkspaces();
			}
		}
	}
}
