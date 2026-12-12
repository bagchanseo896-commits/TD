# 모션캡처 데이터 (BVH)

용량이 커서(반다이남코 약 300MB, CMU 약 1GB) 저장소에 직접 넣지 않고 **서브모듈**로 연결해 두었습니다.
필요할 때 저장소 폴더에서 아래 명령으로 받으세요.

```
git submodule update --init --depth 1 assets/mocap/cmu-mocap
git submodule update --init --depth 1 assets/mocap/bandai-namco-NONCOMMERCIAL
```

| 폴더 | 내용 | 라이선스 | 판매용 게임 |
|---|---|---|---|
| `cmu-mocap/` | CMU 모션캡처 2,548개 동작 (BVH) | CMU·변환자: 자유 사용, 데이터 재판매 금지 | 가능 |
| `bandai-namco-NONCOMMERCIAL/` | 반다이남코 연구소 3,000개+ 동작 (BVH) + 블렌더 확인 스크립트(MIT) | 데이터 CC BY-NC 4.0 | **불가** (연습·연구용) |

BVH는 Godot에서 바로 열리지 않습니다. 블렌더에서 BVH를 불러와 캐릭터 뼈대에 리타깃한 뒤 glTF(.glb)로 내보내서 쓰세요.
