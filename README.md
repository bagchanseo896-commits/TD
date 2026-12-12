# TD

타워 디펜스(Tower Defense) 게임 프로젝트입니다.

## 방향
- 1단계: 브라우저(웹) 게임으로 먼저 만든다.
- 최종 목표: 로블록스에 올린다. 로블록스는 Roblox Studio + Luau로 다시 만들어야 하므로,
  웹 버전에서는 게임 규칙, 맵, 타워/적 수치, 그림·사운드처럼 옮길 수 있는 것을 정리해 둔다.

## 도트 그래픽: pixelcore
`.claude/skills/pixelcore/`에 [pixelcore](https://github.com/xikhar/pixelcore) v0.2.0 (MIT) 스킬이 들어 있습니다.
이 저장소에서 Claude Code로 작업하면 "도트 그래픽", "픽셀 아트", "2D 게임" 같은 요청에 자동으로 쓰입니다.
스크립트 실행에는 Node.js 22 이상과 Chrome이 필요하고, GIF/MP4 출력에는 ffmpeg가 있으면 좋습니다.
업데이트하려면 원본 저장소의 `skills/pixelcore/` 폴더로 교체하세요.

## AI 스킬 (`.claude/skills/`)
- `pixelcore`: 조명이 들어간 도트 그래픽과 웹 엔진 (xikhar/pixelcore, MIT)
- `pixelfx`: 도트 이펙트 244개 사용과 제작 (patch-gg/pixelfx, MIT; 필요할 때 라이브러리를 clone)
- `threejs-*` 10개: 3D 웹 게임 제작 (majidmanzarpour/threejs-game-skills, MIT; 에셋 AI 생성은 API 키 필요)
- `gamedev-router` 외 22개: gamedev-skills/awesome-gamedev-agent-skills (Apache-2.0)에서 웹(Phaser, PixiJS),
  로블록스(roblox-*), 타워 디펜스 장르, 프로토타입, itch.io 출시, 기획 문서, 게임 감각, 레벨/UI/저장/성능 스킬만 골라 넣음
