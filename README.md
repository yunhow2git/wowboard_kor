# WOWboard 한국어판

월드 오브 워크래프트에서 리치마작, 체스, 바둑, 오목, 장기를 플레이 할 수 있는 애드온입니다.
싱글에서는 AI와 대국, 멀티에서는 같은 파티나 공격대에 있는 플레이어와 대국합니다.

## 설치

1. [WOWboard 1.0.0 ZIP](downloads/WOWboard-1.0.0.zip)을 내려받습니다. 본섭과 포에버서버에 같은 ZIP을 사용합니다.
2. 플레이할 클라이언트의 `Interface/AddOns/` 아래에 `WowBoard` 폴더를 넣습니다.
3. 게임을 시작하거나 `/reload`한 뒤 미니맵의 중(中) 아이콘을 누릅니다. `/wmj`로도 창을 열 수 있습니다. 멀티플레이는 파티원 모두 같은 버전을 권장합니다.

## 플레이 화면

애드온 미리보기에서 캡처한 리치마작 싱글 대국과 네 종목의 멀티플레이 대국입니다.

![리치마작 대국 중 내 손패와 네 플레이어의 버림패](docs/screenshots/mahjong.png)

| 체스 | 바둑 |
| --- | --- |
| ![체스 대국의 기물 배치와 이동 기록](docs/screenshots/chess.png) | ![바둑판의 흑백 돌과 착수 기록](docs/screenshots/go.png) |
| **오목** | **장기** |
| ![오목 대국의 흑백 돌과 착수 기록](docs/screenshots/gomoku.png) | ![장기 대국의 초·한 기물과 이동 기록](docs/screenshots/janggi.png) |

## 저작권 및 배포

외부 코드와 리소스에는 원저작자가 정한 개별 조건이 적용됩니다. 배포할 때는 아래 고지와 라이선스 파일을 함께 보관하세요.

| 구성 요소 | 제작자와 이용 조건 |
| --- | --- |
| 마작패·효과음 | FluffyStuff, Kenney, SFXMint 공개 라이브러리. [마작패 CC0](WowBoard/TILE-LICENSE.md) · [음원별 출처와 가공 내역](WowBoard/Media/Audio/SOURCES.md) |
| 체스·장기 기물 | Cburnett의 BSD 3-Clause, Kadagaden의 CC BY 4.0. [작가·원본·변환 내역](WowBoard/Media/Skin/PIECE-LICENSES.txt) |
| AI 및 난수 생성기 | GarboChess 계열과 MT19937은 BSD 계열, easyAI·Michi·Gomoku는 MIT. [원작자 및 라이선스 전문](WowBoard/BOARD-AI-LICENSES.txt) |
| 메이플스토리 Bold | 넥슨코리아 제공 원본 서체. 수정과 글꼴 자체의 유료 판매가 제한됩니다. [원본 정보](WowBoard/Media/Fonts/CREDITS.md) · [배포 조건](WowBoard/Media/Fonts/Maplestory-LICENSE.txt) |

World of Warcraft 및 관련 표장은 Blizzard Entertainment의 자산입니다. WOWboard는 비공식 팬 제작 애드온입니다. 얼라이언스·호드 문양은 게임 클라이언트의 텍스처를 참조합니다. [Blizzard 애드온 개발 정책](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534)
