# Credits

제작 : 윤하우-아즈샤라  
AI 슬롭 제작 전문

The game window's 크레딧 button lists the mahjong tile art, sound effects, chess and janggi pieces, Heroic and Mythic AI authors and addon creator.

Chess pieces are by Colin M. L. Burnett (Cburnett), under BSD 3-Clause. White janggi pieces are by Kadagaden, under CC BY 4.0. Source links, conversion notes and redistribution terms are in `Media/Skin/PIECE-LICENSES.txt`.

## 영웅 · 신화 AI

신화 체스는 Gary Linscott 원작, Chessforeva의 Lua 이식, DeltaChess의 WoW 적용을 거친 GarboChess 엔진 파일을 사용합니다(BSD 3-Clause). WOWboard가 대국 상태 변환과 프레임 분할 실행을 담당합니다. 신화 장기의 장군·교환 연장 탐색, 바둑의 축 읽기, 오목의 연속 4 탐색은 WOWboard에서 추가했습니다.

체스는 Gary Linscott의 Garbochess-JS 기물·위치 평가와 교환 탐색(BSD 3-Clause), 장기는 Zulko의 easyAI Negamax 탐색(MIT)을 사용합니다. 바둑은 Petr Baudis의 Michi 탐색(MIT), 오목은 lunatikek(鲁纳提)의 Gomoku 후보 선별·패턴 평가·탐색(MIT)을 WOWboard 규칙에 맞춰 Lua로 이식했습니다. 원본 버전, 이식 범위, 저작권 고지 및 라이선스 전문은 [BOARD-AI-LICENSES.txt](BOARD-AI-LICENSES.txt)에 있습니다.

## Mahjong tiles

- Author: FluffyStuff (Kristján)
- Source: https://github.com/FluffyStuff/riichi-mahjong-tiles/tree/26e127ba2117f45cdce5ea0225748cc0cfad3169
- Revision: 26e127ba2117f45cdce5ea0225748cc0cfad3169
- Original files: Export/Regular/*.png (34 tile faces, 3 red fives, 1 back)
- Dedication: CC0 1.0 Universal. The upstream notice is reproduced in `TILE-LICENSE.md`. [Original notice](https://github.com/FluffyStuff/riichi-mahjong-tiles/blob/26e127ba2117f45cdce5ea0225748cc0cfad3169/LICENSE.md)
- Modifications: PNGs composited onto white at the original 600×800 resolution, then filtered with Lanczos
  into 32, 64, 128, 256 and 512 px square RGB TGA canvases with lossless compression. Each glyph occupies
  the middle 75% of the canvas width (384×512 for the highest resolution).
  WoW selects the level closest above the on-screen pixel height and samples
  horizontal coordinates 0.125–0.875 and the full height. LÖVE uses the original
  PNGs composited onto white in memory before trilinear mipmap filtering.
  Transparent source PNGs remain unchanged. Tile bodies and selection borders are UI geometry.
  The bundled upstream back is distinct from the bronze compass tile back drawn for the addon in `Media/Skin/Back.*`.


## Sound effects

The ten bundled effects use four public-library sounds from SFXMint and four recordings from Kenney's Casino Audio and Interface Sounds. The per-file sources, editing notes and both Kenney notices are indexed in [Media/Audio/SOURCES.md](Media/Audio/SOURCES.md).

## 마작패 원화와 효과음의 배포 조건

FluffyStuff의 원본 패 38종과 위 효과음의 원본에는 CC0 1.0 Universal이 적용됩니다. 공개자는 법이 허용하는 범위에서 자신의 저작권과 관련 권리를 포기하며, 권리 포기가 효력을 갖지 못하는 범위에는 문서에 명시된 이용허락을 제공합니다. 별도 허락이나 이용료 없이 상업적 이용, 복제, 수정, 원본과 수정본의 재배포가 가능합니다. 출처 표시는 선택이며 이 배포본은 원작자를 확인할 수 있도록 크레딧을 제공합니다. [CC0 한국어 안내](https://creativecommons.org/publicdomain/zero/1.0/deed.ko) · [CC0 법률 원문](https://creativecommons.org/publicdomain/zero/1.0/legalcode.en)
