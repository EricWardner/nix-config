import QtQuick
import Quickshell.Services.Pipewire

// The output volume, from PipeWire, as an icon; a change pops up the centre
// island with the level. A left click opens the control centre's sound page,
// scrolling steps 5% up to 150%, a middle click mutes, a right click opens
// pavucontrol. No scroll-to-mute: crossing the bar with the wheel would flip
// it.
BarIcon {
	id: root

	readonly property PwNode sink: Pipewire.defaultAudioSink
	readonly property real volume: sink?.audio?.volume ?? 0
	readonly property bool muted: sink?.audio?.muted ?? true

	signal openSound

	glyphs: [Glyphs.speakerMute, Glyphs.speakerLow, Glyphs.speakerMedium, Glyphs.speakerHigh]
	fromLeft: true
	glyph: muted || volume === 0 ? Glyphs.speakerMute : volume < 0.34 ? Glyphs.speakerLow : volume < 0.67 ? Glyphs.speakerMedium : Glyphs.speakerHigh
	tint: muted ? Theme.dim : Theme.fg

	onClicked: mouse => {
		if (mouse.button === Qt.LeftButton)
			openSound();
		else if (mouse.button === Qt.MiddleButton)
			sink.audio.muted = !muted;
		else
			Desktop.launch(["pavucontrol"]);
	}
	onScrolled: wheel => {
		if (!sink?.audio)
			return;
		const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
		sink.audio.volume = Math.max(0, Math.min(1.5, volume + step));
	}

	// The sink's volume and mute are only kept up to date while tracked
	PwObjectTracker {
		objects: [root.sink]
	}
}
