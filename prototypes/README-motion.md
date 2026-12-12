# 웹캠 모션 인식 자료

게임 방향(2026-12-12): 웹캠으로 몸·손 동작을 인식해 마법을 쓰고 보스를 잡는 3D 게임 (Godot).

| 폴더 | 출처 | 라이선스 | 용도 |
|---|---|---|---|
| `gdmp-demo/` | [j20001970/GDMP-demo](https://github.com/j20001970/GDMP-demo) + [GDMP](https://github.com/j20001970/GDMP) 플러그인 + [godot-cameraserver-extension](https://github.com/j20001970/godot-cameraserver-extension) | MIT | Godot에서 MediaPipe로 몸·손·얼굴·제스처 인식. 바로 열어서 실행 가능한 데모 |
| `virtual-hand-clone/` | [trflorian/virtual-hand-clone](https://github.com/trflorian/virtual-hand-clone) | MIT | 파이썬 MediaPipe → UDP → Godot 3D 손 예제 (참고용) |

## gdmp-demo 실행 (윈도우)
1. Godot 4.8로 `prototypes/gdmp-demo/project.godot` 열기
2. 실행 후 `hand_landmarker`(손), `pose_landmarker`(몸), `gesture_recognizer`(손동작) 장면 선택
3. 처음 실행 때 MediaPipe 모델 파일을 storage.googleapis.com에서 받아옵니다 (인터넷 필요)

- 저장소 용량 때문에 GDMP 바이너리는 **Windows x86_64, Linux x86_64**만 남겼습니다. 맥·모바일·웹은 원본에서 받으세요.
- 원본 데모 기준 Godot 4.7, GDMP 플러그인은 Godot 4.4 이상 호환.
