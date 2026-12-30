## What beat it is. The level's simulation clock owns the beat (design:
## "Shared rules for all worlds", Rhythm): this clock reads simulation seconds
## from `source` and turns them into beats and bars at the music's tempo. It
## never reads the audio clock or the wall clock, so it stops with a pause,
## stops while the runner is dead (the timer does), and jumps with a restart
## exactly as the simulation does; the music follows it, never the other way.
##
## A level asks: `Audio.shared().clock.beat()`, `.bar()`, `.beat_in_bar()`,
## `.phase()` (0..1 through the beat) or `.time_of_beat(n)` (simulation seconds).
class_name BeatClock
extends RefCounted

var bpm := 160.0
var beats_per_bar := 4
## Returns the simulation seconds the beat is counted from (0 = beat 0, a downbeat).
var source: Callable = Callable()

func _init(p_bpm := 160.0, p_beats_per_bar := 4) -> void:
	bpm = p_bpm
	beats_per_bar = p_beats_per_bar

func seconds() -> float:
	return float(source.call()) if source.is_valid() else 0.0

func beat_length() -> float:
	return 60.0 / bpm

func bar_length() -> float:
	return beat_length() * float(beats_per_bar)

## Beats since the clock's zero, with the fraction.
func beats() -> float:
	return seconds() / beat_length()

func beat() -> int:
	return floori(beats() + 1e-6)

func bar() -> int:
	return floori(beats() / float(beats_per_bar) + 1e-6)

## 0 on the downbeat.
func beat_in_bar() -> int:
	return posmod(beat(), beats_per_bar)

## How far through the current beat (0..1).
func phase() -> float:
	return beats() - floorf(beats() + 1e-6)

## Simulation seconds at which beat `n` falls.
func time_of_beat(n: int) -> float:
	return float(n) * beat_length()

func time_of_bar(n: int) -> float:
	return float(n) * bar_length()
