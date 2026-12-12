class_name GdmpSource
extends Node
## Webcam source using GDMP (MediaPipe): Gesture Recognizer (2 hands) + Pose Landmarker (body).
## Only loaded when the GDMP extension is available (see MagicArena.gd).
## Godot 4.8 notes: never call MediaPipePacket.get(); camera list needs CameraServerExtension on Windows.

const GESTURE_MODEL := "gesture_recognizer/gesture_recognizer/float16/latest/gesture_recognizer.task"
const POSE_MODEL := "pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task"

var input: MotionInput
var status := "starting"

var _gesture: MediaPipeGestureRecognizer
var _pose: MediaPipePoseLandmarker
var _ext: CameraServerExtension
var _feed: CameraFeed
var _viewport: SubViewport
var _rect: TextureRect
var _pending := 0
var _busy := false
var _wrists := [Vector2(0.3, 0.5), Vector2(0.7, 0.5)]  # last normalized wrist 15, 16

func _ready() -> void:
	input.source_name = "webcam (GDMP)"
	_viewport = SubViewport.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rect = TextureRect.new()
	_rect.flip_h = true
	_viewport.add_child(_rect)
	add_child(_viewport)
	Global.enable_download_files = true
	_load_models()

# ---------- models ----------
func _load_models() -> void:
	for path in [GESTURE_MODEL, POSE_MODEL]:
		if Global.get_model(path) == null:
			_pending += 1
			status = "downloading models"
			Global.get_external_model(path, _model_downloaded)
	if _pending == 0:
		_init_tasks()

func _model_downloaded() -> void:
	_pending -= 1
	if _pending <= 0:
		_init_tasks()

func _init_tasks() -> void:
	var gf := Global.get_model(GESTURE_MODEL)
	var pf := Global.get_model(POSE_MODEL)
	if gf == null or pf == null:
		status = "model download failed"
		return
	var go := MediaPipeTaskBaseOptions.new()
	go.delegate = MediaPipeTaskBaseOptions.DELEGATE_CPU
	go.model_asset_buffer = gf.get_buffer(gf.get_length())
	_gesture = MediaPipeGestureRecognizer.new()
	_gesture.initialize(go, MediaPipeVisionTask.RUNNING_MODE_LIVE_STREAM, 2)
	_gesture.result_callback.connect(_on_gesture)
	var po := MediaPipeTaskBaseOptions.new()
	po.delegate = MediaPipeTaskBaseOptions.DELEGATE_CPU
	po.model_asset_buffer = pf.get_buffer(pf.get_length())
	_pose = MediaPipePoseLandmarker.new()
	_pose.initialize(po, MediaPipeVisionTask.RUNNING_MODE_LIVE_STREAM)
	_pose.result_callback.connect(_on_pose)
	_open_camera()

# ---------- camera ----------
func _open_camera() -> void:
	status = "opening camera"
	CameraServer.monitoring_feeds = true
	if OS.get_name() == "Windows" and _ext == null:
		_ext = CameraServerExtension.new()
		if not _ext.permission_granted():
			_ext.request_permission()
	# Feeds can appear a moment later; poll for up to ~5 s.
	for i in 50:
		var feeds := CameraServer.feeds()
		if not feeds.is_empty():
			_start_feed(feeds[0])
			return
		await get_tree().create_timer(0.1).timeout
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
	if size.x > 0:
		_viewport.size = size
		_rect.size = size
	input.preview = _viewport.get_texture()

func _on_frame() -> void:
	if _busy or _gesture == null:
		return
	_busy = true
	await RenderingServer.frame_post_draw
	_busy = false
	var img := _viewport.get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_RGB8)
	var mp := MediaPipeImage.new()
	mp.set_image(img)
	var ts := Time.get_ticks_msec()
	_gesture.recognize_async(mp, ts)
	_pose.detect_async(mp, ts)

# ---------- results (worker thread -> main thread) ----------
func _on_gesture(result: MediaPipeGestureRecognizerResult, _img: MediaPipeImage, _ts: int) -> void:
	var list: Array = []
	for i in result.gestures.size():
		var g: String = result.gestures[i].categories[0].category_name
		var s: float = result.gestures[i].categories[0].score
		var side: String = result.handedness[i].categories[0].category_name
		var lm = result.hand_landmarks[i].landmarks[9]  # middle-finger knuckle = palm centre
		# The camera image is already mirrored (flip_h), so x is selfie-view.
		var mh := MagicHand.new(side if not list.any(func(h): return h.side == side) else side + "2", g, s, Vector2(lm.x, lm.y))
		mh.wrist = 15 if mh.palm.distance_to(_wrists[0]) < mh.palm.distance_to(_wrists[1]) else 16
		list.append(mh)
	input.call_deferred("push_hands", list)

func _on_pose(result: MediaPipePoseLandmarkerResult, _img: MediaPipeImage, _ts: int) -> void:
	if result.pose_landmarks.is_empty():
		input.call_deferred("push_body", false, Vector2.ZERO, 0.0)
		return
	var lms = result.pose_landmarks[0].landmarks
	var ls = lms[11]
	var rs = lms[12]
	var center := Vector2((ls.x + rs.x) * 0.5, (ls.y + rs.y) * 0.5)
	var width := Vector2(ls.x - rs.x, ls.y - rs.y).length()
	_wrists = [Vector2(lms[15].x, lms[15].y), Vector2(lms[16].x, lms[16].y)]
	input.call_deferred("push_body", true, center, width)
	if not result.pose_world_landmarks.is_empty():
		var pts := PackedVector3Array()
		var vis := PackedFloat32Array()
		for w in result.pose_world_landmarks[0].landmarks:
			# Image is mirrored, so MediaPipe x already matches the avatar seen from behind.
			pts.append(Vector3(w.x, -w.y, w.z))
			vis.append(w.visibility if w.has_visibility() else 1.0)
		input.call_deferred("push_pose", pts, vis)
