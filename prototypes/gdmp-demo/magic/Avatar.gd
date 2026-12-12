class_name MageAvatar
extends Node3D
## Player character that copies the player's pose (MediaPipe 33-point world pose).
## Built from simple limbs so every joint follows the camera exactly; a rigged model
## can replace it later by reading the same `MotionInput.pose_world`.

const HIP_HEIGHT := 1.0
const SMOOTH := 28.0
const LIMBS := [
	[11, 13, 0.07], [13, 15, 0.06], [12, 14, 0.07], [14, 16, 0.06],   # arms
	[23, 25, 0.09], [25, 27, 0.08], [24, 26, 0.09], [26, 28, 0.08],   # legs
	[11, 12, 0.07], [23, 24, 0.09],                                    # shoulder / hip line
]
const LEG_IDS := [25, 26, 27, 28]
const DEFAULT_LEGS := {
	25: Vector3(-0.11, -0.45, -0.03), 26: Vector3(0.11, -0.45, -0.03),
	27: Vector3(-0.12, -0.9, 0.02), 28: Vector3(0.12, -0.9, 0.02),
}

var input: MotionInput
var joints := PackedVector3Array()
var lift := 0.0
var _limbs: Array[MeshInstance3D] = []
var _torso: MeshInstance3D
var _head: Node3D
var _hands: Array[Node3D] = []  # [left(15), right(16)]

func _ready() -> void:
	joints.resize(33)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.16, 0.13, 0.22)
	cloth.rim_enabled = true
	cloth.rim = 0.6
	cloth.roughness = 0.9
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.42, 0.3, 0.6)
	trim.roughness = 0.6
	for l in LIMBS:
		var mi := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = l[2]
		c.height = 0.4
		mi.mesh = c
		mi.material_override = trim if l[0] in [11, 12, 13, 14] else cloth
		add_child(mi)
		_limbs.append(mi)
	_torso = MeshInstance3D.new()
	var tb := CylinderMesh.new()   # robe: wide at the bottom
	tb.top_radius = 0.15
	tb.bottom_radius = 0.3
	tb.height = 1.0
	_torso.mesh = tb
	_torso.material_override = cloth
	add_child(_torso)
	_head = Node3D.new()
	add_child(_head)
	var hood := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.0
	hm.bottom_radius = 0.16
	hm.height = 0.38
	hood.mesh = hm
	hood.material_override = trim
	hood.position = Vector3(0, 0.08, 0.02)
	_head.add_child(hood)
	var face := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.12
	fm.height = 0.24
	face.mesh = fm
	face.material_override = cloth
	_head.add_child(face)
	for i in 2:
		var hand := Node3D.new()
		var orb := MeshInstance3D.new()
		var om := SphereMesh.new()
		om.radius = 0.09
		om.height = 0.18
		orb.mesh = om
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.7, 0.85, 1.0)
		orb.material_override = m
		hand.add_child(orb)
		var l := OmniLight3D.new()
		l.light_color = Color(0.5, 0.7, 1.0)
		l.light_energy = 2.0
		l.omni_range = 2.5
		hand.add_child(l)
		add_child(hand)
		_hands.append(hand)

func _process(delta: float) -> void:
	if input == null or input.pose_world.size() != 33:
		return
	var k := clampf(delta * SMOOTH, 0.0, 1.0)
	for i in 33:
		var p: Vector3 = input.pose_world[i]
		if i in LEG_IDS and input.pose_vis.size() == 33 and input.pose_vis[i] < 0.5:
			p = DEFAULT_LEGS[i]   # legs off-camera (e.g. sitting): stand still
		joints[i] = joints[i].lerp(p + Vector3(0, HIP_HEIGHT, 0), k)
	# Keep feet on the ground.
	var lowest := minf(joints[27].y, joints[28].y)
	lift = 0.08 - lowest
	for i in LIMBS.size():
		_place(_limbs[i], joints[LIMBS[i][0]] + Vector3.UP * lift, joints[LIMBS[i][1]] + Vector3.UP * lift)
	var sh := (joints[11] + joints[12]) * 0.5 + Vector3.UP * lift
	var hp := (joints[23] + joints[24]) * 0.5 + Vector3.UP * lift
	_place(_torso, sh, hp - Vector3(0, 0.35, 0), true)
	_head.position = joints[0] + Vector3(0, 0.05, 0.03) + Vector3.UP * lift
	_hands[0].position = joints[15] + Vector3.UP * lift
	_hands[1].position = joints[16] + Vector3.UP * lift

## Stretch a vertical mesh between two points.
func _place(mi: MeshInstance3D, a: Vector3, b: Vector3, keep_height := false) -> void:
	var d := b - a
	var dl := d.length()
	if dl < 0.001:
		return
	var mid := (a + b) * 0.5
	var up := d / dl
	var side := up.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var fwd := side.cross(up).normalized()
	var s := dl / (1.0 if keep_height else 0.4)
	mi.transform = Transform3D(Basis(side, up * s, fwd), mid)

## World position of a hand (15 = left, 16 = right).
func hand_position(wrist: int) -> Vector3:
	return _hands[0 if wrist == 15 else 1].global_position

func chest_position() -> Vector3:
	return to_global((joints[11] + joints[12]) * 0.5 + Vector3.UP * lift)
