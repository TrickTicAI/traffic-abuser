#!/usr/bin/env bash
# Proves the audio path of tools/record.sh while the game itself is silent:
# records a throwaway Godot project that plays a 440 Hz tone, through the same
# record.sh, and checks the MP4 has an AAC track that is audible and as long as
# the video. (A silent run gets no audio track; record.sh reports that.)
#
#   tools/capture/audio-check.sh          # exits 0 when the check holds
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-audio-check.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
die() { echo "audio-check: FAIL: $*" >&2; exit 1; }

mkdir "$tmp/project"
cat >"$tmp/project/project.godot" <<'EOF'
config_version=5

[application]

config/name="TA audio check"
run/main_scene="res://main.tscn"
config/features=PackedStringArray("4.7", "Forward Plus")

[display]

window/size/viewport_width=1280
window/size/viewport_height=720
EOF
cat >"$tmp/project/main.tscn" <<'EOF'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tone.gd" id="1"]

[node name="Tone" type="Node3D"]
script = ExtResource("1")
EOF
cat >"$tmp/project/tone.gd" <<'EOF'
# A 440 Hz tone for --seconds=N game seconds, then quit.
extends Node3D

var _frames := 0
var _limit := 60

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			_limit = int(float(a.get_slice("=", 1)) * 30.0)
	var rate := 44100
	var data := PackedByteArray()
	data.resize(rate * 2)
	for i in rate:
		data.encode_s16(i * 2, int(sin(TAU * 440.0 * i / rate) * 12000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = rate
	var player := AudioStreamPlayer.new()
	player.stream = wav
	add_child(player)
	player.play()
	var cam := Camera3D.new()
	add_child(cam)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.5, 0.3)
	add_child(env)

func _process(_dt: float) -> void:
	_frames += 1
	if _frames >= _limit:
		get_tree().quit(0)
EOF

echo "audio-check: recording a 3 s tone through record.sh" >&2
TA_RECORD_PROJECT="$tmp/project" "$here/tools/record.sh" "$tmp/tone.mp4" --seconds=3
codec="$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of csv=p=0 "$tmp/tone.mp4")"
[ "$codec" = aac ] || die "the tone recording has no AAC track (got '${codec:-none}')"
adur="$(ffprobe -v error -select_streams a:0 -show_entries stream=duration -of csv=p=0 "$tmp/tone.mp4")"
awk -v d="$adur" 'BEGIN{exit !(d > 2.9 && d < 3.1)}' || die "the audio track lasts ${adur}s, expected 3s"
peak="$(ffmpeg -nostdin -hide_banner -i "$tmp/tone.mp4" -map 0:a:0 -af volumedetect -f null - 2>&1 \
  | sed -n 's/.*max_volume: \(-\?[0-9.]*\) dB.*/\1/p' | tail -1)"
[ -n "$peak" ] && awk -v p="$peak" 'BEGIN{exit !(p > -20)}' || die "the tone is not audible (peak '${peak:-none}' dB)"
echo "audio-check: ok: tone recording has AAC audio, ${adur}s, peak ${peak} dB" >&2
