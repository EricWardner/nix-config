pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// CPU, memory, temperature, the chip's power and the fan. The CPU and
// memory are read only while Sky or the control centre shows them, the
// temperature while the control centre does, and the power and fan while
// its battery page does.
Singleton {
	id: root

	readonly property bool onSky: Quickshell.screens.some(s => Compositor.workspaceEmpty(s))
	readonly property bool onControl: Panels.name === "control"
	readonly property bool onBatteryPage: onControl && Panels.page === "battery"

	property int cpu: 0 // % busy
	property int memory: 0 // % used
	property real temperature: 0 // °C
	property int cores: 1 // the CPUs /proc/stat counts, threads included
	// -1 until read, or with no sensor (Host)
	property real power: -1 // W
	property int fan: -1 // rpm

	property var lastCpu: null

	function readCpu() {
		stat.reload();
		// user nice system idle iowait irq softirq steal
		const lines = stat.text().split("\n");
		cores = Math.max(1, lines.filter(l => /^cpu\d/.test(l)).length);
		const ticks = lines[0].trim().split(/\s+/).slice(1, 9).map(Number);
		const idle = ticks[3] + ticks[4];
		const total = ticks.reduce((sum, t) => sum + t, 0);
		if (lastCpu && total > lastCpu.total)
			cpu = Math.round(100 * (1 - (idle - lastCpu.idle) / (total - lastCpu.total)));
		lastCpu = {
			idle,
			total
		};
	}

	function readMemory() {
		meminfo.reload();
		const kib = name => Number(meminfo.text().match(new RegExp("^" + name + ":\\s+(\\d+)", "m"))?.[1] ?? 0);
		const total = kib("MemTotal");
		if (total > 0)
			memory = Math.round(100 * (1 - kib("MemAvailable") / total));
	}

	// A sensor's number over `scale`, or -1 if it can't be read
	function readSensor(view: FileView, scale: real): real {
		view.reload();
		const text = view.text().trim();
		return text === "" || isNaN(Number(text)) ? -1 : Number(text) / scale;
	}

	// Each read waits for its reload (blockAllReads): text() straight after
	// reload() otherwise gives what the file held before
	FileView {
		id: stat

		path: "/proc/stat"
		blockAllReads: true
	}

	FileView {
		id: meminfo

		path: "/proc/meminfo"
		blockAllReads: true
	}

	FileView {
		id: thermal

		path: Host.temperatureFile
		blockAllReads: true
	}

	FileView {
		id: powerFile

		path: Host.powerFile
		blockAllReads: true
	}

	FileView {
		id: fanFile

		path: Host.fanFile
		blockAllReads: true
	}

	// Two samples a second apart give the first reading, then every 2 s
	Timer {
		interval: root.lastCpu ? 2000 : 1000
		repeat: true
		triggeredOnStart: true
		running: root.onSky || root.onControl
		onRunningChanged: if (!running)
			root.lastCpu = null
		onTriggered: root.readCpu()
	}

	Timer {
		interval: 5000
		repeat: true
		triggeredOnStart: true
		running: root.onSky || root.onControl
		onTriggered: root.readMemory()
	}

	Timer {
		interval: 10000
		repeat: true
		triggeredOnStart: true
		running: Host.temperatureFile !== "" && root.onControl
		onTriggered: root.temperature = root.readSensor(thermal, 1000)
	}

	Timer {
		interval: 2000
		repeat: true
		triggeredOnStart: true
		running: root.onBatteryPage && (Host.powerFile !== "" || Host.fanFile !== "")
		onTriggered: {
			if (Host.powerFile !== "")
				root.power = root.readSensor(powerFile, 1e6);
			if (Host.fanFile !== "")
				root.fan = Math.round(root.readSensor(fanFile, 1));
		}
	}
}
