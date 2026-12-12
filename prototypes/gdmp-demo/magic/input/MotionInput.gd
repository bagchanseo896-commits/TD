class_name MotionInput
extends Node
## Input abstraction layer. Game code only reads this node.
## Sources (GdmpSource, KeyboardSource, later a Web/JS MediaPipe source) push data in.
##   push_hands(list of MagicHand)   - hand gestures + palm positions
##   push_body(present, center, width) - shoulder midpoint (0..1, mirrored) + shoulder width
## Game reads: hands, move_vector() (x = strafe, y = forward), calibrate().

signal hands_changed(hands: Array)

const DEAD_ZONE := 0.05
const LEAN_GAIN := 5.0   # body shift (in shoulder widths) -> full strafe
const DEPTH_GAIN := 7.0  # relative size change -> full forward/back

var hands: Dictionary = {}
var source_name: String = "none"
var preview: Texture2D

## 33 MediaPipe pose points in avatar space: metres, hip-centred, x right, y up, -z forward.
var pose_world := PackedVector3Array()
## Visibility (0..1) per pose point.
var pose_vis := PackedFloat32Array()

var body_present := false
var body_center := Vector2(0.5, 0.5)
var body_width := 0.25
var neutral_center := Vector2(0.5, 0.5)
var neutral_width := 0.25
var calibrated := false
var _present_time := 0.0

func push_hands(list: Array) -> void:
	hands.clear()
	for h in list:
		hands[h.side] = h
	hands_changed.emit(list)

func push_body(present: bool, center: Vector2, width: float) -> void:
	body_present = present
	if present:
		body_center = center
		body_width = maxf(width, 0.01)

func push_pose(points: PackedVector3Array, vis: PackedFloat32Array) -> void:
	pose_world = points
	pose_vis = vis

func _process(delta: float) -> void:
	# Auto-calibrate: the first second the body is visible becomes "standing still".
	if body_present and not calibrated:
		_present_time += delta
		if _present_time > 0.6:
			calibrate()
	elif not body_present:
		_present_time = 0.0

## Use the current posture as the neutral (not moving) posture.
func calibrate() -> void:
	neutral_center = body_center
	neutral_width = body_width
	calibrated = true

## x: -1 left .. 1 right, y: -1 back .. 1 forward.
func move_vector() -> Vector2:
	if not (body_present and calibrated):
		return Vector2.ZERO
	var lean := (body_center.x - neutral_center.x) / neutral_width * LEAN_GAIN
	var depth := (body_width / neutral_width - 1.0) * DEPTH_GAIN
	return Vector2(_dz(lean), _dz(depth))

func _dz(v: float) -> float:
	if absf(v) < DEAD_ZONE:
		return 0.0
	return clampf((absf(v) - DEAD_ZONE) / (1.0 - DEAD_ZONE), 0.0, 1.0) * signf(v)

func get_hand(side: String) -> MagicHand:
	return hands.get(side)

func all_hands() -> Array:
	return hands.values()
