# PROTOTYPE - NOT FOR PRODUCTION
## Webcam -> GDMP Hand Landmarker (two hands, live stream).
## Emits `hands_updated` on the main thread with [{side, points (21 joints, mirrored)}], and
## `arms_updated` with [{wrist (Vector2, mirrored), angle (elbow degrees, -1 unknown)}] from the Pose Landmarker.
## Godot 4.8 notes: the camera list needs CameraServerExtension on Windows; never call MediaPipePacket.get().
## Only loaded when GDMP is present (see CleaveTest.gd).
extends Node

signal hands_updated(hands: Array)
signal arms_updated(arms: Array)
## {ok, nose_y, shoulder_y, wrist_l_y, wrist_r_y} in image space (y grows downward)
signal body_updated(body: Dictionary)

const MODEL := "hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task"
const POSE_MODEL := "pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task"
# shoulder, elbow, wrist for each arm
const ARMS := [[11, 13, 15], [12, 14, 16]]

var status := "starting"
var preview: Texture2D
var aspect := 4.0 / 3.0

var _task: MediaPipeHandLandmarker
var _pose: MediaPipePoseLandmarker
var _ext: Object
var _feed: CameraFeed
var _viewport: SubViewport
var _rect: TextureRect
var _busy := false
## Frame-rate guards: the camera picture is read back small (the hand model works on 256 px anyway), a new picture is
## sent only when the last one has come back, and the body model looks every other picture.
const READ_W := 480
var _hand_wait := false
var _pose_wait := false
var _sent_ms := 0
var _pose_turn := false
var main_us := 0.0          # main-thread time of the last camera picture (read back + convert), for --perf

func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rect = TextureRect.new()
	_rect.flip_h = true   # selfie view: move right, the brush goes right
	_viewport.add_child(_rect)
	add_child(_viewport)
	Global.enable_download_files = true
	if Global.get_model(MODEL) != null:
		_init_task()
	else:
		status = "downloading hand model"
		if Global.get_external_model(MODEL, _on_downloaded) == null:
			status = "hand model missing"

func _on_downloaded(_a = null, _b = null, _c = null, _d = null) -> void:
	_init_task()

func _init_task() -> void:
	var file := Global.get_model(MODEL)
	if file == null:
		status = "hand model download failed"
		return
	var opts := MediaPipeTaskBaseOptions.new()
	opts.delegate = MediaPipeTaskBaseOptions.DELEGATE_CPU
	opts.model_asset_buffer = file.get_buffer(file.get_length())
	_task = MediaPipeHandLandmarker.new()
	# confidences 0.3 (as Small Magic): a quick, blurred hand is kept instead of dropped
	_task.initialize(opts, MediaPipeVisionTask.RUNNING_MODE_LIVE_STREAM, 2, 0.3, 0.3, 0.3)
	_task.result_callback.connect(_on_result)
	var pf := Global.get_model(POSE_MODEL)   # optional: arm extension for the laser
	if pf != null:
		var po := MediaPipeTaskBaseOptions.new()
		po.delegate = MediaPipeTaskBaseOptions.DELEGATE_CPU
		po.model_asset_buffer = pf.get_buffer(pf.get_length())
		_pose = MediaPipePoseLandmarker.new()
		_pose.initialize(po, MediaPipeVisionTask.RUNNING_MODE_LIVE_STREAM)
		_pose.result_callback.connect(_on_pose)
	_open_camera()

func _open_camera() -> void:
	status = "opening camera"
	CameraServer.monitoring_feeds = true
	if OS.get_name() == "Windows" and _ext == null and ClassDB.class_exists("CameraServerExtension"):
		_ext = ClassDB.instantiate("CameraServerExtension")
		if not _ext.call("permission_granted"):
			_ext.call("request_permission")
	for i in 50:   # feeds can show up a moment later
		var feeds := CameraServer.feeds()
		if not feeds.is_empty():
			_start_feed(feeds[0])
			return
		await get_tree().create_timer(0.1, true, false, true).timeout
	status = "no camera found"

func _start_feed(feed: CameraFeed) -> void:
	_feed = feed
	_feed.format_changed.connect(_setup_texture, CONNECT_DEFERRED)
	_feed.frame_changed.connect(_on_frame, CONNECT_DEFERRED)
	_feed.feed_is_active = true
	_setup_texture()
	status = "camera: %s" % feed.get_name()

func _setup_texture() -> void:
	if _feed == null:
		return
	var size := Vector2i.ZERO
	match _feed.get_datatype():
		CameraFeed.FEED_RGB:
			var t := CameraTexture.new()
			t.camera_feed_id = _feed.get_id()
			t.which_feed = CameraServer.FEED_RGBA_IMAGE
			size = t.get_size()
			_rect.material = null
			_rect.texture = t
		CameraFeed.FEED_YCBCR:
			var t := CameraTexture.new()
			t.camera_feed_id = _feed.get_id()
			t.which_feed = CameraServer.FEED_YCBCR_IMAGE
			size = t.get_size()
			var m := ShaderMaterial.new()
			m.shader = load("res://vision/yuy2_to_rgb.gdshader")
			m.set_shader_parameter("texture_yuy2", t)
			_rect.material = m
			_rect.texture = ImageTexture.create_from_image(Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8))
		CameraFeed.FEED_YCBCR_SEP:
			var ty := CameraTexture.new()
			var tuv := CameraTexture.new()
			ty.camera_feed_id = _feed.get_id()
			tuv.camera_feed_id = _feed.get_id()
			ty.which_feed = CameraServer.FEED_Y_IMAGE
			tuv.which_feed = CameraServer.FEED_CBCR_IMAGE
			size = ty.get_size()
			var m := ShaderMaterial.new()
			m.shader = load("res://vision/yuv420_to_rgb.gdshader")
			m.set_shader_parameter("texture_y", ty)
			m.set_shader_parameter("texture_uv", tuv)
			_rect.material = m
			_rect.texture = ImageTexture.create_from_image(Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8))
		_:
			return
	if size.x > 0 and size.y > 0:
		aspect = float(size.x) / float(size.y)
		var small := Vector2i(mini(size.x, READ_W), int(round(mini(size.x, READ_W) / aspect)))
		_viewport.size = small
		_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_rect.size = small
	preview = _viewport.get_texture()

func _on_frame() -> void:
	if _busy or _task == null:
		return
	var now := Time.get_ticks_msec()
	if _hand_wait and now - _sent_ms < 250:   # the last picture is still being looked at: skip this one
		return
	_busy = true
	await RenderingServer.frame_post_draw
	_busy = false
	var t0 := Time.get_ticks_usec()
	var img := _viewport.get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_RGB8)
	var mp := MediaPipeImage.new()
	mp.set_image(img)
	main_us = lerpf(main_us, float(Time.get_ticks_usec() - t0), 0.2)
	var ts := Time.get_ticks_msec()
	_hand_wait = true
	_sent_ms = ts
	_task.detect_async(mp, ts)
	_pose_turn = not _pose_turn
	if _pose != null and _pose_turn and not _pose_wait:
		_pose_wait = true
		_pose.detect_async(mp, ts)

# Worker thread: copy out plain data, hand it to the main thread.
func _on_result(result: MediaPipeHandLandmarkerResult, _img: MediaPipeImage, _ts: int) -> void:
	_hand_wait = false
	var list := []
	for i in result.hand_landmarks.size():
		var lms = result.hand_landmarks[i].landmarks
		if lms.size() < 21:
			continue
		var pts := PackedVector3Array()
		for l in lms:
			pts.append(Vector3(l.x, l.y, l.z))
		var side := "Hand%d" % i
		if i < result.handedness.size() and not result.handedness[i].categories.is_empty():
			side = result.handedness[i].categories[0].category_name
		for h in list:
			if h["side"] == side:
				side += str(i)
		# the same joints in metres: what hand shapes are measured on (the same however the hand is turned)
		var world := PackedVector3Array()
		if i < result.hand_world_landmarks.size():
			for l in result.hand_world_landmarks[i].landmarks:
				world.append(Vector3(l.x, l.y, l.z))
		list.append({"side": side, "points": pts, "world": world})
	call_deferred("emit_signal", "hands_updated", list)

# Worker thread: elbow angle per arm from 3D world points (works when the arm points at the camera too).
func _on_pose(result: MediaPipePoseLandmarkerResult, _img: MediaPipeImage, _ts: int) -> void:
	_pose_wait = false
	var arms := []
	if not result.pose_landmarks.is_empty():
		var img_l = result.pose_landmarks[0].landmarks
		var world = result.pose_world_landmarks[0].landmarks if not result.pose_world_landmarks.is_empty() else null
		for a in ARMS:
			var w = img_l[a[2]]
			var angle := -1.0
			var vis := 1.0
			for idx in a:
				if img_l[idx].has_visibility():
					vis = minf(vis, img_l[idx].visibility)
			if world != null and vis > 0.5:
				var s := Vector3(world[a[0]].x, world[a[0]].y, world[a[0]].z)
				var e := Vector3(world[a[1]].x, world[a[1]].y, world[a[1]].z)
				var wr := Vector3(world[a[2]].x, world[a[2]].y, world[a[2]].z)
				angle = rad_to_deg((s - e).angle_to(wr - e))
			arms.append({"wrist": Vector2(w.x, w.y), "angle": angle})
	call_deferred("emit_signal", "arms_updated", arms)
	var body := {"ok": false}
	if not result.pose_landmarks.is_empty():
		var l = result.pose_landmarks[0].landmarks
		body = {
			"ok": true,
			"nose_y": l[0].y,
			"shoulder_y": (l[11].y + l[12].y) * 0.5,
			"wrist_l_y": l[15].y,
			"wrist_r_y": l[16].y,
			"wrist_gap": Vector2(l[15].x - l[16].x, l[15].y - l[16].y).length(),
			"shoulder_w": absf(l[11].x - l[12].x),
			"mid_x": (l[11].x + l[12].x) * 0.5,
			# how far one shoulder is behind the other, in metres (the body turned), from the 3D points
			"turn": (result.pose_world_landmarks[0].landmarks[11].z - result.pose_world_landmarks[0].landmarks[12].z) if not result.pose_world_landmarks.is_empty() else 0.0,
			# nose, then left arm shoulder-elbow-wrist, then right arm (image space, for the preview skeleton)
			"pts": PackedVector2Array([Vector2(l[0].x, l[0].y), Vector2(l[11].x, l[11].y), Vector2(l[13].x, l[13].y), Vector2(l[15].x, l[15].y),
				Vector2(l[12].x, l[12].y), Vector2(l[14].x, l[14].y), Vector2(l[16].x, l[16].y)]),
		}
	call_deferred("emit_signal", "body_updated", body)