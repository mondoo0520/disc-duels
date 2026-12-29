# 원반 결투 (Disc Duels) 프로젝트 사실

이 게임에만 해당하는 사실을 적는다. 공통 규칙은 `AGENTS.md` 1부, 설계는 `PLAN.md`, 파트 사이 약속은 `docs/CONTRACT.md`가 기준이다.

## 어디에 무엇이 있나

| 무엇 | 위치 |
|---|---|
| 플레이스 | Roblox 클라우드, placeId `84432283216906`, universeId `10796790340`, 비공개. 이름이 `DiscDuels`가 아니니 `list_roblox_studios`에서 placeId로 고른다 (`studio_id`는 매번 바뀔 수 있다) |
| 건드리면 안 되는 플레이스 | placeId `78807227010026` (다른 게임), `78223590570417` (다른 게임) |
| 계획서 | `PLAN.md` |
| 조사 메모 | `research.md` |
| 파트 사이 약속 (경로 담당, 입력 액션, Attribute, 리모트, 모듈 API) | `docs/CONTRACT.md` |
| Server Authority와 입력 적용 정리 | `docs/tech/sim-design.md` |
| 선행 게임 영상 관찰 (HUD 크기, 박자, 연출, 모바일 버튼) | `docs/research-dev/reference-videos.md` |
| 스크립트 사본 | `src/` (인스턴스 경로대로 `.luau`) |
| GitHub 저장소 | `mondoo0520/disc-duels` (공개). 문서와 `src/`의 스크립트만 올린다. 플레이스 파일은 올리지 않는다 |
| 테스트 훅 | `ServerStorage.DD_Debug` (BindableFunction). op 목록은 계약서에 적는다 |
| 수치 | `ReplicatedStorage.Shared.Config` |

## 진행 상황

| 단계 | 상태 | 확인한 것 |
|---|---|---|
| M1 핵심 루프 | 끝 (2026-12-29) | 문법 22개 통과, `DiscMathTests` 40개 통과, 플레이 테스트 두 번 (아래) |
| M2 조작과 손맛 | 다음 | |

M1 플레이 테스트에서 확인된 것 (Studio 혼자 플레이, 콘솔 오류 0):

- Server Authority가 실제로 돈다. 내 캐릭터와 내 매치의 원반은 `Predicted`, 봇은 `None`.
- 클라이언트가 `AimBinding:Fire`로 보낸 방향이 서버의 `AimAction:GetState()`에 그대로 온다.
- 마우스 클릭으로 원반이 던져진다 (`ThrowSeq`가 오른다). 디버그 훅으로 던진 원반은 벽에 두 번 튕겨 봇을 맞혔다.
- 패드에 걸어 올라가면 봇 매치가 시작된다. 불러오기 → 2초 → 카운트다운 3초 → 시작. 카운트다운과 KO 동안 걷기 0, 싸울 때 18, 로비 16.
- 봇이 던진 원반에 맞으면 내가 KO되고 상대가 득점한다. 5선승 뒤 로비로 돌아오고 매치, 경기장, 봇, 보이는 원반이 남지 않는다.
- HUD: 위 중앙 점수, 가운데 카운트다운 3-2-1, KO 1초 뒤 "라운드 승리/패배", 매치 끝 "승리" 3초.

M1에서 아직 안 된 것과 못 본 것:

- 경기장으로 옮겨진 직후 카메라가 상대 쪽을 보지 않는다. 마우스 오른쪽 버튼으로 돌려야 한다 (카메라는 M2).
- 사람 둘이 붙는 대전, 실제 지연, 터치와 게임패드, 세 화면 크기는 보지 않았다.
- 원반 외형과 색은 `DiscView` 안에 박혀 있다. M2에서 꾸미기 id로 그리게 바꾼다 (계약서 11절).

## 사용자가 정한 것

1. 계획서 승인과 개발 시작 (2026-12-29): 여섯 게임의 계획서 요약을 보고 원반 결투를 먼저 개발할 게임으로 골랐다. 총괄 세션이 이 말을 전하며 개발 차례를 알렸다.
2. 개발은 한 번에 2~3개 게임만 한다 (2026-12-29).
3. 하위 에이전트는 Opus 5.6으로 돌린다. 한 번에 3개 이하.
4. 저장소는 `disc-duels`다. 전역 지침의 저장소 표에 올라 있다. 확인이 끝난 묶음마다 커밋하고 푸시한다.
5. 무엇을 만들든 그 전에 계획서를 다시 보고 수익화를 먼저 생각한다 (2026-12-29). `PLAN.md` 8절을 다시 썼고(무엇을 얼마에, 사고 싶어지는 지점, 재화 흐름, 처음부터 잡아 두는 구조), 파트별 약속은 계약서 11절에 있다. 상품을 실제로 만드는 것은 사용자다.

## 리드가 정한 것 (이유와 함께)

1. **Server Authority를 쓴다** (2026-12-29). `get_best_practices`의 권장 목록에 올라 있고 Studio 스킬과 템플릿이 있다. 받아치기 타이밍과 이동 치트를 엔진이 맡는다. 새 플레이스라 켜도 깨질 기존 스크립트가 없다.
2. **Character Controller Library는 쓰지 않는다.** 커스텀 능력(대시)이 Studio 베타 기능이고 사용자가 Avatar Settings에서 따로 골라야 한다. 대시는 시뮬레이션 안에서 속도를 써서 만든다. 캐릭터는 기본 Humanoid다.
3. 스크립트는 Studio가 원본이다. `src/`는 확인이 끝난 묶음마다 내보내는 사본이다.

## 참고한 선행 게임 영상 (2026-12-29)

파트를 만들기 전에 관련 있는 영상을 본다. 본 시점과 크기 수치는 `docs/research-dev/reference-videos.md`에 있다. 남의 글꼴, 로고, 색 조합, 지도 테마, 무기 모양은 옮기지 않는다.

| 게임 | 주소 | 기기 | 무엇을 봤나 |
|---|---|---|---|
| RIVALS | https://www.youtube.com/watch?v=MSCzWIi4vzc | PC | 한 매치 전체. 로비 패드, 시작 순서, 점수 묶음, 라운드 사이 연출, 매치 끝 화면 |
| RIVALS | https://www.youtube.com/watch?v=ZsYA86F6jJk | 모바일 | 터치 버튼 위치와 크기 |
| Blade Ball | https://www.youtube.com/watch?v=s8Knlbhhlmw | PC | 공의 표현, 표적 경고색, 반사 섬광, 탈락 연출 |
| Blade Ball | https://www.youtube.com/watch?v=TsoOh-HxS3g | 모바일 (3년 전 영상) | 터치 버튼, 대기 화면 |
| KNIFE DUELS | https://www.youtube.com/watch?v=LOuQL3GBr3U | PC 1v1 | 한 매치 전체. 시작 순서, 라운드 박자, HUD, 결과 화면 |
| KNIFE DUELS | https://www.youtube.com/watch?v=NX9qlO6lJXU | PC 팀전 | 던진 무기의 궤적, 맞힘 연출, 같은 팀 표시 |
| KNIFE DUELS | https://www.youtube.com/watch?v=4qy84lffl9U | 모바일 | 터치 버튼 2×2 배치 |

가져온 것:

1. 박자. 선행 게임은 상대를 찾은 뒤 시작까지 17~40초, KO에서 다음 라운드까지 9~10초였다. 우리는 시작 5초(전환 1 + 지도 이름 1 + 카운트다운 3), KO에서 다음 라운드까지 6초(그대로 1 + 결과 2 + 카운트다운 3)로 잡았다. `Config.IntroPause`, `Countdown`, `RoundEndPause`에 들어 있다. 지도 투표와 검은 화면은 넣지 않는다.
2. HUD. 점수 묶음은 위 중앙에 `나 - 시간 - 상대`, 너비 18~20%에 높이 7~8% (폰은 25~30% × 9%). 싸우는 동안 화면 중앙은 비운다. 항상 떠 있는 것은 합쳐 5% 이하로 잡는다 (계획서의 15%보다 엄격하게).
3. 위험과 맞힘은 작은 아이콘이 아니라 캐릭터 온몸의 색으로 알린다. 나를 지나갈 원반은 원반, 궤적, 내 외곽선이 같은 경고색이 된다. KO는 온몸 단색 섬광 0.2초 뒤 튕겨 나가며 터진다.
4. 궤적은 0.4~0.6초 남긴다. 0.2~0.3초면 튕긴 길을 읽기 어려웠다.
5. 모바일 버튼은 오른쪽 아래에 4개 이하. 가장 큰 것이 너비의 10.5%, 나머지는 9%. 받아치기를 가장 크게 둔다.
6. 경기장은 가운데를 트고 사람 키를 조금 넘는 벽 3~6개. 두 시작 지점은 벽으로 가린다. 바닥과 벽은 채도 낮은 단색.

못 본 것: 패드에 올라서서 시작하는 흐름, 첫 접속자의 첫 5분, 소리, 게임패드 표시. M3에서 로비를 만들 때 다시 찾아본다.

## 배운 것

- `Workspace.AuthorityMode`는 Edit 모드에서 `execute_luau`로 `Enum.AuthorityMode.Server`로 바뀐다 (2026-12-29에 확인. 값은 `Server`와 `Automatic` 두 가지). 같이 켜져야 하는 설정들은 스크립트로 읽히지 않는다. 예측이 실제로 도는지는 첫 플레이 테스트에서 스킬의 점검 방법으로 확인하고, 안 돌면 사용자가 Properties 창에서 AuthorityMode를 다시 골라야 한다.
- 개발을 시작할 때 플레이스는 기본 Baseplate였고 스크립트가 0개였다.
- 스크립트로 켠 `AuthorityMode = Server`만으로 예측이 돌았다 (2026-12-29 첫 플레이 테스트에서 `GetPredictionStatus`로 확인). 사용자가 Properties 창에서 다시 고를 필요가 없었다.
- Server Authority에서는 Studio MCP의 `character_navigation`이 "Success"를 돌려주고도 캐릭터를 움직이지 못한다. 플레이 테스트에서 걷게 하려면 `user_keyboard_input`으로 W 키를 누른다 (1.5초에 24스터드).
- 플레이 테스트에서 시각이 맞아야 하는 화면 글자는 클라이언트에 감시 코드를 먼저 걸어 두고(글자가 바뀔 때마다 기록) 나중에 한 번에 읽는다. 도구 호출 사이가 몇 초씩 벌어져서 그때그때 읽으면 놓친다.

- 조사 단계에서는 안내 도구(`get_best_practices`, `get_roblox_skill`)를 열려 있는 다른 게임의 `studio_id`로 불러도 플레이스에 닿지 않는다. 그 밖의 도구는 자기 플레이스에만 쓴다.
- `rbx-server-authority`와 `rbx-input-action-system` 스킬은 각각 90KB, 104KB라 한 번에 읽히지 않는다. 필요한 내용은 `docs/tech/sim-design.md`에 줄 번호와 함께 정리해 둔다.
- 이 PC에는 Luau 실행기가 없다. 순수 로직 테스트는 Studio의 Edit 모드에서 돌린다.
- Studio에서 이 PC로 HTTP를 보낼 수 없다 (2026-12-29에 확인). `127.0.0.1`은 사설 주소라 막히고 `localhost`는 Assistant HTTP 허용 목록에 없어서 막힌다. 허용 목록은 보안 설정이라 바꾸지 않는다.
- `execute_luau`의 결과는 100,000자에서 잘린다. 그보다 길면 MCP 클라이언트가 결과를 화면에 올리지 않고 파일로 저장한다.
- 그래서 스크립트를 `src/`로 내보낼 때는 `tools/export-scripts.luau`를 `execute_luau`로 돌려 덤프를 받고 (한 번에 소스 80,000바이트까지, `START`를 바꿔 가며 여러 번), 저장된 덤프 파일들을 `node tools/split-export.js <파일들>`로 쪼갠다. 파일마다 길이와 체크섬을 확인한다. 리드의 컨텍스트에 소스가 올라오지 않아 싸다.
