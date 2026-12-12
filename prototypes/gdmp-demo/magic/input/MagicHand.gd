class_name MagicHand
extends RefCounted
## One tracked hand, independent of where the data came from (GDMP, browser JS, keyboard).

## "Left" / "Right" (as reported by the source).
var side: String = ""
## MediaPipe gesture name: None, Closed_Fist, Open_Palm, Pointing_Up, Victory, Thumb_Up, Thumb_Down, ILoveYou.
var gesture: String = "None"
var score: float = 0.0
## Palm centre in screen space, 0..1, already mirrored like a selfie view.
var palm: Vector2 = Vector2(0.5, 0.5)
## Pose wrist index this hand belongs to: 15 = player's left, 16 = player's right.
var wrist: int = 16

func _init(p_side := "", p_gesture := "None", p_score := 1.0, p_palm := Vector2(0.5, 0.5)) -> void:
	side = p_side
	gesture = p_gesture
	score = p_score
	palm = p_palm
