class_name KeyboardSource
extends Node
## Fallback / test source. Mouse = right hand position.
##   F (hold)  = Closed_Fist (charge), release = Open_Palm (fire)
##   L         = Pointing_Up (lightning)
##   Space     = both hands Open_Palm (shield)
##   WASD      = body lean (move)
## With `autoplay` it runs a scripted sequence (used for headless renders).

@export var autoplay := false
var input: MotionInput
var _t := 0.0
var _open_t := 0.0
var _pose := PackedVector3Array()

const ARM_POSES := {
	# gesture: [elbow, wrist] for the +x (index 16) arm; mirrored for the other arm.
	"None": [Vector3(0.24, 0.22, 0.0), Vector3(0.26, -0.05, 0.0)],
	"Closed_Fist": [Vector3(0.26, 0.3, -0.12), Vector3(0.12, 0.42, -0.3)],
	"Open_Palm": [Vector3(0.2, 0.47, -0.3), Vector3(0.17, 0.5, -0.58)],
	"Pointing_Up": [Vector3(0.3, 0.76, -0.05), Vector3(0.28, 1.02, -0.05)],
}

func _ready() -> void:
	input.source_name = "keyboard (autoplay)" if autoplay else "keyboard / mouse"

func _process(delta: float) -> void:
	_t += delta
	var right := MagicHand.new("Right", "None", 1.0, Vector2(0.62, 0.55))
	right.wrist = 16
	var list := [right]
	if autoplay:
		_autoplay(right, list)
	else:
		var vp := get_viewport()
		right.palm = vp.get_mouse_position() / Vector2(vp.get_visible_rect().size)
		if Input.is_key_pressed(KEY_F):
			right.gesture = "Closed_Fist"
			_open_t = 0.4
		elif Input.is_key_pressed(KEY_L):
			right.gesture = "Pointing_Up"
		elif _open_t > 0.0:
			_open_t -= delta
			right.gesture = "Open_Palm"
		else:
			right.gesture = "None"
		if Input.is_key_pressed(KEY_SPACE):
			right.gesture = "Open_Palm"
			list.append(_left("Open_Palm", Vector2(1.0 - right.palm.x, right.palm.y)))
	input.push_hands(list)
	_push_pose(list, delta)
	var lean := Vector2.ZERO
	if autoplay:
		lean = Vector2(sin(_t * 0.7) * 0.6, 0.0)
	else:
		lean.x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		lean.y = float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	# Fake a body: shift the shoulder centre and scale the shoulder width.
	input.push_body(true, Vector2(0.5 + lean.x * 0.1, 0.5), 0.25 * (1.0 + lean.y * 0.25))

func _autoplay(right: MagicHand, list: Array) -> void:
	var t := fmod(_t, 9.0)
	right.palm = Vector2(0.62 + 0.05 * sin(_t * 2.0), 0.55)
	if t < 1.2:
		right.gesture = "Closed_Fist"          # charge
	elif t < 2.6:
		right.gesture = "Open_Palm"            # release -> fireball
	elif t < 3.0:
		right.gesture = "Pointing_Up"          # lightning
	elif t < 5.0:
		right.gesture = "None"
	elif t < 7.2:
		right.gesture = "Open_Palm"            # both palms -> shield
		right.palm = Vector2(0.65, 0.5)
		list.append(_left("Open_Palm", Vector2(0.35, 0.5)))
	else:
		right.gesture = "None"

func _left(g: String, palm: Vector2) -> MagicHand:
	var h := MagicHand.new("Left", g, 1.0, palm)
	h.wrist = 15
	return h

## Synthesises a MediaPipe-like world pose so the avatar can be tested without a camera.
func _push_pose(list: Array, delta: float) -> void:
	var target := PackedVector3Array()
	target.resize(33)
	target[0] = Vector3(0, 0.68, -0.06)
	for i in range(1, 11):
		target[i] = Vector3(0, 0.66, -0.04)
	target[11] = Vector3(-0.19, 0.5, 0)
	target[12] = Vector3(0.19, 0.5, 0)
	target[23] = Vector3(-0.1, 0, 0)
	target[24] = Vector3(0.1, 0, 0)
	target[25] = Vector3(-0.11, -0.45, -0.03)
	target[26] = Vector3(0.11, -0.45, -0.03)
	target[27] = Vector3(-0.12, -0.9, 0.02)
	target[28] = Vector3(0.12, -0.9, 0.02)
	var g15 := "None"
	var g16 := "None"
	for h in list:
		if h.wrist == 15:
			g15 = h.gesture
		else:
			g16 = h.gesture
	var a16: Array = ARM_POSES.get(g16, ARM_POSES["None"])
	var a15: Array = ARM_POSES.get(g15, ARM_POSES["None"])
	var m := Vector3(-1, 1, 1)
	target[14] = a16[0]
	target[16] = a16[1]
	target[13] = a15[0] * m
	target[15] = a15[1] * m
	for i in [17, 19, 21]:
		target[i] = target[15]
	for i in [18, 20, 22]:
		target[i] = target[16]
	for i in range(29, 33):
		target[i] = target[27] if i % 2 == 1 else target[28]
	if _pose.size() != 33:
		_pose = target
	var k := clampf(delta * 12.0, 0.0, 1.0)
	for i in 33:
		_pose[i] = _pose[i].lerp(target[i], k)
	var vis := PackedFloat32Array()
	vis.resize(33)
	vis.fill(1.0)
	input.push_pose(_pose, vis)
