pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The services the system runs on its own (modules.islands.systemJobs:
// updates, virus scans), from units-watch (pkgs/bar-tools), and what a
// scan's last run found, from the journal. A result that failed or found
// something stays shown until its panel is opened or it's right-clicked,
// across restarts.
Singleton {
	id: root

	// By unit, as units-watch gives them
	property var units: ({})
	// What each scan's last run found, by unit: {ended, lines}
	property var found: ({})
	// The `ended` of each unit's run that was looked at
	property var seen: ({})
	property real now: Date.now() / 1000

	// Each configured job with its unit's state and `outcome`: "running",
	// "failed", "found", "ok", "none" (no run since boot) or "missing"
	readonly property var jobs: (Host.config.systemJobs ?? []).map(job => {
		const unit = units[job.unit] ?? {};
		const merged = Object.assign({}, job, unit);
		merged.outcome = outcome(merged);
		merged.lines = merged.outcome === "found" && found[job.unit]?.ended === merged.ended ? found[job.unit].lines : null;
		return merged;
	})
	// For the bar: failures first, then findings, then what's been running
	// over 10 seconds (a quick check comes and goes unseen)
	readonly property var shown: [].concat(...["failed", "found", "running"].map(kind => jobs.filter(job => job.outcome === kind && (kind === "running" ? now - job.started >= 10 : seen[job.unit] !== job.ended))))

	function outcome(job: var): string {
		if (job.loaded !== true)
			return "missing";
		if (job.running)
			return "running";
		if (!job.ended)
			return "none";
		if (job.signal)
			return "failed";
		if (job.findings && job.code === job.findings.code)
			return "found";
		return job.code === 0 ? "ok" : "failed";
	}

	function markSeen(list: var) {
		const next = Object.assign({}, seen);
		for (const job of list)
			if (job.outcome !== "running")
				next[job.unit] = job.ended;
		seen = next;
		seenFile.setText(JSON.stringify(seen));
	}

	// The run's journal in a terminal, followed while it runs; for a scan
	// that found something, only the found lines (clamd logs thousands of
	// others)
	function showLog(job: var) {
		const since = job.started || job.last;
		const range = job.running ? ["--follow"] : job.ended ? ["--until", "@" + (job.ended + 1)] : [];
		const units = job.outcome === "found" ? job.findings.units : [job.unit];
		const grep = job.outcome === "found" ? ["--grep", job.findings.match] : [];
		Desktop.launch(["ghostty", "-e", "journalctl"].concat(...units.map(unit => ["--unit", unit]), since ? ["--since", "@" + since] : [], range, grep));
	}

	// The found lines, for the panel, grouped by what was found: a line
	// "<where>: <what>" (as clamd logs them), with the configured part cut
	// and the home folder as ~. [{what, where: [...]}], in the order found.
	function groups(job: var): var {
		const all = [];
		for (const line of job.lines ?? []) {
			const text = (job.findings.strip ? line.replace(new RegExp(job.findings.strip), "") : line).replace(Quickshell.env("HOME"), "~");
			const at = text.lastIndexOf(": ");
			const what = at < 0 ? "" : text.slice(at + 2);
			let group = all.find(group => group.what === what);
			if (!group) {
				group = {
					"what": what,
					"where": []
				};
				all.push(group);
			}
			group.where.push(at < 0 ? text : text.slice(0, at));
		}
		return all;
	}

	// "9:05 AM", "yesterday 9:05 AM", "tomorrow 4:30 AM", "Mon 1:45 AM", "Dec 2"
	function when(seconds: real): string {
		const date = new Date(seconds * 1000);
		const day = d => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
		const days = Math.round((day(date) - day(new Date())) / 86400000);
		const time = Qt.formatTime(date, "h:mm AP");
		if (days === 0)
			return time;
		if (days === -1)
			return "yesterday " + time;
		if (days === 1)
			return "tomorrow " + time;
		return Math.abs(days) < 7 ? Qt.formatDate(date, "ddd") + " " + time : Qt.formatDate(date, "MMM d");
	}

	Watcher {
		command: ["units-watch"].concat((Host.config.systemJobs ?? []).map(job => job.unit))
		running: (Host.config.systemJobs ?? []).length > 0
		onUpdate: state => root.units = state.units.reduce((all, unit) => Object.assign(all, {
			[unit.unit]: unit
		}), {})
	}

	Timer {
		interval: 1000
		repeat: true
		running: root.jobs.some(job => job.running)
		onTriggered: root.now = Date.now() / 1000
		onRunningChanged: root.now = Date.now() / 1000
	}

	FileView {
		id: seenFile

		path: Quickshell.statePath("system-jobs-seen.json")
		blockLoading: true
		printErrors: false
		onLoaded: {
			try {
				root.seen = JSON.parse(text());
			} catch (e) {}
		}
	}

	onJobsChanged: lookUp()

	// One scan's findings at a time, from its units' journal during the run
	function lookUp() {
		if (lookup.running)
			return;
		const job = jobs.find(job => job.outcome === "found" && found[job.unit]?.ended !== job.ended);
		if (!job)
			return;
		lookup.job = job;
		lookup.lines = [];
		lookup.command = ["journalctl", "--no-pager", "--quiet", "--output", "cat", "--since", "@" + job.started, "--until", "@" + (job.ended + 1), "--grep", job.findings.match].concat(...job.findings.units.map(unit => ["--unit", unit]));
		lookup.running = true;
	}

	Process {
		id: lookup

		property var job: null
		property var lines: []

		stdout: SplitParser {
			onRead: line => lookup.lines.push(line)
		}
		onExited: {
			root.found = Object.assign({}, root.found, {
				[job.unit]: {
					"ended": job.ended,
					"lines": lines
				}
			});
			root.lookUp();
		}
	}
}
