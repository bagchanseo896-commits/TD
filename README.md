# TD

타워 디펜스(Tower Defense) 게임 프로젝트입니다.

## 방향
- 1단계: 브라우저(웹) 게임으로 먼저 만든다.
- 로블록스는 목표에서 제외 (2026-12-12). Godot 엔진 연동(Godot MCP)을 준비해 둠.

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
  Godot(godot-*), 타워 디펜스 장르, 프로토타입, itch.io 출시, 기획 문서, 게임 감각, 레벨/UI/저장/성능 스킬만 골라 넣음

## Godot MCP (`.mcp.json`)
AI가 Godot 에디터를 실행하고, 씬을 만들고, 디버그 출력을 읽게 해 주는 [Coding-Solo/godot-mcp](https://github.com/Coding-Solo/godot-mcp) (MIT) 설정입니다.
- 필요한 것: Node.js, Godot 4 설치
- `.mcp.json`의 `GODOT_PATH`를 내 PC의 Godot 실행 파일 경로로 바꾸세요 (현재 winget 설치 경로, Godot 4.8).
- 윈도우용 설정(`cmd /c npx`)입니다. 맥/리눅스에서는 `"command": "npx"`로 바꾸고 `/c`를 지우세요.
- 이 저장소에서 Claude Code를 처음 열면 이 MCP 서버를 쓸지 묻습니다. 허용하면 됩니다.
