# WOWboard 한국어판

월드 오브 워크래프트에서 리치마작·체스·바둑·오목·장기를 즐기는 한국어 애드온입니다. 싱글에서는 AI와 대국하고, 멀티에서는 같은 파티나 공격대에 있는 플레이어와 방을 만들어 대국합니다.

## 설치

0.11.4 이하 버전에서 업데이트할 때는 WoW를 종료하고 기존 `WowMahjong` 폴더를 `AddOns` 밖으로 옮긴 뒤 새 ZIP을 풀고 게임을 다시 시작하세요. 폴더명이 바뀌어 테마와 미니맵 위치가 기본값으로 표시될 수 있습니다.

1. [WOWboard 0.11.5 ZIP](downloads/WOWboard-0.11.5.zip)을 내려받습니다. 본섭과 포에버서버에 같은 ZIP을 사용합니다.
2. 플레이할 클라이언트의 `Interface/AddOns/` 아래에 `WowBoard` 폴더를 넣습니다. 설치 후 경로는 `Interface/AddOns/WowBoard/WowBoard.toc`입니다.
3. 게임을 시작하거나 `/reload`한 뒤 미니맵의 중(中) 아이콘을 누릅니다. `/wmj`로도 창을 열 수 있습니다. 멀티플레이는 파티원 모두 같은 버전을 권장합니다.

[게임 규칙](WowBoard/RULES.md) · [변경 기록](WowBoard/CHANGELOG.md)

## 개발 및 검증

- `WowBoard/` 아래에 게임 규칙, AI, 파티 통신, 와우 화면 코드와 게임 리소스가 있습니다.
- Python 3에서 `python tools/package.py`를 실행하면 `dist/`에 설치 ZIP과 LÖVE 미리보기 파일이 생성됩니다.
- Windows에서 LÖVE 11.5를 설치한 뒤 `Test.ps1`을 실행하면 게임 규칙과 멀티플레이 자동 검사를 실행합니다. `Start-Preview.ps1`로 화면을 미리 볼 수 있습니다.

## 저작권 및 배포

외부 코드와 리소스에는 원저작자가 정한 개별 조건이 적용됩니다. 배포할 때는 아래 고지와 라이선스 파일을 함께 보관하세요. 자체 제작 코드와 제작자 마크에 별도 오픈소스 라이선스를 지정하지 않았습니다.

| 구성 요소 | 제작자와 이용 조건 |
| --- | --- |
| 마작패·효과음 | FluffyStuff, Kenney, SFXMint 공개 라이브러리. [마작패 CC0](WowBoard/TILE-LICENSE.md) · [음원별 출처와 가공 내역](WowBoard/Media/Audio/SOURCES.md) |
| 체스·장기 기물 | Cburnett의 BSD 3-Clause, Kadagaden의 CC BY 4.0. [작가·원본·변환 내역](WowBoard/Media/Skin/PIECE-LICENSES.txt) |
| AI 및 난수 생성기 | GarboChess 계열과 MT19937은 BSD 계열, easyAI·Michi·Gomoku는 MIT. [원작자 및 라이선스 전문](WowBoard/BOARD-AI-LICENSES.txt) |
| 메이플스토리 Bold | 넥슨코리아 제공 원본 서체. 수정과 글꼴 자체의 유료 판매가 제한됩니다. [원본 정보](WowBoard/Media/Fonts/CREDITS.md) · [배포 조건](WowBoard/Media/Fonts/Maplestory-LICENSE.txt) |

World of Warcraft 및 관련 표장은 Blizzard Entertainment의 자산입니다. WOWboard는 비공식 팬 제작 애드온입니다. 얼라이언스·호드 문양은 게임 클라이언트의 텍스처를 참조합니다. [Blizzard 애드온 개발 정책](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534)
