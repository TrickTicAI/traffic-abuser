## The film fixture (run_film.gd) in World 2's look: dawn in the canyon
## (dry_run), its first theme, canyon_floor, a road at grade between walls.
extends RefCounted

const PATH := "res://tests/level/crossing/fixtures/run_film_dry.gd"
const FILM := preload("res://tests/level/crossing/fixtures/run_film.gd")

func define(b: LevelBuilder) -> void:
	FILM.new().define(b)
	b.level("fixture-cross-film-dry", "Crossing film, dawn").world(2, 1)
	b.look("dry_run")

static func make() -> LevelDef:
	return LevelBuilder.from_script(PATH)
