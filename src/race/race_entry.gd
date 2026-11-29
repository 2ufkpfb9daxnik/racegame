class_name RaceEntry
extends RefCounted

const PlayerBoat = preload("res://race/player_boat.gd")

var body: PlayerBoat
var racer_name: String = ""
var is_player: bool = false
var laps: int = 0
var cp_step: int = 0
var prev := Vector2.ZERO
var have_prev: bool = false
var lap_travel: float = 0.0
var lap_ready: bool = false
var was_inside: bool = false
var finished: bool = false
var place: int = 0
var start_dash: float = 0.0
var path_along: float = 0.0
