# PROTOTYPE - NOT FOR PRODUCTION
# Arms + both hands: runs PoseLandmarker (shoulder/elbow/wrist) and
# HandLandmarker (num_hands = 2) on the same camera frame and draws both
# with DirectLandmarkDraw (Godot 4.8 safe, no MediaPipePacket.get()).
extends VisionTask

const POSE_FILE := "pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task"
const HAND_FILE := "hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task"

# Pose indices: 11/12 shoulders, 13/14 elbows, 15/16 wrists, 23/24 hips.
const ARM_CONNECTIONS: PackedInt32Array = [
	11, 12,          # shoulder line
	11, 13, 13, 15,  # left arm
	12, 14, 14, 16,  # right arm
	11, 23, 12, 24,  # torso sides
]
const HAND_CONNECTIONS: PackedInt32Array = [
	0, 1, 1, 2, 2, 3, 3, 4,
	0, 5, 5, 6, 6, 7, 7, 8,
	5, 9, 9, 10, 10, 11, 11, 12,
	9, 13, 13, 14, 14, 15, 15, 16,
	13, 17, 0, 17, 17, 18, 18, 19, 19, 20,
]

var pose_task: MediaPipePoseLandmarker
var hand_task: MediaPipeHandLandmarker

var _lock := Mutex.new()
var _last_pose: Array[MediaPipeNormalizedLandmarks] = []
var _last_hands: Array[MediaPipeNormalizedLandmarks] = []
var _last_handedness := ""

@onready var lbl_info: Label = $VBoxContainer/Image/Info

func _init_task() -> void:
	var pose_file := get_external_model(POSE_FILE)
	if pose_file == null:
		return
	var hand_file := get_external_model(HAND_FILE)
	if hand_file == null:
		return
	var pose_opts := MediaPipeTaskBaseOptions.new()
	pose_opts.delegate = delegate
	pose_opts.model_asset_buffer = pose_file.get_buffer(pose_file.get_length())
	pose_task = MediaPipePoseLandmarker.new()
	pose_task.initialize(pose_opts, running_mode)
	pose_task.result_callback.connect(self._pose_callback)

	var hand_opts := MediaPipeTaskBaseOptions.new()
	hand_opts.delegate = delegate
	hand_opts.model_asset_buffer = hand_file.get_buffer(hand_file.get_length())
	hand_task = MediaPipeHandLandmarker.new()
	hand_task.initialize(hand_opts, running_mode, 2)
	hand_task.result_callback.connect(self._hand_callback)
	super()

func _pose_callback(result: MediaPipePoseLandmarkerResult, _image: MediaPipeImage, _ts: int) -> void:
	_lock.lock()
	_last_pose = result.pose_landmarks
	_lock.unlock()

func _hand_callback(result: MediaPipeHandLandmarkerResult, image: MediaPipeImage, _ts: int) -> void:
	_store_hands(result)
	_render(image)

func _store_hands(result: MediaPipeHandLandmarkerResult) -> void:
	var text := ""
	for categories in result.handedness:
		for category in categories.categories:
			text += "%s " % category.display_name
	_lock.lock()
	_last_hands = result.hand_landmarks
	_last_handedness = text
	_lock.unlock()

func _render(image: MediaPipeImage) -> void:
	_lock.lock()
	var pose := _last_pose
	var hands := _last_hands
	var info := "Hands: %d  %s\nArms: %s" % [hands.size(), _last_handedness, "yes" if pose.size() > 0 else "no"]
	_lock.unlock()
	var out := DirectLandmarkDraw.draw(image, pose, ARM_CONNECTIONS, Color.YELLOW, Color.CYAN)
	out = DirectLandmarkDraw.draw(out, hands, HAND_CONNECTIONS, Color.RED, Color.GREEN)
	update_image(out.image)
	lbl_info.call_deferred("set_text", info)

func _process_image(image: Image) -> void:
	var input := MediaPipeImage.new()
	input.set_image(image)
	_pose_callback(pose_task.detect(input), input, 0)
	_store_hands(hand_task.detect(input))
	_render(input)

func _process_video(image: Image, timestamp_ms: int) -> void:
	var input := MediaPipeImage.new()
	input.set_image(image)
	_pose_callback(pose_task.detect_video(input, timestamp_ms), input, timestamp_ms)
	_store_hands(hand_task.detect_video(input, timestamp_ms))
	_render(input)

func _process_camera(image: MediaPipeImage, timestamp_ms: int) -> void:
	pose_task.detect_async(image, timestamp_ms)
	hand_task.detect_async(image, timestamp_ms)
