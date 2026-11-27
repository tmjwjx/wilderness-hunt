extends RefCounted

const STRIKE_TIMES := {&"sling": 0.29, &"dart": 0.20, &"spear": 0.27, &"axe": 0.32, &"hammer": 0.37, &"bramble": 0.31}
const HURT_TIME := 0.21
const LANDING_TIME := 0.11

var facing := 1.0
var gait := 0.0
var gait_phase := 0.0
var idle_time := 0.0
var attack_family: StringName
var attack_aim := Vector2.RIGHT
var attack_left := 0.0
var hurt_left := 0.0
var hurt_direction := Vector2.ZERO
var landing_foot := -1
var landing_left := 0.0
var _attack_length := 0.0
var _queued_length := 0.0


func reset() -> void:
	facing = 1.0
	gait = 0.0
	gait_phase = 0.0
	idle_time = 0.0
	attack_family = &""
	attack_aim = Vector2.RIGHT
	attack_left = 0.0
	hurt_left = 0.0
	hurt_direction = Vector2.ZERO
	landing_foot = -1
	landing_left = 0.0
	_attack_length = 0.0
	_queued_length = 0.0


func attack(family: StringName, aim: Vector2) -> void:
	var duration := float(STRIKE_TIMES.get(family, 0.0))
	if duration <= 0.0 or duration < _queued_length:
		return
	_queued_length = duration
	_attack_length = duration
	attack_family = family
	attack_aim = aim
	attack_left = duration
	if absf(aim.x) > 0.17:
		facing = signf(aim.x)


func hurt(direction := Vector2.ZERO) -> void:
	hurt_direction = direction.normalized() if not direction.is_zero_approx() else Vector2(-facing, -0.18).normalized()
	hurt_left = HURT_TIME


func tick(delta: float, travel: Vector2) -> void:
	if delta <= 0.0:
		return
	idle_time = fposmod(idle_time + delta, 1.8)
	var distance := travel.length()
	gait = move_toward(gait, clampf(distance / (delta * 178.0), 0.0, 1.0), 8.0 * delta)
	landing_foot = -1
	landing_left = maxf(0.0, landing_left - delta)
	var next_phase := gait_phase + distance * 0.075
	var contact := floori((next_phase + PI * 0.5) / PI)
	if gait > 0.24 and contact > floori((gait_phase + PI * 0.5) / PI):
		landing_foot = contact % 2
		landing_left = LANDING_TIME
	gait_phase = fposmod(next_phase, TAU)
	attack_left = maxf(0.0, attack_left - delta)
	hurt_left = maxf(0.0, hurt_left - delta)
	if attack_left <= 0.0 and absf(travel.x) > 0.035:
		facing = signf(travel.x)
	_queued_length = 0.0


func attack_amount() -> float:
	return smoothstep(0.0, 1.0, attack_left / _attack_length) if attack_left > 0.0 else 0.0


func hurt_amount() -> float:
	var remaining := hurt_left / HURT_TIME
	return remaining * remaining


func landing_amount() -> float:
	return smoothstep(0.0, 1.0, landing_left / LANDING_TIME)


func body_bob() -> float:
	var breath := sin(idle_time * TAU / 1.8) * 0.65
	return lerpf(breath, -absf(sin(gait_phase)) * 3.0, gait) + landing_amount() * 0.72


func step_offset(back_foot: bool) -> Vector2:
	var step_phase := gait_phase + (PI if back_foot else 0.0)
	return Vector2(sin(step_phase) * 5.8, -maxf(0.0, cos(step_phase)) * 4.6) * gait
