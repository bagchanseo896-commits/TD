# PROTOTYPE - NOT FOR PRODUCTION
## Cleave test: draw a line in the air with your fingers and everything it crosses is cut along it.
##   Both palms open (held)       : shield
##   One palm open (held)         : time slows right down (aim)
##   OK sign (thumb+index, held)  : while slowed, the pinch is a brush; draw any shape, curves included
##   Let the pinch go             : a blade of light runs along the drawn path and cuts everything it crosses
##   Fist, then push the arm out and open the hand : laser beam from that hand until the arm folds back
## Keyboard / mouse test: Space held = one palm, left mouse drag = draw, B held = both palms,
## L held = laser at the mouse, R = reset, C = cooldowns on/off (off while developing).
##
## One spell at a time: every frame the gesture is labelled (meteor > earth > blast > laser > shield > slow), the label must
## win 70% of the last 0.3 s, and the winner then owns casting until it is done; nothing else can start meanwhile, and
## after it there is a short rest. So a motion passing through another spell's pose on the way never casts that spell.
##
## The cut and its timing follow "the Cleave" in Small Magic v2.2.1 by Patch (MIT, see LICENSE-small-magic-MIT.txt):
## each cut is the flat sheet through the eye and two points of the drawn line, so what you draw across on screen is
## what is cut; the world all but stops while aiming. Here the stroke is cut segment by segment, so a curve cuts as a
## curve. Godot tools: Engine.time_scale, CSG intersection (slicing), RigidBody3D, Line2D, ImmediateMesh,
## GPUParticles3D, PhysicsDirectSpaceState3D (laser ray), Tween.
extends Node3D

const HandShape := preload("res://cleave/HandShape.gd")

# --- numbers from Small Magic 2.2.1 cleave.js (MIT) ---
const SLOW := 0.06          # time while aiming / drawing
const AFTER := 0.16         # time while the blade runs and just after
const HANG := 0.6           # real s the world stays slow after the blade has run
const BACK := 0.45          # real s to ease back to full speed
const WIDE := 14.0          # FOV opens by this while aiming (deg)
const PUNCH := 15.0         # FOV snaps narrower by this on the cut (deg)
const SEAM := 1.2           # how long the seam of light stays (game s)
const SHORTEST := 0.12      # shortest stroke (path length) that cuts, fraction of screen width
const REACH := 95.0         # how far a cut reaches (m)
const LAY := 6.0            # the 3D seam is laid this far before the eye (m)
# --- ours: steadiness (stops shield / cuts going off by themselves) ---
const SHAPE_HOLD := 0.1     # a hand shape must last this long (real s) before it counts
const PINCH_HOLD := 0.07    # a pinch must be seen this long before drawing starts
const POINT_HOLD := 0.16    # a pointing finger held this long slows time
const SHIELD_ON := 0.2      # both palms held this long (after the vote) -> shield
const SHIELD_OFF := 0.4     # ...and it drops after this long without
const AIM_ON := 0.15        # one palm held this long (after the vote) -> time slows
const AIM_LINGER := 1.0     # real s with no point / pinch before aiming ends
const DRAW_GRACE := 0.05    # the pinch (already confirmed let go over 0.2 s) ends the stroke this much later
const DRAW_GONE := 1.0      # ...but a hand lost from view mid-stroke (a quick hand blurs) is waited for this long
const ROOM_W := 3.4         # the hand's working box, in shoulder widths (bigger = the line moves less for a hand move)
const ROOM_H := 2.5
const BRUSH_SMOOTH := 18.0  # brush smoothing (higher = snappier)
const FLASH_T := 0.08       # white flash before the blade runs (real s)
# --- laser ---
const FIST_HOLD := 0.3      # fist held this long arms the laser
const ARMED_FOR := 1.0      # real s after the fist opens that it stays armed
const ARM_OUT := 135.0      # elbow angle (deg) = arm extended
const ARM_IN := 100.0       # elbow angle (deg) = arm folded
const SIZE_OUT := 1.1       # or: palm this much bigger than when the fist was made = arm out
const SIZE_IN := 0.92       # ...back under this = arm folded
const LASER_EASY := 0.6     # (keyboard / old path)
# --- one hand, shape and height (Small Magic style) ---
const UP_H := 0.6           # palm height (0 shoulders, 1 nose) over this = held up by the face
const LOW_H := 0.25         # ...under this = by the chest
const STILL := 2.5          # shoulder widths a second: under this the hand is held, not passing
const THROW_FAST := 3.0     # ...over this it is thrown
const GROWN := 1.18         # the hand this much bigger than it was held = pushed out at the camera
const LASER_RANGE := 60.0
const LASER_BURN := 0.45    # game s a thing stays in the beam before it is cut through
const BEAM_COOL := 0.8      # real s after a beam ends in which nothing else can start (stops the arm folding back from slashing)
const FIST_PALM := 0.5      # a palm opened within this long of a fist is beam intent, never slow time
const CHARGE_FULL := 1.0    # real s of fist for a full charge
# --- cooldowns (real s), one table: when each skill can be used again ---
const COOLDOWN := {
	"shield": 3.0,   # after the shield drops
	"slow": 2.5,     # after slow time ends (a slash ends it too)
	"slash": 1.5,    # after a slash
	"laser": 5.0,    # after the beam stops
	"earth": 6.0,    # rock pillars
	"blast": 8.0,    # compression blast
	"meteor": 60.0,  # the ultimate
	"bind": 7.0,     # bind
	"ult": 90.0,     # the sword from the sky
	"punch": 6.0,    # after the last of the four punches
}
const SKILL_NAMES := {"shield": "방패", "slow": "슬로모션", "slash": "참격", "laser": "레이저", "earth": "바위기둥", "blast": "폭발", "meteor": "메테오", "bind": "속박", "ult": "필살기", "punch": "권격"}
# --- big two-handed spells ---
const RAISE_HOLD := 0.2     # both fists over the head this long readies the pillars
const SLAM_WINDOW := 0.8    # ...then both must come down within this
const HEAD_H := 0.9         # palm height over this = over the head (both fists here = rock pillars, never the laser)
const BLAST_MAX := 1.5      # real s of clasp for a full blast
const CLASP_GRACE := 1.5    # interlocked fingers often lose a hand: keep the clasp this long
# --- meteor: every condition here, to change easily. Three steps, none skipped: ---
const METEOR_PALM_H := 0.9    # 1) an open palm held this high (0 shoulders, 1 nose) ...
const METEOR_PALM_T := 0.2    #    ...this long
const METEOR_GRAB_T := 1.6    # 2) then a fist made within this long, still up there: the star is caught
const METEOR_HOLD := 0.15     #    (the caught fist held this long locks the meteor in the sky)
const METEOR_WINDOW := 3.0    # 3) then the fist brought down within this ...
const METEOR_DOWN_FALL := 1.3 #    ...falling this fast (shoulder widths a second) ...
const METEOR_DOWN_H := 0.35    #    ...or dropped below this height
# --- bind: arms crossed in an X in front of the chest / face, then flung apart ---
const BIND_HOLD := 0.3        # the X held this long readies it
const BIND_WINDOW := 1.5      # ...then the arms spread within this
const BIND_SPREAD := 1.6      # spread = wrists this many shoulder widths apart
const BIND_TIME := 4.0        # real s things stay bound
# --- the ultimate (sword from the sky): four steps in order, each within ULT_STEP of the last, all within ULT_TOTAL ---
# --- laser (ki beam): palms together gather; both hands made into a ring fire from its middle ---
const KI_FULL := 1.0          # real s of palms together for a full charge
const KI_MIN := 0.3           # the ring fires only with at least this much gathered ...
const KI_WINDOW := 2.0        # ...and within this long of the palms parting
const RING_SLACK := 0.4       # the beam stops this long after the ring is broken
# --- punches: both fists clenched below the head gather; each fist thrust out fires one, PUNCH_SHOTS in all ---
const PUNCH_HOLD := 0.25      # both fists seen this long counts (raising them for the pillars passes quicker)
const PUNCH_GATHER := 0.6     # ...then held this long the power is in them
const PUNCH_SHOTS := 4
const PUNCH_GROW := 1.08      # a thrust: the fist this much bigger than it was held (it came at the camera) ...
const PUNCH_FAST := 2.0       # ...or moving this fast (shoulder widths a second)
const PUNCH_IDLE := 6.0       # the shots left are lost after this long without a punch
const PUNCH_SPEED := 38.0     # m/s
const ULT_PRAY_T := 0.3       # 1) palms together in front of the chest, held this long
const ULT_TRI_T := 0.25       # 2) thumb tips together and first-finger tips together (a triangle), held this long
const ULT_UP_T := 0.2         # 3) the triangle raised over the head, held this long
const ULT_STEP := 2.0         # 4) then brought down at once. Each step must come within this of the last ...
const ULT_TOTAL := 6.0        # ...and all of it within this, or it starts again
const ULT_TOUCH := 1.1        # palms this many palm lengths apart count as together
const ULT_TIP := 0.8          # thumb tips / first-finger tips this close make the ring ...
const ULT_HOLE := 0.45        # ...with at least this gap between the two pairs (the hole in it)
# --- one spell at a time ---
const VOTE_WINDOW := 0.3    # real s of gesture labels that are voted on
const VOTE_SHARE := 0.7     # a gesture must have this share of the window to start its spell
const LOSE := 0.6           # the owning spell is let go after this long with nothing of it going on (a glitch is shorter)
const REST := 0.3           # after a spell is let go, nothing starts for this long
const SPELL_COLOR := {
	"shield": Color(0.35, 0.7, 1.0), "slow": Color(0.7, 0.45, 1.0), "slash": Color(1.0, 0.95, 0.8),
	"laser": Color(1.0, 0.3, 0.35), "earth": Color(0.8, 0.6, 0.35), "blast": Color(0.45, 0.9, 1.0), "meteor": Color(1.0, 0.55, 0.15),
	"bind": Color(0.55, 1.0, 0.7), "ult": Color(1.0, 0.9, 0.55), "punch": Color(1.0, 0.78, 0.3),
}
const SPELL_ORDER := ["slow"]   # the slash only (its page is "slow": three fingers slow time, then the cut). More can be added here.
const SPELL_MOVE := {"shield": "🖐🖐\n양손 펴기", "slow": "✌+엄지\n세 손가락", "slash": "☝ 검지로 긋고\n→ 손 펴기", "laser": "🙏 합장\n→ 양손 동그라미", "punch": "✊✊ 꽉 쥐기\n→ 내지르기 x4",
	"blast": "✊ 가슴 앞\n→ 펴기", "meteor": "🖐→✊ 머리 위\n→ 내리찍기", "earth": "✊✊ 위로\n→ 내리기", "bind": "🙅 팔 X자\n→ 벌리기", "ult": "🙏→🔺→⬆\n→ 내리기"}
const SHAPE_ICON := {"open": "🖐", "fist": "✊", "pinch": "👌", "point": "☝", "two": "✌", "three": "🤟"}
const SpellBar := preload("res://cleave/SpellBar.gd")
const Runes := preload("res://cleave/Runes.gd")
const Arena := preload("res://cleave/Arena.gd")
const WizardScript := preload("res://cleave/Mage.gd")
## Third person: the camera over the mage's left shoulder; moving by leaning the upper body (works seated) or WASD.
const CAM_OFF := Vector3(-0.75, 1.95, 2.7)
const CAM_LOOK := Vector3(-0.5, 1.55, -10.0)
const MOVE_SPEED := 7.0         # m/s at a full lean
const TURN_SPEED := 3.0         # rad/s at a full shoulder turn
const ARENA_MIN := Vector2(-11.0, -16.0)
const ARENA_MAX := Vector2(11.0, 9.0)
const LOG_PATH := "user://cast_log.txt"
## Short moves under each medallion (one line, so they never run into each other).
const SPELL_SHORT := {"shield": "양손 펴기", "slow": "세 손가락", "slash": "긋고→펴기", "laser": "합장→동그라미",
	"punch": "주먹→내지르기", "meteor": "별잡기→내리기", "earth": "주먹위→내리기", "bind": "X자→벌리기",
	"blast": "", "ult": ""}
const FIRE_SHADER := preload("res://cleave/fx/spatial_fx_fire.gdshader")
const LAVA_SHADER := preload("res://cleave/fx/spatial_fx_lava_rock.gdshader")
const STAR_SKY := Vector3(3.0, 15.0, -32.0)   # the star that answers the raised palm
const GOLD := Color(0.82, 0.72, 0.52)    # muted gold (lines, accents)
const IVORY := Color(0.93, 0.9, 0.84)  # text
const PLATE := Color(0.035, 0.032, 0.04, 0.5)   # the one plate colour: near black, half see-through
const SPELL_ICON := {"shield": "🛡", "slow": "⚔", "slash": "⚔", "laser": "🔴", "earth": "⛰", "blast": "💥", "meteor": "☄", "bind": "⛓", "ult": "🗡", "punch": "👊"}
const SPELL_LONG := {"shield": "방패", "slow": "참격", "slash": "참격", "laser": "레이저", "earth": "바위 기둥", "blast": "중력 구체", "meteor": "메테오", "bind": "속박", "ult": "천공의 검", "punch": "권격"}
# --- ours ---
const BASE_FOV := 70.0
const MAX_PIECES := 420
var house_cuts := 0          # houses of the town cut through
var house_stroke := -1
var house_in_stroke := 0
const BRUSH_GAIN := 1.35    # hand moves less than the screen: stretch it out from the middle

enum State { IDLE, AIM, DRAW, CUT }

var state := State.IDLE
var cam: Camera3D
var cam_src: Node
var cam_hands: Array = []
var cam_arms: Array = []
var trk := {}                 # side -> per-hand tracking (see _track)
var stroke := PackedVector2Array()   # screen px
var drawer := ""              # which hand is drawing
var draw_lost := 0.0
var brush := Vector2.ZERO
var brush_on := false
var shield_t := 0.0
var shield_off_t := 0.0
var aim_t := 0.0
var aim_idle := 0.0
var cut_t := 0.0              # real s since the pinch was let go
var cut_path := PackedVector2Array()
var cut_len := 0.0
var cut_head := 0.0           # how far along the path the blade is (px)
var cut_seg := 0                # next segment to cut
var sweep_time := 0.4
var after_t := -1.0
var stroke_no := 0
var fov := BASE_FOV
var fov_target := BASE_FOV
var shake := 0.0
var shield: MeshInstance3D
var shield_on := false
var seam_mat: StandardMaterial3D
var cut_face_mat: StandardMaterial3D
var last_us := 0
var cuts := 0
var autoplay := false
var key_charge := 0.0
var auto_t := 0.0
# laser
var laser_on := false
var laser_side := ""
var laser_at := Vector2.ZERO
var laser_root: Node3D
var laser_core: MeshInstance3D
var laser_glow: MeshInstance3D
var sm_beam: MeshInstance3D   # Small Magic by Patch (MIT): the streaming ribbon beam
var laser_sparks: GPUParticles3D
var laser_light: OmniLight3D
var laser_hits := 0
var laser_cool := 0.0         # real s left of the after-beam lockout
var cd := {"shield": 0.0, "slow": 0.0, "slash": 0.0, "laser": 0.0, "earth": 0.0, "blast": 0.0, "meteor": 0.0, "bind": 0.0, "ult": 0.0, "punch": 0.0}
var ki := 0.0                  # gathered by palms together, 0..1
var ki_at := Vector2.ZERO
var ki_window := 0.0
var ring_beam := false
var ring_slack := 0.0
var ring_t := 0.0
var fists2_t := 0.0
var punch_gather := 0.0
var punch_shots := 0
var punch_idle := 0.0
var punch_fired := 0
var punch_open_t := 0.0
var punch_glows: Array = []
var punches_live: Array = []
var key_j_was := false
var ult_stage := 0             # steps done (0..3); the fourth casts
var ult_hold := 0.0
var ult_step_t := 0.0
var ult_total := 0.0
var ult_row: HBoxContainer
var ult_labels: Array = []
var ult_sword: Node3D
var ult_shaft: MeshInstance3D
var ult_sky_rune: Node3D
var ult_target := Vector3.ZERO
var ult_falling := false
var ult_flash := 0.0           # real s the fourth step's icon stays lit after the cast
var key_ult := 0.0
var bind_t := 0.0
var bind_window := 0.0
var bind_after := 0.0          # real s after a bind in which the open hands do not raise the shield
var bound: Array = []          # [{body, fx, rune, until, frozen, floating}]
var cd_labels := {}
var hint_t := 0.0
var charge := 0.0             # 0..1 shown charge (fades out when the fist opens without a beam)
var charge_at := Vector2.ZERO
var laser_power := 1.0
var charge_root: Node3D
var charge_orb: MeshInstance3D
var charge_ring: MeshInstance3D
var charge_light: OmniLight3D
var charge_suck: GPUParticles3D
var env: Environment
var cam_body := {}
var big_busy := false         # a two-handed spell is being made: nothing else starts
var raise_t := 0.0
var slam_window := 0.0
var blast_charge := 0.0
var clasp_lost := 0.0
var clasp_was := false
var clasp_at := Vector2.ZERO
var blast_orb: MeshInstance3D
var blast_suck: GPUParticles3D
var meteor_t := 0.0
var meteor_window := 0.0
var meteor_glow: MeshInstance3D
var earth_aim := Vector2(-1, -1)   # where the two fingers point (screen px); -1 = ahead
var earth_mark: MeshInstance3D
var dev_mode := true          # cooldowns off while developing (C toggles)
var votes: Array = []         # [real time, label]
var vote_clock := 0.0
var caster := ""               # the spell that owns casting now ("" = none)
var owner_idle := 0.0
var rest_t := 0.0
var lead := ""                # the leading gesture in the vote, and its share
var lead_share := 0.0
var casts := {}
var gauge_box: PanelContainer
var gauge_label: Label
var gauge_bar: ProgressBar
var dbg: Label
var skel: Control
var burst: ColorRect
var cd_bar: HBoxContainer

# UI
var line_glow: Line2D
var line_core: Line2D
var line_hot: Line2D
var brush_dot: Polygon2D
var tint: ColorRect
var flash: ColorRect
var hud: Label
var big: Label
var preview_rect: TextureRect
var room_c := Vector2(0.5, 0.5)
var room_size := Vector2.ZERO   # zero until the body is seen: then the hand's box about the chest
var stroke_times := PackedFloat64Array()
var stroke_gaps := PackedFloat64Array()
var hands_fresh := false
var cam_dt := 0.0
var hand_no := 0
# effects shared by every spell (after Small Magic's beat: stop, ink, white, punch, kick)
var kicks: Array = []         # [power, real age]
var hitstop := 0.0            # real s the world stays all but stopped
var ink := 0.0                # real s of the dark frame left
var white := 0.0              # white-out, fading fast
var dark := 0.0               # how dark the day is made by a spell gathering
var shake_clock := 0.0
var shake_off := Vector2.ZERO
var last_rdt := 0.016
var ink_rect: ColorRect
var prompt: Label
var ui_preview := "--uipreview" in OS.get_cmdline_user_args()   # the webcam's UI, without the webcam (to look at)
var spell_bar: Control
var help: Label
var help_t := 0.0
var show_dbg := false
var cam_big := true             # Tab: the camera picture big (40% of the height) or small (25%)
var vote_text := ""            # every gesture's share of the vote, for the I panel
var cam_frame: Panel
var blast_rune: Node3D
var meteor_rune: Node3D
var meteor_falling := false
var earth_runes: Array = []
var earth_spots: Array = []
var slab_pool: Array = []
var laser_muzzle: MeshInstance3D
var sky_mat: ShaderMaterial
var shot_i := -1
var player_pos := Vector3(0.75, 0.0, 4.3)
var player_yaw := 0.0
var move_in := Vector2.ZERO      # eased walk: x to the side, y forward
var turn_in := 0.0
var lean0 := {}                  # the neutral seated/standing pose, taken at the start (N takes it again)
var lean_cal := 0.0
var aim_screen := Vector2(-1, -1) # the aim mark: hands steer it round the middle of the view; it holds on a target near it
var lock_body: Node3D
var lock_scan := 0.0
var aim_ui: Control
var aim_anchor := Vector2(-1, -1) # where the three fingers were when the line may begin
var last_info := ""
var log_on := false
var bind_torus: TorusMesh
var cast_zoom := 0.0      # 1 the moment a spell goes, easing back to 0: the camera leans in on the mage
var cam_off_s := Vector3.ZERO
var atmos: Array = []     # dust motes, ground mist, moon shafts (quality hides them)
## Graphics quality (K cycles): 2 high, 1 medium, 0 low. Drops by itself if the frame rate stays under 55.
var quality := 2
var q_fps_t := 0.0
var q_frames := 0
var q_low_s := 0
## The optical impact pass: a ring of bent light (shockwave) with split colour at its edge, over the whole screen.
var cut_rect: ColorRect       # Small Magic's Cleave instant (post_fx_cut_instant)
var cut_mat: ShaderMaterial
var cut_ring: Control
var cutfx_t := 9.0
var shock_rect: ColorRect
var shock_mat: ShaderMaterial
var shock_t := 9.0
var shock_at := Vector2(0.5, 0.5)
var shock_power := 0.0
var beam_helix: MeshInstance3D
## The spellbook: the spell on the open page is loaded, and with the webcam only it can be cast. The left hand swept
## quickly across (alone: the other hand still) turns the page: toward the left the next, toward the right back.
const BOOK := ["slow"]
## Flight (Iron Man style): open palms pushed down by the sides are thrusters. Both hands low: fly forward and a
## little up; both spread wide: straight up; both pushed toward the camera: back; one hand alone: slide and turn away
## from it. Let go and the mage drifts on, slowing, and settles to the ground.
const THRUST_H := -0.55     # palm height (0 shoulders, 1 nose) under this, open = a thruster
const THRUST_HOLD := 0.2
const FLY_ACCEL := 16.0
const FLY_MAX := 10.0
const WALK_MAX := 6.5            # m/s at a full lean (a brisk run: slow walking was tiresome)
var laser_cam_k := 0.0
const GRAVITY := 7.0
const FLY_CEIL := 40.0   # high enough to look down on the town
var vel := Vector3.ZERO
var thrust_t := 0.0
var thrust_vec := Vector3.ZERO   # this frame: x right, y up, z forward, in the mage's own frame (0..1 each)
var thrust_hands := [0.0, 0.0]   # how hard each hand is pushing (for the flames)
const FLIP_SPEED := 0.9   # screen widths a second the sweep must reach ...
const FLIP_DIST := 0.15   # ...and this far it must go
var book_page := 0
var flip_acc := 0.0
var flip_prev := Vector2(-1, -1)
var other_prev := Vector2(-1, -1)
var flip_cd := 0.0
var flip_lock := 0.0
const BIND_MAX := 24
var perf_t := 0.0
var perf_n := 0
var perf_worst := 0.0
var floor_rune: Node3D
var wizard: Node3D
const Sigils := preload("res://cleave/Sigils.gd")
const Village := preload("res://cleave/Village.gd")
var village: Village        # the town round the arena: to fly over and break (Village.gd)
var test_cam := Transform3D()   # --villagetest: the eye put somewhere by hand
var test_hold := false
var test_pos := Vector3.ZERO
var test_yaw := 0.0
var star_node: MeshInstance3D
var star_light: OmniLight3D
var star_sparks: GPUParticles3D
var star_thread: MeshInstance3D
var star_rune: Node3D
var star_pos := STAR_SKY  # (start)
var star_scale := 0.022
var star_hand := Vector2(-1, -1)
var star_flying := false
var star_away := 0.0
var star_mode := "sky"
var laser_runes: Array = []
var ki_rune: Node3D
var fist_runes: Array = []

func _ready() -> void:
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	_build_world()
	_build_laser()
	_build_charge()
	_build_big()
	_build_ui()
	_build_sigil_ui()
	_build_walk_hud()   # (the left-hand joystick is drawn here now)
	if "--joytest" in OS.get_cmdline_user_args():
		_joy_test.call_deferred()
	pass   # (the sky sword is gone)
	if ClassDB.class_exists("MediaPipeHandLandmarker") and not autoplay and not "--keyboard" in OS.get_cmdline_user_args():
		cam_src = load("res://cleave/HandCam.gd").new()
		add_child(cam_src)
		cam_src.hands_updated.connect(func(h):
			cam_hands = h
			hands_fresh = true)
		cam_src.arms_updated.connect(func(a): cam_arms = a)
		cam_src.body_updated.connect(func(b): cam_body = b)
	wizard = WizardScript.new()
	add_child(wizard)
	wizard.setup(cam)
	_show_page(0.0)
	_place_cam()
	_prewarm()
	_lights_off_town.call_deferred()
	if "--perf" in OS.get_cmdline_user_args() and autoplay:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	log_on = cam_src != null or "--castlog" in OS.get_cmdline_user_args()
	if log_on:
		_log("=== 시작 %s ===" % Time.get_datetime_string_from_system())
		print("CAST_LOG ", ProjectSettings.globalize_path(LOG_PATH))
	last_us = Time.get_ticks_usec()

const FXK := 2.3   # effects held in the hands are this much bigger than when they were drawn by the eye

## The camera over the mage's shoulder, and the mage where the player stands.
func _place_cam() -> void:
	var tf := Transform3D(Basis(Vector3.UP, player_yaw), player_pos)
	var dt := get_process_delta_time() / maxf(Engine.time_scale, 0.05)
	cast_zoom = move_toward(cast_zoom, 0.0, dt * 1.6)
	var push := ease(cast_zoom, 0.4)
	var sp := clampf(vel.length() / FLY_MAX, 0.0, 1.0)
	var want := CAM_OFF.lerp(Vector3(-0.6, 1.75, 1.9), push) * (1.0 + 0.3 * sp)
	laser_cam_k = move_toward(laser_cam_k, 1.0 if laser_on else 0.0, dt * 2.5)
	want += Vector3(2.4, 0.3, -0.4) * ease(laser_cam_k, -2.0)   # while the beam runs the camera steps aside, so it is seen side-on
	cam_off_s = want if cam_off_s == Vector3.ZERO else cam_off_s.lerp(want, clampf(dt * 8.0, 0.0, 1.0))
	cam.global_position = tf * cam_off_s
	cam.look_at(tf * CAM_LOOK, Vector3.UP)
	if test_cam != Transform3D():
		cam.global_transform = test_cam
	if wizard != null:
		wizard.global_transform = Transform3D(Basis(Vector3.UP, face_yaw), player_pos)

func _dead(v: float, dz: float, full: float) -> float:
	return signf(v) * clampf((absf(v) - dz) / (full - dz), 0.0, 1.0)

## The upper body's lean from the webcam (x side, y forward, z turn; each -1..1), against the neutral pose taken
## over the first 1.5 s (seated or standing). Forward/back is read from how wide the shoulders look (leaning in
## brings them closer); side from where they are; the turn from one shoulder being further back than the other.
func _body_lean(rdt: float) -> Vector3:
	var b := cam_body
	if not b.get("ok", false) or not b.has("mid_x"):
		return Vector3.ZERO
	var sw: float = maxf(b["shoulder_w"], 0.05)
	if lean0.is_empty():
		lean0 = {"sw": sw, "x": b["mid_x"], "turn": b["turn"]}
		lean_cal = 1.5
	if lean_cal > 0.0:
		lean0["sw"] = lerpf(lean0["sw"], sw, 0.1)
		lean0["x"] = lerpf(lean0["x"], b["mid_x"], 0.1)
		lean0["turn"] = lerpf(lean0["turn"], b["turn"], 0.1)
		lean_cal -= rdt
		if lean_cal <= 0.0:
			_say("자세 기준 저장! 어깨를 앞뒤·옆으로 옮기면 걷고, 돌리면 돌아요", Color(0.8, 0.9, 1.0))
		return Vector3.ZERO
	var f := _dead(sw / lean0["sw"] - 1.0, 0.04, 0.16)
	var x := _dead((b["mid_x"] - lean0["x"]) / lean0["sw"], 0.12, 0.45)
	var r := -_dead(b["turn"] - lean0["turn"], 0.035, 0.13)
	return Vector3(x, f, r)

## Whether a hand is held up (casting): the body's lean then does not walk.
func _hands_up() -> bool:
	for h in cam_hands:
		var k: String = h.get("key", "")
		if trk.has(k) and trk[k]["hgt"] > LOW_H:
			return true
	return false

## What the hands say about flight, into thrust_vec (with the webcam).
func _thrust_input(rdt: float) -> void:
	thrust_vec = Vector3.ZERO
	thrust_hands = [0.0, 0.0]
	var vp := get_viewport().get_visible_rect().size
	var hs := []
	for h in cam_hands:
		var k: String = h.get("key", "")
		if trk.has(k) and trk[k].get("thrust", false):
			hs.append(trk[k])
	thrust_t = thrust_t + rdt if not hs.is_empty() else 0.0
	if thrust_t < THRUST_HOLD:
		return
	var sw := _body_unit()
	var push := 0.0
	var low := 0.0
	for t in hs:
		push += t["size"] / maxf(t.get("tbase", t["size"]), 0.001)
		low += clampf((THRUST_H - t["hgt"]) / 1.2, 0.0, 1.0)
		thrust_hands[0 if (t["at"] as Vector2).x < vp.x * 0.5 else 1] = 1.0
	push /= hs.size()
	var k := 0.7 + 0.5 * low / hs.size()   # lower = harder
	if hs.size() >= 2:
		var spread := absf((hs[0]["img_palm"] as Vector2).x - (hs[1]["img_palm"] as Vector2).x) / sw
		if push > 1.18:
			thrust_vec = Vector3(0, 0.25, -1.0) * k        # both pushed at the camera: back
		elif spread > 2.4:
			thrust_vec = Vector3(0, 1.0, 0.15) * k         # spread wide: up
		else:
			thrust_vec = Vector3(0, 0.45, 1.0) * k         # down by the sides: forward and up a little
	else:
		var side := -1.0 if thrust_hands[0] > 0.0 else 1.0   # pushed by the left hand: away to the right
		thrust_vec = Vector3(-side * 0.8, 0.35, 0.3) * k
	if hs.size() == 1:
		turn_in = lerpf(turn_in, (1.0 if thrust_hands[1] > 0.0 else -1.0) * 0.6, clampf(rdt * 6.0, 0.0, 1.0))

func _step_move(rdt: float) -> void:
	var thr := Vector3.ZERO
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		thr.z += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		thr.z -= 1.0
	if Input.is_physical_key_pressed(KEY_A):
		thr.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		thr.x += 1.0
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_Q):
		turn += 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		turn -= 1.0
	var jv := _joy_input(rdt)   # the left hand's floating joystick (webcam; also the demo)
	if autoplay and ((auto_t > 6.6 and auto_t < 7.6) or (auto_t > 15.6 and auto_t < 16.6)):
		turn = 1.0   # the demo looks round at more of the town
	var steer := 0.0
	if jv != Vector2.ZERO:
		thr.x = jv.x
		thr.z = jv.y
		if jv.y > -0.2:   # walking forward or across: the camera comes round behind the mage, slowly (not dizzying)
			steer = -clampf(jv.x, -1.0, 1.0) * JOY_TURN
	if sig != Sig.IDLE:
		thr *= 0.5   # half speed while a sigil is drawn
	if turn != 0.0:
		turn_in = lerpf(turn_in, turn, clampf(rdt * 10.0, 0.0, 1.0))
	elif thrust_vec == Vector3.ZERO or cam_src == null:
		turn_in = lerpf(turn_in, 0.0, clampf(rdt * 6.0, 0.0, 1.0))
	player_yaw += turn_in * TURN_SPEED * rdt + steer * rdt
	var b := Basis(Vector3.UP, player_yaw)
	var airborne := player_pos.y > 0.02
	# on foot (no flying): the walk takes the speed asked for quickly and stops quickly
	var want := b * Vector3(thr.x, 0.0, -thr.z).limit_length(1.0) * WALK_MAX
	var ease_k := 1.0 - exp(-rdt * 10.0)
	vel = Vector3(lerpf(vel.x, want.x, ease_k), -GRAVITY if airborne else 0.0, lerpf(vel.z, want.z, ease_k))
	var h := Vector2(vel.x, vel.z)
	vel.x = h.x
	vel.z = h.y
	vel.y = clampf(vel.y, -9.0, 7.0)
	player_pos += vel * rdt
	if player_pos.y <= 0.0:
		if vel.y < -3.0:   # landing: dust
			_burst(player_pos + Vector3.UP * 0.05, Color(0.75, 0.7, 0.65), 1.4, 40, 3.5)
			_kick(0.25)
		player_pos.y = 0.0
		vel.y = maxf(vel.y, 0.0)
	if player_pos.y > FLY_CEIL:
		player_pos.y = FLY_CEIL
		vel.y = minf(vel.y, 0.0)
	var off := Vector2(player_pos.x - Village.CENTER.x, player_pos.z - Village.CENTER.z)   # the whole town, inside its wall
	if off.length() > Village.WALL_R - 8.0:
		off = off.normalized() * (Village.WALL_R - 8.0)
		player_pos.x = Village.CENTER.x + off.x
		player_pos.z = Village.CENTER.z + off.y
	if village != null:   # and not through the houses
		player_pos = village.push_out(player_pos)
	if test_hold:
		player_pos = test_pos
		player_yaw = test_yaw
		vel = Vector3.ZERO
	var local := b.inverse() * vel
	move_in = Vector2(local.x, -local.z) / WALK_MAX   # how the mage leans
	wizard.set_thrust([0.0, 0.0], false, Vector2(vel.x, vel.z).length() / WALK_MAX)
	# the mage turns to face the way it walks (not when stepping back: it backs away facing forward), and back to the
	# front when it stops, so it casts ahead
	var hv := Vector2(vel.x, vel.z)
	var face_to := player_yaw
	if hv.length() > 0.8 and local.z < 0.3 * hv.length():
		face_to = atan2(-vel.x, -vel.z)
	face_yaw = lerp_angle(face_yaw, face_to, clampf(rdt * (8.0 if face_to != player_yaw else 3.0), 0.0, 1.0))
	_place_cam()

## The aim mark: the middle of the view, steered by where the hands are (mouse on the keyboard); within reach of a
## target it holds on it (a soft lock), so a punch or a meteor goes where it is meant to.
func _step_aim(rdt: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var want := vp * Vector2(0.5, 0.5)
	if cam_src != null:
		var best := -1.0   # direct aim: the casting hand (the one furthest right on the view) moves the mark, nothing else
		for h in cam_hands:
			var k: String = h.get("key", "")
			if trk.has(k) and (trk[k]["at"] as Vector2).x > best:
				best = (trk[k]["at"] as Vector2).x
				want = trk[k]["at"]
	elif not autoplay:
		want = get_viewport().get_mouse_position()
	lock_body = null   # no aim assist: where the hand points is where it goes
	if false:
		lock_scan = 0.08
		lock_body = null
		var best := vp.x * 0.09
		for b in get_tree().get_nodes_in_group("cuttable"):
			var p: Vector3 = (b as Node3D).global_position
			if cam.is_position_behind(p) or p.distance_to(cam.global_position) > 32.0:
				continue
			var dd := cam.unproject_position(p).distance_to(want)
			if dd < best:
				best = dd
				lock_body = b
	var goal := want
	if is_instance_valid(lock_body):
		goal = cam.unproject_position(lock_body.global_position)
	aim_screen = goal if aim_screen.x < 0.0 else aim_screen.lerp(goal, 1.0 - exp(-rdt * 14.0))   # only the shake filtered out
	aim_ui.queue_redraw()

## A screen point pulled onto the locked target, if it is near it.
func _lock(screen: Vector2) -> Vector2:
	if is_instance_valid(lock_body):
		var p := cam.unproject_position(lock_body.global_position)
		if p.distance_to(screen) < get_viewport().get_visible_rect().size.x * 0.14:
			return p
	return screen

func _draw_aim() -> void:
	var sp := vel.length() / FLY_MAX
	if sp > 0.35:   # speed lines streaming past the edges of the view
		var vp := get_viewport().get_visible_rect().size
		var c0 := vp * 0.5
		var seed_t := int(vect_t() * 30.0)
		for i in 28:
			var a := float(hash(i * 7919 + seed_t) % 6283) / 1000.0
			var dir := Vector2.from_angle(a)
			var r0 := vp.length() * (0.32 + float(hash(i * 31 + seed_t) % 100) / 400.0)
			aim_ui.draw_line(c0 + dir * r0, c0 + dir * (r0 + vp.y * 0.18 * sp), Color(0.9, 0.95, 1.0, 0.22 * (sp - 0.3)), 2.0, true)
	if state == State.AIM or state == State.DRAW or state == State.CUT or aim_screen.x < 0.0:
		return
	var locked := is_instance_valid(lock_body)
	var c := Color(GOLD.r, GOLD.g, GOLD.b, 0.9) if locked else Color(IVORY.r, IVORY.g, IVORY.b, 0.55)
	var r := 11.0 if locked else 14.0
	for i in 4:   # a thin ring broken at the four points: still, quiet
		var a := i * PI * 0.5 + PI * 0.25
		aim_ui.draw_arc(aim_screen, r, a - 0.55, a + 0.55, 10, Color(0, 0, 0, 0.25), 3.0, true)
		aim_ui.draw_arc(aim_screen, r, a - 0.55, a + 0.55, 10, c, 1.2, true)
	aim_ui.draw_circle(aim_screen, 1.6, c)

## The mage's hands: with the webcam each goes where that hand is on the screen (at the mage's depth, pushed out
## while a punch is thrown) with its real fingers; without it they go where the spell being made is.
func _step_mage(rdt: float, inp: Dictionary) -> void:
	var vp := get_viewport().get_visible_rect().size
	var d: float = wizard.depth() + 0.3
	var scr: Array = [null, null]
	var pts: Array = [PackedVector3Array(), PackedVector3Array()]
	var fists: Array = [false, false]
	var push: Array = [0.0, 0.0]
	if cam_src != null:
		for h in cam_hands:
			var k: String = h.get("key", "")
			if not trk.has(k):
				continue
			var t: Dictionary = trk[k]
			var at: Vector2 = t["at"]
			var i := 0 if at.x < vp.x * 0.5 else 1
			if scr[i] != null:
				i = 1 - i
			scr[i] = at
			pts[i] = h.get("world", PackedVector3Array())
			fists[i] = t["g"] == "fist"
			push[i] = 0.35 if t.get("punch_out", false) else 0.0
	else:
		var c := vp * 0.5
		if state == State.AIM or state == State.DRAW or state == State.CUT:
			scr[1] = brush if state != State.AIM else inp["brush"]
			if (scr[1] as Vector2) == Vector2.ZERO:
				scr[1] = vp * Vector2(0.62, 0.45)
		elif laser_on or charge > 0.0:
			var at: Vector2 = laser_at if laser_on else charge_at
			scr = [at + Vector2(-vp.x * 0.03, 0), at + Vector2(vp.x * 0.03, 0)]
		elif punch_shots > 0 or punch_gather > 0.0:
			scr = [vp * Vector2(0.5, 0.55), vp * Vector2(0.64, 0.55)]
			fists = [true, true]
			if not punches_live.is_empty() and punches_live[punches_live.size() - 1]["t"] < 0.15:
				push[punch_fired % 2] = 0.35
		elif meteor_window > 0.0 or meteor_t > 0.0 or inp.get("meteor_palm", false):
			scr[1] = vp * Vector2(0.66, 0.08)
			fists[1] = meteor_window > 0.0 or meteor_t > 0.0
		elif raise_t > 0.0 or slam_window > 0.0:
			var y := 0.85 if slam_window > 0.0 else 0.05
			scr = [vp * Vector2(0.52, y), vp * Vector2(0.66, y)]
			fists = [true, true]
		elif bind_t > 0.0:
			scr = [vp * Vector2(0.66, 0.55), vp * Vector2(0.52, 0.55)]
		elif bind_window > 0.0 or bind_after > 0.0:
			scr = [vp * Vector2(0.3, 0.45), vp * Vector2(0.92, 0.45)]
		elif shield_on:
			scr = [vp * Vector2(0.52, 0.5), vp * Vector2(0.68, 0.5)]
	var targets: Array = [null, null]
	for i in 2:
		if scr[i] != null:
			targets[i] = cam.project_position(scr[i], d + push[i])
	var tint: Color = SPELL_COLOR.get(caster, Color.WHITE) if caster != "" else Color.WHITE
	wizard.update(rdt, targets, pts, fists, tint, caster != "", move_in)

## Where a spell made by the hand nearest a screen point comes from: that hand of the mage.
func _hand3d(screen: Vector2) -> Vector3:
	return wizard.hand_pos(wizard.nearest_hand(screen))

## Whether the input shows the move of one spell (the same tests as _gesture_label, one spell at a time).
func _gesture_ok(inp: Dictionary, k: String) -> bool:
	match k:
		"laser":
			return ring_beam or inp.get("ult_pray", false) or inp.get("ult_tri", false) or inp["laser"] or inp.get("charge", 0.0) > 0.0 or inp.get("laser_armed", false)
		"punch":
			return inp.get("fists2", false) or punch_shots > 0 or punch_gather > 0.0
		"bind":
			return inp.get("x_cross", false)
		"meteor":
			return inp.get("crossed", false) or (inp.get("meteor_palm", false) and inp["open"] < 2)
		"earth":
			return inp.get("raised", false)
		"shield":
			return inp["open"] >= 2
		"slow":
			return inp["open"] == 1 or (inp["pinch"] and state != State.IDLE)
	return false

func _show_page(dir: float) -> void:
	var k: String = BOOK[book_page]
	if dir != 0.0:
		_sfx("page")
	wizard.set_page(SPELL_ICON[k], SPELL_LONG[k], SPELL_SHORT[k], SPELL_COLOR[k], dir)
	wizard.set_sigil(Sigils.shape(k))
	_page_hud(k, dir)
	if dir != 0.0:
		_say("📖 %s 장전" % SPELL_LONG[k], (SPELL_COLOR[k] as Color).lerp(Color.WHITE, 0.3))
		if log_on:
			_log("%s  책장: %s" % [Time.get_time_string_from_system(), SPELL_LONG[k]])

## The page turn: the hand on the left of the view swept quickly sideways while the other hand stays put.
func _step_flip(rdt: float) -> void:
	flip_cd = maxf(0.0, flip_cd - rdt)
	flip_lock = maxf(0.0, flip_lock - rdt)
	if cam_src == null or rdt <= 0.0:
		return
	var vp := get_viewport().get_visible_rect().size
	var left := Vector2(-1, -1)
	var left_shape := ""
	var other := Vector2(-1, -1)
	for h in cam_hands:
		var k: String = h.get("key", "")
		if not trk.has(k):
			continue
		var at: Vector2 = trk[k]["at"] / vp
		if left.x < 0.0 or at.x < left.x:
			if left.x >= 0.0:
				other = left
			left = at
			left_shape = trk[k]["shape"]
		else:
			other = at
	if left.x < 0.0 or left.x > 0.6 or left_shape == "point":   # a pointing left hand steers the walk, it does not turn pages
		flip_prev = Vector2(-1, -1)
		flip_acc = 0.0
		return
	var still_other := true
	if other.x >= 0.0 and other_prev.x >= 0.0:
		still_other = absf(other.x - other_prev.x) / rdt < FLIP_SPEED * 0.5   # both hands moving = a two-handed move
	other_prev = other
	if flip_prev.x >= 0.0:
		var d := left - flip_prev
		var vx := d.x / rdt
		if absf(vx) > FLIP_SPEED and absf(d.x) > absf(d.y) * 1.5 and still_other and (flip_acc == 0.0 or signf(vx) == signf(flip_acc)):
			flip_acc += d.x
		else:
			flip_acc = move_toward(flip_acc, 0.0, rdt * 0.6)
		if absf(flip_acc) > FLIP_DIST and flip_cd <= 0.0 and caster == "" and state == State.IDLE:
			var dir := -signf(flip_acc)   # swept toward the left: the next page
			book_page = wrapi(book_page + int(dir), 0, BOOK.size())
			_show_page(dir)
			flip_acc = 0.0
			flip_cd = 0.4
			flip_lock = 0.3
	flip_prev = left

## A double helix strip one unit long along Y (two ribbons half a turn apart), built once for the beam.
func _helix_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var turns := 24.0
	var n := 480
	for strand in 2:
		var ph := strand * PI
		for i in n:
			var a0 := float(i) / n
			var a1 := float(i + 1) / n
			var r := 0.16
			var w := 0.035
			var p0 := Vector3(cos(a0 * TAU * turns + ph) * r, a0 - 0.5, sin(a0 * TAU * turns + ph) * r)
			var p1 := Vector3(cos(a1 * TAU * turns + ph) * r, a1 - 0.5, sin(a1 * TAU * turns + ph) * r)
			var up := Vector3(0, w, 0)
			st.add_vertex(p0 - up)
			st.add_vertex(p0 + up)
			st.add_vertex(p1 + up)
			st.add_vertex(p0 - up)
			st.add_vertex(p1 + up)
			st.add_vertex(p1 - up)
	return st.commit()

## The Cleave's instant (Small Magic): 0-3 two colours with light from the line, 4 a blink, 5-8 the dark with
## slivers flying out, 9 a blink again, 10-11 two colours as the day comes back; each beat a whole thirtieth.
func _step_cutfx(rdt: float) -> void:
	if cut_mat == null:
		return
	cutfx_t += rdt
	var f := int(floor(cutfx_t * 30.0))
	cut_rect.visible = f < 12
	if cut_ring != null:
		cut_ring.queue_redraw()
	if not cut_rect.visible:
		return
	var mode := 1.0
	var k := 0.0
	if f <= 1: k = 0.0
	elif f <= 3: k = 1.0
	elif f == 4: mode = 2.0
	elif f <= 8:
		mode = 3.0
		k = float(f - 5) / 3.0
	elif f == 9:
		mode = 2.0
		k = 1.0
	else: k = 0.5
	cut_mat.set_shader_parameter("mode", mode)
	cut_mat.set_shader_parameter("ky", k)
	cut_mat.set_shader_parameter("frame", float(f))

## The optical shockwave: a ring of bent light racing out from where something hit, colour split at its edge.
func _shockwave(at: Vector3, power: float) -> void:
	if shock_mat == null or quality == 0:
		return
	var vp := get_viewport().get_visible_rect().size
	shock_at = Vector2(0.5, 0.5)
	if at != Vector3.INF and not cam.is_position_behind(at):
		shock_at = cam.unproject_position(at) / vp
	shock_t = 0.0
	shock_power = clampf(power, 0.3, 1.6)

func _step_shock(rdt: float) -> void:
	if shock_mat == null:
		return
	shock_t += rdt
	var life := 0.55
	shock_rect.visible = shock_t < life
	if not shock_rect.visible:
		return
	var k := shock_t / life
	shock_mat.set_shader_parameter("center", shock_at)
	shock_mat.set_shader_parameter("radius", k * 0.75)
	shock_mat.set_shader_parameter("strength", (1.0 - k) * (1.0 - k) * 0.035 * shock_power)
	shock_mat.set_shader_parameter("aspect", get_viewport().get_visible_rect().size.x / get_viewport().get_visible_rect().size.y)

func _build_shock(ui: CanvasLayer) -> void:
	shock_rect = ColorRect.new()
	shock_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	shock_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := Shader.new()
	s.code = """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec2 center = vec2(0.5);
uniform float radius = 0.2;
uniform float strength = 0.0;
uniform float aspect = 1.7;
void fragment() {
	vec2 d = SCREEN_UV - center;
	d.x *= aspect;
	float dist = length(d) + 1e-5;
	float band = smoothstep(0.09, 0.0, abs(dist - radius));   // a thin ring
	vec2 dir = d / dist;
	dir.x /= aspect;
	vec2 off = dir * band * strength;
	vec3 c = texture(screen_tex, SCREEN_UV - off).rgb;   // the air bent by the pressure wave: one shift, no colour split (realistic)
	COLOR = vec4(c, 1.0);
}
"""
	shock_mat = ShaderMaterial.new()
	shock_mat.shader = s
	shock_rect.material = shock_mat
	shock_rect.visible = false
	ui.add_child(shock_rect)
	ui.move_child(shock_rect, 0)

## Graphics quality: shadows, glow, particle counts. Cycled by K; lowered by itself when frames run slow.
## The air of the place: shafts of moonlight slanting down through the haze, motes of dust drifting round the mage,
## and low mist creeping over the stones (Small Magic's marks, kinds 3 and 2).
func _build_atmos(moon: Vector3) -> void:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(0.45, 0.5, 0.85);
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float drift = n(vec2(UV.x * 6.0 + seed * 9.0, UV.y * 1.5 - TIME * 0.05));
	float a = pow(across, 2.5) * smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.55, UV.y) * (0.5 + 0.5 * drift);
	ALBEDO = col * a * 0.09;
}
"""
	for i in 6:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.2 + i * 0.5, 26.0)
		q.mesh = qm
		var m := ShaderMaterial.new()
		m.shader = s
		m.set_shader_parameter("seed", float(i))
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		var foot := Vector3(-8.0 + i * 3.2, 0.0, -12.0 + (i % 3) * 4.0)
		var up := moon
		var c := foot + up * 13.0
		var side := up.cross(Vector3.FORWARD).normalized()
		q.global_transform = Transform3D(Basis(side, up, side.cross(up).normalized()), c)
		atmos.append(q)
	var dust := SmallMagicFx.emit(cam, cam.global_position, 3, {"amount": 90, "life": 7.0, "size": Vector2(0.05, 0.05), "colour": Color(1.0, 0.85, 0.6), "alpha": 0.6, "speed": Vector2(0.05, 0.25), "grav": 0.03, "extents": Vector3(9, 3, 9), "stream": 1.0})
	dust.position = Vector3(0, -1, -6)
	dust.local_coords = false
	atmos.append(dust)
	var mist := SmallMagicFx.emit(self, Vector3(0, 0.25, -4), 2, {"amount": 26, "life": 9.0, "size": Vector2(3.0, 5.5), "colour": Color(0.55, 0.55, 0.75), "alpha": 0.18, "speed": Vector2(0.1, 0.35), "grav": 0.0, "extents": Vector3(12, 0.2, 10), "dir": Vector3(1, 0, 0), "spread": 40.0, "stream": 1.0})
	atmos.append(mist)

func _apply_quality() -> void:
	for a in atmos:
		(a as Node3D).visible = quality >= 1
	for n in get_children():
		if n is DirectionalLight3D:
			(n as DirectionalLight3D).shadow_enabled = quality >= 1
			(n as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	env.glow_enabled = quality >= 1
	env.fog_enabled = quality >= 1
	env.ssao_enabled = quality >= 2
	if village != null:
		village.apply_quality(quality)

var _q_read := false
func _step_quality(rdt: float) -> void:
	if not _q_read:   # --quality=0|1|2: start at that level (to measure)
		_q_read = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--quality="):
				quality = int(a.substr(10))
				_apply_quality()
	q_fps_t += rdt
	q_frames += 1
	if q_fps_t >= 1.0:
		var fps := q_frames / q_fps_t
		q_fps_t = 0.0
		q_frames = 0
		q_low_s = q_low_s + 1 if fps < 55.0 else 0
		if q_low_s >= 3 and quality > 0 and not autoplay:
			quality -= 1
			q_low_s = 0
			_apply_quality()
			print("QUALITY -> ", quality)

func _hands_mid() -> Vector3:
	return (wizard.hand_pos(0) + wizard.hand_pos(1)) * 0.5

func _log(line: String) -> void:
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE) if FileAccess.file_exists(LOG_PATH) else FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(line)

## Every effect shader drawn once, tiny and under the floor, at the start: the first cast of a spell then does not
## stall while its shader is built (the stutter at the first laser and the first meteor).
func _prewarm() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var at := cam.global_position - cam.global_basis.z * 12.0 + Vector3.DOWN * 3.0
	var i := 0
	for p in ["res://cleave/fx/spatial_fx_fire.gdshader", "res://cleave/fx/spatial_fx_lava_rock.gdshader", "res://cleave/fx/spatial_fx_beam.gdshader",
			"res://cleave/fx/spatial_fx_star.gdshader", "res://cleave/fx/spatial_fx_hex_shield.gdshader", "res://cleave/fx/spatial_fx_magic_circle.gdshader"]:
		var m := ShaderMaterial.new()
		m.shader = load(p)
		var mi := MeshInstance3D.new()
		mi.mesh = _spark_quad(0.05, Color.WHITE)
		mi.material_override = m
		mi.position = at + Vector3(i * 0.1, 0, 0)
		holder.add_child(mi)
		i += 1
	for c in [_glow_mat(Color.WHITE, 2.0), seam_mat, cut_face_mat, _rock_mat()]:
		var mi := MeshInstance3D.new()
		mi.mesh = _spark_quad(0.05, Color.WHITE)
		mi.material_override = c
		mi.position = at + Vector3(i * 0.1, 0, 0)
		holder.add_child(mi)
		i += 1
	_burst(at, Color.WHITE, 0.01, 4, 0.1)
	get_tree().create_timer(0.5).timeout.connect(holder.queue_free)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# ================= world =================
func _build_world() -> void:
	env = Environment.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://cleave/fx/sky_night.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.42, 0.65)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.3
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.5   # Forward+: real HDR bloom, soft and wide on what is bright (Small Magic's staff and seam)
	for lv in 7:
		env.set_glow_level(lv, lv >= 1 and lv <= 5)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = true   # (Forward+) contact shadow in corners and under things
	env.ssao_intensity = 1.2
	env.ssao_radius = 1.2
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.3
	env.adjustment_enabled = true   # colour drains while time is slow
	env.adjustment_contrast = 1.08
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.12, 0.24)
	env.fog_light_energy = 1.2
	env.fog_density = 0.0045   # thin enough to see the town, thick enough that its far side goes blue
	env.fog_height = 0.8
	env.fog_height_density = 0.12
	env.fog_sky_affect = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sky_sun = sun
	sun.light_color = Color(0.62, 0.7, 1.0)   # moonlight, from where the moon is in the sky
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.basis = Basis.looking_at(-Vector3(-0.45, 0.42, -0.79).normalized(), Vector3.UP)
	add_child(sun)
	_build_atmos.call_deferred(Vector3(-0.45, 0.42, -0.79).normalized())

	var ground := StaticBody3D.new()
	add_child(ground)
	var gm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(330, 330)   # the old paving runs on under the whole town
	gm.mesh = pm
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://cleave/fx/spatial_env_flagstone.gdshader")
	gm.material_override = gmat
	ground.add_child(gm)
	var gc := CollisionShape3D.new()
	gc.shape = WorldBoundaryShape3D.new()
	ground.add_child(gc)

	cam = Camera3D.new()
	cam.fov = BASE_FOV
	add_child(cam)   # placed behind the mage every frame (_place_cam)

	seam_mat = StandardMaterial3D.new()
	seam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	seam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	seam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	seam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	seam_mat.vertex_color_use_as_albedo = true
	seam_mat.albedo_color = Color(1.6, 1.3, 0.6, 1.0)
	cut_face_mat = StandardMaterial3D.new()
	cut_face_mat.albedo_color = Color(0.95, 0.78, 0.5)
	cut_face_mat.roughness = 0.92
	cut_face_mat.emission_enabled = true   # (Small Magic: a glowing seam on every cut face)
	cut_face_mat.emission = Color(1.0, 0.62, 0.22)
	cut_face_mat.emission_energy_multiplier = 1.6
	cut_face_mat.albedo_texture = Village._soft_noise()
	cut_face_mat.uv1_triplanar = true
	cut_face_mat.uv1_world_triplanar = true
	cut_face_mat.uv1_scale = Vector3.ONE * 1.5

	_build_targets()
	if not "--novillage" in OS.get_cmdline_user_args():   # --novillage: without the town (to measure what it costs)
		village = Village.new()
		add_child(village)
		village.setup(self)
	_build_embers()

	shield = MeshInstance3D.new()   # the ward: a curved membrane of force (fx/shield_membrane.gdshader): it bends the light
	var qm := SphereMesh.new()      # through it, with a thin cold rim; a dome flattened toward what comes at it
	qm.radius = 1.0
	qm.height = 1.0
	qm.is_hemisphere = true
	qm.radial_segments = 40
	qm.rings = 16
	shield.mesh = qm
	var shm := ShaderMaterial.new()
	shm.shader = load("res://cleave/fx/shield_membrane.gdshader")
	shield.material_override = shm
	shield.rotation = Vector3(-PI * 0.5, 0, 0)
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield.position = Vector3(0.7, -0.4, -3.7)   # in front of the mage
	shield.scale = Vector3(2.3, 0.9, 2.3)
	shield.visible = false
	cam.add_child(shield)

func _target_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.4
	m.metallic = 0.1
	m.rim_enabled = true
	m.rim = 0.4
	return m

## A cuttable thing: a frozen RigidBody3D with a "Mesh" child and a convex collider.
func _add_target(mesh: PrimitiveMesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, floating := false) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.freeze = true
	b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	b.position = pos
	b.rotation = rot
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.material_override = mat
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_convex_shape()
	b.add_child(cs)
	b.add_to_group("cuttable")
	if floating:
		b.set_meta("float_origin", pos)
		b.set_meta("float_phase", randf() * TAU)
		b.add_to_group("floating")
	add_child(b)
	return b

func _build_targets() -> void:
	Arena.build(self, _add_target)
	floor_rune = get_node_or_null("FloorRune")

## Something stacked (a brick, a capital, a statue's head) loses what held it up: everything of its stack above it
## comes loose and falls, and so on up.
func _loosen(body: Node3D) -> void:
	if not body.has_meta("stack"):
		return
	var s: int = body.get_meta("stack")
	body.remove_meta("stack")
	var p := body.global_position
	for n in get_tree().get_nodes_in_group("cuttable"):
		var b := n as RigidBody3D
		if b == null or b == body or not b.freeze or b.get_meta("stack", -1) != s:
			continue
		var q := b.global_position
		if q.y > p.y + 0.1 and Vector2(q.x - p.x, q.z - p.z).length() < 0.8:
			b.freeze = false
			b.remove_from_group("floating")
			b.apply_central_impulse(Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3)) * b.mass)
			_loosen(b)

## Turn a magic circle (flat in its XZ) to face the eye, at `at`, `s` m in radius.
func _face_cam(n: Node3D, at: Vector3, s: float) -> void:
	var to_eye := (cam.global_position - at).normalized()
	var x := to_eye.cross(Vector3.UP if absf(to_eye.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(to_eye).normalized()
	n.global_transform = Transform3D(Basis(x, to_eye, z) * Basis.from_scale(Vector3.ONE * s), at)

func _build_embers() -> void:
	var p := GPUParticles3D.new()
	p.amount = 45   # a few drifting from the braziers; not a snow of glitter (the sparks of a cut must read)
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 14, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(10, 0.5, 8)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0, 0.1, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	p.process_material = pm
	p.draw_pass_1 = _spark_quad(0.06, Color(1.5, 0.9, 0.4))
	p.position = Vector3(0, 0, -2)
	add_child(p)

func _spark_quad(size: float, c: Color) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size) * 2.4   # a soft round dot, not a square
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.albedo_texture = Arena._soft_dot()
	qm.albedo_color = c
	q.material = qm
	return q

func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy, c.a)
	return m

func _build_laser() -> void:
	laser_root = Node3D.new()
	laser_root.visible = false
	add_child(laser_root)
	laser_core = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.05
	cm.height = 1.0
	cm.radial_segments = 12
	laser_core.mesh = cm
	laser_core.material_override = _glow_mat(Color(1.0, 0.95, 0.9, 1.0), 3.0)
	laser_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser_root.add_child(laser_core)
	laser_glow = MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.24
	gm.bottom_radius = 0.24
	gm.height = 1.0
	gm.radial_segments = 20
	laser_glow.mesh = gm
	var bmat := ShaderMaterial.new()
	bmat.shader = load("res://cleave/fx/plasma_beam.gdshader")
	laser_glow.material_override = bmat
	for i in 3:   # circles stacked along the beam, bigger further out
		var r := Runes.make(Color(1.0, 0.4, 0.55), 1.3, 8)
		r.visible = false
		add_child(r)
		laser_runes.append(r)
	ki_rune = Runes.make(Color(1.0, 0.55, 0.7), 2.6, 6)
	ki_rune.visible = false
	add_child(ki_rune)
	laser_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser_root.add_child(laser_glow)
	sm_beam = SmallMagicFx.make_beam()
	laser_root.add_child(sm_beam)
	beam_helix = MeshInstance3D.new()
	beam_helix.mesh = _helix_mesh()
	beam_helix.material_override = _glow_mat(Color(1.0, 0.55, 0.75, 0.55), 2.2)
	beam_helix.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser_root.add_child(beam_helix)
	laser_sparks = GPUParticles3D.new()
	laser_sparks.amount = 90
	laser_sparks.lifetime = 0.45
	laser_sparks.emitting = false
	laser_sparks.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 70.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -9, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	laser_sparks.process_material = pm
	laser_sparks.draw_pass_1 = _spark_quad(0.035, Color(2.2, 1.3, 0.55))
	add_child(laser_sparks)
	laser_light = OmniLight3D.new()
	laser_light.light_color = Color(0.85, 0.9, 1.0)
	laser_light.light_energy = 0.0
	laser_light.omni_range = 6.0
	add_child(laser_light)
	laser_muzzle = MeshInstance3D.new()
	var mm := SphereMesh.new()
	mm.radius = 1.0
	mm.height = 2.0
	laser_muzzle.mesh = mm
	laser_muzzle.material_override = _glow_mat(Color(1.0, 0.75, 0.8, 0.9), 4.0)
	laser_muzzle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser_muzzle.visible = false
	add_child(laser_muzzle)

# ================= UI =================
func _new_line(width: float, c: Color, taper: Curve) -> Line2D:
	var l := Line2D.new()
	l.width = width
	l.default_color = c
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	l.width_curve = taper
	return l

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	var th := Theme.new()   # one face for all the text: a book serif, quiet
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Noto Serif KR", "Nanum Myeongjo", "NanumMyeongjo", "Batang", "Georgia", "Times New Roman"])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	th.default_font = sf
	th.default_font_size = 18
	get_tree().root.theme = th
	add_child(ui)
	tint = ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Color(0.1, 0.07, 0.26, 0.0)   # Small Magic's indigo, while the world is held
	ui.add_child(tint)
	var taper := Curve.new()
	taper.add_point(Vector2(0, 0.25))
	taper.add_point(Vector2(1, 1))
	line_glow = _new_line(22.0, Color(1.0, 0.7, 0.2, 0.45), taper)
	ui.add_child(line_glow)
	line_core = _new_line(6.0, Color(1.0, 0.98, 0.9, 1.0), taper)
	ui.add_child(line_core)
	line_hot = _new_line(14.0, Color(1.0, 1.0, 1.0, 1.0), null)   # the part the blade has already run along
	for l2 in [line_glow, line_core, line_hot]:   # (no glowing 2D stroke over the picture: the cut is drawn in the world)
		l2.modulate.a = 0.0
	ui.add_child(line_hot)
	brush_dot = Polygon2D.new()
	var circle := PackedVector2Array()
	for i in 16:
		circle.append(Vector2(cos(TAU * i / 16.0), sin(TAU * i / 16.0)) * 4.0)
	brush_dot.polygon = circle
	brush_dot.color = Color(IVORY.r, IVORY.g, IVORY.b, 0.85)
	brush_dot.visible = false
	ui.add_child(brush_dot)
	flash = ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1, 0.97, 0.85, 0.0)
	ui.add_child(flash)
	burst = ColorRect.new()   # a flash in the colour of the spell that just went off
	burst.set_anchors_preset(Control.PRESET_FULL_RECT)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst.color = Color(1, 1, 1, 0.0)
	ui.add_child(burst)
	ink_rect = ColorRect.new()   # one dark frame at the moment a spell lands
	ink_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	ink_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink_rect.color = Color(0.04, 0.03, 0.1, 0.88)
	var ish := Shader.new()   # Small Magic's ink frame: black, with white rays rushing in to where it landed
	ish.code = "shader_type canvas_item;\nuniform vec2 center = vec2(0.5);\nuniform float seed = 0.0;\nuniform float aspect = 1.78;\nfloat h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }\nvoid fragment() {\n\tvec2 d = (SCREEN_UV - center) * vec2(aspect, 1.0);\n\tfloat r = length(d), a = atan(d.y, d.x + 1e-6) / 6.2832 * 90.0;\n\tfloat id = floor(a), f = fract(a), rh = h(vec2(id, seed));\n\tfloat ray = step(0.45, rh) * step(abs(f - 0.5) * 2.0, (0.2 + 0.6 * h(vec2(id, seed + 3.0))) * smoothstep(0.08 + 0.3 * h(vec2(id, seed + 7.0)), 1.2, r));\n\tCOLOR = vec4(mix(vec3(0.0), vec3(1.0), ray), 1.0);\n}\n"
	var ism := ShaderMaterial.new()
	ism.shader = ish
	ink_rect.material = ism
	ink_rect.visible = false
	ui.add_child(ink_rect)
	var vig := ColorRect.new()   # a soft dark vignette, deeper in the corners (film framing)
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := Shader.new()
	vs.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec2 d = UV - 0.5;\n\tfloat v = smoothstep(0.35, 0.85, length(d * vec2(1.25, 1.0)));\n\tCOLOR = vec4(0.0, 0.0, 0.0, v * 0.42);\n}\n"
	var vm := ShaderMaterial.new()
	vm.shader = vs
	vig.material = vm
	ui.add_child(vig)
	ui.move_child(vig, 1)
	# the spells, top-left (after Small Magic's spell bar): the one cast glows, its ring fills, its move under it
	spell_bar = SpellBar.new()
	spell_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spell_bar.position = Vector2(24, 18)
	spell_bar.size = Vector2(1400, 320)
	spell_bar.order = SPELL_ORDER
	spell_bar.icons = SPELL_ICON
	spell_bar.names = SPELL_LONG
	spell_bar.moves = SPELL_SHORT
	spell_bar.colors = SPELL_COLOR
	ui.add_child(spell_bar)
	spell_bar.visible = false   # (one spell: no bar)
	big = Label.new()   # the name of a spell as it goes off, upper middle, brief
	big.set_anchors_preset(Control.PRESET_CENTER_TOP)
	big.offset_left = -500
	big.offset_right = 500
	big.offset_top = 150
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_size_override("font_size", 64)
	big.add_theme_constant_override("outline_size", 14)
	big.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.08, 0.9))
	big.modulate.a = 0.0
	big.visible = false   # (no spell name shouted over the picture)
	ui.add_child(big)
	# the camera picture, bottom-left and big enough to read, with the one next thing to do written over it
	cam_frame = Panel.new()
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color(0, 0, 0, 0.35)
	fs.border_color = Color(IVORY.r, IVORY.g, IVORY.b, 0.22)
	fs.set_border_width_all(1)
	fs.set_corner_radius_all(18)
	fs.shadow_color = Color(0, 0, 0, 0.3)
	fs.shadow_size = 12
	cam_frame.add_theme_stylebox_override("panel", fs)
	cam_frame.clip_contents = true
	cam_frame.visible = false
	cam_frame.modulate.a = 0.82   # a see-through window, not a framed TV
	ui.add_child(cam_frame)
	preview_rect = TextureRect.new()
	preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_rect.offset_left = 3
	preview_rect.offset_top = 3
	preview_rect.offset_right = -3
	preview_rect.offset_bottom = -3
	cam_frame.add_child(preview_rect)
	skel = Control.new()
	skel.set_anchors_preset(Control.PRESET_FULL_RECT)
	skel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skel.draw.connect(_draw_skel)
	cam_frame.add_child(skel)
	prompt = Label.new()
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	prompt.add_theme_font_size_override("font_size", 22)
	prompt.add_theme_constant_override("outline_size", 0)
	prompt.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.08, 0.92))
	prompt.add_theme_color_override("font_color", IVORY)
	var plate := StyleBoxFlat.new()
	plate.bg_color = PLATE
	plate.border_color = Color(0, 0, 0, 0)
	plate.set_border_width_all(0)
	plate.set_corner_radius_all(20)
	plate.content_margin_left = 18
	plate.content_margin_right = 18
	plate.content_margin_top = 4
	plate.content_margin_bottom = 4
	plate.shadow_color = Color(0, 0, 0, 0.25)
	plate.content_margin_top = 7
	plate.content_margin_bottom = 7
	plate.shadow_size = 8
	prompt.add_theme_stylebox_override("normal", plate)
	ui.add_child(prompt)
	help = Label.new()   # every move, top-right; fades on its own, H brings it back
	help.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help.offset_left = -620
	help.offset_top = 150
	help.offset_right = -24
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help.add_theme_font_size_override("font_size", 14)
	help.add_theme_color_override("font_color", Color(IVORY.r, IVORY.g, IVORY.b, 0.85))
	help.add_theme_constant_override("line_spacing", 4)
	var hp := StyleBoxFlat.new()
	hp.bg_color = PLATE
	hp.border_color = Color(0, 0, 0, 0)
	hp.set_border_width_all(0)
	hp.set_corner_radius_all(14)
	hp.content_margin_left = 14
	hp.content_margin_right = 14
	hp.content_margin_top = 8
	hp.content_margin_bottom = 8
	help.add_theme_stylebox_override("normal", hp)
	aim_ui = Control.new()
	aim_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	aim_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_ui.draw.connect(_draw_aim)
	ui.add_child(aim_ui)
	_build_shock(ui)
	_build_page_hud(ui)
	cut_ring = Control.new()
	cut_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	cut_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cut_ring.draw.connect(_draw_cut_ring)
	ui.add_child(cut_ring)
	_page_hud(BOOK[book_page], 0.0)
	cut_rect = ColorRect.new()
	cut_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	cut_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cut_mat = ShaderMaterial.new()
	cut_mat.shader = load("res://cleave/fx/post_fx_cut_instant.gdshader")
	cut_rect.material = cut_mat
	cut_rect.visible = false
	ui.add_child(cut_rect)
	ui.move_child(cut_rect, 1)
	ui.move_child(aim_ui, 1)
	help.add_theme_constant_override("outline_size", 8)
	help.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.08, 0.9))
	help.add_theme_color_override("font_color", Color(0.965, 0.918, 0.816))
	ui.add_child(help)
	dbg = Label.new()   # what the camera thinks, bottom-right (I shows it)
	dbg.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dbg.offset_left = -760
	dbg.offset_top = -120
	dbg.offset_right = -24
	dbg.offset_bottom = -20
	dbg.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dbg.add_theme_font_size_override("font_size", 16)
	dbg.add_theme_constant_override("outline_size", 6)
	dbg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	dbg.visible = false
	ui.add_child(dbg)
## Whether words may be shown: only while the help (H) or the debug panel (I) is up. Otherwise the screen speaks
## with icons, colour, circles and rings alone.
func _words() -> bool:
	return show_dbg or help_t > 2.0

func _say(text: String, c: Color) -> void:
	if not _words():
		return
	big.text = text
	big.add_theme_color_override("font_color", c)
	big.modulate.a = 1.0
	big.scale = Vector2.ONE * 1.25
	big.pivot_offset = Vector2(500, 40)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(big, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.55)
	tw.tween_property(big, "modulate:a", 0.0, 0.4)

# ================= input =================
## One frame of what the player is doing, whatever the source:
## {open: int, pinch: bool, pinch_side: String, brush: Vector2 px, laser: bool, laser_at: Vector2 px, info: String}
func _read_input(rdt: float) -> Dictionary:
	var vp := get_viewport().get_visible_rect().size
	if autoplay:
		return _autoplay_input(vp)
	if cam_src != null:
		return _camera_input(vp, rdt)
	var out := {"open": 0, "pinch": false, "pinch_side": "mouse", "brush": Vector2.ZERO, "laser": false, "laser_at": Vector2.ZERO, "info": ""}
	if Input.is_key_pressed(KEY_B):
		out["open"] = 2
	elif Input.is_key_pressed(KEY_SPACE):
		out["open"] = 1
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		out["pinch"] = true
		out["brush"] = get_viewport().get_mouse_position()
	if Input.is_key_pressed(KEY_F):
		key_charge += rdt
		out["charge"] = clampf(key_charge / CHARGE_FULL, 0.0, 1.0)
		out["charge_at"] = get_viewport().get_mouse_position()
	else:
		key_charge = 0.0
	if Input.is_key_pressed(KEY_L):
		out["laser"] = true
		out["laser_at"] = get_viewport().get_mouse_position()
	# big spells: E held = hands up (let go = slam down), X held = clasp (let go = pull apart), M held = arms crossed (let go = spread)
	out["raised"] = Input.is_key_pressed(KEY_E)
	out["lowered"] = not out["raised"]
	out["fists2"] = Input.is_key_pressed(KEY_P)
	out["fist_ats"] = [get_viewport().get_mouse_position() + Vector2(-90, 40), get_viewport().get_mouse_position() + Vector2(90, 40)]
	var j := Input.is_key_pressed(KEY_J)
	if j and not key_j_was:
		out["punch"] = true
		out["punch_at"] = get_viewport().get_mouse_position()
	key_j_was = j
	out["clasp_at"] = vp * 0.5
	out["crossed"] = Input.is_key_pressed(KEY_M)
	out["spread"] = not out["crossed"]
	out["star_at"] = get_viewport().get_mouse_position()
	out["x_cross"] = Input.is_key_pressed(KEY_V)
	out["x_spread"] = not out["x_cross"]
	return out

## Where the hand works: a box about the player's chest and face, sized by their shoulders, so it is the same seated
## or standing, near the camera or far, and small hand moves cover the screen. (Idea from Small Magic's hand casting,
## which measures the hand's room from the player's own body; our own code.) Never moves under a stroke.
func _update_room(rdt: float) -> void:
	if state == State.DRAW or state == State.CUT:
		return
	var b := cam_body
	if not b.get("ok", false) or not b.has("pts"):
		return
	var p: PackedVector2Array = b["pts"]
	var sw := absf(p[1].x - p[4].x)
	if sw < 0.05:
		return
	var asp: float = cam_src.aspect
	var c := Vector2((p[1].x + p[4].x) * 0.5, (p[1].y + p[4].y) * 0.5 - sw * asp * 0.3)
	var size := Vector2(sw * ROOM_W, sw * asp * ROOM_H)
	if room_size == Vector2.ZERO:
		room_c = c
		room_size = size
	else:
		var k := clampf(rdt * 2.0, 0.0, 1.0)
		room_c = room_c.lerp(c, k)
		room_size = room_size.lerp(size, k)

func _to_screen(n: Vector2, vp: Vector2) -> Vector2:
	var b: Vector2
	if room_size == Vector2.ZERO:
		b = (n - Vector2(0.5, 0.5)) * BRUSH_GAIN + Vector2(0.5, 0.5)
	else:
		b = (n - room_c) / room_size + Vector2(0.5, 0.5)
	return b.clamp(Vector2.ZERO, Vector2.ONE) * vp

## Elbow angle of the arm whose wrist is nearest this hand's wrist (-1 if unknown).
func _arm_angle(wrist: Vector2) -> float:
	var best := -1.0
	var best_d := 0.15
	for a in cam_arms:
		var d: float = (a["wrist"] as Vector2).distance_to(wrist)
		if d < best_d:
			best_d = d
			best = a["angle"]
	return best

## How far apart thumb and finger must get to end a pinch: a third of a palm past how loosely this hand has been
## holding it in this stroke, 0.6 to 0.9 of a palm (some pinch tight, some loosely).
func _release_gap(t: Dictionary) -> float:
	return clampf(t["gap_avg"] + 0.33, 0.6, 0.9)

## Which tracked hand this is: the one whose palm was nearest last time (not the tracker's left/right word, which
## flips now and then and would reset everything the hand was doing).
func _hand_key(h: Dictionary, taken: Dictionary) -> String:
	var pts: PackedVector3Array = h["points"]
	var palm := Vector2.ZERO
	for i in [0, 5, 9, 13, 17]:
		palm += Vector2(pts[i].x, pts[i].y)
	palm /= 5.0
	var best := ""
	var best_d := 0.3
	for k in trk.keys():
		if taken.has(k):
			continue
		var p: Vector2 = trk[k].get("img_palm", Vector2(-1, -1))
		if p.x < 0.0:
			continue
		var d := p.distance_to(palm)
		if d < best_d:
			best_d = d
			best = k
	if best == "":
		hand_no += 1
		best = "H%d" % hand_no
	return best

## One Euro filter (Casiez et al.): heavy on a still value, all but absent on a quick one. min cutoff 1.5 Hz, beta 16
## (in screens), derivative cutoff 1 Hz.
func _euro(st: Dictionary, k: String, v: float, dt: float) -> float:
	if not st.has(k) or dt <= 0.0 or dt > 0.3:
		st[k] = v
		st[k + "_d"] = 0.0
		return v
	var a := func(cut: float) -> float:
		var r := TAU * cut * dt
		return r / (r + 1.0)
	var dx: float = (v - st[k]) / dt
	st[k + "_d"] = st[k + "_d"] + (dx - st[k + "_d"]) * a.call(1.0)
	st[k] = st[k] + (v - st[k]) * a.call(1.0 + 10.0 * absf(st[k + "_d"]))
	return st[k]

func _drawer_gap() -> float:
	return 0.0   # the cut is drawn with a pointing finger now: no thumb gap to read

## How high a palm is held: 0 at the shoulders, 1 at the nose (from the body; without it, from the picture).
func _height(palm: Vector2) -> float:
	var b := cam_body
	if b.get("ok", false):
		var span := maxf(b["shoulder_y"] - b["nose_y"], 0.03)
		return (b["shoulder_y"] - palm.y) / span
	return (0.6 - palm.y) / 0.25

## A body length to measure hand speed by (shoulder width in the picture, or a fixed guess).
## Whether another hand than this one is a fist too (two fists = the pillars, not a laser).
func _other_fist(side: String) -> bool:
	for h in cam_hands:
		if h["side"] != side and trk.has(h["side"]) and trk[h["side"]]["g"] == "fist":
			return true
	return false

func _body_unit() -> float:
	var b := cam_body
	if b.get("ok", false) and b["shoulder_w"] > 0.05:
		return b["shoulder_w"]
	return 0.25

## One hand each look, Small Magic style: what a spell is begun by is the hand's SHAPE and how HIGH it is held, never
## the whole body's pose (which the camera gets wrong, seated most of all). Each spell begins from its own shape, and
## where two share a shape, the height tells them apart:
##   two open hands            shield
##   point (first finger)      slow time; then pinch to draw, let go to cut
##   fist low, by the chest    blast gathers; the hand opened lets it go
##   fist up, by the face      laser charges; pushed out (fast, or the hand grows) or opened, it fires; a fist or the hand lowered ends it
##   open hand up, held still  meteor gathers in the sky; the hand brought down fast throws it
##   both fists over the head  rock pillars ready; both brought down at once raises them (two hands: never the laser)
## A shape that has cast must be let go before it casts again. (After Small Magic's hand casting by Patch: its ideas,
## our code.)
func _camera_input(vp: Vector2, rdt: float) -> Dictionary:
	var out := {"open": 0, "point": 0, "pinch": false, "pinch_side": "", "brush": Vector2.ZERO, "laser": false, "laser_at": Vector2.ZERO,
		"info": "", "raised": false, "lowered": false, "clasp": false, "apart": false, "crossed": false, "spread": false}
	var aspect: float = cam_src.aspect
	_update_room(rdt)
	var unit := _body_unit()
	var seen := {}
	var opens := 0
	var fresh := hands_fresh   # a new look from the camera this frame (it looks ~30 times a second)
	hands_fresh = false
	cam_dt += rdt
	var look_dt := cam_dt
	if fresh:
		cam_dt = 0.0
	for h in cam_hands:
		var side := _hand_key(h, seen)
		h["key"] = side
		seen[side] = true
		var t: Dictionary = trk.get(side, {"raw": "none", "raw_t": 0.0, "shape": "none", "pinch_raw": false,
			"brush": Vector2(-1, -1), "lost": 0.0, "held_gap": 0.3, "open_began": -1.0,
			"palm_prev": Vector2(-1, -1), "speed": 0.0, "img_prev": Vector2(-1, -1), "quick": 0.0, "fall": 0.0,
			"fist_t": 0.0, "lz": "", "lz_t": 0.0, "base": 0.0, "spent_fist": false, "spent_up": false, "still_t": 0.0, "out": false,
			"g": "none", "hgt": 0.0, "gap_avg": 0.3, "raw_off_at": -1.0, "fx": {}, "slack": 0.0, "img_palm": Vector2(-1, -1),
				"mpalm": 0.0, "mpalm_at": -9.0, "star": false, "star_t": 0.0, "star_slack": 0.0})
		trk[side] = t
		t["lost"] = 0.0
		var r := HandShape.classify(h["points"], aspect, t["shape"], _release_gap(t), h.get("world", PackedVector3Array()))
		var palm_img: Vector2 = r["palm"]
		t["img_palm"] = palm_img
		t["gap"] = r["gap"]
		t["size"] = r["size"]
		t["at"] = _to_screen(palm_img, vp)
		# speeds, measured only when the camera has looked again (between looks the hand only seems to stop):
		# on the screen (for the brush), and in the picture in shoulder widths a second (for throws)
		var palm_s := _to_screen(palm_img, vp) / vp
		if fresh and look_dt > 0.0 and look_dt < 0.3:
			if t["palm_prev"].x >= 0.0:
				t["speed"] = lerpf(t["speed"], palm_s.distance_to(t["palm_prev"]) / look_dt, 0.5)
			if t["img_prev"].x >= 0.0:
				var d: Vector2 = (palm_img - t["img_prev"]) / unit / look_dt
				t["quick"] = lerpf(t["quick"], d.length(), 0.5)
				t["fall"] = lerpf(t["fall"], d.y, 0.5)
		if fresh:
			t["palm_prev"] = palm_s
			t["img_prev"] = palm_img
		var hgt := _height(palm_img)
		# the pinch: how tightly this hand holds it, and when it began to open (the stroke ends before that)
		var raw: String = r["doing"]
		var wide: bool = r["gap"] > 0.95
		# a MOVING pinch blurs and looks open when it is not: it is kept unless wide open (Small Magic's finding)
		if t["shape"] == "pinch" and raw != "pinch" and t["speed"] > 0.5 and not wide:
			raw = "pinch"
		# a moving pointing finger blurs too and looks half bent: kept unless the hand clearly changed shape
		if t["shape"] == "point" and raw == "rest" and t["speed"] > 0.5:
			raw = "point"
		if raw == "pinch" and fresh:
			t["gap_avg"] = lerpf(t["gap_avg"], r["gap"], 0.25) if t["shape"] == "pinch" else r["gap"]
		# three fingers blur while they draw too: kept unless the hand clearly opened or closed
		if t["shape"] == "three" and (raw == "rest" or raw == "point" or raw == "two") and t["speed"] > 0.5:
			raw = "three"
		var drawing_shape: bool = t["shape"] in ["pinch", "point", "three", "two"]
		if drawing_shape and raw != t["shape"] and t["raw_off_at"] < 0.0:
			t["raw_off_at"] = vote_clock   # the hand began to change shape (the stroke will end before this)
		elif raw in ["pinch", "point", "three", "two"]:
			t["raw_off_at"] = -1.0
		t["pinch_raw"] = raw == "pinch"
		if raw == t["raw"]:
			t["raw_t"] += rdt
		else:
			t["raw"] = raw
			t["raw_t"] = 0.0
		# a new shape must be seen so long, by the clock: begin a pinch 70 ms, point 160 ms, others 100 ms;
		# leaving a pinch (which cuts) 200 ms, 110 ms if wide open
		var hold := SHAPE_HOLD
		if t["shape"] == "pinch":
			hold = 0.11 if wide else 0.2
		elif t["shape"] == "point":
			hold = 0.15
		elif raw == "pinch":
			hold = PINCH_HOLD
		elif raw == "point":
			hold = POINT_HOLD
		if t["raw_t"] >= hold:
			t["shape"] = raw
		var g: String = t["shape"]
		if g != "fist":
			t["spent_fist"] = false
		if not (g == "open" and hgt > UP_H):
			t["spent_up"] = false
		# the brush: heavy smoothing on a still hand, almost none on a moving one
		var target := _to_screen(r["brush"], vp) / vp
		if fresh or t["brush"].x < 0.0:
			t["goal"] = Vector2(_euro(t["fx"], "x", target.x, look_dt), _euro(t["fx"], "y", target.y, look_dt))
		var goal: Vector2 = t.get("goal", target) * vp
		if t["brush"].x < 0.0:
			t["brush"] = goal
		else:   # eased every frame toward the filtered goal: quicker the further it has to go
			var gap_px: float = (goal - t["brush"]).length() / vp.x
			t["brush"] = (t["brush"] as Vector2).lerp(goal, 1.0 - exp(-rdt * 32.0 * (1.0 + 6.0 * gap_px)))
		var at := _to_screen(palm_img, vp)
		var still: bool = t["quick"] < STILL
		# --- laser: fist up by the face charges; thrown out, or opened, it fires; a fist again or lowered ends it ---
		match t["lz"]:
			"":
				if false:   # the one-fist laser is gone: the beam is the ki ring now (see _ki_input)
					t["lz"] = "charge"
					t["lz_t"] = 0.0
					t["base"] = r["size"]
			"charge":
				t["lz_t"] += rdt
				if g == "fist" and still:
					t["base"] = lerpf(t["base"], r["size"], clampf(rdt * 1.5, 0.0, 1.0))   # leaning in slowly is not a throw
				var fast: bool = t["quick"] > THROW_FAST
				var grown: bool = r["size"] > t["base"] * GROWN
				var opened: bool = g == "open" or r["open"] or r["loose"]
				var votes := int(fast) + int(grown) + int(opened)
				if t["lz_t"] > 0.25 and (votes >= 2 or (opened and t["lz_t"] > 0.5)):
					t["lz"] = "beam"
					t["lz_t"] = 0.0
				elif g != "fist" and not opened and t["lz_t"] > 0.25:
					t["slack"] += rdt
					if t["slack"] > 0.4:   # put away, only after a while: a glitch of a frame or two is not
						t["lz"] = ""
				elif g == "fist":
					t["slack"] = 0.0
				elif hgt < LOW_H and g == "fist":
					t["lz"] = ""   # lowered to the chest: that is the blast
				else:
					out["charge"] = maxf(out.get("charge", 0.0), clampf(t["lz_t"] / CHARGE_FULL, 0.0, 1.0))
					out["charge_at"] = at
					out["laser_armed"] = true
			"beam":
				t["lz_t"] += rdt
				if t["lz_t"] > 0.5 and (g == "fist" or hgt < LOW_H - 0.4 or t["lz_t"] > 6.0):
					t["lz"] = ""
					t["spent_fist"] = g == "fist"
				else:
					out["laser"] = true
					out["laser_at"] = at
					laser_side = side
		t["out"] = t["lz"] == "beam"
		# --- blast: a fist held still by the chest gathers; the hand opened lets it go ---
		if false:   # the gathered blast is gone (its code is kept for now)
			out["clasp"] = true
			out["clasp_at"] = at
			t["clasp_slack"] = 0.0
		elif blast_charge > 0.0 and g != "open" and g != "three" and g != "two" and not r["open"] and not r["loose"] and t.get("clasp_slack", 9.0) < 0.5:
			t["clasp_slack"] = t.get("clasp_slack", 0.0) + rdt   # a fist misread for a moment keeps gathering
			out["clasp"] = true
			out["clasp_at"] = at
		elif blast_charge > 0.0 and (g == "open" or g == "three" or g == "two" or r["open"] or r["loose"]):
			out["apart"] = true
			t["spent_fist"] = true
		# --- meteor: an open hand held still up by the face; brought down fast, it is thrown ---
		# --- meteor, three steps and none skipped: an open palm held up high; a fist made up there catches a star
		# (locked in the sky); the fist brought down fast throws it. Raising a hand alone never casts it. ---
		if g == "open" and hgt > METEOR_PALM_H and not t["spent_up"]:
			t["mpalm"] += rdt
			t["mpalm_at"] = vote_clock
			if t["mpalm"] >= METEOR_PALM_T:
				out["meteor_palm"] = true
				out["star_at"] = t.get("at", Vector2(-1, -1))
		elif g != "fist" and vote_clock - t["mpalm_at"] > METEOR_GRAB_T:
			t["mpalm"] = 0.0
		# any closing of the hand up there catches it (a fist overhead is often seen half-closed)
		var closing: bool = g == "fist" or (g != "open" and g != "three" and g != "two" and not r["open"])
		if not t["star"] and closing and hgt > METEOR_PALM_H * 0.6 and t["mpalm"] >= METEOR_PALM_T and vote_clock - t["mpalm_at"] < METEOR_GRAB_T:
			t["star"] = true
			t["star_t"] = 0.0
			t["star_slack"] = 0.0
			t["mpalm"] = 0.0
			t["lz"] = ""
		if t["star"]:
			t["star_t"] += rdt
			if g != "open":
				t["star_slack"] = 0.0
			else:
				t["star_slack"] += rdt   # only a clearly opened hand lets the star go
			if meteor_window > 0.0 and (t["fall"] > METEOR_DOWN_FALL or hgt < METEOR_DOWN_H):
				out["spread"] = true
				t["star"] = false
				t["spent_fist"] = true
				t["spent_up"] = true
			elif t["star_slack"] > 0.8 or t["star_t"] > METEOR_HOLD + METEOR_WINDOW + 0.5:
				t["star"] = false
			else:
				out["crossed"] = true
				out["star_at"] = t.get("at", Vector2(-1, -1))
		# (rock pillars are two hands at once: see after this loop)
		t["g"] = g
		t["hgt"] = hgt
		# --- flight: an open hand held low by the side is a thruster (never the shield) ---
		t["thrust"] = (g == "open" or r["open"] or r["loose"]) and hgt < THRUST_H and not t["out"]
		if t["thrust"]:
			if not t.get("thrust_was", false):
				t["tbase"] = t["size"]
			t["tbase"] = lerpf(t.get("tbase", t["size"]), t["size"], clampf(rdt * 0.3, 0.0, 1.0))
		t["thrust_was"] = t["thrust"]
		# --- shield, slow time, the pinch ---
		if (g == "open" or (r["loose"] and not t["out"])) and not t["thrust"]:
			opens += 1
		if (g == "three" or g == "two") and not t["out"]:
			out["point"] += 1   # thumb, first and middle out: time slows
		var draws: bool = g == "point" or g == "pinch" or ((g == "three" or g == "two") and (state == State.AIM or state == State.DRAW))
		if draws and not t["out"] and (not out["pinch"] or side == drawer):
			out["pinch"] = true
			out["pinch_side"] = side
			out["brush"] = t["brush"]
		out["info"] += "%s:%s %s " % ["왼" if palm_img.x < 0.5 else "오", SHAPE_NAMES.get(g, "-"), "위" if hgt > UP_H else ("아래" if hgt < LOW_H else "가운데")]
	if opens >= 2:
		out["open"] = 2
	elif out["point"] > 0:
		out["open"] = 1
	# --- rock pillars: both fists over the head a moment, then both brought down at once ---
	var up_fists := 0
	var down := 0
	var falling := 0
	for side in seen.keys():
		var t: Dictionary = trk[side]
		if t["g"] == "fist" and t["hgt"] > HEAD_H:
			up_fists += 1
		if t["hgt"] < LOW_H:
			down += 1
		if t["fall"] > THROW_FAST * 0.6:
			falling += 1
	if up_fists >= 2:
		out["raised"] = true
		for side in seen.keys():   # two fists up is the pillars, never a laser charging
			trk[side]["lz"] = ""
		out["charge"] = 0.0
		out["laser_armed"] = false
	var b := cam_body
	if b.get("ok", false) and b.has("pts"):
		var bp: PackedVector2Array = b["pts"]
		var sw: float = maxf(b["shoulder_w"], 0.05)
		var sh_side := signf(bp[1].x - bp[4].x)
		var wr_side := signf(bp[3].x - bp[6].x)
		var wr_y := (bp[3].y + bp[6].y) * 0.5
		var chest_up: bool = wr_y < b["shoulder_y"] + sw * 0.9 and wr_y > b["nose_y"] - sw * 0.7
		if wr_side != 0.0 and wr_side != sh_side and absf(bp[3].x - bp[6].x) > sw * 0.25 and absf(bp[3].x - bp[6].x) < sw * 1.2 and chest_up:
			out["x_cross"] = true
		if bind_window > 0.0 and wr_side == sh_side and absf(bp[3].x - bp[6].x) > sw * BIND_SPREAD:
			out["x_spread"] = true
	var body_down: bool = b.get("ok", false) and b["wrist_l_y"] > b["shoulder_y"] and b["wrist_r_y"] > b["shoulder_y"]
	pass   # (the sky sword is gone)
	_ki_input(out, rdt, seen.size())
	_punch_input(out, rdt, seen)
	if state == State.DRAW and trk.has(drawer) and seen.has(drawer):
		var dt_: Dictionary = trk[drawer]
		out["drawer_shape"] = "open" if dt_["g"] == "open" else dt_["g"]
	if slam_window > 0.0 and (down >= 2 or falling >= 2 or body_down or (seen.size() < 2 and falling >= 1)):
		out["lowered"] = true
		for side in seen.keys():
			trk[side]["spent_fist"] = true
	for side in trk.keys():
		if not seen.has(side):
			var t: Dictionary = trk[side]
			t["lost"] += rdt
			if side == drawer:
				out["drawer_gone"] = true
				out["drawer_shape"] = "gone"
			if t["lz"] == "beam" and t["lost"] < 0.6:   # the beam survives a short dropout
				out["laser"] = true
				out["laser_at"] = laser_at
			elif t["lost"] >= 0.6:
				t["lz"] = ""
			if t.get("star", false) and t["lost"] < 0.6:   # so does a caught star
				out["crossed"] = true
			if t["lost"] > 1.5:   # what a hand was doing is remembered this long after it is lost
				trk.erase(side)
	out["body_info"] = "몸 보임" if cam_body.get("ok", false) else "몸 안 보임 (화면 높이로 판단)"
	return out

## The ultimate's steps from the camera, measured on where wrists and fingertips are (two hands pressed together are
## often seen badly, so it goes by distances, generously): palms together, the triangle, raised, brought down.
func _ult_input(out: Dictionary, aspect: float, body_down: bool) -> void:
	var hs: Array = []
	for h in cam_hands:
		if trk.has(h.get("key", "")):
			hs.append(h)
	var A := Vector2(aspect, 1.0)
	var b := cam_body
	if hs.size() >= 2:
		var a: PackedVector3Array = hs[0]["points"]
		var c: PackedVector3Array = hs[1]["points"]
		var ta: Dictionary = trk[hs[0]["key"]]
		var tc: Dictionary = trk[hs[1]["key"]]
		var P := func(p: PackedVector3Array, i: int) -> Vector2:
			return Vector2(p[i].x, p[i].y)
		var palm: float = ((P.call(a, 0) - P.call(a, 9)) * A).length() * 0.5 + ((P.call(c, 0) - P.call(c, 9)) * A).length() * 0.5
		palm = maxf(palm, 0.01)
		var pa: Vector2 = (P.call(a, 0) + P.call(a, 9)) * 0.5
		var pc: Vector2 = (P.call(c, 0) + P.call(c, 9)) * 0.5
		var apart: float = ((pa - pc) * A).length() / palm
		var thumbs: float = ((P.call(a, 4) - P.call(c, 4)) * A).length() / palm
		var firsts: float = ((P.call(a, 8) - P.call(c, 8)) * A).length() / palm
		var hole: float = (((P.call(a, 4) + P.call(c, 4)) * 0.5 - (P.call(a, 8) + P.call(c, 8)) * 0.5) * A).length() / palm
		var no_fist: bool = ta["g"] != "fist" and tc["g"] != "fist"
		var vp := get_viewport().get_visible_rect().size
		if thumbs < ULT_TIP and firsts < ULT_TIP and hole > ULT_HOLE and no_fist:
			out["ult_tri"] = true
			out["ring_at"] = _to_screen((P.call(a, 4) + P.call(c, 4) + P.call(a, 8) + P.call(c, 8)) * 0.25, vp)
		elif apart < ULT_TOUCH and no_fist:
			out["ult_pray"] = true
			out["pray_at"] = _to_screen((pa + pc) * 0.5, vp)
		if no_fist and apart < 2.5 and ta["hgt"] > HEAD_H * 0.8 and tc["hgt"] > HEAD_H * 0.8:
			out["ult_up"] = true
		if ult_stage >= 3 and ((ta["hgt"] < LOW_H and tc["hgt"] < LOW_H) or (ta["fall"] > THROW_FAST * 0.6 and tc["fall"] > THROW_FAST * 0.6)):
			out["ult_down"] = true
	if b.get("ok", false) and b.has("pts"):   # hands pressed together are often seen as one, or lost: the wrists then
		var bp: PackedVector2Array = b["pts"]
		var sw: float = maxf(b["shoulder_w"], 0.05)
		var wrists_close: bool = (bp[3] - bp[6]).length() < sw * 0.6
		var wr_y := (bp[3].y + bp[6].y) * 0.5
		if false and wrists_close and hs.size() <= 1:   # (one hand seen is never palms together: it started the beam by itself)
			out["ult_pray"] = true
			out["pray_at"] = _to_screen((bp[3] + bp[6]) * 0.5 + Vector2(0, -sw * 0.4), get_viewport().get_visible_rect().size)
		if wrists_close and wr_y < b["nose_y"] - sw * 0.2:
			out["ult_up"] = true
		if ult_stage >= 3 and body_down:
			out["ult_down"] = true
	if ult_stage >= 3 and hs.size() < 2:   # the hands lost as they swing down: one falling fast is enough
		for h in hs:
			if trk[h["key"]]["fall"] > THROW_FAST * 0.6:
				out["ult_down"] = true

## The ki beam: palms pressed together gather (a light grows between them); then both hands made into a ring, thumbs
## together and first fingers together with a hole between, fire a beam from the ring's middle for as long as it is
## held. Its states live here, before the vote, so a palm-pair that wins it goes straight on.
func _ki_input(out: Dictionary, rdt: float, hands: int) -> void:
	var pray: bool = out.get("ult_pray", false)
	var ring: bool = out.get("ult_tri", false)
	if pray and not ring_beam:
		ki = minf(1.0, ki + rdt / KI_FULL)
		ki_window = KI_WINDOW
		ki_at = out.get("pray_at", ki_at)
	elif not ring_beam:
		ki_window = maxf(0.0, ki_window - rdt)
		if ki_window <= 0.0:
			ki = maxf(0.0, ki - rdt * 1.5)
	if ring and ki >= KI_MIN and not ring_beam:
		ring_beam = true
		ring_slack = 0.0
		ring_t = 0.0
	if ring_beam:
		ring_t += rdt
		if ring:
			ring_slack = 0.0
			ki_at = out.get("ring_at", ki_at)
		else:
			ring_slack += rdt
		var slack := RING_SLACK if hands >= 2 else RING_SLACK + 0.3   # hands lost from view: a little longer
		if ring_slack > slack or ring_t > 6.0:
			ring_beam = false
			ki = 0.0
			ki_window = 0.0
		else:
			out["laser"] = true
			out["laser_at"] = ki_at
	elif ki > 0.0:
		out["charge"] = ki
		out["charge_at"] = ki_at
		out["laser_armed"] = true
		if ring and ki < KI_MIN:
			pass

## Punches: both fists clenched below the head (above it is the pillars) for a moment; then, once gathered, each fist
## thrust out (grown toward the camera, or fast) fires one. A fist that has fired must come back before it fires again.
func _punch_input(out: Dictionary, rdt: float, seen: Dictionary) -> void:
	var fists := []
	for side in seen.keys():
		var t: Dictionary = trk[side]
		if t["g"] == "fist" and t["hgt"] < HEAD_H * 0.75 and t["quick"] < STILL * 1.6:   # held still below the head (rising fists = the pillars)
			fists.append(side)
	fists2_t = fists2_t + rdt if fists.size() >= 2 and not out["raised"] else 0.0
	out["fists2"] = fists2_t >= PUNCH_HOLD
	var ats := []
	for side in seen.keys():
		var t: Dictionary = trk[side]
		if t["g"] == "fist":
			ats.append(t["at"])
		var size: float = t.get("size", 0.0)
		if punch_shots <= 0:
			t["pbase"] = size
			t["punch_out"] = false
			continue
		if not t.get("punch_out", false):
			if t["quick"] < STILL:
				t["pbase"] = lerpf(t.get("pbase", size), size, clampf(rdt * 2.0, 0.0, 1.0))
			var thrust: bool = size > t.get("pbase", size) * PUNCH_GROW or t["quick"] > PUNCH_FAST
			if thrust and not out.get("punch", false) and t["g"] != "open":
				out["punch"] = true
				out["punch_at"] = t["at"]
				t["punch_out"] = true
				t["pout_t"] = 0.0
		else:
			t["pout_t"] = t.get("pout_t", 0.0) + rdt
			var back: bool = size < t.get("pbase", size) * 1.06 and t["quick"] < STILL
			if (back and t["pout_t"] > 0.12) or t["pout_t"] > 0.9:
				t["punch_out"] = false
	out["fist_ats"] = ats
	out["fists_open"] = fists.is_empty() and seen.size() >= 1 and not out.get("punch", false)

## Scripted run for headless checks: aim, draw a curve across the pillars, let go, then a laser.
## The demo: the slash only. Each one: three fingers (time slows), a line drawn across what stands, the hand opened
## (the cut). Between them the mage turns to face more of the town.
const SLASH_DEMO := [[0.3, Vector2(0.06, 0.44), Vector2(0.94, 0.4), 0.05], [4.6, Vector2(0.12, 0.2), Vector2(0.88, 0.62), 0.03],
	[9.2, Vector2(0.05, 0.47), Vector2(0.95, 0.5), 0.06], [13.6, Vector2(0.75, 0.12), Vector2(0.3, 0.7), 0.02], [18.2, Vector2(0.04, 0.38), Vector2(0.96, 0.46), 0.04]]
func _autoplay_input(vp: Vector2) -> Dictionary:
	var out := {"open": 0, "pinch": false, "pinch_side": "auto", "brush": Vector2.ZERO, "laser": false, "laser_at": Vector2.ZERO, "info": "auto"}
	for s in SLASH_DEMO:
		var lt: float = auto_t - s[0]
		if lt < 0.0 or lt > 1.6:
			continue
		if lt < 0.45:
			out["open"] = 1
		elif lt < 1.35:
			out["pinch"] = true
			var k := (lt - 0.45) / 0.9
			var a: Vector2 = s[1]
			var b: Vector2 = s[2]
			out["brush"] = (a.lerp(b, k) + Vector2(0, sin(k * PI * 2.0) * s[3])) * vp
	return out

# ================= frame =================
func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var rdt := clampf((now - last_us) / 1e6, 0.0, 0.1)   # real time, untouched by slow motion
	last_us = now
	if autoplay:
		auto_t += rdt
		if "--villagetest" in OS.get_cmdline_user_args():
			_village_test(auto_t - rdt, auto_t)
		if "--fxtest" in OS.get_cmdline_user_args():   # a still look at single spells: bind, then pillars, then the ward
			_fx_test(auto_t - rdt, auto_t)
		for a in OS.get_cmdline_user_args():   # --shots=<dir>: a picture of the screen every 0.75 s, to look at
			if a.begins_with("--shots=") and int(auto_t / _shot_dt()) != shot_i and auto_t < _shot_to():
				shot_i = int(auto_t / _shot_dt())
				get_viewport().get_texture().get_image().save_png(a.substr(8).path_join("shot_%03d.png" % shot_i))
		if auto_t > 23.0:
			var others := 0
			for k in casts.keys():
				if k != "slow" and k != "slash":
					others += casts[k]
			print("CLEAVE_SLASH %s slashes=%d cuts=%d house_cuts=%d other_spells=%d pieces=%d" % ["OK" if casts.get("slash", 0) >= 4 and house_cuts >= 1 and others == 0 else "FAIL", casts.get("slash", 0), cuts, house_cuts, others, get_tree().get_nodes_in_group("cuttable").size()])
			get_tree().quit()
	last_rdt = rdt
	if village != null:
		village.step(delta)
	if "--perf" in OS.get_cmdline_user_args():   # once a second: frame rate and where the time goes
		perf_t += rdt
		perf_n += 1
		perf_worst = maxf(perf_worst, rdt)
		if perf_t >= 1.0:
			print("PERF t=%.0f fps=%d worst=%.0fms cam=%.1fms proc=%.1fms phys=%.1fms draws=%d prims=%dk nodes=%d active_bodies=%d cuttable=%d" % [
				auto_t, perf_n, perf_worst * 1000.0, (cam_src.main_us / 1000.0) if cam_src != null else 0.0,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
				get_tree().get_nodes_in_group("cuttable").size()])
			perf_t = 0.0
			perf_n = 0
			perf_worst = 0.0
	_step_move(rdt)
	_step_flip(rdt)
	_step_shock(rdt)
	_step_cutfx(rdt)
	_step_quality(rdt)
	var raw := _read_input(rdt)   # still read: it keeps track of the hands (their shapes, where the finger is)
	var inp := _arbitrate(raw, rdt)   # the hand gestures again (three fingers: slow, draw, open: cut); only the slash is left
	last_info = inp.get("info", "")
	_step_aim(rdt)
	_step_mage(rdt, inp)
	for k in cd.keys():
		cd[k] = maxf(0.0, cd[k] - rdt)
	hint_t = maxf(0.0, hint_t - rdt)
	_step_charge(inp, rdt)
	_step_big(inp, rdt)
	_step_laser(inp, delta)
	_step_state(inp, rdt)
	_step_time(rdt)
	_step_floating(delta)
	_step_view(rdt)
	_step_ui(inp)
	if floor_rune != null:
		Runes.spin(floor_rune, rdt * 0.05)

func _step_state(inp: Dictionary, rdt: float) -> void:
	var open: int = inp["open"]
	var pinch: bool = inp["pinch"]
	if laser_on or laser_cool > 0.0 or big_busy or bind_after > 0.0:   # during the beam / a big spell, nothing else starts
		open = 0
		if state != State.DRAW:
			pinch = false
	# shield: both palms held a moment; drops a moment after
	if open >= 2 and state != State.DRAW and state != State.CUT and not laser_on:
		shield_t += rdt
		shield_off_t = 0.0
	else:
		shield_t = 0.0
		shield_off_t += rdt
	if shield_on:
		(shield.material_override as ShaderMaterial).set_shader_parameter("rot", Time.get_ticks_msec() * 0.0014)
	var want_shield := shield_t >= SHIELD_ON or (shield_on and shield_off_t < SHIELD_OFF)
	if want_shield and not shield_on and cd["shield"] > 0.0:
		_cooldown_hint("shield")
		want_shield = false
	if shield_on and not want_shield:
		_start_cd("shield")
	if want_shield != shield_on:
		shield_on = want_shield
		shield.visible = shield_on
		if shield_on:
			_cast_fx("shield")
			_shield_pop()
			if state == State.AIM:
				_leave_aim()
	match state:
		State.IDLE:
			aim_t = aim_t + rdt if open == 1 and not laser_on and not shield_on else 0.0
			if aim_t >= AIM_ON and (cd["slow"] > 0.0 or cd["slash"] > 0.0):
				_cooldown_hint("slow" if cd["slow"] >= cd["slash"] else "slash")
				aim_t = 0.0
			elif aim_t >= AIM_ON:
				state = State.AIM
				aim_idle = 0.0
				fov_target = BASE_FOV + WIDE
				_cast_fx("slow")
		State.AIM:
			if pinch and aim_anchor.x < 0.0:
				aim_anchor = inp["brush"]   # the line begins once the fingers move off from here
			elif not pinch:
				aim_anchor = Vector2(-1, -1)
			if pinch and (inp["brush"] as Vector2).distance_to(aim_anchor) >= get_viewport().get_visible_rect().size.x * 0.025:
				state = State.DRAW
				drawer = inp["pinch_side"]
				draw_lost = 0.0
				brush = inp["brush"]
				stroke.clear()
				stroke.append(aim_anchor)
				stroke.append(brush)
				aim_anchor = Vector2(-1, -1)
				stroke_times.clear()
				stroke_times.append(vote_clock - 0.05)
				stroke_times.append(vote_clock)
				stroke_gaps.clear()
				stroke_gaps.append(_drawer_gap())
				stroke_gaps.append(_drawer_gap())
			elif open == 0:
				aim_idle += rdt
				if aim_idle > AIM_LINGER:
					_leave_aim()
			else:
				aim_idle = 0.0
		State.DRAW:
			if pinch:
				draw_lost = 0.0
				brush = inp["brush"]
				if stroke[stroke.size() - 1].distance_to(brush) > 4.0:
					stroke.append(brush)
					stroke_times.append(vote_clock)
					stroke_gaps.append(_drawer_gap())
			else:
				# with the camera the cut is made by opening the hand wide; a fist takes the line back; any other
				# shape (three fingers, a half-bent finger) only pauses it. Mouse and autoplay: letting go cuts.
				var ds: String = inp.get("drawer_shape", "")
				if inp.get("drawer_gone", false):
					draw_lost += rdt
					if draw_lost > DRAW_GONE:
						_cancel_stroke()
				elif ds == "":
					draw_lost += rdt
					if draw_lost > DRAW_GRACE:
						_end_stroke()
				elif ds == "open":
					_end_stroke()
				elif ds == "fist":
					_cancel_stroke()
		State.CUT:
			cut_t += rdt
			_step_blade(rdt)
			if cut_seg >= cut_path.size() - 1 and after_t > HANG + BACK:
				_start_cd("slash")
				state = State.IDLE
				after_t = -1.0
				aim_t = 0.0

## The line drawn is let go without cutting: back to slow time, aiming.
func _cancel_stroke() -> void:
	stroke.clear()
	state = State.AIM
	aim_idle = 0.0
	_say("선 취소", Color(0.8, 0.8, 0.85))

func _leave_aim() -> void:
	aim_anchor = Vector2(-1, -1)
	if state == State.AIM or state == State.DRAW:
		_start_cd("slow")
	state = State.IDLE
	stroke.clear()
	fov_target = BASE_FOV
	aim_t = 0.0

func _path_length(p: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, p.size()):
		l += p[i - 1].distance_to(p[i])
	return l

func _end_stroke() -> void:
	var vp := get_viewport().get_visible_rect().size
	# the stroke ends where the brush was just before the fingers began to open: as they open the finger springs,
	# and that flick must not be part of the cut (idea from Small Magic's hand casting)
	if trk.has(drawer) and stroke.size() == stroke_times.size() and stroke.size() == stroke_gaps.size():
		var ref: float = trk[drawer]["raw_off_at"]
		if ref < 0.0:
			ref = vote_clock - draw_lost
		# the last point 60-250 ms before the fingers began to open at which they were still close; else 130 ms back
		var keep_n := -1
		for i in stroke.size():
			var age := ref - stroke_times[i]
			if age >= 0.06 and age <= 0.25 and stroke_gaps[i] < 0.36:
				keep_n = i + 1
		if keep_n < 0:
			for i in stroke.size():
				if ref - stroke_times[i] >= 0.13:
					keep_n = i + 1
		if keep_n >= 2:
			stroke.resize(keep_n)
			stroke_times.resize(keep_n)
			stroke_gaps.resize(keep_n)
	# simplify: points at least 18 px apart, so each cut segment is meaningful
	var path := PackedVector2Array()
	for p in stroke:
		if path.is_empty() or path[path.size() - 1].distance_to(p) >= 18.0:
			path.append(p)
	if path.size() >= 1 and path[path.size() - 1] != stroke[stroke.size() - 1]:
		path.append(stroke[stroke.size() - 1])
	var length := _path_length(path)
	if path.size() < 2 or length < SHORTEST * vp.x:
		stroke.clear()
		state = State.AIM
		aim_idle = 0.0
		return
	state = State.CUT
	cut_path = path
	cut_len = length
	cut_head = 0.0
	cut_seg = 0
	cut_t = 0.0
	sweep_time = clampf(length / vp.x * 0.35, 0.22, 0.6)
	stroke_no += 1
	after_t = -1.0

## The blade of light runs from the start of the drawn path to its end, cutting segment by segment.
func _step_blade(rdt: float) -> void:
	if cut_t < FLASH_T:
		return
	if cut_seg < cut_path.size() - 1:
		if cut_head == 0.0:
			fov = BASE_FOV - PUNCH * 0.5
			_cast_fx("slash")
			_impact(0.5, 0.0, false)
		cut_head = minf(cut_len, cut_head + cut_len * rdt / sweep_time)
		var walked := 0.0
		for i in cut_path.size() - 1:
			walked += cut_path[i].distance_to(cut_path[i + 1])
			if i >= cut_seg and walked <= cut_head + 0.5:
				_cut_segment(cut_path[i], cut_path[i + 1])
				cut_seg = i + 1
		shake = minf(1.0, shake + rdt * 3.0)
		if cut_seg >= cut_path.size() - 1:
			_lay_seam(cut_path)
			_impact(1.0, 0.05)
			_air_cut(cut_path)   # a real cut: the air sheared along it, dust and grit thrown up under it
			if true:   # Small Magic's instant: indigo and gold, the dark with slivers, back through gold
				var vpc := get_viewport().get_visible_rect().size
				var ca: Vector2 = cut_path[0] / vpc
				var cb: Vector2 = cut_path[cut_path.size() - 1] / vpc
				cut_mat.set_shader_parameter("cut_line", Vector4(ca.x, ca.y, cb.x, cb.y))
				cut_mat.set_shader_parameter("size", vpc)
				cutfx_t = 0.0
				hitstop = maxf(hitstop, 0.42)   # the instant is held: its holding is its weight
			fov = BASE_FOV - PUNCH
			fov_target = BASE_FOV
			shake = 1.0
			after_t = 0.0

func _step_time(rdt: float) -> void:
	var ts := 1.0
	match state:
		State.AIM, State.DRAW:
			ts = SLOW
		State.CUT:
			if cut_t < FLASH_T:
				ts = 0.0001
			elif after_t < 0.0:
				ts = AFTER
			else:
				after_t += rdt
				ts = AFTER if after_t < HANG else lerpf(AFTER, 1.0, clampf((after_t - HANG) / BACK, 0.0, 1.0))
	if hitstop > 0.0:   # the breath at the moment a spell lands
		hitstop -= rdt
		ts = 0.02
	Engine.time_scale = ts

func _step_floating(delta: float) -> void:
	for b in get_tree().get_nodes_in_group("floating"):
		var body := b as RigidBody3D
		if not body.freeze:
			continue
		var ph: float = body.get_meta("float_phase") + delta * 1.6
		body.set_meta("float_phase", ph)
		var o: Vector3 = body.get_meta("float_origin")
		body.position = o + Vector3(sin(ph) * 1.2, sin(ph * 2.0) * 0.35, cos(ph) * 0.6)

func _step_view(rdt: float) -> void:
	fov = lerpf(fov, fov_target, clampf(rdt * 8.0, 0.0, 1.0))
	cam.fov = fov
	shake = maxf(0.0, shake - rdt * 2.0)
	var s := shake * shake * 0.6 + (0.08 if laser_on else 0.0)
	var i := kicks.size() - 1
	while i >= 0:   # each kick: a sharp attack (1/60 s) and a fast fall
		kicks[i][1] += rdt
		if kicks[i][1] > 1.5:
			kicks.remove_at(i)
		else:
			s += kicks[i][0] * exp(-5.5 * kicks[i][1]) * clampf(kicks[i][1] * 60.0, 0.0, 1.0)
		i -= 1
	shake_clock += rdt
	if shake_clock >= 1.0 / 30.0:   # a new offset only 30 times a second: a drawn, stuttering shake
		shake_clock = 0.0
		shake_off = Vector2(randf_range(-1, 1), randf_range(-1, 1))
	s = minf(s, 2.0)
	cam.h_offset = shake_off.x * 0.12 * s
	cam.v_offset = shake_off.y * 0.12 * s

func _step_ui(inp: Dictionary) -> void:
	var empty := PackedVector2Array()
	if state == State.DRAW:
		line_core.points = stroke
		line_glow.points = stroke
		line_hot.points = empty
		line_core.width = 6.0
		line_glow.width = 22.0
	elif state == State.CUT and after_t < 0.15:
		line_core.points = cut_path
		line_glow.points = cut_path
		line_glow.width = 30.0
		line_core.width = 9.0
		var hot := PackedVector2Array()   # the part the blade has run along, white hot
		var walked := 0.0
		for i in cut_path.size():
			if i > 0:
				walked += cut_path[i - 1].distance_to(cut_path[i])
			if walked > cut_head:
				break
			hot.append(cut_path[i])
		line_hot.points = hot
	else:
		line_core.points = empty
		line_glow.points = empty
		line_hot.points = empty
	brush_dot.visible = state == State.DRAW or (state == State.AIM and inp["pinch"])
	brush_dot.position = brush if state == State.DRAW else inp["brush"]
	var tint_a := 0.0
	var flash_a := 0.0
	match state:
		State.AIM, State.DRAW:
			tint_a = 0.28   # (Small Magic: the world held, dimmed toward indigo while the line is drawn)
		State.CUT:
			tint_a = 0.0 if cutfx_t < 0.4 else (0.55 if after_t < 0.0 else maxf(0.0, 0.55 - after_t * 1.2))   # (none under the instant: its two colours are made from the day itself)
			if cut_t < FLASH_T:
				flash_a = 0.8
			elif after_t >= 0.0:
				flash_a = maxf(0.0, 0.7 - after_t * 4.0)
	tint.color.a = 0.0 if (state == State.CUT and cutfx_t < 0.4) else lerpf(tint.color.a, maxf(tint_a, dark), 0.35)
	white *= exp(-7.0 * last_rdt)
	flash.color.a = maxf(flash_a, white)
	ink = maxf(0.0, ink - last_rdt)
	ink_rect.visible = ink > 0.0
	# colour drains while time is slow (and while a big spell darkens the day)
	var sat := 1.0
	if state == State.AIM or state == State.DRAW:
		sat = 0.55
	elif state == State.CUT and after_t < HANG:
		sat = 1.0
	sat = minf(sat, 1.0 - dark * 0.8)
	env.adjustment_saturation = lerpf(env.adjustment_saturation, sat, clampf(last_rdt * 10.0, 0.0, 1.0))
	_step_gauge()
	skel.queue_redraw()
	# the camera picture: bottom-left, a quarter of the screen wide; the prompt just above it
	var vp := get_viewport().get_visible_rect().size
	var asp: float = cam_src.aspect if cam_src != null and cam_src.aspect > 0.0 else 4.0 / 3.0
	var fh := vp.y * (0.36 if cam_big else 0.2)
	var fw := fh * asp
	var margin := vp.x * 0.016
	cam_frame.visible = cam_src != null or ui_preview
	cam_frame.size = Vector2(fw, fh)
	cam_frame.position = Vector2(margin, vp.y - fh - margin)
	if cam_frame.visible:
		prompt.position = Vector2(margin - 40, cam_frame.position.y - 58)
		prompt.size = Vector2(fw + 80, 50)
	else:
		prompt.position = Vector2(vp.x * 0.5 - 500, vp.y - 90)
		prompt.size = Vector2(1000, 50)
	if cam_src != null and cam_src.preview != null and preview_rect.texture != cam_src.preview:
		preview_rect.texture = cam_src.preview
	help_t -= last_rdt
	help.modulate.a = clampf(help_t / 2.0, 0.0, 1.0)
	help.text = "참격\n\n오른손 엄지 · 검지 · 중지를 펴면 시간이 느려집니다\n그 손 그대로 움직여 선을 긋고, 손을 펴면 벱니다\n주먹을 쥐면 취소\n\n왼손 검지로 가리키는 쪽으로 걷기\n왼손을 옆으로 쓸면 책장 넘기기\n\nSpace · 마우스로 긋기   WASD 걷기   R 다시   H 숨기기\nC 쿨타임 (%s)   I 인식 정보 (%s)   Tab 카메라 크기   K 그래픽   T 시간" % [
		"끔" if dev_mode else "켬", "보임" if show_dbg else "숨김"]
	dbg.visible = show_dbg
	if show_dbg:
		var src := "웹캠: %s" % cam_src.status if cam_src != null else ("자동 테스트" if autoplay else "키보드/마우스")
		var why := "-"
		if caster != "":
			why = "%s 잠금 중 (다른 마법 막힘)" % SPELL_LONG[caster]
		elif rest_t > 0.0:
			why = "방금 끝나서 쉬는 중 %.1f초" % rest_t
		elif lead != "none" and lead_share < VOTE_SHARE:
			why = "점수 부족 (%d%% / %d%% 필요)" % [int(lead_share * 100), int(VOTE_SHARE * 100)]
		elif lead != "none" and lead != "slow" and cd.get(lead, 0.0) > 0.0:
			why = "쿨타임"
		dbg.text = "%s   시간 x%.2f   자른 수 %d\n손: %s   몸: %s\n후보 점수: %s\n상태: %s" % [
			src, Engine.time_scale, cuts, inp["info"] if inp["info"] != "" else "-", inp.get("body_info", "-"), vote_text, why]
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_H:
		help_t = 9999.0 if help_t < 2.0 else 0.0
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_I:
		show_dbg = not show_dbg
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_TAB:
		cam_big = not cam_big
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_1 and caster == "":
		var np: int = e.keycode - KEY_1
		if np != book_page:
			var dir := 1.0 if np > book_page else -1.0
			book_page = np
			_show_page(dir)
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_T:   # the day: fast, held, as it goes
		tod_speed = 30.0 if tod_speed == 1.0 else (0.0 if tod_speed == 30.0 else 1.0)
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_K:
		quality = (quality + 2) % 3
		_apply_quality()
		_say("그래픽: %s" % ["낮음", "중간", "높음"][quality], Color(0.85, 0.85, 0.9))
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_N:
		lean0 = {}
		_say("자세 기준 다시 잡는 중 - 편하게 앉거나 서 있어요", Color(0.8, 0.9, 1.0))
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_G and wizard != null:
		wizard.shown = not wizard.shown
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_C:
		dev_mode = not dev_mode
		for k in cd.keys():
			cd[k] = 0.0
		_say("쿨타임 끔 (개발 모드)" if dev_mode else "쿨타임 켬", Color(0.9, 0.9, 0.9))
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_R:
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()

# ================= the cut =================
## Cut whatever one segment of the drawn path crosses (the sheet through the eye and its two ends).
func _cut_segment(a2: Vector2, b2: Vector2) -> void:
	var eye := cam.global_position
	var da := cam.project_ray_normal(a2)
	var db := cam.project_ray_normal(b2)
	var n := da.cross(db)
	if n.length() < 1e-6:
		return
	n = n.normalized()
	var wedge := da.angle_to(db)
	var pieces := get_tree().get_nodes_in_group("cuttable").size()
	for node in get_tree().get_nodes_in_group("cuttable"):
		var body := node as RigidBody3D
		if body.get_meta("born", -1) == stroke_no:
			continue   # a piece made by this stroke is not cut again by it
		var mi := body.get_node_or_null("Mesh") as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box := mi.global_transform * mi.mesh.get_aabb()
		var c := box.get_center()
		var r := box.size.length() * 0.5
		var dist := n.dot(c - eye)
		if absf(dist) > r * 0.9:
			continue
		var on := (c - eye) - n * dist
		if on.length() > REACH or on.length() < 0.3:
			continue
		var d := on.normalized()
		var spread := atan2(r, on.length())
		if d.angle_to(da) + d.angle_to(db) > wedge + 2.0 * spread:
			continue
		if pieces + 1 > MAX_PIECES:
			return
		pieces += 1
		cuts += 1
		_split(body, mi, eye, n, stroke_no)
	# the town's houses too: one the sheet goes through is taken out of the town and cut like anything else
	if village != null:
		if house_stroke != stroke_no:
			house_stroke = stroke_no
			house_in_stroke = 0
		var took := 0
		for e in village.standing_boxes(eye, REACH):
			var box: AABB = e[1]
			var c := box.get_center()
			var r := box.size.length() * 0.5
			var dist := n.dot(c - eye)
			if absf(dist) > r * 0.8:
				continue
			var on := (c - eye) - n * dist
			if on.length() > REACH or on.length() < 1.0:
				continue
			var d := on.normalized()
			if d.angle_to(da) + d.angle_to(db) > wedge + 2.0 * atan2(r * 0.7, on.length()):
				continue
			if took >= 2 or house_in_stroke >= [2, 4, 6][quality] or pieces + 2 > MAX_PIECES:
				break
			var got: Dictionary = village.take(e[0])
			if got.is_empty():
				continue
			took += 1
			pieces += 2
			cuts += 1
			house_cuts += 1
			house_in_stroke += 1
			var hb := RigidBody3D.new()
			hb.freeze = true
			hb.mass = 40.0
			hb.set_meta("building", true)
			hb.set_meta("stroke_dir", (db - da).normalized())
			var hm := MeshInstance3D.new()
			hm.name = "Mesh"
			hm.mesh = got["mesh"]
			hm.material_override = _house_mat(got["color"])
			hb.add_child(hm)
			add_child(hb)
			hb.global_transform = got["xf"]
			_split(hb, hm, eye, n, stroke_no, 0.0)

## Cut one body along the sheet (eye, normal n) into two dynamic halves, using CSG intersection.
func _split(body: RigidBody3D, mi: MeshInstance3D, eye: Vector3, n: Vector3, born: int, push := 2.0) -> void:
	var xf := mi.global_transform
	var src_mat := mi.material_override
	var on_plane := xf.origin - n * n.dot(xf.origin - eye)
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var basis := Basis.looking_at(n, up)
	var lin := body.linear_velocity
	_loosen(body)
	body.remove_from_group("cuttable")
	body.remove_from_group("floating")
	body.visible = false
	body.process_mode = Node.PROCESS_MODE_DISABLED
	var halves: Array[CSGMesh3D] = []
	for side in [1.0, -1.0]:
		var csg := CSGMesh3D.new()
		csg.mesh = mi.mesh
		csg.material = src_mat
		add_child(csg)
		csg.global_transform = xf
		var cutter := CSGBox3D.new()
		cutter.size = Vector3(60, 60, 60)
		cutter.operation = CSGShape3D.OPERATION_INTERSECTION
		cutter.material = cut_face_mat
		csg.add_child(cutter)
		cutter.global_transform = Transform3D(basis, on_plane + n * 30.0 * side)
		halves.append(csg)
	await get_tree().process_frame
	for i in halves.size():
		var csg := halves[i]
		var side: float = 1.0 if i == 0 else -1.0
		var m: ArrayMesh = csg.bake_static_mesh()
		var csg_xf := csg.global_transform
		csg.queue_free()
		if m == null or m.get_surface_count() == 0:
			continue
		var half := RigidBody3D.new()
		var hm := MeshInstance3D.new()
		hm.name = "Mesh"
		hm.mesh = m
		half.add_child(hm)
		var cs := CollisionShape3D.new()
		cs.shape = m.create_convex_shape()
		half.add_child(cs)
		half.set_meta("born", born)
		half.add_to_group("cuttable")
		add_child(half)
		half.global_transform = csg_xf
		if body.has_meta("building"):   # a house: what is below the cut stands; what is above slides off down the cut face
			var upper := (n * side).y > 0.0
			half.mass = 40.0
			half.set_meta("building", true)
			if not upper:
				half.freeze = true
			else:
				var down_slope := (Vector3.DOWN - n * n.dot(Vector3.DOWN))
				var along: Vector3 = body.get_meta("stroke_dir", Vector3.ZERO)
				along = (along - n * n.dot(along)).normalized()   # the way the blade went, in the cut face
				half.linear_velocity = Vector3.UP * 5.5 + along * 1.2   # (Small Magic: what was above the cut is thrown up off it, and hangs while time is slow)
				half.angular_velocity = Vector3(randf_range(-0.4, 0.4), randf_range(-0.3, 0.3), randf_range(-0.4, 0.4))
				var slick := PhysicsMaterial.new()
				slick.friction = 0.12
				half.physics_material_override = slick
				half.set_meta("slide", true)
			half.set_meta("cut_t", vote_clock)
		else:
			half.linear_velocity = lin + n * side * push + Vector3.UP * 3.0
		if not body.has_meta("building"):
			half.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))
	body.queue_free()

## The seam of light, left in the world along the whole drawn path (LAY m before the eye).
func _lay_seam(path: PackedVector2Array) -> void:
	if path.size() < 2:
		return
	var im := ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var pts: Array[Vector3] = []
	for p in path:
		pts.append(cam.project_position(p, LAY))
	var to_eye := (cam.global_position - pts[0]).normalized()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in pts.size():
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, pts.size() - 1)]
		var side := (b - a).cross(to_eye).normalized()
		var w := 0.05 * (0.25 + 0.75 * float(i) / (pts.size() - 1))   # the seam of gold light (Small Magic)
		im.surface_set_color(Color(1.0, 0.85, 0.5, 1.0))
		im.surface_add_vertex(pts[i] + side * w)
		im.surface_set_color(Color(1.0, 0.85, 0.5, 1.0))
		im.surface_add_vertex(pts[i] - side * w)
	im.surface_end()
	var mat := seam_mat.duplicate() as StandardMaterial3D
	mi.material_override = mat
	var tw := create_tween()
	tw.tween_interval(SEAM * 0.6)
	tw.tween_property(mat, "albedo_color:a", 0.0, SEAM * 0.4)
	tw.tween_callback(mi.queue_free)

# ================= one spell at a time =================
const HAND_BONES := [[0, 1], [1, 2], [2, 3], [3, 4], [0, 5], [5, 6], [6, 7], [7, 8], [5, 9], [9, 10], [10, 11], [11, 12],
	[9, 13], [13, 14], [14, 15], [15, 16], [13, 17], [17, 18], [18, 19], [19, 20], [0, 17]]
const SHAPE_NAMES := {"open": "펴짐", "fist": "주먹", "pinch": "OK", "point": "검지", "two": "브이", "three": "세손가락", "rest": "-", "none": "-"}

## Which spell this frame's pose looks like. Body poses come first; with an arm over the shoulder, hand shapes are
## only a pose on the way somewhere and count as nothing.
func _gesture_label(inp: Dictionary) -> String:
	if ring_beam or inp.get("ult_pray", false) or inp.get("ult_tri", false):
		return "laser"   # palms pressed together (or the ring) are never the shield, nor crossed arms
	if inp.get("x_cross", false) and punch_shots == 0 and punch_gather <= 0.0:
		return "bind"   # crossed arms with clenched hands are the bind, not the punches
	if inp.get("fists2", false) or punch_shots > 0 or punch_gather > 0.0:
		return "punch"
	if inp.get("crossed", false) or (inp.get("meteor_palm", false) and inp["open"] < 2):
		return "meteor"
	if inp.get("raised", false):
		return "earth"
	if inp.get("clasp", false):
		return "blast"
	if inp.get("arms_up", false):
		return "none"
	if inp["laser"] or inp.get("charge", 0.0) > 0.0 or inp.get("laser_armed", false):
		return "laser"
	if inp["open"] >= 2:
		return "shield"
	if inp["open"] == 1 or (inp["pinch"] and state != State.IDLE):
		return "slow"
	return "none"

## Votes on the gesture, hands casting to one spell at a time, and returns the input with everything that is not
## the owning spell's switched off.
func _arbitrate(inp: Dictionary, rdt: float) -> Dictionary:
	vote_clock += rdt
	var label := _gesture_label(inp)
	if label != "slow":   # the slash is the only spell now: every other pose is nothing
		label = "none"
	if false:   # (one page only: the slash)
		label = BOOK[book_page] if _gesture_ok(inp, BOOK[book_page]) else "none"
	votes.append([vote_clock, label])
	while not votes.is_empty() and votes[0][0] < vote_clock - VOTE_WINDOW:
		votes.pop_front()
	if flip_lock > 0.0:   # the page was just turned: that sweep is no spell
		votes.clear()
	var count := {}
	for v in votes:
		count[v[1]] = count.get(v[1], 0) + 1
	lead = "none"
	lead_share = 0.0
	var parts := []
	for k in count.keys():
		var share := float(count[k]) / votes.size()
		if share > lead_share:
			lead = k
			lead_share = share
		if k != "none":
			parts.append("%s %d%%" % [SPELL_LONG.get(k, k), int(share * 100)])
	vote_text = ", ".join(parts) if not parts.is_empty() else "없음"
	rest_t = maxf(0.0, rest_t - rdt)
	if caster != "":
		if _owner_active(inp):
			owner_idle = 0.0
		else:
			owner_idle += rdt
			if owner_idle > LOSE:
				caster = ""
				rest_t = REST
	if caster == "" and rest_t <= 0.0 and vote_clock >= VOTE_WINDOW and lead != "none" and lead_share >= VOTE_SHARE:
		caster = lead
		owner_idle = 0.0
		if cam_src == null and lead in BOOK and BOOK.find(lead) != book_page:   # keyboard and demo: the book follows
			var dir := 1.0 if BOOK.find(lead) > book_page else -1.0
			book_page = BOOK.find(lead)
			_show_page(dir)
		if log_on:
			_log("%s  시작: %s   | 후보 %s | 손 %s" % [Time.get_time_string_from_system(), SPELL_LONG.get(lead, lead), vote_text, last_info])
	var g := inp.duplicate()
	if caster != "shield" and caster != "slow":
		g["open"] = 0
	elif caster == "slow":
		g["open"] = mini(g["open"], 1)
	if caster != "slow":
		g["pinch"] = false
	if caster != "laser":
		g["laser"] = false
		g["charge"] = 0.0
		for s in trk.keys():
			trk[s]["out"] = false
			trk[s]["armed"] = 0.0
	if caster != "earth":
		g["raised"] = false
		g["lowered"] = false
	if caster != "blast":
		g["clasp"] = false
		g["apart"] = false
	if caster != "meteor":
		g["crossed"] = false
		g["spread"] = false
	if caster != "bind":
		g["x_cross"] = false
		g["x_spread"] = false
	if caster != "punch":
		g["fists2"] = false
		g["punch"] = false
	return g

func _owner_active(inp: Dictionary) -> bool:
	match caster:
		"shield":
			return shield_on or shield_t > 0.0
		"slow":
			return state != State.IDLE or aim_t > 0.0
		"laser":
			return laser_on or inp["laser"] or inp.get("laser_armed", false) or inp.get("charge", 0.0) > 0.0 or ring_beam or inp.get("ult_pray", false)
		"earth":
			return raise_t > 0.0 or slam_window > 0.0
		"blast":
			return blast_charge > 0.02 or clasp_was
		"meteor":
			return meteor_t > 0.0 or meteor_window > 0.0 or inp.get("meteor_palm", false) or inp.get("crossed", false)
		"bind":
			return bind_t > 0.0 or bind_window > 0.0 or inp.get("x_cross", false)
		"punch":
			return punch_gather > 0.0 or punch_shots > 0 or inp.get("fists2", false) or not punches_live.is_empty()
	return false

func _start_cd(k: String) -> void:
	if not dev_mode:
		cd[k] = COOLDOWN[k]

## A spell goes off: its name big in its colour, a flash of its colour over the screen, a jolt.
## Sound hook: plays res://cleave/sfx/<name>.ogg if it exists (none yet: silent).
func _sfx(name: String) -> void:
	var p := "res://cleave/sfx/%s.ogg" % name
	if not ResourceLoader.exists(p):
		return
	var a := AudioStreamPlayer.new()
	a.stream = load(p)
	add_child(a)
	a.play()
	a.finished.connect(a.queue_free)

func _cast_fx(k: String) -> void:
	_sfx("cast_" + k)
	cast_zoom = 1.0
	if false:   # (no rune embers at the feet any more: realistic look)
		SmallMagicFx.rune_embers(self, wizard.global_position + Vector3.UP * 0.05, 1.1, SPELL_COLOR.get(k, Color(1, 0.8, 0.6)), 0.6, [0.4, 0.7, 1.0][quality])
	casts[k] = casts.get(k, 0) + 1
	if log_on:
		_log("%s  발동: %s   | 후보 %s | 손 %s" % [Time.get_time_string_from_system(), SPELL_LONG.get(k, k), vote_text, last_info])
	var c: Color = SPELL_COLOR[k]
	_say("%s %s!" % [SPELL_ICON[k], SPELL_LONG[k]], c)
	burst.color = Color(c.r, c.g, c.b, 0.0)   # no coloured screen flash
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(burst, "color:a", 0.0, 0.6)
	shake = maxf(shake, 0.5)

func _shield_pop() -> void:
	shield.scale = Vector3(0.6, 0.3, 0.6)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(shield, "scale", Vector3(2.3, 0.9, 2.3), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_impact(0.3, 0.0, false)
	var m := shield.material_override as ShaderMaterial   # it is written round from its rim, flashing, then settles
	var tw2 := create_tween()
	tw2.set_ignore_time_scale(true)
	tw2.tween_method(func(k: float):
		m.set_shader_parameter("reveal", k)
		m.set_shader_parameter("hit", 1.0 - k), 0.0, 1.0, 0.45)

## What the camera sees, drawn over the webcam picture: arms, each hand's bones (white when pinching, warm when
## pointing, the spell's colour while it is cast, over a dark outline so they show on a pale wall), the brush point,
## and each hand's shape written large along the bottom.
func _draw_skel() -> void:
	if cam_src == null:
		return
	var s := skel.size
	var asp: float = cam_src.aspect
	var w := minf(s.x, s.y * asp)
	var h := w / asp
	var o := (s - Vector2(w, h)) * 0.5
	var outline := Color(0.067, 0.047, 0.133, 0.6)
	if cam_body.get("ok", false) and cam_body.has("pts"):
		var bp: PackedVector2Array = cam_body["pts"]
		for chain in [[1, 2, 3], [4, 5, 6], [1, 4]]:
			for i in chain.size() - 1:
				var p0 := o + bp[chain[i]] * Vector2(w, h)
				var p1 := o + bp[chain[i + 1]] * Vector2(w, h)
				skel.draw_line(p0, p1, outline, 6.0)
				skel.draw_line(p0, p1, Color(GOLD.r, GOLD.g, GOLD.b, 0.7), 3.0)
	var font := ThemeDB.fallback_font
	var words: Array = []
	for hand in cam_hands:
		var pts: PackedVector3Array = hand["points"]
		var tr: Dictionary = trk.get(hand.get("key", ""), {})
		var shape: String = tr.get("shape", "none")
		var col := Color(GOLD.r, GOLD.g, GOLD.b, 0.9)
		if shape == "pinch":
			col = Color(1, 1, 1)
		elif shape == "point":
			col = Color(1.0, 0.914, 0.659)
		if caster != "":
			col = col.lerp(SPELL_COLOR[caster], 0.6)
		for b in HAND_BONES:
			var p0 := o + Vector2(pts[b[0]].x * w, pts[b[0]].y * h)
			var p1 := o + Vector2(pts[b[1]].x * w, pts[b[1]].y * h)
			skel.draw_line(p0, p1, outline, 5.0)
			skel.draw_line(p0, p1, col, 2.5)
		var tip := o + Vector2(pts[8].x * w, pts[8].y * h)
		if shape == "pinch":
			tip = (tip + o + Vector2(pts[4].x * w, pts[4].y * h)) * 0.5
			skel.draw_arc(tip, 11.0, 0.0, TAU, 24, Color(1, 1, 1), 2.5)
		skel.draw_circle(tip, 5.0, Color(1, 1, 1))
		var palm := o + Vector2(pts[9].x * w, pts[9].y * h)
		words.append([palm.x, "%s %s" % [SHAPE_ICON.get(shape, "·"), SHAPE_NAMES.get(shape, "-")]])
	words.sort_custom(func(x, y): return x[0] < y[0])   # left hand's word on the left
	var fs := int(clampf(h * 0.09, 18.0, 44.0))
	for i in words.size():
		var text: String = words[i][1]
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := s.x * (0.25 + 0.5 * i) - tw * 0.5 if words.size() > 1 else (s.x - tw) * 0.5
		var at := Vector2(x, s.y - fs * 0.6)
		skel.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.03, 0.02, 0.08, 0.9))
		skel.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))

## One line over the camera picture: the single next thing to do. And the spell bar: which spell is being cast,
## how far its charge or hold has got, and which are cooling down. A gesture not yet locked in fills its ring.
func _step_gauge() -> void:
	var text := ""
	var prog := 0.0
	var shown := caster
	match caster:
		"":
			if lead != "none" and lead_share > 0.25 and rest_t <= 0.0:
				shown = lead
				prog = lead_share / VOTE_SHARE
				text = ""
			elif cam_src != null and cam_hands.is_empty():
				text = "손을 카메라에 보여 주세요"
			elif cam_src != null or ui_preview:
				var k: String = BOOK[book_page]
				text = "오른손 세 손가락을 펴서 시간을 늦추세요" if k == "slow" else SPELL_LONG[k]
			else:
				text = ""
		"shield":
			text = "방패! 손을 내리면 꺼져요" if shield_on else "양손을 편 채로 잠깐"
			prog = 1.0 if shield_on else shield_t / SHIELD_ON
		"slow":
			match state:
				State.AIM:
					text = "그대로 움직여 벨 선을 그으세요"
					prog = 1.0
				State.DRAW:
					shown = "slash"
					text = "손을 펴면 벱니다  ·  주먹은 취소"
					prog = clampf(_path_length(stroke) / (get_viewport().get_visible_rect().size.x * 0.4), 0.0, 1.0)
				State.CUT:
					shown = "slash"
					text = ""
					prog = 1.0
				_:
					text = "엄지 · 검지 · 중지"
					prog = aim_t / AIM_ON
		"laser":
			if laser_on:
				text = "빔 발사 중! 동그라미를 풀면 멈춰요"
				prog = 1.0
			elif charge >= KI_MIN:
				text = "기가 모였어요 - 양손으로 동그라미!"
				prog = charge
			else:
				text = "🙏 합장한 채 기를 모아요"
				prog = charge
		"punch":
			if punch_shots > 0:
				text = "주먹을 앞으로 내질러요! 남은 %d발" % punch_shots
				prog = float(punch_shots) / PUNCH_SHOTS
			else:
				text = "두 주먹을 꽉 쥔 채 힘을 모아요"
				prog = punch_gather / PUNCH_GATHER
		"earth":
			text = "지금! 두 주먹을 한번에 내려요" if slam_window > 0.0 else "두 주먹을 머리 위에서 잠깐"
			prog = 1.0 if slam_window > 0.0 else raise_t / RAISE_HOLD
		"blast":
			text = "다 모았어요 - 손을 펴서 터뜨려요!" if blast_charge >= BLAST_MAX * 0.98 else "모으는 중 - 손을 펴면 터져요"
			prog = blast_charge / BLAST_MAX
		"meteor":
			if meteor_window > 0.0:
				text = "별을 잡았어요! 주먹을 아래로 내리찍어요"
				prog = 1.0
			elif meteor_t > 0.0:
				text = "별 잡는 중 - 주먹 그대로"
				prog = meteor_t / METEOR_HOLD
			else:
				text = "그 자리에서 주먹을 꽉 쥐어 별을 잡아요"
				prog = 0.3
		"ult":
			match ult_stage:
				0:
					text = "가슴 앞에서 두 손바닥을 맞대요 (합장)"
					prog = ult_hold / ULT_PRAY_T * 0.25
				1:
					text = "엄지끼리, 검지끼리 끝을 맞대 삼각형"
					prog = 0.25 + ult_hold / ULT_TRI_T * 0.25
				2:
					text = "삼각형 그대로 머리 위로!"
					prog = 0.5 + ult_hold / ULT_UP_T * 0.25
				_:
					text = "지금! 한 번에 아래로 내려요!"
					prog = 1.0
			if ult_falling:
				text = "천공의 검!"
		"bind":
			text = "지금! 양팔을 활짝 벌려요" if bind_window > 0.0 else "팔을 X자로 교차한 채 잠깐"
			prog = 1.0 if bind_window > 0.0 else bind_t / BIND_HOLD
	if text != prompt.text and text != "":   # rewritten only when it changes (no flicker); an empty one fades the last out
		prompt.text = text
	var want_a := 1.0 if (text != "" and _words()) else 0.0   # soft in and out, never a pop
	prompt.modulate.a = move_toward(prompt.modulate.a, want_a, last_rdt * 3.0)
	prompt.visible = prompt.modulate.a > 0.01
	spell_bar.words = _words()
	var pc := GOLD
	if caster != "":
		pc = (SPELL_COLOR[shown] as Color).lerp(Color.WHITE, 0.35)
	prompt.add_theme_color_override("font_color", pc)
	spell_bar.active = shown if caster != "" else ""
	spell_bar.loaded = BOOK[book_page]
	spell_bar.progress = {shown: clampf(prog, 0.0, 1.0)} if shown != "" else {}
	var cooling := {}
	for k in cd.keys():
		if cd[k] > 0.0:
			cooling[k] = cd[k] / COOLDOWN[k]
	spell_bar.cooling = cooling
## Shown when a skill is tried while it is cooling down (at most once a second).
func _cooldown_hint(k: String) -> void:
	if hint_t > 0.0:
		return
	hint_t = 1.0
	_say("%s 쿨타임 %.1f초" % [SKILL_NAMES[k], cd[k]], Color(0.7, 0.7, 0.75))

# ================= the beam charge (fist held) =================
func _build_charge() -> void:
	charge_root = Node3D.new()
	charge_root.visible = false
	add_child(charge_root)
	charge_orb = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	charge_orb.mesh = sm
	charge_orb.material_override = _glow_mat(Color(1.0, 0.35, 0.5, 0.9), 2.5)
	charge_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	charge_root.add_child(charge_orb)
	charge_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	charge_ring.mesh = tm
	charge_ring.material_override = _glow_mat(Color(1.0, 0.6, 0.7, 0.6), 1.8)
	charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	charge_root.add_child(charge_ring)
	charge_light = OmniLight3D.new()
	charge_light.light_color = Color(1.0, 0.4, 0.55)
	charge_light.omni_range = 3.0
	charge_light.light_energy = 0.0
	charge_root.add_child(charge_light)
	# sparks drawn in from all round toward the fist
	charge_suck = GPUParticles3D.new()
	charge_suck.amount = 70
	charge_suck.lifetime = 0.5
	charge_suck.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 0.55
	pm.radial_accel_min = -9.0
	pm.radial_accel_max = -6.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	charge_suck.process_material = pm
	charge_suck.draw_pass_1 = _spark_quad(0.035, Color(2.0, 1.0, 1.2))
	charge_root.add_child(charge_suck)

func _step_charge(inp: Dictionary, rdt: float) -> void:
	var target: float = inp.get("charge", 0.0)
	if laser_on:
		target = 0.0
	if target > 0.0:
		charge = maxf(charge, target)   # builds while the fist is held
		charge_at = inp["charge_at"]
	else:
		charge = maxf(0.0, charge - rdt * 1.6)   # fades if the fist opens without a beam
	charge_root.visible = charge > 0.01
	charge_suck.emitting = target > 0.0
	if not charge_root.visible:
		charge_light.light_energy = 0.0
		ki_rune.visible = false
		return
	charge_root.global_position = _hands_mid() - cam.global_basis.z * 0.12
	ki_rune.visible = true
	_face_cam(ki_rune, charge_root.global_position - (charge_root.global_position - cam.global_position).normalized() * -0.05, (0.06 + 0.16 * charge) * FXK)
	Runes.spin(ki_rune, rdt * (1.5 + 5.0 * charge))
	var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.025) * 0.08 * charge
	charge_orb.scale = Vector3.ONE * (0.04 + 0.12 * charge) * pulse * FXK
	charge_ring.scale = Vector3.ONE * (0.12 + 0.1 * charge) * FXK
	charge_ring.rotate_object_local(Vector3.RIGHT, rdt * 4.0)
	charge_ring.rotate_object_local(Vector3.FORWARD, rdt * 7.0)
	charge_light.light_energy = 3.0 * charge
	if charge >= 1.0 and hint_t <= 0.0 and target > 0.0 and not big.modulate.a > 0.1:
		hint_t = 1.5
		_say("충전 완료!", Color(1.0, 0.5, 0.6))

# ================= big two-handed spells: rock pillars, compression blast, meteor =================
## Adds raised / lowered / crossed / spread (from the body) and clasp / apart (from the two hands) to the camera input.
func _big_input(out: Dictionary, vp: Vector2) -> Dictionary:
	var b := cam_body
	out["raised"] = false
	out["lowered"] = false
	out["crossed"] = false
	out["spread"] = false
	if b.get("ok", false):
		var up: bool = b["wrist_l_y"] < b["nose_y"] and b["wrist_r_y"] < b["nose_y"]
		var close: bool = b["wrist_gap"] < b["shoulder_w"] * 0.6
		out["raised"] = up and not close
		out["crossed"] = up and close
		out["lowered"] = b["wrist_l_y"] > b["shoulder_y"] + 0.05 and b["wrist_r_y"] > b["shoulder_y"] + 0.05
		out["spread"] = absf(b["wrist_l_y"] - b["shoulder_y"]) < 0.18 and absf(b["wrist_r_y"] - b["shoulder_y"]) < 0.18 and b["wrist_gap"] > b["shoulder_w"] * 2.2
		out["arms_up"] = b["wrist_l_y"] < b["nose_y"] or b["wrist_r_y"] < b["nose_y"]   # over the head, not the shoulder: seated hands are often up by the face
		out["body_info"] = "X 교차" if out["crossed"] else ("머리 위" if out["raised"] else ("벌림" if out["spread"] else ("한 팔 위" if out["arms_up"] else ("내림" if out["lowered"] else "중간"))))
	else:
		out["body_info"] = "몸 안 보임"
	# clasp: two hands with their palms together; apart: two hands well away from each other
	out["clasp"] = false
	out["apart"] = false
	if cam_hands.size() >= 2 and cam_src != null:
		var a: PackedVector3Array = cam_hands[0]["points"]
		var c: PackedVector3Array = cam_hands[1]["points"]
		var asp: float = cam_src.aspect
		var pa := Vector2((a[0].x + a[9].x) * 0.5 * asp, (a[0].y + a[9].y) * 0.5)
		var pc := Vector2((c[0].x + c[9].x) * 0.5 * asp, (c[0].y + c[9].y) * 0.5)
		var palm := (Vector2(a[0].x * asp, a[0].y).distance_to(Vector2(a[9].x * asp, a[9].y)) + Vector2(c[0].x * asp, c[0].y).distance_to(Vector2(c[9].x * asp, c[9].y))) * 0.5
		var d := pa.distance_to(pc)
		out["clasp"] = d < palm * 1.3
		out["apart"] = d > palm * 3.0
		out["clasp_at"] = _to_screen(Vector2((pa.x + pc.x) * 0.5 / asp, (pa.y + pc.y) * 0.5), vp)
	elif clasp_was and clasp_lost < CLASP_GRACE:
		out["clasp"] = true   # interlocked fingers: MediaPipe often loses or merges a hand
		out["clasp_at"] = clasp_at
	return out

func _build_big() -> void:
	blast_orb = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	blast_orb.mesh = sm
	blast_orb.material_override = _glow_mat(Color(0.7, 0.85, 1.0, 0.95), 3.0)
	blast_orb.visible = false
	blast_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blast_orb)
	blast_suck = GPUParticles3D.new()
	blast_suck.amount = 90
	blast_suck.lifetime = 0.4
	blast_suck.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 0.7
	pm.radial_accel_min = -14.0
	pm.radial_accel_max = -10.0
	pm.gravity = Vector3.ZERO
	blast_suck.process_material = pm
	blast_suck.draw_pass_1 = _spark_quad(0.04, Color(1.2, 1.6, 2.2))
	blast_orb.add_child(blast_suck)
	meteor_glow = MeshInstance3D.new()
	var mg := SphereMesh.new()
	mg.radius = 1.0
	mg.height = 2.0
	meteor_glow.mesh = mg
	meteor_glow.material_override = _glow_mat(Color(1.0, 0.35, 0.1, 1.0), 3.0)
	meteor_glow.visible = false
	meteor_glow.position = Vector3(6, 28, -30)
	add_child(meteor_glow)
	earth_mark = MeshInstance3D.new()   # where the pillars will rise
	var em := TorusMesh.new()
	em.inner_radius = 0.9
	em.outer_radius = 1.2
	earth_mark.mesh = em
	earth_mark.material_override = _glow_mat(Color(0.9, 0.65, 0.3, 0.8), 2.0)
	earth_mark.visible = false
	add_child(earth_mark)
	blast_rune = Runes.make(Color(0.5, 0.85, 1.0))
	blast_rune.visible = false
	add_child(blast_rune)
	meteor_rune = Runes.make(Color(1.0, 0.45, 0.15))
	meteor_rune.visible = false
	add_child(meteor_rune)
	_build_star()

func _build_star() -> void:
	star_node = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	star_node.mesh = q
	var sm := ShaderMaterial.new()
	sm.shader = load("res://cleave/fx/spatial_fx_moon.gdshader")   # the moon itself, to be taken down
	star_node.material_override = sm
	star_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star_node.extra_cull_margin = 4.0
	add_child(star_node)
	star_node.global_position = _moon_sky()
	star_light = OmniLight3D.new()
	star_light.light_color = Color(0.7, 0.8, 1.0)
	star_light.light_energy = 0.0
	star_light.omni_range = 4.0
	star_node.add_child(star_light)
	star_sparks = GPUParticles3D.new()
	star_sparks.amount = 50
	star_sparks.lifetime = 0.5
	star_sparks.local_coords = false
	star_sparks.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.04
	pm.spread = 180.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.6
	pm.gravity = Vector3.ZERO
	star_sparks.process_material = pm
	star_sparks.draw_pass_1 = _spark_quad(0.012, Color(1.5, 1.7, 2.2))
	add_child(star_sparks)
	star_thread = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 6
	star_thread.mesh = cm
	star_thread.material_override = _glow_mat(Color(0.7, 0.85, 1.0, 0.5), 2.0)
	star_thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star_thread.visible = false
	add_child(star_thread)
	star_rune = Runes.make(Color(0.7, 0.85, 1.0), 3.0, 5)
	star_rune.visible = false
	add_child(star_rune)

## The star: in the sky it is just a bright one; an open palm held up makes it flare and a thread of light runs down
## to the hand; the fist closing pulls it down into the hand, where it burns with a circle round it.
func _step_star(inp: Dictionary, rdt: float) -> void:
	if inp.has("star_at"):
		star_hand = inp["star_at"]
	var held: bool = meteor_window > 0.0 or (inp.get("crossed", false) and meteor_t > 0.0)
	var calling: bool = inp.get("meteor_palm", false) and not held
	star_away = maxf(0.0, star_away - rdt)
	if star_flying:
		star_thread.visible = false
		star_rune.visible = false
		return
	var vp := get_viewport().get_visible_rect().size
	var hand_at := _hand3d(star_hand if star_hand.x >= 0.0 else vp * Vector2(0.6, 0.3)) + cam.global_basis.y * 0.12
	var target := _moon_sky()
	var ang := 0.105
	var mode := "sky"
	if held:
		target = hand_at
		ang = 0.05 + 0.006 * sin(vect_t() * 12.0)
		mode = "held"
	elif calling:
		ang = 0.15 + 0.02 * sin(vect_t() * 10.0)
		mode = "call"
	if mode != star_mode:
		if mode == "held":
			_burst(hand_at, Color(0.7, 0.85, 1.0), 0.35, 40, 2.5)
			_kick(0.25)
			white = maxf(white, 0.15)
		star_mode = mode
	var k := 1.0 - exp(-rdt * (16.0 if held else 5.0))
	star_pos = star_pos.lerp(target, k)
	star_scale = lerpf(star_scale, ang, k)
	var appear := 1.0 - clampf(star_away / 0.8, 0.0, 1.0)   # after a cast it comes back slowly
	star_node.global_position = star_pos
	star_node.scale = Vector3.ONE * maxf(0.001, cam.global_position.distance_to(star_pos) * star_scale * appear)
	var mm := star_node.material_override as ShaderMaterial
	mm.set_shader_parameter("energy", 2.4 if held else (2.2 if calling else 1.4) * lerpf(1.0, 0.45, sky_day))
	mm.set_shader_parameter("halo", 1.0 if calling or held else 0.0)
	mm.set_shader_parameter("burn", 0.0)
	star_node.visible = mode != "sky" and moon_up >= 1.0
	sky_moon_k = 0.0 if star_node.visible else moon_up
	star_light.light_energy = 3.0 if held else 0.0
	star_sparks.global_position = star_pos
	star_sparks.emitting = held
	star_thread.visible = calling
	if calling:
		WizardScript.place(star_thread, _moon_sky(), hand_at, 0.008 + 0.005 * sin(vect_t() * 20.0))
	star_rune.visible = held
	if held:
		_face_cam(star_rune, star_pos, 0.09)
		Runes.spin(star_rune, rdt * 3.0)

func _step_big(inp: Dictionary, rdt: float) -> void:
	# --- rock pillars: both hands up a moment, then down at once ---
	if inp.has("earth_at"):
		earth_aim = inp["earth_at"]
	if inp.get("raised", false):
		raise_t += rdt
	else:
		if raise_t >= RAISE_HOLD:
			slam_window = SLAM_WINDOW
		raise_t = 0.0
	slam_window = maxf(0.0, slam_window - rdt)
	if slam_window > 0.0 and inp.get("lowered", false):
		slam_window = 0.0
		if cd["earth"] > 0.0:
			_cooldown_hint("earth")
		else:
			_start_cd("earth")
			_cast_earth()
	# --- compression blast: clasp to charge, pull apart to burst ---
	var clasp: bool = inp.get("clasp", false)
	if clasp:
		if not clasp_was and cd["blast"] > 0.0:
			_cooldown_hint("blast")
		elif cd["blast"] <= 0.0:
			blast_charge = minf(BLAST_MAX, blast_charge + rdt)
		clasp_at = inp.get("clasp_at", clasp_at)
		clasp_lost = 0.0 if cam_hands.size() >= 2 or cam_src == null else clasp_lost + rdt
	elif clasp_was:
		if inp.get("apart", false) and blast_charge >= 0.3:
			_start_cd("blast")
			_cast_blast(blast_charge / BLAST_MAX)
			blast_charge = 0.0
	if not clasp:
		blast_charge = maxf(0.0, blast_charge - rdt * 1.5)
	clasp_was = clasp
	var k := blast_charge / BLAST_MAX
	blast_orb.visible = blast_charge > 0.02
	blast_suck.emitting = clasp and blast_charge > 0.0
	if blast_orb.visible:
		blast_orb.global_position = cam.project_position(clasp_at, 1.1)
		blast_orb.scale = Vector3.ONE * lerpf(0.22, 0.07, k) * (1.0 + sin(Time.get_ticks_msec() * 0.05) * 0.1 * k)   # pressed smaller, brighter
		(blast_orb.material_override as StandardMaterial3D).albedo_color = Color(0.7, 0.85, 1.0, 0.95) * (1.5 + 3.0 * k)
	# --- meteor: arms crossed overhead 3 s, then spread ---
	if inp.get("crossed", false) and meteor_window <= 0.0:
		if meteor_t == 0.0 and cd["meteor"] > 0.0:
			_cooldown_hint("meteor")
		elif cd["meteor"] <= 0.0:
			meteor_t += rdt
			if meteor_t >= METEOR_HOLD:
				meteor_window = METEOR_WINDOW
				_say("별을 잡았다! 내리찍어!", Color(1.0, 0.5, 0.2))
	elif meteor_window <= 0.0:
		meteor_t = maxf(0.0, meteor_t - rdt * 2.0)
	if meteor_window > 0.0:
		meteor_window -= rdt
		if inp.get("spread", false):
			meteor_window = 0.0
			meteor_t = 0.0
			_start_cd("meteor")
			_cast_meteor()
		elif meteor_window <= 0.0:
			meteor_t = 0.0
	var mk := clampf(meteor_t / METEOR_HOLD, 0.0, 1.0)
	meteor_glow.visible = false   # the caught star shows it now
	meteor_glow.scale = Vector3.ONE * (0.3 + 2.2 * mk)
	_sky_set("danger", snappedf(maxf(mk, 1.0 if meteor_window > 0.0 or meteor_falling else 0.0) * 0.8, 0.02))
	env.ambient_light_energy = lerpf(lerpf(0.6, 1.0, sky_day), 0.25, mk)
	_step_daycycle(rdt)
	# rune circles written on the ground where the pillars will break out, one after another
	var earth_k := 1.0 if slam_window > 0.0 else clampf(raise_t / RAISE_HOLD, 0.0, 1.0)
	if earth_k > 0.0 and earth_spots.is_empty():
		_earth_plan()
	elif earth_k <= 0.0 and not earth_spots.is_empty():
		_earth_clear()
	for i in earth_runes.size():
		var r: Node3D = earth_runes[i]
		var each := clampf(earth_k * 4.0 - i * 0.35, 0.0, 1.0)
		r.scale = Vector3.ONE * maxf(0.001, float(r.get_meta("s", 0.9)) * (1.0 - pow(1.0 - each, 3.0)))
		Runes.spin(r, rdt * (1.5 + 3.0 * float(slam_window > 0.0)))
	# the blast's circle on the ground grows and spins up as it gathers
	blast_rune.visible = blast_charge > 0.02
	if blast_rune.visible:
		var bc := _blast_center()
		blast_rune.global_position = Vector3(bc.x, 0.04, bc.z)
		blast_rune.scale = Vector3.ONE * (1.2 + 3.3 * k)
		Runes.spin(blast_rune, rdt * (1.0 + 6.0 * k))
		Runes.set_alpha(blast_rune, 0.4 + 0.6 * k)
	# the meteor's circle where it will land, and the day darkening toward it
	var mk2 := 1.0 if meteor_window > 0.0 else mk
	meteor_rune.visible = mk2 > 0.01 or meteor_falling
	if meteor_rune.visible:
		if not meteor_falling:
			var vp := get_viewport().get_visible_rect().size
			var mt := _aim_point(vp * Vector2(0.5, 0.6))
			meteor_rune.global_position = Vector3(mt.x, 0.05, mt.z)
		var pulse := 1.0 + (sin(vect_t() * 14.0) * 0.06 if meteor_window > 0.0 or meteor_falling else 0.0)
		meteor_rune.scale = Vector3.ONE * (1.5 + 4.5 * mk2) * pulse
		Runes.spin(meteor_rune, rdt * (0.8 + 4.0 * mk2))
		Runes.set_alpha(meteor_rune, 0.3 + 0.7 * mk2)
	_step_star(inp, rdt)
	dark = maxf(0.18 * k, 0.25 * mk2)
	if meteor_falling:
		dark = 0.3
	_step_bind_aim()
	# --- bind: arms crossed in an X a moment, then flung apart ---
	if inp.get("x_cross", false) and bind_window <= 0.0:
		if bind_t == 0.0 and cd["bind"] > 0.0:
			_cooldown_hint("bind")
		elif cd["bind"] <= 0.0:
			bind_t += rdt
			if bind_t >= BIND_HOLD:
				bind_window = BIND_WINDOW
				bind_t = 0.0
	elif bind_window <= 0.0:
		bind_t = maxf(0.0, bind_t - rdt)
	if bind_window > 0.0:
		bind_window -= rdt
		if inp.get("x_spread", false):
			bind_window = 0.0
			_start_cd("bind")
			_cast_bind()
			bind_after = 1.0
	bind_after = maxf(0.0, bind_after - rdt)
	_step_bound(rdt)
	_step_punch(inp, rdt)
	big_busy = raise_t > 0.1 or slam_window > 0.0 or blast_charge > 0.05 or meteor_t > 0.1 or meteor_window > 0.0 or bind_t > 0.1 or bind_window > 0.0 or punch_gather > 0.05 or punch_shots > 0

## Where the middle of the view meets the ground (or 10 m ahead).
func _aim_point(screen: Vector2, far := 40.0) -> Vector3:
	var from := cam.global_position
	var dir := cam.project_ray_normal(screen)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * far))
	return hit["position"] if not hit.is_empty() else from + dir * 10.0

func vect_t() -> float:
	return Time.get_ticks_msec() / 1000.0

## Where the pillars will break out (and their heights), and a rune circle on each spot.
func _earth_plan() -> void:
	_earth_clear()
	var target := _aim_point(earth_aim if earth_aim.x >= 0.0 else aim_screen)
	var start := wizard.global_transform * Vector3(0, 0, -0.9)
	start.y = 0.0
	var dir := Vector3(target.x - start.x, 0, target.z - start.z).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	# a wide fan of slabs, low, row after row (wall.js's slabs, laid out as a spreading band)
	var rows: int = [4, 5, 6][quality]
	for i in rows:
		var half: float = 1.0 + i * 0.7
		var mid: Vector3 = start + dir * (1.6 + i * 1.35)
		var count: int = [2, 3, 3][quality] + i
		for j in count:
			var u := (float(j) / maxf(count - 1, 1) - 0.5) * 2.0
			var at: Vector3 = mid + side * u * half + dir * randf_range(-0.35, 0.35) + side * randf_range(-0.2, 0.2)
			var h: float = (1.1 + i * 0.16) * (1.12 - 0.2 * u * u) + randf_range(-0.2, 0.25)
			earth_spots.append([at, h, i, u, dir])
		var r := Runes.make(Color(1.0, 0.7, 0.35), 3.0)
		add_child(r)
		r.global_position = mid + Vector3.UP * 0.03
		r.scale = Vector3.ONE * 0.001
		r.set_meta("s", half * 0.55)
		earth_runes.append(r)
func _earth_clear() -> void:
	for r in earth_runes:
		if is_instance_valid(r):
			r.queue_free()
	earth_runes.clear()
	earth_spots.clear()

## A rune circle that has done its work: it flares up bright and bigger, and fades.
func _flare_rune(r: Node3D, at: Vector3, s: float) -> void:
	if r.get_parent() == null:
		add_child(r)
	r.visible = true
	var lines := r.get_node("Lines") as MeshInstance3D
	lines.material_override = lines.material_override.duplicate()   # a copy may share the original's material
	r.global_position = at
	r.scale = Vector3.ONE * s
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(r, "scale", Vector3.ONE * s * 1.5, 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(a: float): Runes.set_alpha(r, a), 2.0, 0.0, 0.6)
	tw.parallel().tween_method(func(a: float): Runes.set_flash(r, a), 1.0, 0.0, 0.35)
	tw.tween_callback(r.queue_free)

## Bind: the one thing under the aim is picked out (outlined while the arms are crossed); flung apart, chains of light
## break out of a circle on the ground beneath it, wind round it and draw tight, and a seal turns over it.
func _bind_pick() -> RigidBody3D:
	var best: RigidBody3D = null
	var best_d := 190.0
	var aim := aim_screen if aim_screen.x >= 0.0 else get_viewport().get_visible_rect().size * 0.5
	for node in get_tree().get_nodes_in_group("cuttable"):
		var body := node as RigidBody3D
		if body == null or body.has_meta("bound") or cam.is_position_behind(body.global_position):
			continue
		if body.global_position.distance_to(cam.global_position) > 24.0:
			continue
		var d := cam.unproject_position(body.global_position).distance_to(aim)
		if d < best_d:
			best_d = d
			best = body
	return best

var bind_hl: MeshInstance3D
var bind_hl_on: RigidBody3D
func _step_bind_aim() -> void:
	var want: RigidBody3D = null
	if bind_t > 0.0 or bind_window > 0.0:
		want = _bind_pick()
	if want == bind_hl_on and (want == null or is_instance_valid(bind_hl)):
		return
	if bind_hl != null and is_instance_valid(bind_hl):
		bind_hl.queue_free()
	bind_hl = null
	bind_hl_on = want
	if want == null:
		return
	var mi := want.get_node_or_null("Mesh") as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	bind_hl = MeshInstance3D.new()   # an outline round it: its own shape, grown a little and turned inside out
	bind_hl.mesh = mi.mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	m.grow = true
	m.grow_amount = 0.05
	m.albedo_color = Color(0.6, 1.0, 0.8)
	bind_hl.material_override = m
	bind_hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(bind_hl)

func _cast_bind() -> void:
	_cast_fx("bind")
	_impact(0.8, 0.05)
	var c: Color = SPELL_COLOR["bind"]
	var target := _bind_pick()
	print("CLEAVE_BIND target=", target.name if target != null else "none")
	if bind_hl != null and is_instance_valid(bind_hl):
		bind_hl.queue_free()
	bind_hl = null
	bind_hl_on = null
	if target == null:   # nothing there: the circle opens on the ground where it aims, and the chains find nothing
		var at := _aim_point(aim_screen)
		at.y = 0.04
		SmallMagicFx.chips(self, at, 6)   # the chains strike bare ground
		SmallMagicFx.spark_burst(self, at + Vector3.UP * 0.3, Color(1.0, 0.85, 0.45), 0.6, 40, 4.0)
		return
	_bind_one(target, c, 0.0)

func _bind_one(body: RigidBody3D, c: Color, delay: float) -> void:
	var mi := body.get_node_or_null("Mesh") as MeshInstance3D
	var r := 0.8
	if mi != null and mi.mesh != null:
		r = clampf(mi.mesh.get_aabb().size.length() * 0.45, 0.4, 2.0)
	var e := {"body": body, "until": vote_clock + BIND_TIME + delay, "frozen": body.freeze, "floating": body.is_in_group("floating"), "age": 0.0, "r": r, "locked": false}
	body.set_meta("bound", true)
	body.remove_from_group("floating")
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	var fx := Node3D.new()
	fx.top_level = true
	add_child(fx)
	var gold := Color(1.0, 0.82, 0.4)
	var link_mat := _iron_mat()   # forged iron: metal, a little worn, no light of its own
	if bind_torus == null:   # one link shape shared by all chains
		bind_torus = TorusMesh.new()
		bind_torus.inner_radius = 0.07
		bind_torus.outer_radius = 0.115
		bind_torus.rings = 10
		bind_torus.ring_segments = 5
	var ground := Vector3(body.global_position.x, 0.04, body.global_position.z)
	var chains := []
	var nch: int = [3, 4, 5][quality]
	for k in nch:
		var a := TAU * k / nch + randf() * 0.4
		var anchor := ground + Vector3(cos(a), 0, sin(a)) * r * 2.0
		var links := []
		for j in 22:
			var l := MeshInstance3D.new()
			l.mesh = bind_torus
			l.material_override = link_mat
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			l.visible = false
			fx.add_child(l)
			links.append(l)
		chains.append({"anchor": anchor, "phase": a + PI * 0.5, "dirn": 1.0 if k % 2 == 0 else -1.0, "links": links, "delay": k * 0.04})
	e["chains"] = chains
	var ring := MeshInstance3D.new()   # the lock: a ring of light that snaps shut round it when the chains draw tight
	var tm := TorusMesh.new()
	tm.inner_radius = 0.95
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	ring.mesh = tm
	ring.material_override = link_mat   # the lock: an iron band
	ring.visible = false
	ring.name = "Lock"
	fx.add_child(ring)
	e["ring"] = ring
	var seal := Runes.make(gold, 2.0)   # a seal turning over it
	add_child(seal)
	seal.scale = Vector3.ONE * 0.001
	e["seal"] = seal
	seal.visible = false   # (no glowing seal or circle: realistic look)
	var rn := Runes.make(c, 2.5)
	add_child(rn)
	rn.global_position = ground
	rn.scale = Vector3.ONE * r * 2.4
	rn.visible = false
	var column := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 14.0
	cyl.radial_segments = 24
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	column.mesh = cyl
	var cmat := ShaderMaterial.new()
	var csh := Shader.new()
	csh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;\nuniform float k = 1.0;\nvoid fragment() {\n\tfloat up = UV.y;\n\tfloat rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);\n\tfloat flow = 0.75 + 0.25 * sin(up * 40.0 + TIME * 8.0);\n\tfloat I = (0.25 + rim) * flow * smoothstep(0.0, 0.25, up) * (1.0 - smoothstep(0.85, 1.0, up));\n\tALBEDO = mix(vec3(0.5, 1.0, 0.75), vec3(1.0, 0.85, 0.45), rim) * I * k * 1.4;\n}\n"
	cmat.shader = csh
	column.material_override = cmat
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(column)
	e["column"] = column
	column.visible = false
	e["fx"] = fx
	e["rune"] = rn
	e["lift"] = body.global_position.y + 0.5
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(0.35)
	tw.tween_property(body, "global_position:y", e["lift"], 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bound.append(e)

## Where a chain runs, from 0 (its end in the ground) to 1: up from the ground to the thing, then wound round it.
func _chain_at(ch: Dictionary, s: float, ctr: Vector3, rad: float, r: float) -> Vector3:
	var helix := func(q: float) -> Vector3:
		var a: float = ch["phase"] + ch["dirn"] * q * TAU * 1.4
		return ctr + Vector3(cos(a) * rad, -r * 0.55 + q * r * 1.1, sin(a) * rad)
	if s < 0.32:
		var to: Vector3 = helix.call(0.0)
		var k := s / 0.32
		var p: Vector3 = (ch["anchor"] as Vector3).lerp(to, k)
		p.y += sin(k * PI) * r * 0.5
		return p
	return helix.call((s - 0.32) / 0.68)

func _step_bound(rdt: float) -> void:
	var i := bound.size() - 1
	while i >= 0:
		var e: Dictionary = bound[i]
		var body = e["body"]
		var fx: Node3D = e["fx"]
		var rn: Node3D = e["rune"]
		var seal: Node3D = e["seal"]
		if not is_instance_valid(body):   # cut or broken while bound
			fx.queue_free()
			rn.queue_free()
			seal.queue_free()
			bound.remove_at(i)
			i -= 1
			continue
		var b := body as RigidBody3D
		e["age"] += rdt
		var age: float = e["age"]
		var r: float = e["r"]
		var ctr := b.global_position
		var far := clampf(ctr.distance_to(cam.global_position) / 6.0, 1.0, 3.0)   # far off, all of it drawn bigger so it reads
		# out of the ground (0-0.3 s), then drawn tight (0.3-0.45 s), and a faint pull after
		var tight := smoothstep(0.3, 0.45, age)
		var rad := lerpf(r * 1.7, r * 0.8, tight) * (1.0 + 0.03 * sin(age * 9.0))
		for ch in e["chains"]:
			var links: Array = ch["links"]
			var reveal := clampf((age - ch["delay"]) / 0.3, 0.0, 1.0)
			var n := links.size()
			for j in n:
				var l: MeshInstance3D = links[j]
				var s := float(j) / (n - 1)
				l.visible = s <= reveal
				if not l.visible:
					continue
				var p := _chain_at(ch, s, ctr, rad, r)
				var q := _chain_at(ch, minf(s + 0.02, 1.0) if s < 1.0 else s - 0.02, ctr, rad, r)
				l.global_position = p
				var fwd := (q - p) if s < 1.0 else (p - q)
				if fwd.length() > 0.001:
					l.look_at(p + fwd, Vector3.UP if absf(fwd.normalized().y) < 0.95 else Vector3.RIGHT)
				l.rotate_object_local(Vector3.FORWARD, PI * 0.5 * float(j % 2))
				l.rotate_object_local(Vector3.RIGHT, PI * 0.5)
				l.scale = Vector3(1.0, 1.0, 1.5) * far * (1.0 + 0.5 * (1.0 - tight) * float(s > reveal - 0.1))
		var ring: MeshInstance3D = e["ring"]
		if age >= 0.45 and not e["locked"]:   # drawn tight: a flash, the lock snaps shut, the seal opens
			e["locked"] = true
			ring.visible = true
			ring.global_position = ctr
			ring.scale = Vector3.ONE * r * 2.5
			var lk := create_tween()
			lk.set_ignore_time_scale(true)
			lk.tween_property(ring, "scale", Vector3.ONE * r * 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			SmallMagicFx.spark_burst(self, ctr, Color(1.0, 0.9, 0.6), 0.5, int(40 * [0.4, 0.7, 1.0][quality]), 5.0)
			_impact(0.5, 0.04, false, ctr)
			_kick(0.2)
			var so := create_tween()
			so.set_ignore_time_scale(true)
			so.tween_property(seal, "scale", Vector3.ONE * r * 1.1, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if ring.visible:
			ring.global_position = ctr
			ring.rotate_object_local(Vector3.UP, rdt * 2.0)
		seal.global_position = ctr + Vector3.UP * (r * 0.9 + 0.5 * far)
		if e["locked"]:
			seal.scale = Vector3.ONE * r * 1.1 * far
		var col: MeshInstance3D = e["column"]   # a column of light from the circle up through it, seen from anywhere
		col.global_position = Vector3(ctr.x, 0.0, ctr.z)
		col.scale = Vector3(r * 0.55 * far, 1.0, r * 0.55 * far) * (0.3 + 0.7 * smoothstep(0.0, 0.45, age))
		(col.material_override as ShaderMaterial).set_shader_parameter("k", (1.6 if age < 0.6 else 1.0) * clampf((e["until"] - vote_clock) / 0.5, 0.0, 1.0))
		Runes.spin(seal, rdt * 2.5)
		Runes.spin(rn, rdt * 1.5)
		if vote_clock > e["until"]:   # let go: the chains break, and fall to light
			b.remove_meta("bound")
			rn.queue_free()
			seal.queue_free()
			for ch in e["chains"]:
				var links: Array = ch["links"]
				for j in range(0, links.size(), 5):
					SmallMagicFx.spark_burst(self, (links[j] as Node3D).global_position, Color(1.0, 0.85, 0.45), 0.25, 10, 3.0)
			fx.queue_free()
			if not e["frozen"]:
				b.freeze = false
			if e["floating"]:
				b.add_to_group("floating")
			bound.remove_at(i)
		i -= 1
# ================= the ultimate: a sword of light from the sky =================
func _build_ult() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ult_row = HBoxContainer.new()   # the four steps, lit as each is made
	ult_row.set_anchors_preset(Control.PRESET_CENTER_TOP)
	ult_row.offset_left = -420
	ult_row.offset_right = 420
	ult_row.offset_top = 236
	ult_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ult_row.add_theme_constant_override("separation", 28)
	ult_row.visible = false
	layer.add_child(ult_row)
	for s in ["🙏 합장", "🔺 삼각형", "⬆ 머리 위", "⬇ 내리기"]:
		var l := Label.new()
		l.text = s
		l.add_theme_font_size_override("font_size", 30)
		l.add_theme_constant_override("outline_size", 12)
		l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.08, 0.92))
		ult_row.add_child(l)
		ult_labels.append(l)
	# the sword: its tip at the node's origin, pointing down
	ult_sword = Node3D.new()
	ult_sword.visible = false
	add_child(ult_sword)
	var c: Color = SPELL_COLOR["ult"]
	var edge := _glow_mat(Color(c.r, c.g, c.b, 0.85), 3.0)
	var heart := _glow_mat(Color(1.0, 1.0, 0.95, 1.0), 5.0)
	var gold := _glow_mat(Color(1.0, 0.75, 0.3, 0.95), 2.5)
	var parts := [
		[BoxMesh.new(), Vector3(1.1, 16.0, 0.2), Vector3(0, 10.2, 0), edge],    # blade
		[BoxMesh.new(), Vector3(0.35, 16.0, 0.25), Vector3(0, 10.2, 0), heart], # its white heart
		[BoxMesh.new(), Vector3(6.0, 0.7, 0.8), Vector3(0, 18.6, 0), gold],     # guard
		[BoxMesh.new(), Vector3(0.5, 3.2, 0.5), Vector3(0, 20.6, 0), gold],     # grip
		[SphereMesh.new(), Vector3(1.1, 1.1, 1.1), Vector3(0, 22.6, 0), heart], # pommel
	]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var m = pt[0]
		if m is BoxMesh:
			(m as BoxMesh).size = pt[1]
		else:
			(m as SphereMesh).radius = 0.55
			(m as SphereMesh).height = 1.1
		mi.mesh = m
		mi.position = pt[2]
		mi.material_override = pt[3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ult_sword.add_child(mi)
	var tip := MeshInstance3D.new()   # the point
	var pm := PrismMesh.new()
	pm.size = Vector3(1.1, 2.2, 0.2)
	tip.mesh = pm
	tip.material_override = edge
	tip.position = Vector3(0, 1.1, 0)
	tip.rotation = Vector3(0, 0, PI)
	ult_sword.add_child(tip)
	var sl := OmniLight3D.new()
	sl.light_color = Color(1.0, 0.9, 0.6)
	sl.light_energy = 8.0
	sl.omni_range = 30.0
	sl.position = Vector3(0, 6, 0)
	ult_sword.add_child(sl)
	ult_shaft = MeshInstance3D.new()   # light coming down through the parted sky
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 32
	ult_shaft.mesh = cm
	ult_shaft.material_override = _glow_mat(Color(1.0, 0.92, 0.65, 0.22), 2.0)
	ult_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ult_shaft.visible = false
	add_child(ult_shaft)
	ult_sky_rune = Runes.make(c, 3.0)   # a great circle written in the sky
	ult_sky_rune.visible = false
	add_child(ult_sky_rune)

func _step_ult(inp: Dictionary, rdt: float) -> void:
	if ult_stage < 3 and not ult_falling:
		var want: String = ["ult_pray", "ult_tri", "ult_up"][ult_stage]
		var need: float = [ULT_PRAY_T, ULT_TRI_T, ULT_UP_T][ult_stage]
		if inp.get(want, false):
			if ult_stage == 0 and ult_hold == 0.0 and cd["ult"] > 0.0:
				_cooldown_hint("ult")
			else:
				ult_hold += rdt
				if ult_hold >= need:
					ult_stage += 1
					ult_hold = 0.0
					ult_step_t = 0.0
					_ult_step_fx()
		else:
			ult_hold = maxf(0.0, ult_hold - rdt * 0.5)
	if ult_stage > 0 and not ult_falling:
		ult_step_t += rdt
		ult_total += rdt
		if ult_stage >= 3 and inp.get("ult_down", false):
			_cast_ult()
		elif ult_step_t > ULT_STEP or ult_total > ULT_TOTAL:
			_ult_reset()
			_say("처음부터 다시 (합장부터)", Color(0.8, 0.8, 0.85))
	# the row of steps
	ult_flash = maxf(0.0, ult_flash - rdt)
	ult_row.visible = caster == "ult" or ult_stage > 0 or ult_falling or ult_flash > 0.0
	if ult_row.visible:
		var pulse := 0.6 + 0.4 * sin(vect_t() * 10.0)
		for i in ult_labels.size():
			var l: Label = ult_labels[i]
			var lit := i < ult_stage or ult_falling or ult_flash > 0.0
			if lit:
				l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
				l.modulate = Color(1.3, 1.25, 1.1)
			elif i == ult_stage:
				l.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
				l.modulate = Color(1, 1, 1, pulse)
			else:
				l.add_theme_color_override("font_color", Color(0.6, 0.6, 0.66))
				l.modulate = Color(1, 1, 1, 0.55)
	# the sky darkens step by step; a circle in the sky, light through it, then the sword waiting up there
	if ult_stage > 0 and not ult_falling:
		var vp := get_viewport().get_visible_rect().size
		ult_target = _aim_point(vp * Vector2(0.5, 0.62))
	var on := ult_stage > 0 or ult_falling
	if on:
		dark = maxf(dark, 0.7 if ult_falling or ult_stage >= 3 else 0.22 * ult_stage)
	ult_sky_rune.visible = on
	if on:
		ult_sky_rune.global_position = ult_target + Vector3.UP * 26.0
		ult_sky_rune.scale = Vector3.ONE * (3.0 + 2.5 * ult_stage)
		Runes.spin(ult_sky_rune, rdt * (0.6 + 1.2 * ult_stage))
	ult_shaft.visible = on and ult_stage >= 2
	if ult_shaft.visible:
		var w := 0.6 if ult_stage == 2 else 1.6
		ult_shaft.scale = Vector3(w, 26.0, w)
		ult_shaft.global_position = ult_target + Vector3.UP * 13.0
	if ult_stage >= 3 and not ult_falling:
		ult_sword.global_position = ult_sword.global_position.lerp(ult_target + Vector3.UP * (24.0 + sin(vect_t() * 3.0) * 0.4), clampf(rdt * 3.0, 0.0, 1.0))
		ult_sword.rotation.y += rdt * 0.4

func _ult_step_fx() -> void:
	_kick(0.3 + 0.2 * ult_stage)
	white = maxf(white, 0.25)
	if ult_stage >= 3:   # the sword comes out of the sky and waits there
		ult_sword.visible = true
		ult_sword.global_position = ult_target + Vector3.UP * 60.0
		ult_sword.rotation = Vector3.ZERO
		_kick(0.8)

func _ult_reset() -> void:
	ult_stage = 0
	ult_hold = 0.0
	ult_step_t = 0.0
	ult_total = 0.0
	if not ult_falling:
		ult_sword.visible = false

func _cast_ult() -> void:
	_start_cd("ult")
	_cast_fx("ult")
	ult_falling = true
	ult_flash = 1.5
	_ult_reset()
	ult_sword.visible = true
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(ult_sword, "global_position", ult_target + Vector3.DOWN * 1.5, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_ult_hit)

func _ult_hit() -> void:
	ult_falling = false
	_impact(2.5, 0.18)
	_explode(ult_target, 16.0, 2.0, Color(1.0, 0.85, 0.45))
	_ground_ring(ult_target, 45.0, Color(1.0, 0.95, 0.8))
	var tw2 := create_tween()
	tw2.set_ignore_time_scale(true)
	tw2.tween_interval(0.15)
	tw2.tween_callback(_ground_ring.bind(ult_target, 30.0, SPELL_COLOR["ult"]))
	tw2.tween_callback(_kick.bind(1.2))
	_scorch(ult_target, 6.0)
	_flare_rune(ult_sky_rune.duplicate() as Node3D, ult_sky_rune.global_position, ult_sky_rune.scale.x)
	var sword := ult_sword
	var tw := create_tween()   # it stands where it struck a while, then sinks away
	tw.tween_interval(2.5)
	tw.tween_property(sword, "global_position:y", ult_target.y - 26.0, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): sword.visible = false)

# ================= punches =================
func _step_punch(inp: Dictionary, rdt: float) -> void:
	if inp.get("fists2", false) and punch_shots == 0:
		if punch_gather == 0.0 and cd["punch"] > 0.0:
			_cooldown_hint("punch")
		elif cd["punch"] <= 0.0:
			punch_gather += rdt
			if punch_gather >= PUNCH_GATHER:
				punch_gather = 0.0
				punch_shots = PUNCH_SHOTS
				punch_idle = 0.0
				punch_open_t = 0.0
				_say("👊 힘이 모였다! %d발" % PUNCH_SHOTS, SPELL_COLOR["punch"])
				_kick(0.4)
				white = maxf(white, 0.2)
	elif punch_shots == 0:
		punch_gather = maxf(0.0, punch_gather - rdt * 2.0)
	if punch_shots > 0:
		punch_idle += rdt
		punch_open_t = punch_open_t + rdt if inp.get("fists_open", false) else 0.0
		if inp.get("punch", false):
			_fire_punch(inp["punch_at"])
			punch_shots -= 1
			punch_idle = 0.0
		if punch_shots > 0 and (punch_idle > PUNCH_IDLE or punch_open_t > 0.5):   # let go, or waited too long
			punch_shots = 0
		if punch_shots == 0:
			_start_cd("punch")
	_step_punches_live(get_process_delta_time())
	# light gathering on the fists: growing while gathering, full and pulsing while shots are left
	var k := 1.0 if punch_shots > 0 else punch_gather / PUNCH_GATHER
	var ats: Array = inp.get("fist_ats", [])
	while punch_glows.size() < 2:
		var gm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		gm.mesh = sm
		gm.material_override = _glow_mat(Color(1.0, 0.75, 0.3, 0.85), 3.0)
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gm.visible = false
		add_child(gm)
		punch_glows.append(gm)
	for i in 2:
		var gm: MeshInstance3D = punch_glows[i]
		gm.visible = k > 0.02 and i < ats.size()
		if gm.visible:
			gm.global_position = _hand3d(ats[i])
			var pulse := 1.0 + (sin(vect_t() * 16.0 + i) * 0.12 if punch_shots > 0 else 0.0)
			gm.scale = Vector3.ONE * (0.012 + 0.022 * k) * pulse * FXK
		while fist_runes.size() < 2:
			var fr0 := Runes.make(SPELL_COLOR["punch"], 2.8, 5)
			add_child(fr0)
			fist_runes.append(fr0)
		var fr: Node3D = fist_runes[i]
		fr.visible = gm.visible
		if fr.visible:
			_face_cam(fr, gm.global_position, (0.05 + 0.09 * k) * FXK)
			Runes.spin(fr, rdt * 4.0)

## A fist of light from where the hand is on the screen, straight out along that line.
func _fire_punch(screen: Vector2) -> void:
	punch_fired += 1
	if punch_shots == PUNCH_SHOTS:
		_cast_fx("punch")
	else:
		casts["punch"] = casts.get("punch", 0) + 0   # counted once per volley
	var from := _hand3d(screen)
	var dir := (_aim_point(_lock(screen), 60.0) - from).normalized()   # from the fist to what is aimed at
	var p := Node3D.new()
	add_child(p)
	p.global_position = from
	p.look_at(from + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	var c: Color = SPELL_COLOR["punch"]
	var body := _glow_mat(Color(c.r, c.g, c.b, 0.95), 2.8)
	var hot := _glow_mat(Color(1.0, 1.0, 0.9, 1.0), 4.0)
	var fist := MeshInstance3D.new()   # the back of the fist
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	fist.mesh = sm
	fist.scale = Vector3(1.1, 0.9, 1.2)
	fist.material_override = body
	p.add_child(fist)
	for i in 4:   # knuckles along its front
		var kn := MeshInstance3D.new()
		var ks := SphereMesh.new()
		ks.radius = 0.17
		ks.height = 0.34
		kn.mesh = ks
		kn.material_override = hot
		kn.position = Vector3(-0.36 + i * 0.24, 0.15 - absf(i - 1.5) * 0.04, -0.52)
		p.add_child(kn)
	var thumb := MeshInstance3D.new()
	var ts := CapsuleMesh.new()
	ts.radius = 0.13
	ts.height = 0.6
	thumb.mesh = ts
	thumb.material_override = body
	thumb.position = Vector3(-0.1, -0.25, -0.42)
	thumb.rotation = Vector3(0, 0, PI * 0.5)
	p.add_child(thumb)
	var halo := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 1.0
	hs.height = 2.0
	halo.mesh = hs
	halo.material_override = _glow_mat(Color(c.r, c.g, c.b, 0.3), 1.6)
	p.add_child(halo)
	var trail := GPUParticles3D.new()
	trail.amount = 60
	trail.lifetime = 0.35
	trail.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.4
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.8
	pm.scale_max = 1.8
	trail.process_material = pm
	trail.draw_pass_1 = _spark_quad(0.18, Color(c.r * 2.0, c.g * 2.0, c.b * 2.0))
	p.add_child(trail)
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 4.0
	l.omni_range = 6.0
	p.add_child(l)
	p.scale = Vector3.ONE * 0.4
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(p, "scale", Vector3.ONE * 0.75, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var cone := MeshInstance3D.new()   # a cone of torn air behind the fist (a 60-degree shape, not a circle)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.75
	cm.height = 2.4
	cm.radial_segments = 16
	cm.cap_top = false
	cm.cap_bottom = false
	cone.mesh = cm
	cone.material_override = _glow_mat(Color(c.r, c.g, c.b, 0.22), 1.4)
	cone.rotation.x = -PI * 0.5
	cone.position = Vector3(0, 0, 1.3)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(cone)
	var flame := SmallMagicFx.emit(p, from, 0, {"amount": 40, "life": 0.45, "size": Vector2(0.55, 0.15), "speed": Vector2(0.2, 1.0), "grav": 2.0, "box": 0.15, "stream": 1.0})
	flame.top_level = false
	punches_live.append({"node": p, "dir": dir, "t": 0.0})
	var flare := Runes.make(c, 3.5, 5)
	add_child(flare)
	Runes.written(flare)
	var fx := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	flare.global_basis = Basis(fx, dir, fx.cross(dir).normalized())
	_flare_rune(flare, from + dir * 0.4, 0.3)
	_kick(0.45)
	white = maxf(white, 0.15)
	fov = minf(fov, fov_target - 2.0)

func _step_punches_live(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var i := punches_live.size() - 1
	while i >= 0:
		var e: Dictionary = punches_live[i]
		var p: Node3D = e["node"]
		e["t"] += delta
		var step: Vector3 = e["dir"] * PUNCH_SPEED * delta
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position, p.global_position + step * 1.2))
		if not hit.is_empty():
			_explode(hit["position"], 3.5, 0.6, SPELL_COLOR["punch"])
			p.queue_free()
			punches_live.remove_at(i)
		elif e["t"] > 1.6:
			_burst(p.global_position, SPELL_COLOR["punch"], 0.8, 40, 5.0)
			p.queue_free()
			punches_live.remove_at(i)
		else:
			p.global_position += step
		i -= 1

func _rock_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.36, 0.3)
	m.roughness = 1.0
	return m

func _cast_earth() -> void:
	_cast_fx("earth")
	shake = 0.9
	if earth_spots.is_empty():
		_earth_plan()
	_impact(0.8, 0.05)
	var qk: float = [0.4, 0.7, 1.0][quality]
	var row_t := 0.11
	# first a crack runs out along the ground, glowing, and each row breaks out as it gets there
	var first: Vector3 = earth_spots[0][0]
	var last: Vector3 = earth_spots[earth_spots.size() - 1][0]
	var dir0: Vector3 = earth_spots[0][4]
	_earth_crack(first - dir0 * 1.2, dir0, earth_runes.size() * 1.35 + 1.2, earth_runes.size() * row_t)
	for i in earth_runes.size():
		var rn: Node3D = earth_runes[i]
		var flare := create_tween()   # each circle flares as its row breaks out
		flare.tween_interval(0.06 + i * row_t)
		flare.tween_callback(func(): _flare_rune(rn, rn.global_position, rn.get_meta("s", 1.0)))
		var kick := create_tween()
		kick.tween_interval(0.06 + i * row_t)
		kick.tween_callback(_kick.bind(0.3))
	for e in earth_spots:
		var at: Vector3 = e[0]
		var h: float = e[1]
		var row: int = e[2]
		var u: float = e[3]
		var dir: Vector3 = e[4]
		var w := 0.8 + 0.45 * randf()
		var d := 0.6 + 0.3 * randf()
		var slant := (-1.0 if randf() < 0.5 else 1.0) * (0.3 + 0.75 * randf())
		if slab_pool.is_empty():   # a dozen slabs made once, each one stretched to the size wanted
			for n in 12:
				slab_pool.append(SmallMagicFx.rock_slab(1.0, 1.0, 1.0, (-1.0 if n % 2 == 0 else 1.0) * (0.3 + 0.06 * n), 100 + n * 37, SmallMagicFx.STONE[n % 5]))
		var slab := AnimatableBody3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = slab_pool[randi() % slab_pool.size()]
		mi.material_override = SmallMagicFx.rock_mat()
		mi.scale = Vector3(w, h + 0.55, d)
		slab.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(w * 0.85, h + 0.55, d * 0.85)
		cs.shape = bs
		cs.position.y = (h + 0.55) * 0.5
		slab.add_child(cs)
		var heave := MeshInstance3D.new()   # the earth heaved up round its foot
		var sm := SphereMesh.new()
		sm.radial_segments = 8
		sm.rings = 4
		sm.radius = 0.5
		sm.height = 1.0
		heave.mesh = sm
		var hm := StandardMaterial3D.new()
		hm.albedo_color = SmallMagicFx.SOIL * 0.8
		hm.roughness = 1.0
		heave.material_override = hm
		heave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(heave)
		heave.global_position = at
		heave.scale = Vector3(0.01, 0.01, 0.01)
		add_child(slab)
		var yaw := atan2(dir.x, dir.z) + randf_range(-0.35, 0.35)
		slab.rotation = Vector3(-u * 0.09 + randf_range(-0.06, 0.06), yaw, u * 0.12 + randf_range(-0.06, 0.06))
		var base := -h - 0.6
		slab.global_position = at + Vector3(0, base, 0)
		var delay := 0.06 + row * row_t + absf(u) * 0.05 + randf() * 0.03
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(_earth_hit.bind(at, h, dir, qk))
		tw.tween_method(func(p: float): slab.global_position.y = at.y + base + (h + 0.05) * SmallMagicFx.thrown(p), 0.0, 1.0, 0.3)
		tw.parallel().tween_property(heave, "scale", Vector3(w * 1.8, 0.45, d * 2.2), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(2.4 + row * 0.05 + randf() * 0.3)
		# it goes back into the ground it came from, shaking and shedding stone
		tw.tween_callback(func(): SmallMagicFx.chips(self, at + Vector3.UP * h * 0.6, int(3 * qk) + 1, Vector3.ZERO, 0.8))
		tw.tween_method(func(p: float):
			slab.global_position = Vector3(at.x + sin(p * 70.0) * 0.04 * (1.0 - p), at.y + base + (h + 0.05) * (1.0 - p * p), at.z + cos(p * 63.0) * 0.04 * (1.0 - p)), 0.0, 1.0, 0.9)
		tw.parallel().tween_property(heave, "scale", Vector3(w * 1.8, 0.01, d * 2.2), 1.2)
		tw.tween_callback(slab.queue_free)
		tw.tween_callback(heave.queue_free)
	earth_runes.clear()   # the flares free them
	earth_spots.clear()

## The crack that runs ahead of the stone: a jagged seam of light along the ground, cooling dark.
func _earth_crack(from: Vector3, dir: Vector3, length: float, secs: float) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.035, 0.03, 0.028)   # a real fissure: a dark split in the stone, dust breathing out of it
	m.roughness = 1.0
	var root := Node3D.new()
	add_child(root)
	var n := int(length / 0.45)
	var p := from + Vector3.UP * 0.03
	for b in 3:   # the main seam and two that branch off it
		var q := p
		var bd := dir.rotated(Vector3.UP, [0.0, 0.5, -0.5][b])
		var segs := n if b == 0 else n / 3
		var off := 0 if b == 0 else n / 3 + b * 2
		if b > 0:
			q = p + dir * 0.45 * off
		for s in segs:
			var step := (bd + side * randf_range(-0.6, 0.6)).normalized() * 0.45
			var seg := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(0.11 if b == 0 else 0.05, 0.015, step.length() + 0.04)
			seg.mesh = bx
			seg.material_override = m
			seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(seg)
			seg.global_position = q + step * 0.5
			seg.look_at(q + step + Vector3(0, 0.0001, 0), Vector3.UP)
			seg.visible = false
			var tw := seg.create_tween()
			tw.tween_interval(secs * float(off + s) / maxf(n, 1))
			tw.tween_callback(seg.show)
			if s % 3 == 0 and quality >= 1:
				var dq := q
				tw.tween_callback(func():
					var du := SmallMagicFx.emit(self, dq + Vector3.UP * 0.05, 2, {"amount": 5, "life": 1.8, "size": Vector2(0.5, 1.3), "colour": Color(0.4, 0.36, 0.31), "alpha": 0.55, "speed": Vector2(0.3, 1.0), "dir": Vector3.UP, "spread": 30.0, "extents": Vector3(0.2, 0.02, 0.2)})
					SmallMagicFx._stop_after(du, 0.1))
			q += step
	var fade := create_tween()
	fade.tween_interval(secs + 0.2)
	fade.tween_interval(0.8)
	fade.tween_interval(2.0)
	fade.tween_property(m, "albedo_color:a", 0.0, 1.0)
	fade.tween_callback(root.queue_free)
## A pillar breaking out of the ground: dust, and whatever stands there is broken and thrown up.
func _earth_hit(at: Vector3, h: float, dir := Vector3.ZERO, qk := 1.0) -> void:
	SmallMagicFx.spray(self, at, 1.6, dir, qk)
	if village != null:   # a pillar coming up under a house breaks it from below
		village.blast(at, 2.4, 0.9)
	for node in get_tree().get_nodes_in_group("cuttable"):
		var body := node as RigidBody3D
		var flat := Vector2(body.global_position.x - at.x, body.global_position.z - at.z)
		if flat.length() > 1.3:
			continue
		var mi := body.get_node_or_null("Mesh") as MeshInstance3D
		if body.freeze and mi != null and flat.length() < 1.2:
			var n := Vector3(randf_range(-1, 1), randf_range(0.3, 1.0), randf_range(-1, 1)).normalized()
			_split(body, mi, body.global_position, n, -3, 3.0)
		else:
			body.freeze = false
			body.remove_from_group("floating")
			var away := Vector3(flat.x, 0, flat.y).normalized() if flat.length() > 0.01 else Vector3.ZERO
			body.apply_central_impulse((Vector3.UP * (6.0 + h) + away * 2.5) * body.mass)

func _blast_center() -> Vector3:
	var center := _aim_point(clasp_at, 25.0)
	if center.distance_to(cam.global_position) > 14.0:
		center = cam.global_position + (center - cam.global_position).normalized() * 9.0
	return center

func _cast_blast(power: float) -> void:
	var center := _blast_center()
	if blast_rune.visible:   # the circle flares and is gone
		_flare_rune(blast_rune.duplicate() as Node3D, blast_rune.global_position, blast_rune.scale.x)
	_explode(center, 4.5 + 5.5 * power, power, Color(0.45, 0.9, 1.0))
	_cast_fx("blast")

func _cast_meteor() -> void:
	_cast_fx("meteor")
	var target := _aim_point(aim_screen)
	meteor_falling = true
	_kick(0.4)
	# the star flies from the hand back up into the sky ...
	star_flying = true
	star_node.visible = true
	sky_moon_k = 0.0
	(star_node.material_override as ShaderMaterial).set_shader_parameter("burn", 1.0)
	star_rune.visible = false
	star_sparks.emitting = false
	star_light.light_energy = 0.0
	var up := create_tween()
	up.set_ignore_time_scale(true)
	up.tween_property(star_node, "global_position", _moon_sky(), 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	up.parallel().tween_property(star_node, "scale", Vector3.ONE * cam.global_position.distance_to(_moon_sky()) * 0.08, 0.32)
	up.tween_callback(func(): _meteor_fall(target))

## ... and comes down as a burning rock where the circle is.
func _meteor_fall(target: Vector3) -> void:
	star_node.scale = Vector3.ONE * 0.001
	star_pos = _moon_sky()
	star_scale = 0.0
	star_away = 0.0
	moon_up = 0.0   # the sky has no moon now: a new one comes up from the horizon over MOON_RISE s
	star_flying = false
	star_mode = "sky"
	white = maxf(white, 0.3)
	var from := _moon_sky() + (_moon_sky() - target).normalized() * 6.0
	var back := (from - target).normalized()
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.0
	sm.height = 4.0
	sm.radial_segments = 48
	sm.rings = 24
	rock.mesh = sm
	var rm := ShaderMaterial.new()
	rm.shader = LAVA_SHADER
	rock.material_override = rm
	add_child(rock)
	rock.global_position = from
	rock.look_at(target, Vector3.UP if absf(back.y) < 0.95 else Vector3.RIGHT)
	for shell_i in 2:   # the burning shell, and a long tail of fire behind it
		var sh := MeshInstance3D.new()
		var ss := SphereMesh.new()
		ss.radius = 1.0
		ss.height = 2.0
		ss.radial_segments = 40
		ss.rings = 20
		sh.mesh = ss
		var fm := ShaderMaterial.new()
		fm.shader = FIRE_SHADER
		fm.set_shader_parameter("heat", 1.3 if shell_i == 0 else 0.9)
		fm.set_shader_parameter("speed", 5.0)
		fm.set_shader_parameter("wobble", 0.2)
		fm.set_shader_parameter("flow", Vector3(0, 0, 1))
		sh.material_override = fm
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rock.add_child(sh)
		if shell_i == 0:
			sh.scale = Vector3.ONE * 2.1
		else:
			sh.position = Vector3(0, 0, 3.6)
			sh.scale = Vector3(1.8, 1.8, 5.0)
	var smoke := GPUParticles3D.new()   # dark smoke left hanging along the way
	smoke.amount = 90
	smoke.lifetime = 2.0
	smoke.local_coords = false
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spm.emission_sphere_radius = 1.0
	spm.gravity = Vector3(0, 0.3, 0)
	spm.scale_min = 1.5
	spm.scale_max = 3.0
	var sg := Gradient.new()
	sg.set_color(0, Color(0.15, 0.1, 0.08, 0.6))
	sg.set_color(1, Color(0.05, 0.05, 0.06, 0.0))
	var sgt := GradientTexture1D.new()
	sgt.gradient = sg
	spm.color_ramp = sgt
	smoke.process_material = spm
	var sq := QuadMesh.new()
	sq.size = Vector2(1.2, 1.2)
	var sqm := StandardMaterial3D.new()
	sqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sqm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sqm.vertex_color_use_as_albedo = true
	sqm.albedo_texture = Arena._soft_dot()
	sq.material = sqm
	smoke.draw_pass_1 = sq
	rock.add_child(smoke)
	var trail := GPUParticles3D.new()
	trail.amount = 160
	trail.lifetime = 0.8
	trail.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.2
	pm.gravity = Vector3.ZERO
	pm.scale_min = 1.0
	pm.scale_max = 2.5
	trail.process_material = pm
	trail.draw_pass_1 = _spark_quad(0.4, Color(2.0, 0.8, 0.2))
	rock.add_child(trail)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.2)
	light.light_energy = 6.0
	light.omni_range = 25.0
	rock.add_child(light)
	var face := MeshInstance3D.new()   # the moon itself, burning, round the rock
	var fq := QuadMesh.new()
	fq.size = Vector2(1, 1)
	face.mesh = fq
	var fmm := ShaderMaterial.new()
	fmm.shader = load("res://cleave/fx/spatial_fx_moon.gdshader")
	fmm.set_shader_parameter("burn", 1.0)
	fmm.set_shader_parameter("halo", 1.0)
	fmm.set_shader_parameter("energy", 2.0)
	face.material_override = fmm
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.top_level = true
	rock.add_child(face)
	var shadow := MeshInstance3D.new()   # its shadow on the ground, growing as it comes
	var shq := PlaneMesh.new()
	shq.size = Vector2(1, 1)
	shadow.mesh = shq
	var shm := ShaderMaterial.new()
	var shs := Shader.new()
	shs.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;\nuniform float k = 0.0;\nvoid fragment() {\n\tfloat r = length(UV - 0.5) * 2.0;\n\tALBEDO = vec3(0.0);\n\tALPHA = smoothstep(1.0, 0.3, r) * (0.35 + 0.5 * k);\n}\n"
	shm.shader = shs
	shadow.material_override = shm
	add_child(shadow)
	shadow.global_position = Vector3(target.x, 0.05, target.z)
	shadow.scale = Vector3.ONE * 2.0
	var tw := create_tween()
	tw.tween_method(func(p: float):
		face.global_position = rock.global_position
		face.scale = Vector3.ONE * 9.0
		shadow.scale = Vector3.ONE * lerpf(2.0, 12.0, p)
		shm.set_shader_parameter("k", p), 0.0, 1.0, 0.9)
	tw.parallel().tween_property(rock, "global_position", target, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(rock, "rotation:z", rock.rotation.z + 6.0, 0.9)
	tw.tween_callback(func():
		meteor_falling = false
		_flare_rune(meteor_rune.duplicate() as Node3D, meteor_rune.global_position, meteor_rune.scale.x)
		_explode(target, 11.0, 1.6, Color(1.0, 0.5, 0.15))
		_ground_ring(target, 30.0, Color(1.0, 0.75, 0.4))
		_crater(target)
		shadow.queue_free()
		rock.queue_free())

## Where the meteor struck: a molten ring that cools, and hot stones thrown out.
func _crater(at: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.8
	tm.outer_radius = 1.0
	ring.mesh = tm
	var rmat := _glow_mat(Color(1.0, 0.45, 0.1, 0.9), 2.5)
	ring.material_override = rmat
	add_child(ring)
	ring.global_position = Vector3(at.x, 0.05, at.z)
	ring.scale = Vector3(3.2, 0.4, 3.2)
	var tw := create_tween()
	tw.tween_property(rmat, "albedo_color:a", 0.0, 3.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(ring.queue_free)
	for i in 16:
		var b := RigidBody3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := randf_range(0.18, 0.42)
		bm.size = Vector3(s, s * randf_range(0.6, 1.0), s * randf_range(0.7, 1.2))
		mi.mesh = bm
		var m := _rock_mat()
		m.emission_enabled = true
		m.emission = Color(1.0, 0.4, 0.08)
		m.emission_energy_multiplier = 3.0
		mi.material_override = m
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bm.size
		cs.shape = sh
		b.add_child(cs)
		add_child(b)
		var a := TAU * i / 16.0 + randf() * 0.3
		b.global_position = at + Vector3(cos(a) * 1.2, 0.6, sin(a) * 1.2)
		b.linear_velocity = Vector3(cos(a) * randf_range(4, 9), randf_range(6, 12), sin(a) * randf_range(4, 9))
		b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
		var cool := create_tween()
		cool.tween_property(m, "emission_energy_multiplier", 0.0, 3.0)
		cool.tween_interval(3.0)
		cool.tween_callback(b.queue_free)

## A ring of light running out over the ground from `at`.
func _ground_ring(at: Vector3, reach: float, c: Color) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 64
	ring.mesh = tm
	var rm := _glow_mat(Color(c.r, c.g, c.b, 1.0), 3.5)
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = Vector3(at.x, 0.08, at.z)
	ring.scale = Vector3(0.5, 0.4, 0.5)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(ring, "scale", Vector3(reach, 0.4, reach), 0.7).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rm, "albedo_color:a", 0.0, 0.8)
	tw.tween_callback(ring.queue_free)

## A burnt mark on the ground that stays a while, then fades.
func _scorch(at: Vector3, r: float) -> void:
	var d := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.01
	cm.radial_segments = 40
	d.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.03, 0.015, 0.01, 0.85)
	d.material_override = m
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(d)
	d.global_position = Vector3(at.x, 0.02, at.z)
	d.scale = Vector3(r, 1, r)
	var glow := MeshInstance3D.new()   # its middle still glowing, cooling first
	glow.mesh = cm
	var gm := _glow_mat(Color(1.0, 0.4, 0.1, 0.8), 2.0)
	glow.material_override = gm
	glow.scale = Vector3(0.6, 1, 0.6)
	glow.position.y = 0.01
	d.add_child(glow)
	var tw := create_tween()
	tw.tween_property(gm, "albedo_color:a", 0.0, 2.5)
	tw.tween_interval(3.0)
	tw.tween_property(m, "albedo_color:a", 0.0, 2.0)
	tw.tween_callback(d.queue_free)

## The moment a spell lands (Small Magic's beat, our numbers): the world all but stops for a breath, one dark frame,
## a white-out that fades fast, the view snaps narrower and springs back, and a jolt.
func _impact(power: float, stop: float, with_ink := true, at := Vector3.INF) -> void:
	hitstop = maxf(hitstop, stop)
	_shockwave(at, power)
	if with_ink:
		ink = 0.06 if power < 2.0 else 0.1
		var im := ink_rect.material as ShaderMaterial
		if im != null:
			im.set_shader_parameter("center", shock_at)
			im.set_shader_parameter("seed", randf() * 100.0)
			var vsz := get_viewport().get_visible_rect().size
			im.set_shader_parameter("aspect", vsz.x / vsz.y)
	white = maxf(white, clampf(0.35 + 0.3 * power, 0.0, 0.9))
	fov = minf(fov, fov_target - 5.0 * power)
	_kick(power)

func _kick(p: float) -> void:
	kicks.append([p, 0.0])

## A blast at `center`: flash, shock sphere, sparks, light; breaks what is near and throws everything in reach.
func _explode(center: Vector3, radius: float, power: float, c: Color) -> void:
	if village != null:   # the town takes it too: a punch knocks a cottage down, the meteor flattens a quarter
		village.blast(center, radius, power)
	_impact(1.0 + power, 0.06 + 0.06 * power, true, center)
	# realistic: a ray-marched fireball that cools into a smoke column, a dust skirt along the ground, rock thrown out,
	# a heat-wave ring in the air, and a short warm light. No neon shells or coloured spheres.
	var big := radius >= 8.0
	var fq: float = [0.45, 0.7, 1.0][quality]
	_volume_fire(center + Vector3.UP * radius * 0.15, radius * (0.55 if big else 0.45), 1.0, (5.0 if big else 2.6), 0.0)
	if big:   # the mushroom: a second hotter mass rising and a smoke column climbing for seconds
		_volume_fire(center + Vector3.UP * radius * 0.35, radius * 0.4, 1.2, 6.5, radius * 0.9)
		if quality >= 2:
			_volume_fire(center + Vector3.UP * radius * 0.2, radius * 0.6, 0.0, 9.0, radius * 0.5)
	var dust := SmallMagicFx.emit(self, center + Vector3.UP * 0.3, 2, {"amount": int(46 * fq), "life": 3.2, "size": Vector2(1.2, radius * 0.45 + 1.5), "colour": Color(0.36, 0.32, 0.27), "alpha": 0.75, "speed": Vector2(radius * 0.9, radius * 1.6), "dir": Vector3.UP, "spread": 88.0, "extents": Vector3(radius * 0.2, 0.1, radius * 0.2)})
	SmallMagicFx._stop_after(dust, 0.2)
	_debris_spray(center, radius, int((26 if big else 12) * fq + 4))
	_scorch(center, radius * 0.55)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.3)
	l.light_energy = 9.0 * (0.6 + power)
	l.omni_range = radius * 2.2
	add_child(l)
	l.global_position = center + Vector3.UP * 1.5
	var tw := create_tween()
	tw.tween_property(l, "light_energy", l.light_energy * 0.3, 0.25)
	tw.tween_property(l, "light_energy", 0.0, 1.2)
	tw.tween_callback(l.queue_free)
	var pieces := get_tree().get_nodes_in_group("cuttable").size()
	var splits := []
	for node in get_tree().get_nodes_in_group("cuttable"):
		var body := node as RigidBody3D
		var d := body.global_position.distance_to(center)
		if d > radius:
			continue
		var mi := body.get_node_or_null("Mesh") as MeshInstance3D
		var away := (body.global_position - center + Vector3.UP * 0.5).normalized()
		var fall := 1.0 - d / radius
		if body.freeze and mi != null and d < radius * 0.5 and pieces < MAX_PIECES:
			pieces += 1
			splits.append([body, mi, 6.0 * fall + 2.0])
		else:
			body.freeze = false
			body.remove_from_group("floating")
			_loosen(body)
			body.apply_central_impulse(away * (6.0 + 14.0 * power) * fall * body.mass)
	# breaking things is the costly part (each is sliced and gets a new hull): two a frame, so the frame never stalls
	for j in splits.size():
		if j > 0 and j % 2 == 0:
			await get_tree().process_frame
		var sb = splits[j][0]
		if is_instance_valid(sb) and sb.is_inside_tree() and is_instance_valid(splits[j][1]):
			_split(sb, splits[j][1], sb.global_position, Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), -4, splits[j][2])

## Dark smoke billowing up after an explosion.
func _smoke(at: Vector3, radius: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = int(clampf(radius * 6.0, 12.0, 70.0))
	p.lifetime = 2.6
	p.one_shot = true
	p.explosiveness = 0.85
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.25
	pm.direction = Vector3.UP
	pm.spread = 50.0
	pm.initial_velocity_min = radius * 0.2
	pm.initial_velocity_max = radius * 0.5
	pm.gravity = Vector3(0, 0.6, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 1.0
	pm.scale_max = 2.0
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.4))
	cv.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = cv
	pm.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(0.12, 0.1, 0.1, 0.35))
	g.set_color(1, Color(0.05, 0.05, 0.06, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(radius * 0.35, radius * 0.35)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = Arena._soft_dot()
	q.material = qm
	p.draw_pass_1 = q
	add_child(p)
	p.global_position = at + Vector3.UP * 0.5
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_callback(p.queue_free)

func _burst(at: Vector3, c: Color, size: float, amount: int, speed: float) -> void:
	SmallMagicFx.spark_burst(self, at, c, size, maxi(4, int(amount * [0.35, 0.65, 1.0][quality])), speed)

func _burst_old(at: Vector3, c: Color, size: float, amount: int, speed: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = maxi(4, int(amount * [0.35, 0.65, 1.0][quality]))
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -6, 0)
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.scale_min = 0.6 * size
	pm.scale_max = 1.4 * size
	p.process_material = pm
	p.draw_pass_1 = _spark_quad(0.09, Color(c.r * 2.0, c.g * 2.0, c.b * 2.0))
	add_child(p)
	p.global_position = at
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_callback(p.queue_free)

# ================= the laser =================
func _step_laser(inp: Dictionary, delta: float) -> void:
	var want: bool = inp["laser"] and state != State.CUT and not big_busy
	if want and not laser_on and cd["laser"] > 0.0:
		_cooldown_hint("laser")
		want = false
	if laser_on and not want:
		laser_cool = BEAM_COOL
		_start_cd("laser")
	laser_cool = maxf(0.0, laser_cool - get_process_delta_time() / maxf(Engine.time_scale, 0.0001))
	if want and not laser_on:
		laser_power = maxf(0.35, charge)   # the beam is as strong as the charge was
		charge = 0.0
		if state == State.AIM or state == State.DRAW:
			_leave_aim()   # the beam wins: drop any slow time / half-drawn line
		_cast_fx("laser")
		_impact(0.5 + 0.4 * laser_power, 0.03, false)
	laser_on = want
	laser_root.visible = laser_on
	laser_sparks.emitting = laser_on
	laser_muzzle.visible = laser_on
	if not laser_on:
		laser_light.light_energy = lerpf(laser_light.light_energy, 0.0, 0.3)
		_laser_runes(false, Vector3.ZERO, Vector3.ZERO)
		return
	laser_at = laser_at.lerp(inp["laser_at"], 0.4) if laser_at != Vector2.ZERO else inp["laser_at"]
	var dir := cam.project_ray_normal(laser_at)
	# aimed along the eye's line through the ring of hands, and drawn from the mage's hands out to what it hits
	var to := cam.global_position + dir * LASER_RANGE
	var q := PhysicsRayQueryParameters3D.create(cam.global_position + dir * 3.2, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit["position"] if not hit.is_empty() else to
	var from := _hands_mid()
	from += (end - from).normalized() * 0.15
	_place_beam(from, end)
	_laser_runes(false, from, Vector3.ZERO)   # no circles along a real beam
	laser_muzzle.global_position = from   # a white-hot knot of light at the hand
	laser_muzzle.scale = Vector3.ONE * (0.035 + 0.025 * laser_power) * 0.5 * (1.0 + randf_range(-0.15, 0.15))
	laser_sparks.global_position = end
	laser_light.global_position = end + (from - end).normalized() * 0.4
	laser_light.light_energy = (4.0 + randf() * 2.0) * (0.6 + 0.8 * laser_power)
	if hit.is_empty():
		return
	if village != null and village.laser(hit["collider"], hit["position"], dir, delta, laser_power):
		return
	laser_sparks.global_basis = Basis.looking_at(-hit["normal"], Vector3.UP if absf(hit["normal"].y) < 0.9 else Vector3.RIGHT)
	var body := hit["collider"] as RigidBody3D
	if body == null or not body.is_in_group("cuttable"):
		return
	# heat it up; push it; once burned through, cut it with a sheet along the beam
	var heat: float = body.get_meta("heat", 0.0) + delta * (0.6 + 0.8 * laser_power)
	body.set_meta("heat", heat)
	var mi := body.get_node_or_null("Mesh") as MeshInstance3D
	if mi != null and mi.material_override is StandardMaterial3D:
		var m := (mi.material_override as StandardMaterial3D)
		if not body.has_meta("hot_mat"):
			m = m.duplicate()
			m.emission_enabled = true
			mi.material_override = m
			body.set_meta("hot_mat", true)
		m.emission = Color(1.0, 0.35, 0.2)
		m.emission_energy_multiplier = clampf(heat / LASER_BURN, 0.0, 1.0) * 4.0
	if not body.freeze:
		body.apply_central_impulse(dir * 6.0 * delta)
	if heat >= LASER_BURN and mi != null:
		laser_hits += 1
		_kick(0.5)
		hitstop = maxf(hitstop, 0.03)
		var side := dir.cross(Vector3.UP)
		if side.length() < 0.1:
			side = dir.cross(Vector3.RIGHT)
		_split(body, mi, body.global_position, side.normalized(), -2, 4.0)   # the sheet runs along the beam

## Stretch the two beam cylinders from `a` to `b`.
func _place_beam(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	var flicker := (1.0 + randf_range(-0.12, 0.12)) * (0.6 + 0.8 * laser_power)
	laser_root.global_transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
	# one column of plasma (fx/plasma_beam.gdshader): white-hot core, thin sheath, the air bending round it
	laser_core.visible = true   # a thin white-hot thread down the middle (always visible, whatever the renderer does with the sheath)
	var cs := (0.45 + 0.35 * laser_power) * (1.0 + randf_range(-0.1, 0.1))
	laser_core.scale = Vector3(cs, l, cs)
	laser_glow.visible = true
	var rad := 0.09 + 0.05 * laser_power
	laser_glow.scale = Vector3(rad / 0.24, l, rad / 0.24)
	var pm := laser_glow.material_override as ShaderMaterial
	pm.set_shader_parameter("length_m", l)
	pm.set_shader_parameter("power", 0.7 + 0.5 * laser_power)
	if beam_helix != null:
		beam_helix.visible = false
	if sm_beam != null:
		sm_beam.visible = false

## The beam's circles: three, one in the ring of hands and two further out along the beam, each bigger, turning
## opposite ways.
func _laser_runes(on: bool, from: Vector3, dir: Vector3) -> void:
	for i in laser_runes.size():
		var r: Node3D = laser_runes[i]
		r.visible = on
		if not on:
			continue
		var at := from + dir * (i * 1.3 * (1.0 + i * 0.3))
		var x := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		var z := x.cross(dir).normalized()
		var s := (0.34 + i * 0.2) * (0.8 + 0.4 * laser_power)
		r.global_transform = Transform3D(Basis(x, dir, z) * Basis.from_scale(Vector3.ONE * s), at)
		Runes.spin(r, last_rdt * (3.0 - i) * (1.0 if i % 2 == 0 else -1.0))

# ---- the loaded page, also shown large in the lower left: a disc of the spell's colour with its picture, no words ----
var page_hud: Control
var page_hud_icon: Label
var page_hud_disc: Panel
func _build_page_hud(ui: Node) -> void:
	page_hud = Control.new()
	page_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_hud.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	page_hud.position = Vector2(28, -150)
	page_hud.size = Vector2(124, 124)
	page_hud.pivot_offset = Vector2(62, 62)
	ui.add_child(page_hud)
	page_hud_disc = Panel.new()
	page_hud_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_hud_disc.size = Vector2(124, 124)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.12, 0.72)
	sb.set_corner_radius_all(62)
	sb.set_border_width_all(4)
	sb.border_color = Color(1, 0.8, 0.4)
	sb.shadow_color = Color(1, 0.8, 0.4, 0.55)
	sb.shadow_size = 14
	page_hud_disc.add_theme_stylebox_override("panel", sb)
	page_hud.add_child(page_hud_disc)
	page_hud_icon = Label.new()
	page_hud_icon.size = Vector2(124, 124)
	page_hud_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_hud_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	page_hud_icon.add_theme_font_size_override("font_size", 64)
	page_hud.add_child(page_hud_icon)
	page_hud.position.y = get_viewport().get_visible_rect().size.y - 152
	page_hud.visible = false   # (the book in the left hand is the page: no disc in the corner)

func _page_hud(k: String, dir: float) -> void:
	if page_hud == null:
		return
	var c: Color = SPELL_COLOR[k]
	page_hud_icon.text = SPELL_ICON[k]
	var sb := page_hud_disc.get_theme_stylebox("panel") as StyleBoxFlat
	sb.border_color = c
	sb.shadow_color = Color(c.r, c.g, c.b, 0.6)
	page_hud.position.y = get_viewport().get_visible_rect().size.y - 152
	page_hud.visible = false   # (the book in the left hand is the page: no disc in the corner)
	if dir != 0.0:   # it turns over and flares as the page does
		page_hud.scale = Vector2(0.2, 1.0)
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(page_hud, "scale", Vector2.ONE * 1.15, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(page_hud, "scale", Vector2.ONE, 0.2)
## --shotdt=<s>: how often --shots takes a picture (0.75 s unless given).
func _shot_to() -> float:   # --shotto=<s>: no pictures after this
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotto="):
			return float(a.substr(9))
	return INF

func _shot_dt() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotdt="):
			return float(a.substr(9))
	return 0.75

var _fx_saved_cast := false
func _fx_test(t0: float, t1: float) -> void:
	var at := func(s: float) -> bool: return t0 < s and t1 >= s
	if at.call(0.6):
		aim_screen = get_viewport().get_visible_rect().size * Vector2(0.45, 0.42)
		bind_t = 0.1
	if at.call(1.4):
		bind_t = 0.0
		_cast_bind()
	if at.call(5.6):
		earth_aim = get_viewport().get_visible_rect().size * Vector2(0.5, 0.4)
		_cast_earth()
	if at.call(9.0):
		shield_t = 99.0
	if at.call(10.5):
		get_tree().quit()
# ================= the sky: the moon that can be taken, and the day going round =================
const DAY_SECS := 300.0        # one whole day (night, dawn, day, dusk) in real seconds
const MOON_RISE := 6.0         # a new moon takes this long to come up after the last was thrown
const MOON_DIR := Vector3(-0.45, 0.42, -0.79)
var sky_sun: DirectionalLight3D
var tod := 0.0                 # time of day: 0 midnight, 0.25 dawn, 0.5 noon, 0.75 dusk
var tod_speed := 1.0           # T: 1, 30 (fast), 0 (held)
var moon_up := 1.0             # 1 the moon stands in the sky; 0 just thrown; rises from the horizon between
var sky_day := 0.0
var sky_moon_k := 1.0
var _sky_left := 0.0

func _moon_dir() -> Vector3:
	var high := MOON_DIR.normalized()
	var low := Vector3(MOON_DIR.x, -0.06, MOON_DIR.z).normalized()
	return low.slerp(high, smoothstep(0.0, 1.0, moon_up))

func _moon_sky() -> Vector3:
	var from := cam.global_position if cam != null else Vector3(0, 2, 4)
	return from + _moon_dir() * 38.0

var _tod_read := false
func _step_daycycle(rdt: float) -> void:
	if not _tod_read:
		_tod_read = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--tod="):
				tod = float(a.substr(6))
	tod = fposmod(tod + rdt * tod_speed / DAY_SECS, 1.0)
	moon_up = minf(1.0, moon_up + rdt / MOON_RISE)
	var a := tod * TAU
	var sun_dir := Vector3(sin(a) * 0.75, -cos(a), -0.55).normalized()
	var el := sun_dir.y
	var day := smoothstep(0.02, 0.3, el)
	var dusk := clampf(1.0 - absf(el - 0.02) / 0.22, 0.0, 1.0)
	sky_day = day
	var night := 1.0 - maxf(day, dusk * 0.7)
	if village != null:
		village.set_night(night)
	# the light: the moon's by night (less while it is gone), warm and low at dawn and dusk, the sun's by day
	var moon_l := Color(0.62, 0.7, 1.0)
	var col := moon_l.lerp(Color(1.0, 0.6, 0.38), dusk).lerp(Color(1.0, 0.95, 0.88), day)
	var energy := lerpf(lerpf(0.8, 1.0, dusk), 1.5, day) * (lerpf(0.35, 1.0, moon_up) if el < 0.0 else 1.0)
	if sky_sun != null:
		sky_sun.light_color = col
		sky_sun.light_energy = energy
		var from := _moon_dir() if el < 0.0 else sun_dir
		sky_sun.basis = Basis.looking_at(-from, Vector3.UP if absf(from.y) < 0.98 else Vector3.RIGHT)
	env.ambient_light_color = Color(0.4, 0.42, 0.65).lerp(Color(0.75, 0.55, 0.5), dusk).lerp(Color(0.72, 0.78, 0.9), day)
	env.fog_light_color = Color(0.12, 0.12, 0.24).lerp(Color(0.55, 0.36, 0.3), dusk).lerp(Color(0.55, 0.62, 0.75), day)
	env.tonemap_exposure = lerpf(1.3, 0.95, day)
	env.glow_hdr_threshold = lerpf(1.3, 1.6, day)
	for n in atmos:   # the moon's shafts and the mist belong to the night
		if is_instance_valid(n) and n is GeometryInstance3D and not (n.get_parent() == cam):
			(n as Node3D).visible = night > 0.4
	_sky_left -= rdt
	if _sky_left <= 0.0:   # (the sky's light map is redrawn whenever one of these is set: so seldom, and only on a change)
		_sky_left = 0.5
		_sky_set("day", snappedf(day, 0.01))
		_sky_set("dusk", snappedf(dusk, 0.01))
		_sky_set("sun_dir", sun_dir.snappedf(0.01))
		_sky_set("moon_dir", _moon_dir().snappedf(0.005))
	_sky_set("moon_k", snappedf(sky_moon_k, 0.05))

var _sky_vals := {}
func _sky_set(k: String, v: Variant) -> void:
	if _sky_vals.get(k) != v:
		_sky_vals[k] = v
		sky_mat.set_shader_parameter(k, v)
## --villagetest (with --autoplay): a look at the town and at breaking it. From the plaza; from above; down a street,
## where a punch, a blast and the meteor's fall come down on the houses; and the town by day from above.
func _village_test(t0: float, t1: float) -> void:
	var at := func(s: float) -> bool: return t0 < s and t1 >= s
	if at.call(0.2):
		test_hold = true
		test_pos = Vector3(0, 7, 12)
		test_yaw = 0.0
	if at.call(3.0):
		test_cam = Transform3D(Basis.IDENTITY, Vector3(90, 95, 120)).looking_at(Village.CENTER + Vector3(0, 0, -20), Vector3.UP)
	if at.call(5.5):
		test_cam = Transform3D()
		var i: int = village.nearest(Village.CENTER + Vector3(30, 0, -32), 6.0)
		var c: Vector3 = village.center_of(i)
		var away := Vector3(c.x - Village.CENTER.x, 0, c.z - Village.CENTER.z).normalized()
		test_pos = c - away * 17.0
		test_pos.y = 3.0
		var d := c - test_pos
		test_yaw = atan2(-d.x, -d.z)
		set_meta("vt", i)
	if at.call(7.0) or at.call(8.0):
		var i: int = get_meta("vt")
		var c: Vector3 = village.center_of(i)
		_explode(c + (test_pos - c).normalized() * 3.0, 3.5, 0.6, SPELL_COLOR["punch"])
	if at.call(10.0):
		var i: int = village.nearest(village.center_of(get_meta("vt")) + Vector3(0, 0, -14), 0.0)
		_explode(village.center_of(i), 8.0, 1.0, Color(0.45, 0.9, 1.0))
	if at.call(12.5):
		var c: Vector3 = village.center_of(get_meta("vt"))
		_explode(c + Vector3(0, 0, -10), 11.0, 1.6, Color(1.0, 0.5, 0.15))
	if at.call(16.5):
		test_hold = false
		tod = 0.5
		tod_speed = 0.0
		test_cam = Transform3D(Basis.IDENTITY, Vector3(-80, 70, 90)).looking_at(Village.CENTER + Vector3(0, 0, -30), Vector3.UP)
	if at.call(19.5):
		print("VILLAGE_TEST broken=%d live=%d pooled=%d" % [village.broken, village.live.size(), village.pool.size()])
		get_tree().quit()

## The small lights that go about with the mage or stand in the arena (hands, book, jets, braziers, crystals: up to
## 7.5 m) light the arena but not the town (Village.LAYER), which would be drawn once more for each. The big ones
## (blasts, the meteor) still light it.
func _lights_off_town() -> void:
	if "--townlights" in OS.get_cmdline_user_args():   # to measure the difference
		return
	var todo: Array = [self]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if n is OmniLight3D and (n as OmniLight3D).omni_range <= 7.5:
			(n as OmniLight3D).light_cull_mask &= ~Village.LAYER

# ================= the book and the drawn sigil =================
# The left hand turns the pages (_step_flip). The right hand casts: its palm shown readies a spell (the sigil of the
# open page shows faintly where the hand is); the first finger draws it; a fist closes it: if what was drawn is that
# sigil (Sigils.gd) the spell goes out toward where it was drawn, as strong as it was well drawn; if not, it breaks.
# Every older hand-shape cast (two palms, the ring, two fists, arms crossed ...) is gone: only this casts.
enum Sig {IDLE, READY, DRAW}
const SIG_PASS := 0.45          # the page's sigil must score this (and be the best or nearly) to cast
const SIG_SIZE := 0.36          # the guide, in screen heights
var sig := Sig.IDLE
var sig_line := PackedVector2Array()
var sig_c := Vector2.ZERO       # the middle of the canvas on the screen
var sig_t := 0.0
var sig_open_t := 0.0
var sig_fist_t := 0.0
var sig_lost := 0.0
var sig_pending := ""
var sig_power := 1.0
var sig_aim := Vector2(-1, -1)
var sig_shield_t := 0.0
var sig_laser_t := 0.0
var sig_cast_t := 0.0
var sig_fizzles := 0
var sig_fx: Array = []          # lines fading out: {"line", "t", "ok", "c"}
var sig_score := -1.0
var sig_canvas: Control
var sig_auto_step := -1
var sig_mouse_was := false

func _build_sigil_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	sig_canvas = Control.new()
	sig_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	sig_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sig_canvas.draw.connect(_draw_sigil)
	layer.add_child(sig_canvas)

## The right hand (the one furthest right on the view): its shape, palm and fingertip on the screen.
func _sigil_hand(vp: Vector2) -> Dictionary:
	if autoplay:
		return _sigil_autoplay(vp)
	if cam_src == null:   # mouse: Space readies, drag draws, letting go closes
		var m := get_viewport().get_mouse_position()
		var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var shape := "none"
		if Input.is_key_pressed(KEY_SPACE):
			shape = "open"
		elif down:
			shape = "point"
		elif sig_mouse_was:
			shape = "fist"
		sig_mouse_was = down
		return {"shape": shape, "at": m, "tip": m}
	var best := -1.0
	var out := {}
	for h in cam_hands:
		var k: String = h.get("key", "")
		if not trk.has(k):
			continue
		var t: Dictionary = trk[k]
		var at: Vector2 = t["at"]
		if at.x > best and at.x > vp.x * 0.35:
			best = at.x
			out = {"shape": t["shape"], "at": at, "tip": t["brush"]}
	return out

## Each frame: the right hand's sigil, and the input the rest of the game reads (only what the sigils started).
func _sigil_input(raw: Dictionary, rdt: float) -> Dictionary:
	var vp := get_viewport().get_visible_rect().size
	vote_clock += rdt
	ring_beam = false
	var h := _sigil_hand(vp)
	var shape: String = h.get("shape", "none")
	var busy := state == State.CUT or big_busy or meteor_falling
	match sig:
		Sig.IDLE:
			sig_open_t = sig_open_t + rdt if shape == "open" and not busy else 0.0
			if sig_open_t >= 0.18:
				sig = Sig.READY
				sig_t = 0.0
				sig_lost = 0.0
				sig_fist_t = 0.0
				sig_line.clear()
				var half := vp.y * SIG_SIZE * 0.5 + 20.0
				sig_c = (h["tip"] as Vector2).clamp(Vector2(half, half), vp - Vector2(half, half))
				_sfx("ready")
		Sig.READY, Sig.DRAW:
			sig_t += rdt
			if shape == "point" or shape == "pinch":
				sig = Sig.DRAW
				sig_lost = 0.0
				sig_fist_t = 0.0
				var tip: Vector2 = h["tip"]
				if sig_line.is_empty() or sig_line[sig_line.size() - 1].distance_to(tip) > 3.0:
					sig_line.append(tip)
			elif shape == "fist":
				sig_fist_t += rdt
				if sig_fist_t >= (0.0 if cam_src == null else 0.09):
					_sigil_close()
			elif shape == "none":
				sig_lost += rdt
				if sig_lost > 1.5:
					_sigil_drop()
			else:
				sig_fist_t = 0.0
			if sig_t > 14.0:
				_sigil_drop()
	# what the spells started, held on for as long as they last
	sig_shield_t = maxf(0.0, sig_shield_t - rdt)
	sig_laser_t = maxf(0.0, sig_laser_t - rdt)
	sig_cast_t = maxf(0.0, sig_cast_t - rdt)
	if sig_shield_t <= 0.0 and sig_laser_t <= 0.0 and sig_cast_t <= 0.0 and not shield_on and not laser_on:
		caster = ""
	var lz_at := sig_aim
	if sig_laser_t > 0.0 and h.has("tip") and sig == Sig.IDLE and cam_src != null:
		lz_at = h["tip"]   # the beam follows the hand that drew it
	var out := {"open": 2 if sig_shield_t > 0.0 else 0, "point": 0, "pinch": false, "pinch_side": "", "brush": Vector2.ZERO,
		"laser": sig_laser_t > 0.0, "laser_at": lz_at, "info": raw.get("info", ""), "raised": false, "lowered": false,
		"clasp": false, "apart": false, "crossed": false, "spread": false}
	for i in range(sig_fx.size() - 1, -1, -1):
		sig_fx[i]["t"] += rdt
		if sig_fx[i]["t"] > 1.0:
			sig_fx.remove_at(i)
	sig_canvas.queue_redraw()
	if walk_hud != null:
		walk_hud.queue_redraw()
	return out

func _sigil_drop() -> void:
	sig = Sig.IDLE
	sig_line.clear()
	sig_open_t = 0.0

## The fist: judge the line against the open page's sigil.
func _sigil_close() -> void:
	var vp := get_viewport().get_visible_rect().size
	var line := sig_line.duplicate()
	_sigil_drop()
	if line.size() < 4 or Sigils._length(line) < vp.y * 0.1:
		return   # a fist with nothing drawn: nothing
	var k: String = BOOK[book_page]
	var r := Sigils.recognise(line)
	var s: float = r["scores"][k]
	sig_score = s
	var ok: bool = s >= SIG_PASS and (r["best"] == k or s >= r["score"] - 0.06)
	print("SIGIL page=%s best=%s score=%.2f %s" % [k, r["best"], s, "CAST" if ok else "FIZZLE"])
	if log_on:
		_log("%s  마법진 %s: %s %d%% (가장 닮은 것 %s)" % [Time.get_time_string_from_system(), SPELL_LONG[k], "성공" if ok else "실패", int(s * 100), SPELL_LONG[r["best"]]])
	if ok and cd.get(k, 0.0) > 0.0:
		_cooldown_hint(k)
		ok = false
	var mid := Vector2.ZERO
	for p in line:
		mid += p
	mid /= line.size()
	sig_fx.append({"line": line, "t": 0.0, "ok": ok, "c": SPELL_COLOR[k]})
	if not ok:
		sig_fizzles += 1
		_sfx("fizzle")
		_say("마법진이 흐트러졌어요 (%d%%) - %s을(를) 그려요" % [int(s * 100), Sigils.NAME[k]], Color(0.9, 0.6, 0.55))
		return
	sig_pending = k
	sig_power = lerpf(0.75, 1.25, clampf((s - SIG_PASS) / (1.0 - SIG_PASS), 0.0, 1.0))
	sig_aim = mid
	_say("%s! (%d%%)" % [SPELL_LONG[k], int(s * 100)], (SPELL_COLOR[k] as Color).lerp(Color.WHITE, 0.4))

## After the aim has been worked out this frame: let the spell go.
func _sigil_fire() -> void:
	if sig_pending == "":
		return
	var k := sig_pending
	sig_pending = ""
	caster = k
	sig_cast_t = 1.5
	aim_screen = sig_aim
	match k:
		"shield":
			sig_shield_t = 3.5 + 2.5 * sig_power
		"laser":
			charge = clampf(sig_power * 0.85, 0.35, 1.0)   # the beam takes its strength from the charge
			sig_laser_t = 1.8 + 1.6 * sig_power
		"slash":
			_sigil_slash()
		"meteor":
			_cast_meteor()
		"bind":
			_cast_bind()
		"earth":
			earth_aim = sig_aim
			_cast_earth()
	_start_cd(k)

## The cut, without slowed time: one long stroke right across the view through where the Z was drawn.
func _sigil_slash() -> void:
	if state != State.IDLE:
		return
	var vp := get_viewport().get_visible_rect().size
	var y := clampf(sig_aim.y, vp.y * 0.25, vp.y * 0.75)
	drawer = ""
	stroke.clear()
	stroke_times.clear()
	stroke_gaps.clear()
	for i in 9:
		var f := i / 8.0
		stroke.append(Vector2(lerpf(vp.x * 0.06, vp.x * 0.94, f), y + vp.y * 0.07 * (1.0 - 2.0 * f) * sig_power))
	state = State.DRAW
	# (the cut counts itself as cast)
	_end_stroke()

func _draw_sigil() -> void:
	var vp := sig_canvas.size
	var k: String = BOOK[book_page]
	var c: Color = SPELL_COLOR[k]
	if sig != Sig.IDLE:
		var size := vp.y * SIG_SIZE
		var ink := Color(1.0, 0.93, 0.8)
		# the guide: the page's sigil, faint, where the hand is; a thin ring round the canvas
		sig_canvas.draw_arc(sig_c, size * 0.72, 0.0, TAU, 64, Color(c.r, c.g, c.b, 0.18), 1.5, true)
		var g := Sigils.on_screen(k, sig_c, size)
		sig_canvas.draw_polyline(g, Color(c.r, c.g, c.b, 0.1), 14.0, true)
		sig_canvas.draw_polyline(g, Color(ink.r, ink.g, ink.b, 0.28), 2.0, true)
		if sig_line.size() >= 2:
			sig_canvas.draw_polyline(sig_line, Color(c.r, c.g, c.b, 0.22), 12.0, true)
			sig_canvas.draw_polyline(sig_line, Color(ink.r, ink.g, ink.b, 0.95), 3.0, true)
	for e in sig_fx:
		var t: float = e["t"]
		var line: PackedVector2Array = e["line"]
		if line.size() < 2:
			continue
		var a := clampf(1.0 - t, 0.0, 1.0)
		if e["ok"]:   # it takes: a bright pulse that fades
			var cc: Color = e["c"]
			sig_canvas.draw_polyline(line, Color(cc.r, cc.g, cc.b, 0.45 * a), 12.0 + 30.0 * t, true)
			sig_canvas.draw_polyline(line, Color(1, 1, 1, a), 3.0, true)
		else:         # it breaks: the line falls apart in pieces, dull red
			var n := line.size()
			var j := 0
			while j < n - 1:
				var seg := PackedVector2Array()
				var drop := Vector2(sin(j * 1.7) * 30.0, 60.0 * t * t + 10.0 * t) * t * 3.0
				for q in range(j, mini(j + 6, n)):
					seg.append(line[q] + drop)
				if seg.size() >= 2:
					sig_canvas.draw_polyline(seg, Color(0.75, 0.3, 0.25, 0.8 * a), 2.5, true)
				j += 7

## The demo: each page in turn, its sigil drawn (a little wobbly), then a fist; once a wrong one, to see it break.
const SIG_DEMO := [["shield", 0.5, Vector2(0.5, 0.5)], ["laser", 3.5, Vector2(0.55, 0.5)], ["slash", 7.5, Vector2(0.5, 0.45)],
	["earth", 10.5, Vector2(0.5, 0.42)], ["meteor", 13.5, Vector2(0.5, 0.35)], ["bind", 17.5, Vector2(0.5, 0.5)], ["slash", 20.5, Vector2(0.5, 0.5)]]
func _sigil_autoplay(vp: Vector2) -> Dictionary:
	for i in SIG_DEMO.size():
		var d: Array = SIG_DEMO[i]
		var t0: float = d[1]
		var lt := auto_t - t0
		if lt < 0.0 or lt > 1.9:
			continue
		var k: String = d[0]
		if i != sig_auto_step:   # turn to the page first
			sig_auto_step = i
			var np := BOOK.find(k)
			if np != book_page:
				var dir := 1.0 if np > book_page else -1.0
				book_page = np
				_show_page(dir)
		var c: Vector2 = d[2] * vp
		var drawn := "shield" if i == SIG_DEMO.size() - 1 else k   # the last one: a circle on the Z page, which must break
		if k == "bind" and bind_target_hint():
			c = aim_screen
		var tip := c
		var shape := "open"
		if lt > 0.3 and lt <= 1.4:
			shape = "point"
			var path := Sigils.on_screen(drawn, c, vp.y * SIG_SIZE)
			var f := clampf((lt - 0.3) / 1.0, 0.0, 1.0)
			var pts := Sigils.resample(path, 60)
			var idx := int(f * (pts.size() - 1))
			tip = pts[idx] + Vector2(sin(lt * 23.0), cos(lt * 17.0)) * 4.0
		elif lt > 1.4:
			shape = "fist"
		return {"shape": shape, "at": tip, "tip": tip}
	return {"shape": "none"}

## The demo aims the bind at something standing (it picks the thing nearest where the sigil is drawn).
func bind_target_hint() -> bool:
	var vp := get_viewport().get_visible_rect().size
	var best := INF
	var pick := Vector2.ZERO
	for b in get_tree().get_nodes_in_group("cuttable"):
		var p: Vector3 = b.global_position
		if not (b as RigidBody3D).freeze or cam.is_position_behind(p):
			continue
		var d := p.distance_to(cam.global_position)
		if d > 18.0:
			continue
		var s := cam.unproject_position(p)
		if s.x < vp.x * 0.15 or s.x > vp.x * 0.85 or s.y < vp.y * 0.15 or s.y > vp.y * 0.6:
			continue   # off to the edge, or low where the book and the mage stand in front of it
		if s.x > vp.x * 0.3 and s.x < vp.x * 0.72 and s.y > vp.y * 0.5:
			continue
		var score := d + absf(s.x - vp.x * 0.62) / vp.x * 10.0
		if score < best:
			best = score
			pick = s
	if best == INF:
		return false
	aim_screen = pick
	return true

# ================= realistic fire, smoke and debris =================
const VOL_FIRE := preload("res://cleave/fx/vol_fire.gdshader")
## A ball of fire turning to smoke (fx/vol_fire.gdshader), swelling, rising `climb` metres and thinning out over `life` s.
func _volume_fire(at: Vector3, r: float, heat: float, life: float, climb: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	mi.mesh = sm
	var m := ShaderMaterial.new()
	m.shader = VOL_FIRE
	m.set_shader_parameter("heat", heat)
	m.set_shader_parameter("life", life)
	m.set_shader_parameter("seed", randf() * 50.0)
	m.set_shader_parameter("steps", [10, 14, 18][quality])
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at
	mi.scale = Vector3.ONE * r * 0.25
	var t := create_tween()
	t.set_ignore_time_scale(true)
	t.tween_property(mi, "scale", Vector3.ONE * r, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.parallel().tween_method(func(a: float): m.set_shader_parameter("age", a), 0.0, life, life)
	t.parallel().tween_property(mi, "scale", Vector3.ONE * r * 1.6, life - 0.35).set_delay(0.35)
	t.parallel().tween_property(mi, "global_position", at + Vector3.UP * (climb + r * 0.4), life).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_callback(mi.queue_free)

static var _debris_mat: StandardMaterial3D
## Lumps of rock and earth thrown out of a blast, falling under gravity and lying a while.
func _debris_spray(at: Vector3, radius: float, n: int) -> void:
	if _debris_mat == null:
		_debris_mat = StandardMaterial3D.new()
		_debris_mat.albedo_color = Color(0.32, 0.29, 0.26)
		_debris_mat.roughness = 0.95
		_debris_mat.albedo_texture = Village._soft_noise()
		_debris_mat.uv1_triplanar = true
		_debris_mat.uv1_scale = Vector3.ONE * 2.0
	for i in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := randf_range(0.12, 0.45) * clampf(radius / 6.0, 0.6, 1.6)
		bm.size = Vector3(s, s * randf_range(0.5, 0.9), s * randf_range(0.6, 1.0))
		mi.mesh = bm
		mi.material_override = _debris_mat
		add_child(mi)
		mi.global_position = at + Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)) * radius * 0.2
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var dir := Vector3(randf_range(-1, 1), randf_range(0.6, 1.6), randf_range(-1, 1)).normalized()
		var v := dir * randf_range(radius * 0.8, radius * 1.8)
		var g := 9.8
		var tl := clampf(2.0 * v.y / g, 0.4, 2.6)
		var land := mi.global_position + Vector3(v.x, 0, v.z) * tl
		land.y = 0.1
		var p0 := mi.global_position
		var tw := create_tween()
		tw.tween_method(func(k: float):
			if is_instance_valid(mi):
				var tt := k * tl
				mi.global_position = Vector3(lerpf(p0.x, land.x, k), maxf(0.1, p0.y + v.y * tt - 0.5 * g * tt * tt), lerpf(p0.z, land.z, k))
				mi.rotation += Vector3(0.15, 0.1, 0.12), 0.0, 1.0, tl)
		tw.tween_interval(3.0)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.8)
		tw.tween_callback(mi.queue_free)

static var _iron_m: StandardMaterial3D
## Forged iron for the chains: metallic, dark, a little rough, with grain from noise.
func _iron_mat() -> StandardMaterial3D:
	if _iron_m == null:
		_iron_m = StandardMaterial3D.new()
		_iron_m.albedo_color = Color(0.36, 0.35, 0.34)
		_iron_m.metallic = 1.0
		_iron_m.roughness = 0.42
		_iron_m.metallic_specular = 0.6
		_iron_m.roughness_texture = Village._soft_noise()
		_iron_m.uv1_triplanar = true
		_iron_m.uv1_scale = Vector3.ONE * 6.0
	return _iron_m

# ================= the slash, real =================
const AIR_CUT := preload("res://cleave/fx/air_cut.gdshader")
## The cut through the air along the drawn path: a sheet a few metres off that shears the view behind it (no line of
## colour), then grit and dust thrown up wherever the cut crosses the ground or a wall.
func _air_cut(path: PackedVector2Array) -> void:
	if path.size() < 2:
		return
	var depth := 7.0
	var half := 16.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	var acc := 0.0
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for i in path.size():
		var p := path[i]
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-d.y, d.x) * half
		if i > 0:
			acc += path[i - 1].distance_to(p)
		var u := acc / maxf(total, 1.0)
		var wl := cam.project_position(p - nrm, depth)
		var wr := cam.project_position(p + nrm, depth)
		if i > 0:
			var u0 := (acc - path[i - 1].distance_to(p)) / maxf(total, 1.0)
			for v in [[prev_l, Vector2(u0, 0)], [prev_r, Vector2(u0, 1)], [wr, Vector2(u, 1)], [prev_l, Vector2(u0, 0)], [wr, Vector2(u, 1)], [wl, Vector2(u, 0)]]:
				st.set_uv(v[1])
				st.add_vertex(v[0])
		prev_l = wl
		prev_r = wr
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = AIR_CUT
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var t := create_tween()
	t.set_ignore_time_scale(true)
	t.tween_method(func(h: float): m.set_shader_parameter("head", h), 0.0, 1.0, 0.1)
	t.tween_method(func(a: float): m.set_shader_parameter("k", a), 0.0, 1.0, 0.7).set_ease(Tween.EASE_IN)
	t.tween_callback(mi.queue_free)
	# where the cut meets the world: grit kicked up and a puff of dust
	var space := get_world_3d().direct_space_state
	var n: int = [4, 6, 9][quality]
	for j in n:
		var sp := path[int(float(j) / (n - 1) * (path.size() - 1))]
		var o := cam.project_ray_origin(sp)
		var q := PhysicsRayQueryParameters3D.create(o, o + cam.project_ray_normal(sp) * 40.0)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var at: Vector3 = hit["position"]
		var dust := SmallMagicFx.emit(self, at, 2, {"amount": 8, "life": 1.6, "size": Vector2(0.4, 1.4), "colour": Color(0.42, 0.38, 0.33), "alpha": 0.6, "speed": Vector2(0.6, 1.8), "dir": hit["normal"], "spread": 50.0, "extents": Vector3(0.2, 0.05, 0.2)})
		SmallMagicFx._stop_after(dust, 0.15)
		SmallMagicFx.chips(self, at, 3, hit["normal"], 0.6)
		var sa := cam.project_position(path[maxi(int(float(j) / (n - 1) * (path.size() - 1)) - 1, 0)], 10.0)
		var sb := cam.project_position(path[mini(int(float(j) / (n - 1) * (path.size() - 1)) + 1, path.size() - 1)], 10.0)
		_cut_sparks(at, hit["normal"], (sb - sa).normalized())
		_cut_scar(at, hit["normal"], (sb - sa).normalized())

# ================= walking by the shoulders, made easy =================
# The shoulders' lean from the neutral pose is shown at the bottom middle (a dot in a ring). Lean one way and hold it
# 0.3 s: the mage starts walking that way (8 directions) and KEEPS walking when you sit back up. Lean the opposite
# way to stop. Leaning another way changes direction. Nothing changes while a sigil is being drawn (the drawing hand
# moves the shoulders). Shoulder rotation still turns. N takes the neutral pose again.
const WALK_IN := 1.0      # how far out (in "clear leans") a lean has to go to count
const WALK_OUT := 0.6     # ... and back in to count as neutral again (hysteresis)
const WALK_HOLD := 0.3    # s a lean is held before it acts
const WALK_UNIT := Vector2(0.22, 0.07)   # one clear lean: side (shoulder widths moved), forward (shoulder width grown)
var walk_dir := Vector2.ZERO     # the walk going on now (x side, y forward), snapped to 8 ways
var walk_v := Vector2.ZERO       # the shoulders' lean now, in clear leans
var walk_hold := 0.0
var walk_cand := Vector2.ZERO
var walk_need_neutral := false
var walk_hud: Control

func _walk_input(rdt: float) -> Vector3:
	var b := cam_body
	if not b.get("ok", false) or not b.has("mid_x"):
		return Vector3(walk_dir.x, walk_dir.y, 0.0)
	var sw: float = maxf(b["shoulder_w"], 0.05)
	if lean0.is_empty() or lean_cal > 0.0:
		_body_lean(rdt)   # takes the neutral pose (1.5 s)
		walk_dir = Vector2.ZERO
		walk_v = Vector2.ZERO
		return Vector3.ZERO
	var raw := Vector2((b["mid_x"] - lean0["x"]) / lean0["sw"], sw / lean0["sw"] - 1.0)
	walk_v = walk_v.lerp(Vector2(raw.x / WALK_UNIT.x, raw.y / WALK_UNIT.y), clampf(rdt * 12.0, 0.0, 1.0))
	var turn := -_dead(b["turn"] - lean0["turn"], 0.03, 0.11)
	if sig != Sig.IDLE:   # drawing a sigil: the walk stays as it is
		walk_hold = 0.0
		return Vector3(walk_dir.x, walk_dir.y, turn)
	var mag := walk_v.length()
	if walk_need_neutral:
		if mag < WALK_OUT:
			walk_need_neutral = false
		walk_hold = 0.0
	elif mag >= WALK_IN:
		var a := snappedf(walk_v.angle(), PI / 4.0)
		var d := Vector2(cos(a), sin(a))
		d = Vector2(snappedf(d.x, 0.001), snappedf(d.y, 0.001)).normalized()
		if d != walk_cand:
			walk_cand = d
			walk_hold = 0.0
		walk_hold += rdt
		if walk_hold >= WALK_HOLD and d != walk_dir:
			if walk_dir != Vector2.ZERO and d.dot(walk_dir) < -0.5:
				walk_dir = Vector2.ZERO   # the opposite lean: stop
				_say("멈춤", Color(0.85, 0.9, 1.0))
			else:
				walk_dir = d
				_say("걷기: %s" % _walk_name(d), Color(0.85, 0.9, 1.0))
			walk_need_neutral = true   # sit back up before the next change
			walk_hold = 0.0
	else:
		walk_hold = 0.0
	return Vector3(walk_dir.x, walk_dir.y, turn)

func _walk_name(d: Vector2) -> String:
	var fb := "앞" if d.y > 0.3 else ("뒤" if d.y < -0.3 else "")
	var lr := "오른쪽" if d.x > 0.3 else ("왼쪽" if d.x < -0.3 else "")
	if fb != "" and lr != "":
		return "%s %s" % [fb, lr]
	return fb + lr

func _build_walk_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	walk_hud = Control.new()
	walk_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	walk_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	walk_hud.draw.connect(_draw_walk_hud)
	layer.add_child(walk_hud)



# ================= walking: the left hand's floating joystick =================
# Point with the left hand (first finger out, the others folded): where the hand is at that moment becomes the
# middle of a joystick. Moving the hand from there walks: up = forward, down = back, to the sides = sideways (the camera
# then comes round behind slowly), further = faster. Fold the finger or drop the hand: the mage slows to a stop.
# An open left palm swept sideways still turns the page (a pointing hand never does).
const JOY_R := 0.11        # screen heights from the middle to a full push
const JOY_DEAD := 0.18     # the part of that which does nothing (a shaking hand)
const JOY_TURN := 1.1      # rad/s the camera comes round at a full sideways push
const JOY_MODE := "point"   # "point": walk the way the left first finger points (as asked); "stick": a floating joystick
var joy_ref := 0.0
var joy_ang := -10.0   # the way kept (radians), -10 = none
var face_yaw := 0.0
var joy_on := false
var joy_c := Vector2.ZERO   # the middle, on the screen
var joy_at := Vector2.ZERO
var joy := Vector2.ZERO     # the push now (x right, y forward), smoothed
var joy_lost := 0.0
var joy_fake := false   # (the test feeds a hand)

## The left hand (furthest left, in the left 55% of the view): its shape and palm.
func _joy_hand(vp: Vector2) -> Dictionary:
	if autoplay:   # the demo walks at the end: forward, then round to the right
		var t := auto_t - 21.0
		if t >= 0.0 and t < 1.9:
			var c := vp * Vector2(0.25, 0.6)
			var push := Vector2(0.0, -1.0) if t < 1.0 else Vector2(0.7, -0.7)
			return {"shape": "point", "at": c, "tip": c + push * vp.y * 0.08}
		return {}
	if cam_src == null and not joy_fake:
		return {}
	var best := INF
	var out := {}
	for h in cam_hands:
		var k: String = h.get("key", "")
		if not trk.has(k):
			continue
		var at: Vector2 = trk[k]["at"]
		if at.x < best and at.x < vp.x * 0.55:
			best = at.x
			out = {"shape": trk[k]["shape"], "at": at, "tip": trk[k]["brush"]}
	return out

func _joy_input(rdt: float) -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	var h := _joy_hand(vp)
	var want := Vector2.ZERO
	if h.get("shape", "") == "point":
		joy_lost = 0.0
		var at: Vector2 = h["at"]
		if not joy_on:
			joy_on = true
			joy_c = at
			joy_ref = 0.0
			joy_ang = -10.0
		if JOY_MODE == "point" and h.has("tip"):
			# the way the finger points (palm to fingertip, on the view): up = forward, down = back, sideways = aside
			var d: Vector2 = (h["tip"] as Vector2) - at
			joy_ref = maxf(joy_ref * (1.0 - rdt * 0.2), d.length())   # the finger's full length lately
			var fore := clampf((d.length() / maxf(joy_ref, 1.0) - 0.35) / 0.3, 0.0, 1.0)   # pointed at the camera (short): stand
			if fore > 0.0:
				var raw_a := atan2(-d.y, d.x)
				var a := snappedf(raw_a, PI / 4.0)   # 8 ways, so a wavering finger does not wobble the walk
				if joy_ang > -9.0 and absf(angle_difference(raw_a, joy_ang)) < PI / 8.0 + 0.14:
					a = joy_ang   # and it keeps its way until the finger has clearly moved on (no flicker at the edges)
				joy_ang = a
				want = Vector2(cos(a), sin(a)) * fore
				want = Vector2(snappedf(want.x, 0.001), snappedf(want.y, 0.001))
		else:
			joy_at = joy_at.lerp(at, clampf(rdt * 18.0, 0.0, 1.0)) if joy_at != Vector2.ZERO else at
			var off := ((joy_at - joy_c) / (vp.y * JOY_R)).limit_length(1.0)
			var m := off.length()
			if m > JOY_DEAD:
				want = off.normalized() * ((m - JOY_DEAD) / (1.0 - JOY_DEAD))
				want = Vector2(want.x, -want.y)   # up on the screen is forward
	else:
		joy_lost += rdt
		if joy_lost > 0.15:   # (a frame or two of a lost finger does not stop it)
			joy_on = false
			joy_at = Vector2.ZERO
		else:
			want = joy
	joy = joy.lerp(want, clampf(rdt * (9.0 if want != Vector2.ZERO else 6.0), 0.0, 1.0))
	if joy.length() < 0.02 and want == Vector2.ZERO:
		joy = Vector2.ZERO
	return joy

## Lower left: the joystick (a ring where the hand began, the dot where it is) and which way the mage walks.
func _draw_walk_hud() -> void:
	# only while the left hand points: a faint ring low in the middle, and a short line the way it walks
	if (cam_src == null and not autoplay) or not joy_on:
		return
	var vp := walk_hud.size
	var c := Vector2(vp.x * 0.5, vp.y - 64.0)
	var r := 30.0
	var k := clampf(joy.length(), 0.0, 1.0)
	walk_hud.draw_arc(c, r, 0.0, TAU, 48, Color(IVORY.r, IVORY.g, IVORY.b, 0.18), 1.0, true)
	if k > 0.05:
		var d := Vector2(joy.x, -joy.y).normalized()
		walk_hud.draw_arc(c, r, d.angle() - 0.35, d.angle() + 0.35, 12, Color(IVORY.r, IVORY.g, IVORY.b, 0.75 * k), 2.0, true)
		walk_hud.draw_circle(c + d * r, 2.5, Color(IVORY.r, IVORY.g, IVORY.b, 0.9 * k))

## --joytest: a fake left hand through a script, and what the walk makes of it (headless).
func _joy_test() -> void:
	var vp := get_viewport().get_visible_rect().size
	var c := vp * Vector2(0.25, 0.6)
	var f := vp.y * 0.08   # the finger's length on the view
	var script := [["none", Vector2.ZERO, 0.5, "no hand"], ["point", Vector2(0, -1), 0.6, "point up"], ["point", Vector2(0.1, -1).normalized(), 0.4, "up, wavering"],
		["point", Vector2(1, 0), 0.6, "point right"], ["point", Vector2(0, 1), 0.6, "point down"], ["point", Vector2(0, -0.15), 0.6, "at the camera (short)"],
		["open", Vector2(0, -1), 0.8, "open palm"]]
	var res := []
	cam_hands = [{"key": "L"}]
	joy_fake = true
	for s in script:
		var n := int(s[2] * 60.0)
		for i in n:
			trk["L"] = {"shape": s[0], "at": c, "brush": c + (s[1] as Vector2) * f}
			if s[0] == "none":
				trk.erase("L")
			_joy_input(1.0 / 60.0)
		res.append([s[3], joy])
	for r in res:
		print("JOY %s -> (%.2f, %.2f)" % [r[0], r[1].x, r[1].y])
	var ok: bool = res[0][1] == Vector2.ZERO and res[1][1].y > 0.95 and absf(res[2][1].x) < 0.02 and res[3][1].x > 0.95
	ok = ok and res[4][1].y < -0.95 and res[5][1].length() < 0.05 and res[6][1].length() < 0.05
	print("CLEAVE_JOY %s" % ("OK" if ok else "FAIL"))
	cam_hands = []
	trk.clear()
	joy_fake = false
	get_tree().quit()

## The paint for a house once cut (the slicer keeps no per-part colours): its walls' colour, the town's soft grain.
func _house_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c   # (sRGB, as the town's vertex colours)
	m.roughness = 0.9
	m.albedo_texture = Village._soft_noise()
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.22
	return m

## Friction sparks where the blade scraped stone: a short spray of hot streaks thrown along the cut, falling and
## dying within half a second. Not magic: orange-white, small, fast.
var _spark_mat: StandardMaterial3D
func _cut_sparks(at: Vector3, nrm: Vector3, along: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = [10, 16, 24][quality]
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 0.9
	p.fixed_fps = 0
	p.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var pm := ParticleProcessMaterial.new()
	pm.direction = (along + nrm * 0.6).normalized()
	pm.spread = 35.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3(0, -14.0, 0)
	pm.damping_min = 2.0
	pm.damping_max = 5.0
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.95, 0.8, 1.0))
	fade.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	if _spark_mat == null:
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_spark_mat.vertex_color_use_as_albedo = true
		_spark_mat.albedo_color = Color(2.0, 1.4, 0.8)
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.16)   # a streak, stretched along its flight
	q.material = _spark_mat
	p.draw_pass_1 = q
	add_child(p)
	p.global_position = at + nrm * 0.03
	p.emitting = true
	var l := OmniLight3D.new()   # the flash of the scrape on the stone nearby
	l.light_color = Color(1.0, 0.7, 0.4)
	l.light_energy = 1.6
	l.omni_range = 2.2
	add_child(l)
	l.global_position = at + nrm * 0.3
	var t := create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.25)
	t.tween_callback(l.queue_free)
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

## The groove the blade left where it met the ground or a wall: a thin dark score with a paler edge (crushed stone),
## laid on the surface along the cut; it stays a while, then fades.
var _scar_mat: StandardMaterial3D
var _scars: Array[Node3D] = []
func _cut_scar(at: Vector3, nrm: Vector3, along: Vector3) -> void:
	var t := (along - nrm * nrm.dot(along))
	if t.length() < 0.05:
		t = nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.RIGHT)
	t = t.normalized()
	var b := nrm.cross(t).normalized()
	if _scar_mat == null:
		_scar_mat = StandardMaterial3D.new()
		_scar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_scar_mat.vertex_color_use_as_albedo = true
		_scar_mat.roughness = 1.0
		_scar_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ln := 2.4
	# three strips across: pale dust, the dark groove, pale dust
	for strip in [[-0.09, -0.025, Color(0.62, 0.58, 0.52, 0.0), Color(0.62, 0.58, 0.52, 0.55)],
			[-0.025, 0.025, Color(0.03, 0.025, 0.02, 0.9), Color(0.03, 0.025, 0.02, 0.9)],
			[0.025, 0.09, Color(0.62, 0.58, 0.52, 0.55), Color(0.62, 0.58, 0.52, 0.0)]]:
		var w0: float = strip[0]
		var w1: float = strip[1]
		var a0 := -t * ln * 0.5 + b * w0
		var a1 := t * ln * 0.5 + b * w0
		var c0 := -t * ln * 0.5 + b * w1
		var c1 := t * ln * 0.5 + b * w1
		for v in [[a0, strip[2]], [a1, strip[2]], [c1, strip[3]], [a0, strip[2]], [c1, strip[3]], [c0, strip[3]]]:
			var col: Color = v[1]
			# the score tapers out at both ends
			var endk := 1.0 - absf((v[0] as Vector3).dot(t)) / (ln * 0.5)
			col.a *= clampf(endk * 3.0, 0.0, 1.0)
			st.set_color(col)
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _scar_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at + nrm * 0.012
	_scars.append(mi)
	while _scars.size() > 40:
		var old: Node3D = _scars.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var tw := create_tween()
	tw.tween_interval(14.0)
	tw.tween_property(mi, "transparency", 1.0, 3.0)
	tw.tween_callback(func(): if is_instance_valid(mi): mi.queue_free())

## The circle written round the view in the Cleave's instant (after Small Magic, MIT v2.2.1 cleave.js: "the circle
## every spell here writes is written round the view"): two rims, a dashed ring, ticks and runes, in cream; written
## round in the first beats, held through the dark, gone as the day comes back.
const RUNE_GLYPHS := "ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ"
var _rune_font: SystemFont
func _draw_cut_ring() -> void:
	var f := int(floor(cutfx_t * 30.0))
	if cut_mat == null or f >= 12 or state != State.CUT:
		return
	if _rune_font == null:
		_rune_font = SystemFont.new()
		_rune_font.font_names = PackedStringArray(["Segoe UI Historic", "Segoe UI Symbol", "Noto Sans Runic"])
	var vp := cut_ring.size
	var c := vp * 0.5
	var R := vp.y * 0.44
	var col := Color(1.0, 0.93, 0.74, 0.95)
	var written := clampf((cutfx_t * 30.0 + 1.0) / 3.0, 0.0, 1.0)   # written round over the first three beats
	var a0 := -PI * 0.5
	var a1 := a0 + TAU * written
	cut_ring.draw_arc(c, R, a0, a1, 128, col, 5.0, true)
	cut_ring.draw_arc(c, R * 0.95, a0, a1, 128, col, 2.0, true)
	cut_ring.draw_arc(c, R * 0.76, a0, a1, 128, col, 2.0, true)
	var dashes := 48
	for i in dashes:   # a dashed inner ring
		var a := a0 + TAU * float(i) / dashes
		if a > a1:
			break
		cut_ring.draw_arc(c, R * 0.72, a, a + TAU / dashes * 0.55, 4, col, 2.0, true)
	for i in 72:   # ticks on the outer rim
		var a := a0 + TAU * float(i) / 72.0
		if a > a1:
			break
		var d := Vector2.from_angle(a)
		cut_ring.draw_line(c + d * R * 0.95, c + d * R * (0.95 - (0.025 if i % 6 == 0 else 0.012)), col, 1.5, true)
	var n := 24
	var fs := int(R * 0.09)
	for i in n:   # runes between the rims, upright to the circle
		var a := a0 + TAU * (float(i) + 0.5) / n
		if a > a1:
			break
		var d := Vector2.from_angle(a)
		var g := RUNE_GLYPHS.substr((i * 7 + 3) % RUNE_GLYPHS.length(), 1)
		cut_ring.draw_set_transform(c + d * R * 0.855, a + PI * 0.5, Vector2.ONE)
		cut_ring.draw_string(_rune_font, Vector2(-fs * 0.3, fs * 0.35), g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	cut_ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
