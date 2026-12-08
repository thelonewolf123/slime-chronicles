class_name SimClock
extends RefCounted

## Pure tick-driven clock for the simulation: converts ticks into in-world
## hours, days and seasons, with no dependence on engine time or frame rate.

const SEASONS: Array[String] = ["dry", "wet"]

var tick: int = 0
var ticks_per_day: int = 10800   ## 18 real minutes at 10 ticks/s
var start_hour: float = 9.0
var days_per_season: int = 6


func advance() -> void:
	tick += 1


## Hours since the clock's origin (not wrapped to a day).
func total_hours() -> float:
	return start_hour + float(tick) * 24.0 / float(ticks_per_day)


## Whole days elapsed since the clock's origin.
func day() -> int:
	return int(floor(total_hours() / 24.0))


## Hour of the current day in [0, 24).
func hour_f() -> float:
	return fposmod(total_hours(), 24.0)


## Whole hour of the current day.
func hour() -> int:
	return int(floor(hour_f()))


## Current season name.
func season() -> String:
	return SEASONS[(day() / days_per_season) % SEASONS.size()]


## Move the clock to hour h on the current day by shifting start_hour.
func set_hour(h: float) -> void:
	var offset: float = float(tick) * 24.0 / float(ticks_per_day)
	start_hour = float(day()) * 24.0 + fposmod(h, 24.0) - offset


func to_dict() -> Dictionary:
	return {
		"tick": tick,
		"ticks_per_day": ticks_per_day,
		"start_hour": start_hour,
		"days_per_season": days_per_season,
	}


static func from_dict(d: Dictionary) -> SimClock:
	var clock := SimClock.new()
	clock.tick = int(d.get("tick", 0))
	clock.ticks_per_day = int(d.get("ticks_per_day", 10800))
	clock.start_hour = float(d.get("start_hour", 9.0))
	clock.days_per_season = int(d.get("days_per_season", 6))
	return clock
