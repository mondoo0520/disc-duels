# 원반 결투 계약서 (파트 사이의 약속)

파트를 나눠 만드는 에이전트들이 지키는 이름, 경로, 값의 기준이다. 리드가 쓴다. 여기 적힌 이름을 바꿔야 하면 코드보다 이 문서를 먼저 고친다.

- 왜 이렇게 정했는지와 Server Authority 규칙은 `docs/tech/sim-design.md`에 있다. 시뮬레이션 코드를 짜는 사람은 그 문서를 먼저 읽는다.
- 게임 설계는 `PLAN.md`, 이 게임만의 사실은 `PROJECT.md`, 공통 규칙은 `AGENTS.md` 1부다.
- 숫자는 전부 `ReplicatedStorage.Shared.Config`에 있고 이 문서에는 이름만 적는다.

## 1. 리드가 정한 규칙 (sim-design 11절의 답)

1. 원반은 **세 축으로** 난다. 보는 쪽으로 위아래까지 날아가고 벽, 바닥, 천장, 경사면에서 똑같이 튕긴다. 모든 맵이 같다 (2026-12-30에 바꿨다. 22절).
2. 맞음 판정은 **몸을 따라 세운 선분**과 원반 사이의 거리다. 낮게 오는 원반은 점프로 넘을 수 있다.
3. 4번까지 튕기고 **다섯 번째로 닿는 순간** 회수가 시작된다 (`State = "Returning"`).
4. 받아친 원반은 튕김 횟수가 0으로 돌아가고 받아친 사람의 공격이 된다. 회수될 때는 **원래 주인**에게 간다.
5. 같은 팀의 원반에는 맞지 않는다. 자기 원반에도 맞지 않는다 (받아쳐져서 상대 공격이 된 뒤에는 맞는다).
6. 같은 스텝에 양쪽이 모두 KO면 무승부다. 점수 없이 라운드를 다시 한다.
7. 시뮬레이션은 60Hz로 돈다. 수치는 모두 초 단위로 적는다.
8. 경기장을 못 불러온 사람이 있으면 제한 시간을 한 번 늘리고, 그래도 안 되면 매치를 취소한다.
9. 던지기 예비 동작은 `Config.ThrowWindup`초다 (M1은 0, M2부터 0.1).
10. 대시는 기본 Humanoid 캐릭터에 시뮬레이션이 속도를 써서 만든다. Character Controller Library는 쓰지 않는다.
11. 카운트다운 동안에는 이동과 행동이 모두 막힌다 (둘러보기는 된다). `LiveAt`이 지나면 풀린다. KO된 참가자는 라운드가 끝날 때까지 이동과 행동이 막힌다.
12. 박자는 영상 관찰(`docs/research-dev/reference-videos.md`)에서 정했다. 매치 시작: 불러오기 → `IntroPause` 2초 → `Countdown` 3초. KO에서 다음 라운드까지: `RoundEndPause` 3초(그대로 1초 + 결과 2초) → `Countdown` 3초. 지도 투표와 검은 화면은 없다.

## 2. 인스턴스 배치와 담당

| 경로 | 종류 | 담당 파트 | 내용 |
|---|---|---|---|
| `ReplicatedStorage.Shared.Config` | ModuleScript | 리드 | 수치 전부. 다른 파트는 읽기만 한다. 값이 더 필요하면 보고에 적는다 |
| `ReplicatedStorage.Shared.Remotes` | Folder | 리드 | RemoteEvent 인스턴스를 Edit 모드에서 미리 만들어 둔다 (5절) |
| `ReplicatedStorage.Simulation` | ModuleScript | A | 진입 모듈. 아래에 `Client`, `Server` Script와 그룹 모듈 |
| `ReplicatedStorage.Simulation.Round` | ModuleScript | A | 라운드 초기화, 자리 옮기기 (서버 가드) |
| `ReplicatedStorage.Simulation.Movement` | ModuleScript | A | 걷기 속도, 대시(M2) |
| `ReplicatedStorage.Simulation.Bots` | ModuleScript | A | 봇 의도를 읽어 같은 규칙으로 싸우게 한다 |
| `ReplicatedStorage.Simulation.Discs` | ModuleScript | A | 던지기, 비행, 튕김, 받아치기(M2), 맞음, 회수 |
| `ReplicatedStorage.Simulation.MatchState` | ModuleScript | A | 매치 Folder 읽기 도우미 (6절). B와 C도 `require`해서 쓴다 |
| `ReplicatedStorage.Simulation.DiscMath` | ModuleScript | A | 순수 계산. 로직 테스트 대상 |
| `ReplicatedStorage.Simulation.ServerIntents` | ModuleScript | A | 서버 전용 의도 테이블 (7절). B의 봇 두뇌와 디버그 훅이 여기에 쓴다 |
| `ServerStorage.Tests` | Folder | A | Edit 모드에서 돌리는 로직 테스트 (`DiscMathTests` 등). `{passed, failed, messages}`를 돌려준다 |
| `ServerScriptService.Server.Main` | Script | B | 서비스들을 순서대로 시작한다 |
| `ServerScriptService.Server.Services.MatchService` | ModuleScript | B | 매치 Folder, 경기장, 원반 만들기와 지우기, 단계 진행, 점수 |
| `ServerScriptService.Server.Services.DuelPadService` | ModuleScript | B | 결투 패드 |
| `ServerScriptService.Server.Services.BotService` | ModuleScript | B | 봇 캐릭터 만들기, 봇 두뇌(M2) |
| `ServerScriptService.Server.Services.DebugService` | ModuleScript | B | `ServerStorage.DD_Debug` 훅 (8절) |
| `ServerStorage.Arenas` | Folder | B(M1 임시), C파트(M3) | 경기장 템플릿 Model들 (4절) |
| `ServerStorage.Templates` | Folder | B | 원반 판정 파트, 봇 캐릭터 템플릿 |
| `Workspace.Lobby` | Model | B(M1 임시) | 로비. 결투 패드는 `Workspace.Lobby.Pads` 아래 |
| `Workspace.Matches` | Folder | 리드가 만듦 | 매치 Folder가 들어가는 자리. 내용은 B의 MatchService만 쓴다 |
| `Workspace.Arenas` | Folder | 리드가 만듦 | 복제된 경기장이 들어가는 자리 |
| `Workspace.Bots` | Folder | 리드가 만듦 | 봇 캐릭터가 들어가는 자리 |
| `StarterPlayer.StarterPlayerScripts.Client.Main` | LocalScript | C | 컨트롤러들을 시작한다 |
| `StarterPlayer.StarterPlayerScripts.Client.Controllers.*` | ModuleScript | C | `Input`(조준 보내기, 터치 버튼), `Camera`, `DiscView`(보이는 원반과 이펙트), `Arena`(불러오기 확인) |
| `StarterPlayer.StarterPlayerScripts.Client.UI.*` | ModuleScript | C(M1 임시), D파트(M3) | HUD |

- 자기 담당이 아닌 경로는 읽기만 한다. 고쳐야 하면 고치지 말고 보고에 적는다.
- 하위 에이전트는 Edit 데이터모델만 쓴다. 플레이 시작과 정지, `save_place`는 리드만 한다.
- 모든 스크립트는 첫 줄이 `--!strict`다. 주석은 짧은 영어, 화면에 보이는 글자는 한국어다.

### 2.1 `Config`에 있는 이름

값은 Studio의 `ReplicatedStorage.Shared.Config`가 기준이다. 리드만 고친다. 단위는 스터드, 초, 초당 스터드.

| 묶음 | 이름 |
|---|---|
| 시뮬레이션 | `StepHz` |
| 원반 비행 | `DiscRadius`, `Hand`, `DiscSpeed`, `MaxDiscSpeed`, `MaxBounces`, `WallSkin`, `ThrowOffset`, `ThrowWindup`, `ReturnSpeed`, `CatchRadius` |
| 맞음 | `HitRadius`, `BodyLow`, `BodyHigh` |
| 받아치기 (M2) | `ParryWindow`, `ParryPenalty`, `ParryRadius`, `ParrySpeedMul` |
| 대시 (M2) | `DashSpeed`, `DashTime`, `DashCooldown` |
| 서든데스 (M2) | `SuddenDeathAfter`, `SuddenMaxBounces`, `SuddenSpeedMul` |
| 이동 | `ArenaWalkSpeed`, `LobbyWalkSpeed` |
| 매치 진행 | `IntroPause`, `Countdown`, `RoundEndPause`, `WinScore`, `LoadTimeout`, `LoadTimeoutExtra`, `CloseTimeout`, `MaxMatches` |
| 경기장 | `ArenaLength`, `ArenaWidth`, `ArenaWallHeight`, `ArenaOrigin`, `ArenaSpacing` |

- 경기장 복제본 i번째(1부터)는 `ArenaOrigin + Vector3.new((i - 1) * ArenaSpacing, 0, 0)`에 놓는다. 긴 쪽(`ArenaLength`)이 Z축이다. 팀 1은 -Z 쪽, 팀 2는 +Z 쪽에서 시작한다.
- 던진 원반은 던진 사람의 손(루트 + `Config.Hand`)에서 던지는 방향으로 `ThrowOffset`만큼 앞에서 출발한다. 출발 지점이 벽 밖이면 던진 사람 위치에서 출발한다.

## 3. 입력 액션

진입 모듈이 서버에서 플레이어마다 `GameplayContext`(InputContext)를 **Player 밑에** 만든다. 액션은 그룹 모듈의 `Actions`에 선언한다.

| 액션 | Type | 키 | Scriptable 바인딩 | 읽는 법 | 들어가는 마일스톤 |
|---|---|---|---|---|---|
| `ThrowAction` | Bool | `MouseLeftButton`, `ButtonR2` | 없음 | 누른 순간 던진다 | M1 |
| `TouchThrowAction` | Bool | 없음 | `TouchBinding` | 누르는 동안 조준, 뗀 순간 던진다 | M1 (화면 버튼은 M2) |
| `AimAction` | Direction3D | 없음 | `AimBinding` | 매 스텝 방향 단위 벡터 | M1 |
| `ParryAction` | Bool | `F`, `MouseRightButton`, `ButtonL2` | `TouchBinding` | 누른 순간 | M2 |
| `DashAction` | Bool | `Q`, `ButtonB` | `TouchBinding` | 누른 순간 | M2 |

- 클라이언트의 `Input` 컨트롤러가 `RenderStepped`마다 `AimBinding:Fire(방향 단위 벡터)`를 부른다. 방향은 내 손에서 십자선이 가리키는 지점으로 뻗는 방향이고 위아래도 들어 있다 (22.2).
- 시뮬레이션은 조준 값을 믿지 않는다. 타입, NaN, 길이를 검사하고 이상하면 캐릭터가 보는 방향을 쓴다.
- `AimBinding`으로 보낸 값이 서버에 도착하지 않는 것으로 확인되면 조준을 `Player:GetCameraState()`로 바꾼다 (리드가 M1 첫 테스트에서 판단).

## 4. 경기장 템플릿

`ServerStorage.Arenas.<이름>` Model. 원점 기준으로 만들고 MatchService가 복제해서 `PivotTo`로 옮긴다.

| 자식 | 내용 |
|---|---|
| `Floor` (Folder) | 바닥 파트. Anchored |
| `Walls` (Folder) | 벽과 키 큰 소품의 판정 파트. 원반과 사람을 막는다. Anchored |
| `Raised` (Folder) | 올라서는 단과 경사로. 원반과 사람을 막는다 (22.3) |
| `Shell` (Folder) | 원반만 막는 투명 파트: 마당 위의 그물, 낮은 소품의 진짜 높이 (22.1) |
| `Spawns` (Folder) | `Spawn1`~`Spawn4` (Attachment 또는 투명 Part). 1, 3이 팀 1이고 2, 4가 팀 2 |
| `Decor` (Folder) | 판정과 무관한 장식 |
| `Blocks` (Folder) | 사람만 막는 투명 상자 (21.2). `CanQuery`를 끈다 |
| `Ceiling` (Folder, 실내만) | 천장 판. 원반과 카메라를 막는다 |

- 복제본은 `Workspace.Arenas.<매치 이름>`에 놓는다. `ModelStreamingMode`는 `PersistentPerPlayer`이고 그 매치의 사람만 `AddPersistentPlayer`로 넣는다. 남의 매치의 큰 맵까지 받지 않게 하려는 것이다.
- 크기는 템플릿의 Attribute `HalfX`, `HalfZ`, 간격은 `Config.ArenaSpacing`을 따른다. 동적 조명은 8개 이하. 파트 예산은 21.1.

## 5. RemoteEvent

던지기, 받아치기, 대시는 리모트가 아니라 입력 액션으로 간다. 리모트는 시뮬레이션 밖의 일에만 쓴다.

| 이름 (`ReplicatedStorage.Shared.Remotes` 아래) | 방향 | 페이로드 | 서버 검사 |
|---|---|---|---|
| `ArenaReady` | 클라이언트 → 서버 | `matchName: string` | 보낸 사람이 그 매치의 참가자인지, 문자열 길이 20 이하, 플레이어당 초당 2회 |

M3 이후에 느는 리모트(재대결, 상점 등)는 그때 이 표에 더한다.

## 6. 매치 Folder와 Attribute

### 6.1 매치 Folder `Workspace.Matches.<매치 이름>`

매치 이름은 `"M" .. 번호`다. **B의 MatchService만 쓰고** 나머지는 읽기만 한다.

| Attribute | 타입 | 뜻 |
|---|---|---|
| `Phase` | string | `Loading`, `Round`, `RoundEnd`, `Closing` |
| `RoundId` | number | 라운드 초기화 신호. 서버 전체에서 겹치지 않게 계속 늘린다 |
| `LiveAt` | number | 싸움이 풀리는 시각 (`time()` 기준). 미리 적는다. **시뮬레이션 안에서만** 이 값과 `time()`을 비교한다 |
| `SuddenAt` | number | 서든데스가 시작되는 시각 (`time()` 기준) |
| `LiveAtClock`, `SuddenAtClock` | number | 같은 두 시각을 `workspace:GetServerTimeNow()` 기준으로 적은 것. **HUD 등 시뮬레이션 밖의 클라이언트 코드**는 이 값과 `workspace:GetServerTimeNow()`를 비교한다 |
| `Slot1`~`Slot4` | number | 참가자 id. 사람은 UserId, 봇은 음수. 빈 자리는 0 |
| `Team1`~`Team4` | number | 자리별 팀 (1 또는 2). 빈 자리는 0 |
| `Spawn1`~`Spawn4` | Vector3 | 라운드 시작 자리 (월드 좌표) |
| `Face1`~`Face4` | Vector3 | 시작할 때 보는 방향 (수평 단위 벡터) |
| `ExitPos` | Vector3 | 매치가 끝나고 돌아갈 로비 자리 |
| `Score1`, `Score2` | number | 팀 점수 |
| `FloorY` | number | 바닥 윗면의 높이 (월드 Y). 시작 자리의 높이로 쓴다 |
| `SolidCount` | number | 원반을 막는 폴더 다섯(`Floor`, `Walls`, `Raised`, `Shell`, `Ceiling`)의 파트 수. 클라이언트가 불러오기를 확인할 때 같은 함수(`MatchState.countSolids`)로 센다 |
| `Winner` | number | 매치 승리 팀. 진행 중에는 0 |

자식:

- `Discs` (Model, `ModelStreamingMode`는 Persistent): 자리마다 판정용 파트 하나. 이름은 모두 `Disc`이고 `OwnerSlot`으로 구분한다. MatchService가 처음 값을 다 넣은 뒤 `Parent`를 준다. Model로 두는 까닭은 스트리밍으로 원반이 늦게 오거나 빠지는 것을 막기 위해서다.

### 6.2 원반 `Disc` (Anchored Part, 투명, 충돌 없음)

**시뮬레이션만 쓴다** (처음 만들 때 넣는 값은 예외).

| Attribute | 타입 | 처음 값 | 뜻 |
|---|---|---|---|
| `OwnerSlot` | number | 자리 번호 | 원래 주인. 안 바뀐다 |
| `AttackSlot` | number | 자리 번호 | 지금 누구의 공격인가 |
| `State` | string | `Held` | `Held`, `Flying`, `Returning` |
| `Dir` | Vector3 | (0,0,-1) | 진행 방향. 단위 벡터 (세 축) |
| `Speed` | number | 0 | 초당 스터드 |
| `Bounces` | number | 0 | 튕긴 횟수 |
| `MaxBounces` | number | `Config.MaxBounces` | 던질 때 정한 한도 |
| `RoundSeen` | number | 0 | 마지막으로 초기화한 라운드 |
| `ThrowSeq`, `BounceSeq`, `ParrySeq`, `HitSeq` | number | 0 | 일어날 때마다 1 증가. 클라이언트 이펙트용 |

위치는 파트의 `CFrame`이다. `Held`일 때 판정용 파트는 그 자리에 두고, 손에 든 원반은 클라이언트가 그린다.

### 6.3 캐릭터의 HumanoidRootPart

**시뮬레이션만 쓴다.**

| Attribute | 타입 | 뜻 |
|---|---|---|
| `KO` | boolean | 이번 라운드에서 빠졌다. 서버만 켠다 |
| `RoundSeen` | number | 마지막으로 초기화한 라운드 |
| `ThrowWasHeld`, `TouchThrowWasHeld` | boolean | 지난 스텝의 입력 |
| `ThrowAt` | number | 예비 동작이 끝나 원반이 나갈 시각. 없으면 0 |
| `ParryWasHeld`, `ParryUntil`, `ParryReadyAt` | boolean, number, number | 받아치기 (M2) |
| `DashWasHeld`, `DashReadyAt`, `DashEndsAt`, `DashDir` | boolean, number, number, Vector3 | 대시 (M2) |
| `BotMove`, `BotAim`, `BotThrow`, `BotParry`, `BotDash` | Vector3, Vector3, boolean, boolean, boolean | 봇 의도. 봇 캐릭터에만 있다 |

### 6.4 봇 캐릭터

`Workspace.Bots.<이름>` Model. Humanoid와 HumanoidRootPart가 있고, Model에 `BotId` Attribute(음수)가 있다. 매치 Folder의 `SlotN`에는 이 음수 id가 들어간다.

### 6.5 `MatchState` 모듈 (A가 만들고 모두가 쓴다)

```lua
MatchState.getMatches(): { Folder }
MatchState.findByParticipant(id: number): (Folder?, number?)   -- match folder and slot index (1..4)
MatchState.getRoot(id: number): BasePart?                       -- player or bot HumanoidRootPart
MatchState.getDisc(match: Folder, slot: number): BasePart?
MatchState.teamOf(match: Folder, slot: number): number
MatchState.canAct(match: Folder, root: BasePart): boolean       -- Phase == "Round" and time() >= LiveAt and not KO
MatchState.isSudden(match: Folder): boolean
MatchState.isLocalMatch(inst: Instance): boolean                -- client only: inst is under the local player's match
```

## 7. 서버 전용 의도 `Simulation.ServerIntents`

예측되는 인스턴스의 Attribute는 시뮬레이션 안에서만 쓸 수 있다. 시뮬레이션 밖의 서버 코드(봇 두뇌, 디버그 훅, MatchService)가 캐릭터나 원반을 움직이고 싶으면 이 모듈의 테이블에 적고, 시뮬레이션의 서버 가드 부분이 읽어서 적용한다. 클라이언트에서는 빈 테이블이다.

```lua
ServerIntents.setBot(botId: number, intent: { move: Vector3?, aim: Vector3?, throw: boolean?, parry: boolean?, dash: boolean? })
ServerIntents.forceThrow(id: number, dir: Vector3)   -- debug: throw from this participant's slot on the next step
ServerIntents.forceKO(id: number)                    -- debug: KO this participant on the next step
ServerIntents.take(id: number): Intent?              -- simulation side: read and clear one-shot fields
```

## 8. 디버그 훅 `ServerStorage.DD_Debug`

BindableFunction. B의 DebugService가 만든다. `RunService:IsStudio()`일 때만 동작한다. 플레이 중 서버 데이터모델에서 `game.ServerStorage.DD_Debug:Invoke(op, a, b)`로 부른다.

| op | 인자 | 하는 일 | 돌려주는 값 |
|---|---|---|---|
| `StartBotMatch` | `userId` | 그 플레이어와 가만히 선 봇의 1v1 매치를 시작한다 | 매치 이름 |
| `State` | 매치 이름 (없으면 전부) | 상태를 한 줄 문자열로 | `M1 Phase=Round RoundId=3 Score=2-0 disc1=Flying b=1 disc2=Held ...` |
| `PlayerThrow` | `userId`, `dir: Vector3?` | 그 플레이어의 원반을 서버에서 강제로 던진다. 방향이 없으면 상대 쪽 | `true` |
| `BotThrow` | 매치 이름, `dir: Vector3?` | 봇이 던진다. 방향이 없으면 상대 쪽 | `true` |
| `ForceKO` | 참가자 id | 그 참가자를 KO시킨다 | `true` |
| `EndMatch` | 매치 이름 | 매치를 취소하고 로비로 돌려보낸다 | `true` |

콘솔 기록 형식 (MatchService가 찍는다. 리드가 테스트에서 이 줄을 읽는다):

```
[DD] M1 start: slot1=<id> slot2=<id> arena=Arena1
[DD] M1 round 3 live
[DD] M1 round 3 end: team 1 scores (2-0)
[DD] M1 round 4 draw
[DD] M1 over: team 1 wins 5-0
[DD] M1 closed: returned to lobby
```

## 9. 매치 진행 순서

| 순서 | 하는 곳 | 일 |
|---|---|---|
| 1 | MatchService | 경기장 복제, 원반 만들기, 매치 Folder 만들기. `Phase = "Loading"`, 새 `RoundId` |
| 2 | `Simulation.Round` (서버 가드) | `RoundSeen ~= RoundId`인 참가자를 시작 자리로 옮기고 KO와 쿨다운을 비운다. 원반을 `Held`로 되돌린다 |
| 3 | 클라이언트 `Arena` 컨트롤러 | 원반을 막는 파트 수(`SolidCount`), 바닥, 원반이 보이면 `ArenaReady`를 보낸다 |
| 4 | MatchService | 모두 준비됐으면 `LiveAt = time() + Config.Countdown` (첫 라운드는 `Config.IntroPause`를 더한다), `SuddenAt`, 두 `...Clock` 값, `Phase = "Round"`. 제한 시간 안에 준비가 안 되면 1절 8번 |
| 5 | 시뮬레이션 | 싸움. 서버가 `KO`를 켠다 |
| 6 | MatchService (`RunService.PostSimulation`) | 한 팀이 모두 KO면 점수를 올리고 `Phase = "RoundEnd"`. 양쪽 다면 무승부 |
| 7 | MatchService | `Config.RoundEndPause` 뒤에 새 `RoundId`로 4번부터. `Config.WinScore`점이면 `Winner`를 적고 `Phase = "Closing"` |
| 8 | `Simulation.Round` (서버 가드) | `Closing`이면 `ExitPos`로 옮긴다 |
| 9 | MatchService | 옮겨진 것을 확인하고 경기장, 원반, 매치 Folder를 지운다 |

- 참가자가 나가거나 캐릭터가 사라지면 기권 처리하고 매치를 닫는다.
- 로비에서는 매치가 없으므로 던질 수 없다. 걷기 속도는 `Config.LobbyWalkSpeed`다.
- 걷기 속도와 이동 막기는 `Simulation.Movement`만 쓴다 (로비 속도, 경기장 속도, 카운트다운과 KO 동안 0). 다른 파트는 `Humanoid.WalkSpeed`를 건드리지 않는다.
- 클라이언트에서 예측을 켜고 끄는 일(`SetPredictionMode`)은 전부 A의 `Simulation` 쪽 코드가 한다: 내 매치의 원반은 켜고, 봇 캐릭터는 끈다. C는 예측 설정을 건드리지 않는다.
- M1의 조준(PC, 지금은 22.2): 마우스가 가리키는 화면 점에서 쏜 광선이 `DiscY` 높이의 수평면과 만나는 지점을 구하고, 내 HumanoidRootPart에서 그 지점을 향하는 수평 방향을 보낸다. 매치가 없으면 캐릭터가 보는 방향을 보낸다. 3인칭 어깨 너머 카메라와 터치 조준은 M2에서 바꾼다.
- M1의 임시 HUD도 자리는 지킨다: 점수는 위 중앙(`내 점수 - 남은 시간 - 상대 점수`, 너비 20% 이내), 카운트다운 숫자는 화면 중앙에 잠깐, 싸우는 동안 화면 가운데 60%는 비운다.

## 10. 마일스톤별 범위

| 마일스톤 | A 시뮬레이션 | B 서버와 월드 | C 클라이언트 |
|---|---|---|---|
| M1 | 진입 모듈, Round, Movement(걷기 속도만), Bots(가만히 선 봇), Discs(던지기·비행·튕김·회수·맞음), MatchState, DiscMath와 로직 테스트, ServerIntents | MatchService, BotService(봇 세우기), DebugService, 봇 결투 패드 하나, 임시 경기장 `Arena1`, 임시 로비 | 조준 보내기, 불러오기 확인, 보이는 원반(임시), 점수와 카운트다운(임시) |
| M2 | 받아치기, 대시, 서든데스, 예비 동작, 봇 의도 적용 | 봇 두뇌 | 터치 버튼, 카메라, 이펙트와 소리 |

M3부터는 그때 표를 늘린다.

## 11. 수익화와 이어지는 약속 (`PLAN.md` 8절)

파트를 만들기 전에 그 파트가 `PLAN.md` 8.3(사고 싶어지는 지점), 8.4(재화 흐름), 8.5(처음부터 잡아 두는 구조)의 어디에 닿는지 먼저 본다. 과제 설명에도 넣는다. 구매 유도 팝업은 만들지 않는다. 상품을 실제로 만드는 것은 사용자다.

| 약속 | 내용 | 담당 | 단계 |
|---|---|---|---|
| 낀 꾸미기 | Player(봇은 봇 Model)의 Attribute `EquipDisc`, `EquipTrail`, `EquipKO` (string id). 서버만 쓴다. 없거나 모르는 id면 그 종류의 기본값 (`disc_default`, `trail_default`, `ko_default`) | M2는 B(기본값 넣기), M4는 데이터 파트 | M2 |
| 꾸미기 표 | `ReplicatedStorage.Shared.Defs.Cosmetics` (만들어 둠): `Cosmetics.get(kind, id)`, `exists(kind, id)`, `list(kind)`, `defaultId(kind)`. 항목은 `id`, `kind`(`Disc`, `Trail`, `KO`), `name`, `rarity`, `source`(`Default`, `Coins`, `Level`, `Pass`), `price`(코인. 없으면 못 삼), `look`(그리는 데 쓰는 값). M2에는 기본값과 시험용(`disc_test`, `trail_test`, `ko_test`)만 있다. `look`에 값이 더 필요하면 C가 보고에 적고 리드가 넣는다 | 리드 | M2 |
| 외형 그리기 | 클라이언트는 주인의 `Equip...` id로 꾸미기 표를 찾아 원반, 궤적, KO 이펙트를 그린다. 판정 크기와 보이는 크기는 스킨과 무관하게 같다. 내 것과 상대 것을 가르는 테두리 색과 경고색은 꾸미기 표와 따로 두고 스킨이 덮지 못한다 | C | M2 |
| KO 기록 | HumanoidRootPart Attribute `KOBySlot`(맞힌 원반의 `AttackSlot`, 강제 KO면 0), `KOBounces`(그 원반의 `Bounces`), `KOParried`(받아친 뒤에 맞힌 원반인가, 20.1). `KO`와 같은 스텝에 서버가 쓰고 라운드 초기화 때 비운다 | A | M2 |
| 결과 알림 | `MatchService.onRoundEnded(fn)`, `MatchService.onMatchEnded(fn)`. 서버 안에서만 쓰는 콜백 등록. 인자는 표 하나: 매치 이름, 모드, 봇전 여부, 이긴 팀(무승부 0), 점수, 참가자별 `{id, team, isBot, koBySlot, koBounces}`, 걸린 시간, 기권 여부. 보상, 과제, 연승, 리더보드, 분석 이벤트가 여기에 붙는다 | B | M2 |
| 코인 지급 | 서버 함수 하나(`RewardService.grant(player, reason, base)`)로만 코인이 들어온다. 배수가 이 한 곳에서 걸린다 | 데이터 파트 | M4 |
| 상품 칸 | `ReplicatedStorage.Shared.Defs.Products`: 키(`DoubleCoins`, `Vip`, `LimitedBundle`, `CoinsSmall`, `CoinsMedium`, `CoinsLarge`), 종류, id(2026-12-30에 여섯 개 모두 넣음), 만들 때의 가격. 진짜 가격과 아이콘은 여기 적지 않고 `GetProductInfoAsync`에서 받는다 (17.10). id가 0이면 버튼은 "준비 중" | 리드 | M4 |
| 보이는 자리 | 라운드 결과의 KO 이펙트 이름 한 줄, 승리 화면(승자 4초), 결과 창의 코인 내역 줄("코인 2배" 줄 포함), 로비의 상점 키오스크와 "오늘의 상점" 전광판 | C, B | M3 |
| UI 부품 | 재화 표시, 가격표, 꾸미기 카드, 등급 색, "준비 중" 버튼 상태 | UI 파트 | M3 |

M1은 이 약속이 생기기 전에 만들었다. M1의 원반 외형과 색은 `DiscView` 안에 박혀 있고, M2에서 위 길로 바꾼다.

## 12. M1을 만들며 정해진 것 (2026-12-29, 에이전트 보고에서)

- `ExitPos`의 Y는 발을 디딜 바닥 높이다. `Round`가 몸 높이를 더해 세운다. `SpawnN`은 X, Z만 쓰고 높이는 `FloorY`에서 구한다.
- 봇 id는 -1001부터 내려간다. Studio 테스트 클라이언트의 UserId가 작은 음수라 -1부터 쓰면 겹친다. 테스트에서는 `start` 줄의 `slot2`나 매치의 `Slot2`를 읽는다.
- 콘솔의 `round N`은 `RoundId`라 서버 전체에서 이어진다. 둘째 매치는 1부터가 아니다.
- 8절 형식 밖의 `[DD]` 줄: `forfeit:`, `cancelled:`, `load slow:`, `pad: no match`, `respawning`(경고).
- `Closing`에서 사람만 `ExitPos`로 옮긴다. 봇은 제자리에 두고 MatchService가 지운다.
- 벽에 붙어 던지면 출발 지점을 벽에서 원반 반지름만큼 떼어 놓는다 (겹친 벽은 `Spherecast`가 못 찾는다).
- `RoundEnd` 동안 원반은 계속 날지만 맞음 판정은 없다. 싸우는 중에 새로 스폰된 캐릭터는 KO로 본다. 시작 자리에서 `Config.DiscRange`(800) 넘게 벗어난 원반은 회수한다.
- `forceThrow`와 `forceKO`는 싸움이 풀린 뒤(`live` 줄 뒤)에만 먹는다. 카운트다운 중에 부르면 버려진다. 디버그 훅은 실패하면 `false, 이유`를 돌려준다 (`StartBotMatch`는 `nil, 이유`).
- 무승부 판정은 서버 프레임 단위다. 한 프레임 안에 양쪽이 KO면 무승부다.
- `MatchState`에 `idOf`, `getPlayer`, `isLive`, `MAX_SLOTS`가 더 있다. `isLive`, `canAct`, `isSudden`은 `time()`을 쓰므로 시뮬레이션 밖의 클라이언트 코드는 부르지 않는다.
- `Walls`에는 벽 파트를 직계 자식으로만 둔다 (직계 자식 수로 불러오기를 확인한다. `SolidCount`). `Floor`에는 자식이 하나 이상 있다.
- 점수는 `RoundId`를 바꾸기 전에 올린다. 매치 승패 글자는 `RoundEnd`에서 점수가 `WinScore`에 닿았는지로 띄우는 것이 안전하다 (`Winner`는 `Closing`에서 적히고 곧 Folder가 지워진다).
- 카운트다운과 KO 동안 걷기는 0이지만 점프는 막지 않는다. 안쪽 벽은 점프로 올라설 수 없게 높이 9다.
- 터치와 게임패드의 조준은 M2까지 캐릭터가 보는 방향이다. 마우스 조준은 `PreferredInput`이 키보드·마우스일 때만 쓴다.
- 클라이언트가 만드는 보이는 원반과 섬광은 `Workspace.ClientFx`에 들어간다.
- 테스트용 조준 고정: Client 데이터모델에서 `Client.Controllers.Input` 모듈에 Vector3 Attribute `DebugAim`을 넣는다 (Studio에서만).
- M2를 시작할 때 `Config`로 옮길 지역 상수: `KoLinger`(1), 팀 색 둘, 궤적 길이(0.5), `CoverHeight`(9), `RootHeight`(3.2), `ExitRadius`(A는 10, B는 15로 서로 다르다. 하나로 맞춘다).

## 13. M2 약속 (조작과 손맛)

M2의 파트: A 시뮬레이션, B 서버, C1 입력·카메라·HUD, C2 원반·이펙트·소리. 경로는 13.6절.

### 13.1 받아치기

- `ParryAction`을 누른 순간 `ParryUntil = time() + Config.ParryWindow`, `ParryReadyAt = ParryUntil + Config.ParryPenalty`를 적는다. `time() < ParryReadyAt`이면 눌러도 무시한다. `canAct`가 아니면 못 쓴다. 내 원반이 나가 있어도 쓸 수 있다.
- 받아치기 창 안에, **상대 팀의 공격**인 `Flying` 원반이 내 몸의 선분에서 `Config.ParryRadius` 안에 들어오면 성공이다. 맞음 판정보다 먼저 본다.
- 성공하면 그 원반은: `AttackSlot` = 받아친 자리, `Bounces` = 0, `Speed` = `min(Speed × Config.ParrySpeedMul, Config.MaxDiscSpeed)`, `Dir` = 받아친 사람의 조준 방향, 위치 = 받아친 사람 앞 출발 지점(던질 때와 같은 규칙), `ParrySeq` += 1. 받아친 사람은 `ParryUntil = 0`, `ParryReadyAt = time()` (다시 바로 쓸 수 있다).
- 창이 성공 없이 끝나면 그 루트의 `ParryMissSeq` += 1 (서버만). 재사용 대기는 그대로 남는다.
- 받아쳐진 원반은 원래 주인도 맞힐 수 있다 (1절 5번). 회수될 때는 원래 주인에게 간다.

### 13.2 대시, 예비 동작, 서든데스, 바라보는 방향

- 대시: `DashAction`을 누른 순간, `time() >= DashReadyAt`이고 `canAct`이면 `DashDir`(움직이는 방향, 서 있으면 보는 방향), `DashEndsAt = time() + Config.DashTime`, `DashReadyAt = time() + Config.DashCooldown`. 대시 중에는 수평 속도가 `DashDir × Config.DashSpeed`다. 무적은 없다. `DashSeq` += 1.
- 예비 동작: 던지기 입력이 들어오면 `ThrowAt = time() + Config.ThrowWindup`을 적고, 그 시각에 그때의 조준 방향으로 원반이 나간다. 그 사이에 KO되면 안 나간다.
- 서든데스: `MatchState.isSudden(match)`인 동안 던진 원반은 `MaxBounces = Config.SuddenMaxBounces`, 속도는 `Config.DiscSpeed × Config.SuddenSpeedMul`.
- 바라보는 방향: 매치에서 싸움이 풀린 동안 참가자의 몸은 조준 방향(수평)을 본다. 시뮬레이션이 돌린다. 카운트다운 동안에는 `FaceN`을 본다. 로비에서는 기본 동작 그대로다.
- KO 기록: `KO`를 켜는 스텝에 `KOBySlot`, `KOBounces`도 적는다 (11절).

### 13.3 `ServerIntents` 추가와 봇

```lua
ServerIntents.forceParry(id: number)                 -- debug: press parry on the next step
ServerIntents.forceDash(id: number, dir: Vector3?)   -- debug: dash on the next step
```

- 봇은 `ServerIntents.setBot(botId, {move, aim, throw, parry, dash})`만으로 움직인다. `Simulation.Bots`가 서버 가드 안에서 읽어 사람과 같은 함수로 적용한다 (이동, 조준, 던지기, 받아치기, 대시).
- 봇 두뇌는 B의 `BotService`가 시뮬레이션 밖에서 `Config.BotLevels[난이도]`로 돌린다: 거리 두고 옆으로 움직이기, 오차를 넣은 조준, 원반이 있으면 던지기, 날아오는 원반에 확률로 받아치기, 가끔 대시. 난이도는 1~3이고 패드의 봇은 1이다.

### 13.4 디버그 훅 추가와 콘솔 기록

| op | 인자 | 하는 일 |
|---|---|---|
| `StartBotMatch` | `userId`, `difficulty: number?`, `brain: boolean?` | 난이도(기본 1)와 두뇌 켬 여부(기본 켬)를 받는다. `brain = false`면 M1처럼 가만히 선다 |
| `SetBotBrain` | 매치 이름, `on: boolean` | 봇 두뇌를 켜고 끈다 |
| `PlayerParry` | `userId` | 그 플레이어가 받아치기를 누른 것으로 한다 |
| `BotParry` | 매치 이름 | 봇이 받아치기를 누른 것으로 한다 |
| `PlayerDash` | `userId`, `dir: Vector3?` | 대시 |
| `SetEquip` | 참가자 id, 종류(`Disc`, `Trail`, `KO`), 꾸미기 id | `Equip...` Attribute를 바꾼다 (꾸미기 표에 있는 id만) |

콘솔 줄 (MatchService가 `PostSimulation`에서 `ParrySeq`, `ParryMissSeq` 변화를 보고 찍는다):

```
[DD] M1 parry ok: slot 1 speed 104
[DD] M1 parry miss: slot 2
[DD] M1 sudden death
```

결과 알림(11절의 `onRoundEnded`, `onMatchEnded`)도 M2에서 B가 만든다.

### 13.5 클라이언트

- 카메라: 3인칭 어깨 너머. 기본 카메라(Custom)를 그대로 쓰고 그 위에 어깨 쪽으로 옮긴다 (캐릭터나 Humanoid의 속성은 쓰지 않는다). 매치에서는 PC의 마우스를 가운데에 잠그고 화면 가운데에 조준점을 둔다. 라운드가 시작될 때 카메라가 `FaceN` 쪽을 보게 돌린다. 로비와 결과 화면에서는 잠금을 푼다.
- 조준: 내 손에서 화면 가운데가 가리키는 지점으로 (22.2). PC, 터치, 게임패드 모두 같다.
- 조준 미리보기: 원반을 들고 있을 때 손에서 처음 닿는 곳까지의 선, 닿는 자리의 고리, 튕긴 뒤의 짧은 선(14스터드)을 그린다. 내 눈에만 보인다.
- 터치: 오른쪽 아래에 버튼 넷 이하. 받아치기가 가장 크고(너비의 10.5%), 던지기와 대시는 9%. 던지기는 뗄 때 나간다 (`TouchThrowAction`). 카메라 돌리기는 기본 터치 조작 그대로다. 버튼에 재사용 대기를 표시한다. 폰 조준 보정은 M3 뒤로 미룬다.
- HUD (임시, 자리는 지킨다): PC는 아래 중앙에 원반 있음/나가 있음, 받아치기, 대시 상태 (너비 18%, 높이 12% 이내). 터치에서는 버튼이 대신한다. 서든데스가 되면 남은 시간 자리에 "서든데스".
- 외형: 원반 몸통과 무늬는 `EquipDisc`, 궤적 모양은 `EquipTrail`, KO 이펙트는 **맞힌 사람**의 `EquipKO` (`KOBySlot`으로 찾는다). 원반의 바깥 테두리 발광과 궤적 색은 팀 색(`Config.TeamColorMine`, `TeamColorEnemy`)이다. 내 쪽으로 오는 상대 원반은 원반, 궤적, 내 캐릭터 외곽선이 `Config.ThreatColor`가 된다 ("지금 직선 경로가 다음 벽에 닿기 전에 나를 `HitRadius`의 1.5배 안으로 지나가는가"로 판정). 받아치거나 지나가면 바로 풀린다.
- 이펙트: 튕김 반짝임, 받아치기 섬광 0.2초와 얇은 고리, 받아칠수록 궤적이 굵고 밝아지는 단계, KO는 온몸 단색 섬광 0.2초 뒤 터짐. 날것의 상자 파트는 쓰지 않는다. 이펙트는 `Workspace.ClientFx`에 둔다.
- 소리: Audio API. 던지기, 튕김, 받아치기, KO, 카운트다운. 쓴 에셋 ID를 보고에 적는다.

### 13.6 M2 경로 담당

| 파트 | 경로 |
|---|---|
| A | `ReplicatedStorage.Simulation.*`, `ServerStorage.Tests.*` |
| B | `ServerScriptService.Server.*`, `ServerStorage.Templates.*`, `Workspace.Lobby` |
| C1 | `Client.Main`, `Client.Controllers.Input`, `Client.Controllers.Camera`, `Client.Controllers.Arena`, `Client.UI.Hud`, `Client.UI.TouchButtons` |
| C2 | `Client.Controllers.DiscView`, `Client.Controllers.Effects`, `Client.Controllers.Audio` |
| 리드 | `ReplicatedStorage.Shared.*` |

`Client.Main`은 C1이 고친다. C2의 컨트롤러 이름(`Effects`, `Audio`)을 C1이 시작 목록에 넣는다. 모듈이 없으면 건너뛰게 짠다.

### 13.7 M2를 만들며 정해진 것 (시뮬레이션)

- 새 모듈: `Simulation.Rules`(받아치기, 대시, 예비 동작, 서든데스의 순수 계산), `Simulation.Inputs`(액션과 조준 읽기). 테스트는 `ServerStorage.Tests.RulesTests`, `SimulationTests`.
- `ServerIntents.clear(id)`: 참가자의 의도를 지운다. 봇을 지울 때 B가 부른다.
- `setBot`의 `move`는 방향이고 길이(0~1)가 걷기 속도 배율이다. `move`와 `aim`은 다음 `setBot`까지 유지된다. 멈추려면 `setBot(id, {})`. `throw`, `parry`, `dash`는 한 번 읽히면 지워진다.
- `forceParry`, `forceDash`는 재사용 대기를 지킨다. `forceThrow`는 예비 동작 없이 바로 나간다.
- 받아치기 창이 KO나 라운드 종료로 끊기면 실패로 세지 않는다 (`ParryMissSeq` 그대로).
- 받아친 원반의 `MaxBounces`는 던질 때 값 그대로다.
- 대시가 끝나는 스텝에 수평 속도를 걷기 속도까지 줄인다.
- `Humanoid.WalkSpeed`와 `AutoRotate`는 `Simulation.Movement`만 쓴다. 매치 중에는 `AutoRotate`가 꺼지고 몸은 루트 `CFrame` 회전으로 돈다.
- 봇 루트의 `BotMove`, `BotAim`, `BotThrow`, `BotParry`, `BotDash`는 시뮬레이션이 쓰는 내부 값이다. 다른 파트는 쓰지 않는다.
- 재사용 대기 읽는 법(클라이언트): `ParryReadyAt`, `DashReadyAt`은 시뮬레이션 시각이라 다른 시계와 비교하지 않는다. 값이 크게 늘면 타이머 시작, 줄면(환불, 라운드 초기화) 해제.
- Edit에서 `require`는 옛 모듈을 캐시한다. 테스트는 `loadstring(스크립트.Source)`나 복제본으로 돌린다.

### 13.8 M2를 만들며 정해진 것 (클라이언트)

- 새 모듈: `Controllers.Camera`, `UI.TouchButtons`, `Input.Abilities`(재사용 타이머), `Input.AimPreview`, `Hud.Kit`(색·크기 상수와 아이콘. M3의 UI 키트가 여기서 시작한다), `DiscView.DiscPatterns`, `DiscView.TrailStyles`, `DiscView.Threat`, `Controllers.Effects`, `Effects.KoStyles`, `Controllers.Audio`.
- 꾸미기 항목을 더하는 곳: 원반 무늬는 `DiscPatterns`의 `PATTERNS`, 궤적은 `TrailStyles`의 `STYLES`, KO 이펙트는 `KoStyles`. 함수 하나씩 넣는다. 테두리, 기본 궤적, 후광, 경고색은 스킨 코드 밖에 있고 무늬는 지름의 78% 안으로 잘린다.
- `look` 필드: 원반 `body`, `accent`(없어도 됨), `material`, `pattern`. 궤적 `style`. KO `style`, `colors`(없어도 됨, 4개 이하).
- 매치 동안 로컬 `Player`의 카메라 속성을 바꾸고 끝나면 되돌린다: 줌 11 고정, `DevEnableMouseLock` 끔, 카메라 모드 Classic. 캐릭터와 Humanoid에는 쓰지 않는다.
- 마우스 잠금은 라운드 사이에도 유지하고 매치 승패가 정해지면 푼다.
- 계약에 없던 연출: KO 터짐 뒤 다음 라운드까지 몸을 숨긴다(내 화면에서만). 경고 때 내 몸이 옅게 물든다. 원반 둘레에 납작한 후광이 있다(모든 스킨 같은 크기).
- 무승부와 기권에는 "KO 이펙트" 줄이 뜨지 않는다. 강제 KO는 기본 이름이 뜬다.
- 소리는 `Workspace.ClientAudio`, 이펙트는 `Workspace.ClientFx`에 둔다.
- `Spawn1`~`4`, `Face1`~`4`는 새 `RoundId`보다 늦지 않게 적혀 있어야 한다 (카메라가 라운드 시작에 읽는다).
- 지역 상수로 남은 것: `Camera`의 어깨 오프셋 2.2 / 0.8, 거리 11, 라운드 시작 각도(지금은 -1.5도, 로비는 -3.5도. 22.2). `Effects`의 `KO_MIN_SIZE` 9.

### 13.9 M2를 만들며 정해진 것 (서버와 리드)

- 새 모듈: `Server.Services.BotBrain`(봇 판단 순수 함수. 테스트는 `ServerStorage.Tests.BotBrainTests`), `Server.Services.EquipService`(`Equip...` Attribute를 쓰는 유일한 곳), `Server.Services.BotAnimator`(봇의 서 있기, 달리기 애니메이션. 서버에서 틀어 모두에게 보인다).
- 매치 Folder Attribute `BotLevel`(1~3). 봇전이 아니면 없다.
- `Config.BotLevels`의 항목: `think`, `reaction`, `aimError`, `parryChance`, `throwDelay`, `moveSpeedMul`, `bankChance`, `dodgeChance`, `lead`.
- 봇의 `reaction`은 "원반이 나를 향하는 것을 알아챈 때부터" 잰다. 받아치기와 회피 대시는 매 프레임 보고, 이동·조준·던지기만 `think` 간격으로 판단한다. 직선이 벽에 막히면 `throwDelay` 뒤 1초까지 더 기다렸다 던진다.
- 결과 알림의 표: `matchName, mode, isBotMatch, roundId, winner, scores, participants, duration, forfeit, cancelled`. 참가자는 `id, slot, team, isBot, gone, ko, koBySlot, koBounces`. 읽기 전용이다.
- M4에서 보상을 붙일 때: 취소된 매치도 `onMatchEnded`가 `cancelled = true, winner = 0`으로 온다 (걸러야 한다). 기권으로 끊긴 라운드는 `onRoundEnded`가 오지 않는다. `duration`은 첫 라운드가 풀린 때부터이고 라운드 사이 쉬는 시간이 들어간다.
- M2에는 클라이언트가 꾸미기를 바꾸는 Remote가 없다. 디버그 훅 `SetEquip`만 있다. M4에서 가진 것인지 검사하는 Remote를 넣는다.
- 카메라 모드(Classic)와 시프트 락 끄기는 `StarterPlayer` 속성으로 정해 둔다. 게임 스크립트는 그 속성을 쓸 수 없다.
- 경기장 시작 자리는 뒷벽 안쪽 면에서 10스터드 이상 띄운다 (카메라 거리 11).

## 14. M3 약속 (로비, 경기장, UI)

화면의 기준은 `docs/mockups/m3-ui.html`이다. 완료 기준은 `PLAN.md` 6.3절의 M3 줄이다.

### 14.1 파트와 경로

| 파트 | 경로 | 순서 |
|---|---|---|
| A 시뮬레이션 | `ReplicatedStorage.Simulation.*`, `ServerStorage.Tests`의 자기 테스트 | 첫 묶음 |
| W 월드 | `Workspace.Lobby`, `ServerStorage.Arenas.*`, `ServerStorage.Templates.*`, `Lighting` | 첫 묶음 |
| C1 매치 UI | `Client.UI.Kit`(새로), `Client.UI.Hud`, `Client.UI.TouchButtons`, `Client.UI.MatchResult`(새로), `Client.Controllers.Camera`, `Client.Main` | 첫 묶음 |
| B 서버 | `ServerScriptService.Server.*` | A가 끝난 뒤 |
| C2 로비 UI | `Client.UI.LobbyHud`, `Client.UI.PadSigns`, `Client.UI.Boards`, `Client.UI.Shop`(껍데기) (모두 새로) | C1의 `Kit`이 생긴 뒤 |
| F 액션감 | `Client.Controllers.Effects`(자식 포함), `Client.Controllers.Audio`, `Client.Controllers.DiscView`(자식 포함), `Client.Controllers.Camera`(흔들림과 밀림만) | C1이 끝난 뒤 |
| 리드 | `ReplicatedStorage.Shared.*` | 먼저 |

`Client.Main`은 C1이 고친다. C2의 모듈 이름(`LobbyHud`, `PadSigns`, `Boards`, `Shop`)을 시작 목록에 넣고 없으면 건너뛴다.

### 14.2 모드와 2v2

- 매치 Folder의 `Mode`: `"1v1"`, `"2v2"`, `"Practice"`.
- 자리 1, 3이 팀 1이고 자리 2, 4가 팀 2다. 한 팀이 모두 KO되면 라운드가 끝난다. 같은 스텝에 양 팀이 모두 KO되면 무승부로 점수 없이 다음 라운드다.
- 2v2에서 KO된 사람은 그 라운드가 끝날 때까지 제자리에서 못 움직이고 못 쓴다. 카메라는 살아 있는 팀원을 따라간다 (17.11).
- 빈 자리는 봇으로 채울 수 있다. 사람과 봇을 어떻게 섞어도 돈다.

### 14.3 연습장 (`Mode = "Practice"`)

- 로비의 연습 패드에 서면 혼자 쓰는 경기장(`Practice`)이 복제되고 상대 자리에 연습 봇이 선다.
- 점수, 제한 시간, 서든데스가 없다. KO되면 `Config.PracticeRevive` 뒤에 그 자리에서 되살아난다 (봇은 시작 자리로). `Phase`는 계속 `Round`다.
- 연습 봇은 걷지 않고 `Config.PracticeThrowEvery`마다 느린 원반(`Config.PracticeDiscSpeed`)을 플레이어 쪽으로 던진다. 받아치기 연습용이다.
- 나가기: 클라이언트가 `MatchRequest`로 `"Leave"`를 보내면 서버가 닫고 로비로 돌려보낸다.
- 연습에서는 `onRoundEnded`, `onMatchEnded`가 불리지 않는다. 대신 `MatchService.onPracticeEvent(fn)`: 인자는 `{ player, kind }`, `kind`는 `"Hit"`(직선으로 맞힘), `"BounceHit"`(한 번 이상 튕겨 맞힘), `"Parry"`(받아치기 성공). M4의 초보 과제가 여기에 붙는다 (초보 과제 보상 150코인이 첫 스킨 구매로 이어진다. `PLAN.md` 8.3의 8번).

### 14.4 결투 패드

`Workspace.Lobby.Pads.<이름>` Model. 이름: `Duel1`~`Duel4`(1v1), `Team1`, `Team2`(2v2), `Bot1`, `Bot2`, `Practice`.

- 파트: `SideA`, `SideB`(올라서는 판. 봇 패드와 연습 패드는 `SideA`만), `Sign`(표지가 붙는 자리).
- W가 넣는 Attribute: `PadMode`(`"1v1"`, `"2v2"`, `"Bot"`, `"Practice"`), `PerSide`(1 또는 2), `BotLevel`(봇 패드만. `Bot1`은 1, `Bot2`는 3), `Label`(표지 글자).
- B가 쓰는 Attribute: `CountA`, `CountB`, `State`(`"Idle"`, `"Waiting"`, `"Starting"`, `"Busy"`), `StartAtClock`(시작 예정 시각, `GetServerTimeNow` 기준), `OfferBots`(봇으로 채울지 물을 수 있으면 true).
- 판 위에 서 있는 사람이 대기자다 (위치로 판정. `Touched`는 쓰지 않는다). 어느 쪽 판에 섰는지가 팀이다. 내 쪽 자리가 다 찼으면 반대쪽 빈자리에 앉는다 (`PadLogic.updateSides`, 17.11). 그래서 1v1은 둘이 같은 판에 서도 시작한다. 양쪽이 차면 `Config.PadStartDelay` 뒤에 시작한다. 그 사이에 누가 내려가면 취소한다.
- 사람이 `Config.PadBotOfferAfter` 동안 기다렸는데 자리가 비어 있으면 `OfferBots`를 켠다. 대기자가 `PadRequest`로 `"FillBots"`를 보내면 빈 자리를 난이도 `Config.FillBotLevel` 봇으로 채워 시작한다.
- 패드 하나는 한 번에 한 매치만 만든다. 매치가 시작되면 패드는 바로 다시 `Idle`이 된다.
- 경기장은 `Enabled`가 false가 아닌 템플릿 중에서 `Weight`대로 무작위로 고르고, 그 서버에서 바로 앞에 나온 것은 뺀다 (21.1). 재대결은 같은 경기장이다.

### 14.5 리모트 (리드가 `Shared.Remotes`에 만든다)

| 이름 | 방향 | 인자 | 서버 검사 |
|---|---|---|---|
| `PadRequest` | 클라이언트 → 서버 | `padName: string`, `action: "FillBots" \| "Leave"` | 타입, 패드가 있는지, 보낸 사람이 그 패드의 대기자인지, `OfferBots`가 켜져 있는지, 0.5초에 한 번 |
| `MatchRequest` | 클라이언트 → 서버 | `action: "Rematch" \| "ToLobby" \| "Leave"` | 타입, 보낸 사람이 매치 참가자인지, 단계가 맞는지(`Rematch`와 `ToLobby`는 `Result`, `Leave`는 연습과 봇뿐인 매치. 20.3), 0.5초에 한 번 |
| `MatchResult` | 서버 → 클라이언트 | 표 하나 (14.6) | |

### 14.6 매치 끝 (승리 화면, 코인 내역, 재대결)

- 마지막 라운드 뒤 단계는 `Result`다 (6.1의 `Phase` 값에 더한다). 매치 Folder에 `Winner`, `ShowcaseSlot`(이긴 팀에서 마지막 KO를 낸 자리. 모르면 이긴 팀의 가장 작은 자리), `ResultAtClock`, `ResultEndsAtClock`, `Rematch1`~`Rematch4`(누가 재대결을 눌렀는지, boolean)를 적는다.
- `Result` 동안 시뮬레이션은 아무도 못 움직이고 못 쓰게 하고, 날던 원반은 주인 손으로 되돌린다. 캐릭터를 옮기지는 않는다 (승자는 마지막에 서 있던 자리에 선다).
- 클라이언트가 잡는 사람: 내가 이긴 팀이면 나, 아니면 `ShowcaseSlot`.
- `Result`의 처음 `Config.ResultShowcaseTime` 동안은 승자 보여주기다: 승자가 경기장에 서 있고 카메라가 승자를 잡는다. 승자의 원반 스킨, KO 이펙트, 이름이 크게 보인다 (`PLAN.md` 8.3의 3번). 그 뒤에 결과 창이 뜬다.
- `Result`에 들어갈 때 서버가 사람 참가자마다 `MatchResult`를 보낸다:

```lua
{
	matchName = "M1",
	won = true, -- false for a loss or a draw
	scores = { mine = 5, theirs = 3 },
	lines = { { id = "RoundWins", count = 5, coins = 20 }, ... }, -- M3 sends an empty list
	total = 0,
	doubled = false, -- true when the double-coins pass applied
	xp = { gain = 0, level = 1, inLevel = 0, toNext = 100 },
}
```

- 줄의 id: `RoundWins`, `Played`, `Win`, `Streak`, `Double`. M3의 클라이언트는 줄이 비어 있으면 다섯 줄을 "–"로 그린다. `Double` 줄은 패스가 없으면 흐리게 보이고 누를 수 없다.
- 값은 `MatchService.setResultProvider(fn)`으로 채운다: 인자는 결과 알림 표와 참가자, 돌려주는 값은 위 표의 `lines`, `total`, `doubled`, `xp`. M3의 기본 제공자는 빈 값을 돌려준다. M4의 `RewardService`가 이 자리에 붙고, 코인을 주는 것도 그 안의 함수 하나다 (`PLAN.md` 8.5의 3번, 4번).
- 재대결: 사람 참가자가 모두 `"Rematch"`를 누르면 (봇은 늘 동의) 같은 매치 Folder와 경기장을 그대로 쓴다. 점수와 `Winner`, `Rematch1`~`Rematch4`를 비우고 새 `RoundId`로 9절의 4번부터 다시 간다 (`IntroPause` 포함). 결과 훅에는 새 매치로 잡힌다. 누구든 `"ToLobby"`를 누르거나 `ResultEndsAtClock`이 지나면 모두 로비로 돌아간다.
- 결과 창에는 구매 창을 띄우는 버튼이 없다.

### 14.7 경기장 3종

`ServerStorage.Arenas`의 `Open`(빈 방), `Pillars`(기둥 방), `Angles`(비스듬한 벽 방). M1의 `Arena1`은 지운다. 4절의 구조를 그대로 따른다. **크기와 시작 자리는 2026-12-30에 바뀌었다. 21절이 기준이다.**

- Model Attribute: `DisplayName`(화면에 뜨는 이름), `Enabled`.
- 바깥 크기는 Attribute `HalfX`, `HalfZ`의 두 배. 길이는 Z 방향, 팀 1이 -Z 쪽. `Config.ArenaLength`와 `ArenaWidth`는 연습장과 테스트 방의 크기다.
- `Walls`의 직계 자식만 원반이 튕기는 벽이다. 블록 파트는 Y축으로 돌려 놓아도 되고(비스듬한 벽), 기둥은 원기둥 파트여도 된다. 높이는 `Config.CoverHeight` 이상.
- `Spawns.Spawn1`~`Spawn4`: 뒷벽 안쪽 면에서 10스터드 이상. 시작 자리끼리는 직선으로 맞힐 수 없게 벽이 가린다.
- 꾸밈은 `Decor`에 두고 원반 길과 걷는 바닥을 막지 않는다. 바닥은 `Floor`.
- 세 경기장은 벽 배치만 다르고 좌우 대칭이다 (어느 팀도 유리하지 않게).

### 14.8 로비

`Workspace.Lobby` 아래:

| 경로 | 무엇 |
|---|---|
| `Spawn` (SpawnLocation) | 로비 가운데. 연습 패드를 보고 선다. 이름은 M1 그대로 `Spawn` |
| `Pads.*` | 14.4. 패드 Model마다 `ModelStreamingMode`를 Persistent로 둔다 (`Shop.Kiosk`, `Boards.*`도 같다) |
| `Shop.Kiosk` | 상점 키오스크 Model. 안에 `Prompt` 파트 (C2가 `ProximityPrompt`를 붙인다). 결투 패드로 가는 길목에 둔다 |
| `Boards.DailyShop` | "오늘의 상점" 전광판. `Screen` 파트 16×9스터드 (C2가 `SurfaceGui`를 붙인다). 결투 패드에서 기다릴 때 보이는 자리 |
| `Boards.Leaderboard` | 리더보드 전광판 자리. `Screen` 파트. 내용은 M4 |

- M3의 키오스크와 상점 버튼은 `Client.UI.Shop.open()`을 부른다. M3에서는 "상점은 곧 열려요" 한 줄만 뜬다. M4에서 창이 들어온다.
- 로비 HUD의 코인과 레벨은 Player Attribute `Coins`, `Level`, `Xp`, `XpToNext`를 읽는다 (M4의 데이터 파트가 쓴다. 없으면 0, 1, 0, 100).
- 봇 템플릿에 옷과 이름을 입힌다. 봇 이름에 다른 게임이나 실제 사람의 이름을 쓰지 않는다.

### 14.9 `Config`에 더하는 값 (리드)

`PadStartDelay` 3, `PadBotOfferAfter` 15, `FillBotLevel` 2, `ResultShowcaseTime` 4, `ResultTime` 15, `PracticeRevive` 1.5, `PracticeThrowEvery` 4, `PracticeDiscSpeed` 45 (2026-12-30에 60에서 낮췄다. 봇에서 나까지 0.40초 → 0.53초).

### 14.10 디버그 훅

| op | 인자 | 하는 일 |
|---|---|---|
| `StartBotMatch` | `userId`, `difficulty?`, `brain?`, `arenaName?`, `mode?` | `mode`가 `"2v2"`면 봇 셋을 채운다. `"Practice"`면 연습 |
| `PadState` | 없음 | 패드마다 상태 한 줄 |
| `SkipResult` | 매치 이름, `"Rematch"` 또는 `"ToLobby"` | 결과 단계를 그 선택으로 끝낸다 |

콘솔 줄: `[DD] pad Duel1: starting (1v1)`, `[DD] M1 result: rematch`, `[DD] M1 result: to lobby`, `[DD] P1 practice start`, `[DD] P1 practice closed`.

### 14.11 액션감 (사용자 지정, 2026-12-29)

싸움 게임 여러 개의 타격감 내는 방식을 참고해 액션감이 느껴지게 한다. 판정과 규칙은 건드리지 않고 보이는 것과 들리는 것만 바꾼다.

- 볼 것: 맞는 순간의 멈칫, 화면 흔들림과 밀림, 소리의 겹침과 높낮이, KO 연출, 받아치기 성공의 손맛, 던질 때의 반동.
- 멈칫은 보이는 것만 멈춘다 (보이는 원반, 이펙트, 카메라). 시뮬레이션의 시간과 Attribute는 그대로다.
- 흔들림 세기는 `Client.Controllers.Camera`의 함수 하나로 넣는다: `Camera.addShake(strength: number, duration: number)`, `Camera.addPunch(direction: Vector3, strength: number)`. 세기에는 상한을 두고, 설정창(M5)이 끌 수 있게 배율 변수 하나를 둔다.
- 내 공격과 상대 공격의 색 구분, 경고색, 화면 가운데 60%를 비우는 규칙은 그대로 지킨다. 화면 전체를 덮는 번쩍임은 0.1초를 넘기지 않는다.
- 본 영상의 주소와 가져온 점은 `docs/research-dev/feel-notes.md`에 적는다.

### 14.12 구조물 윤곽 (사용자 지정, 2026-12-29)

구조물이 색과 크기만 다른 파트 덩어리로 보이면 안 된다. 아래 구조물은 리드가 Blender로 직접 모델링해 얹는다 (Blender는 리드만 몬다. `AGENTS.md` 6절).

| 이름 | 어디에 | 윤곽 | 크기 (스터드, 폭×깊이×높이) |
|---|---|---|---|
| `Kiosk` | `Workspace.Lobby.Shop.Kiosk` | 굽은 계산대 위로 기울어진 큰 원반 지붕 | 12×8×13 |
| `ShopBoard` | `Lobby.Boards.DailyShop` | 낮은 받침에서 솟은 비대칭 날개 둘과 위쪽 호. 16×9 화면을 품는다 | 24×4×17 |
| `RankBoard` | `Lobby.Boards.Leaderboard` | 3단 시상대와 높은 기둥, 꼭대기 고리. 12×9 화면 | 16×6×21 |
| `Gate1v1` | 패드 `Duel1`~`Duel4` | 엇갈려 교차하는 뿔 두 개 | 10×3×12 |
| `Gate2v2` | 패드 `Team1`, `Team2` | 나란한 고리 둘을 가로대로 이은 넓은 아치 | 16×4×12 |
| `GateBot` | 패드 `Bot1`, `Bot2` | 톱니가 난 반 고리와 각진 발 | 10×3×11 |
| `GatePractice` | 패드 `Practice` | 세 겹 과녁 고리와 삼발이 받침 | 8×5×11 |
| `Landmark` | 로비 가운데 근처 | 계단 받침 위에 비스듬히 선 큰 원반과 감아 내려오는 리본 | 16×16×26 |
| `Pylon` | 로비 테두리에 반복 | 위로 좁아지는 지느러미 기둥과 뜬 고리 | 3×2×12 |
| `OpenTower` | 경기장 `Open` 모서리 바깥 | 기울어진 조명탑과 넓은 등 머리 | 6×6×30 |
| `OpenStand` | `Open` 긴 변 바깥 | 낮은 계단식 관중석 조각 | 24×8×7 |
| `PillarCrown` | `Pillars`의 기둥 위 | 벌어진 고리와 갈래 여섯 | 지름 기둥+2, 높이 3 |
| `PillarArch` | `Pillars` 모서리 바깥 | 한쪽이 부서진 아치 | 14×4×20 |
| `AngleShard` | `Angles` 모서리 바깥 | 기울어진 수정 기둥 다섯 덩어리 | 12×12×22 |
| `AngleCap` | `Angles`의 벽 위 | 톱날 모양 덮개 | 8×2×2.5 (길이로 늘린다) |
| `BotHelmet` | 봇 머리 | 눈 가리개와 위 지느러미, 옆 원반 | 1.7×1.7×1.7 |

- **판정은 그대로다.** 경기장의 `Walls`와 `Floor`는 상자와 원기둥 그대로 두고, 모델은 `Decor`에만 둔다. 벽 윗면보다 위나 경기장 바깥에 놓고, 원반 높이(바닥 위 3)를 지나는 자리에는 놓지 않는다. 모델 파트는 `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Anchored = true`.
- 로비의 구조물은 사람이 부딪히는 몸통에만 보이지 않는 단순 충돌 상자를 두고, 메시 자체는 충돌이 없다.
- 메시 하나는 삼각형 20,000개 이하 (Roblox 한도, 2026-12-29 확인). 한 모델은 색 구역별로 2~4개 메시(`Body`, `Trim`, `Accent`, `Glow`)로 나눈다. 색과 재질은 Studio에서 넣는다. `Accent`에 파랑(64,200,255), 주황(255,120,48), 경고색(255,60,90)을 쓰지 않는다.
- 업로드는 두 묶음(로비, 경기장과 봇)으로 한다. 같은 파일을 다시 올리지 않는다. 에셋 ID는 `PROJECT.md`에 적는다.
- 인스턴스 예산(경기장 300, 로비 700)에 모델 파트도 든다.
- 작업 파일은 `art/`에 두고 저장소에 올리지 않는다.
- 위 표의 크기는 처음 잡은 값이다. 로비 구조물의 실제 높이는 14.13의 시야 상한을 따른다.

### 14.13 첫 묶음에서 정해진 것 (2026-12-30, A·W·C1 보고에서. 리드가 확인한 것만)

**시뮬레이션 (A)**

- `Phase` 값에 `Result`가 더해졌다. `Mode`가 없으면 `"1v1"`로 본다. `Mode`는 매치 Folder에 `Parent`를 주기 전에 적는다.
- 루트의 새 Attribute (서버만 쓴다): `KOSeq`(원반이나 `forceKO`로 KO될 때마다 1 증가. 라운드 초기화와 부활에도 줄지 않는다), `KOAt`(KO된 시각 `time()`. 라운드 초기화 때 0).
- `MatchState.isBot(id)`, `MatchState.isPractice(match)`가 생겼다. 시뮬레이션 안의 원반 회수는 `Discs.hold(disc)` 하나다.
- KO된 사람의 공격(`AttackSlot`)으로 날던 원반은 판정을 잃고 원래 주인에게 돌아간다. 남이 받아친 원반은 계속 난다. `Round` 단계에서만 적용한다.
- 연습에서 부활해도 `KOBySlot`, `KOBounces`는 다음 KO까지 남는다. 부활한 사람의 원반은 `Held`가 된다.
- 연습의 맞힘은 봇 루트의 `KOSeq`가 늘었을 때 한 번만 센다: `KOBySlot`이 플레이어 자리이고 `KOBounces == 0`이면 `Hit`, 1 이상이면 `BounceHit`. `KOBySlot == 0`은 디버그 KO라 거른다. 받아치기는 원반의 `ParrySeq`가 늘고 `AttackSlot`이 플레이어 자리일 때 한 번 센다. 지난 값은 루트마다 따로 기억하고, 매치 시작과 루트가 바뀔 때 현재 값으로 맞춘다.
- 연습도 `RoundId`, `LiveAt`, `LiveAtClock`을 꼭 적는다 (`LiveAt`이 없으면 영영 안 풀린다). 연습에서는 한쪽이 모두 KO여도 `RoundEnd`로 넘기지 않는다.
- `Result` 동안에는 `RoundId`를 바꾸지 않는다 (바꾸면 모두 시작 자리로 옮겨진다). 재대결은 `RoundId`, `LiveAt`, `SuddenAt`, `Phase = "Round"`를 중간에 쉬지 않고 한 번에 적는다.
- 연습 봇은 `setBot(id, { aim, throw = true })`만 부르면 느린 원반이 나간다 (속도는 시뮬레이션이 정한다). `move`를 주지 않으면 서 있는다. KO 중에 넣은 `throw`는 버려진다.
- 받아치기 거리와 맞음 판정은 벽을 보지 않고 거리만 잰다 (M2부터의 규칙. 그대로 둔다).
- 테스트 수: `DiscMathTests` 40, `RulesTests` 25, `SimulationTests` 113, `BotBrainTests` 54, `WallTests` 14.

**월드 (W)**

- 패드의 판은 Y축으로 돌아가 있다. 위에 섰는지는 판의 로컬 좌표로 판정한다. 판 윗면은 y 0.4, 크기는 1v1 8×8, 2v2 14×8, 봇과 연습 9×9. A와 B의 가장자리 간격은 8이고 판의 Front가 서로를 본다. 패드 `PrimaryPart`는 `SideA`다.
- `Sign`은 1×1×1 투명 파트로 패드 중심 위 y 10 (연습 9.5)에 있다. `Label` 값: `1v1`, `2v2`, `봇 결투 · 쉬움`, `봇 결투 · 어려움`, `연습장`.
- 경기장은 180도 회전 대칭이다. 피벗 (0,0,0), 바닥 윗면 y 0. 벽은 수직(Y축 회전만), 두께 1.5 이상, 틈은 막거나 4 이상, 안쪽 각 45도 이상, 기둥은 `Shape = Cylinder`를 세운 것.
- `DisplayName`: `Open` "빈 방", `Pillars` "기둥 방", `Angles` "비스듬한 벽 방".
- `Lobby.Spawn` (0, 0.2, 20), -Z를 본다. 로비 바닥 윗면 y 0, 범위 x ±70, z -60~40.
- `Shop.Kiosk.Prompt` (-24.5, 3.2, -11.8), 앞은 +Z. `Boards.DailyShop.Screen` (0, 22, -46), Front +Z, 아래로 7도 기울임. `Boards.Leaderboard.Screen` (-30, 8.5, 18), Front가 시작 자리 쪽. 랜드마크는 (30, -46).
- 봇 템플릿: R15, 강조색 파트의 이름은 `Accent`(10개). 봇의 팀 색은 `Accent`만 바꾼다. 봇에 얹는 것은 고정하지 않고 용접한다 (`Massless`).
- 이름이 `PH_`로 시작하는 파트는 리드가 14.12의 모델로 바꿀 자리 표시다. 스크립트는 `PH_`를 찾지 않는다.
- 시야 상한: 1v1과 2v2 패드의 표지 구조물은 높이 10 이하이고 가운데가 뚫려 있다 (마주 보는 상대와 전광판이 보여야 한다). 봇 패드 7, 연습 패드 9, 키오스크 8.5.
- 생성 도구로 만든 나무 메시(에셋 134213073177330)를 로비에 16그루 썼다. 재질 생성은 도구 오류로 못 했다.

**매치 UI (C1)**

- `UI.Kit`은 `Client.UI.Kit`(자식 `Tokens`, `Shapes`, `Ability`, `Cards`)이다. 쓰는 법은 모듈 머리 주석에 있다. 숫자 단위는 1920×1080 기준 px이고 전역 배율이 줄인다. 누르는 것의 높이는 `Kit.touch(units)`로 준다.
- 기본 플레이어 목록은 `UI.Hud`가 늘 꺼 둔다 (매치에서는 경기장을, 로비에서는 봇 결투 표지를 가린다. 2026-12-30부터 로비에서도 끈다). 서버에 누가 있는지는 Roblox 메뉴에서 본다. 다른 모듈은 `SetCoreGuiEnabled(PlayerList)`를 부르지 않는다.
- `MatchRequest`는 `UI.MatchResult.request(action)`으로만 보낸다 (0.5초 제한이 여기에 있다).
- 연습장 나가기 키는 `X`와 `DPadDown`이다 (`Controllers.UiKeys`로 받는다, 17.8).
- 서버는 `Result`에 들어갈 때 `Winner`, `ShowcaseSlot`, `ResultAtClock`, `ResultEndsAtClock`을 `Phase`보다 늦지 않게 적는다 (클라이언트는 들어간 순간 한 번만 읽는다). 재대결 동의는 서버에 남아 있는 사람 참가자만 센다.
- `Result` 단계가 없으면 "승리/패배" 화면이 뜨지 않는다 (옛 HUD의 글자는 없앴다).
- 카메라를 쓰는 곳은 `Controllers.Camera`의 `apply(camera, view)` 하나다. 흔들림과 밀림은 여기에 더한다.
- `Effects`는 KO된 몸을 다음 라운드까지 숨긴다. `Result`에 들어가면 숨김을 푼다 (승자 화면에 승자가 보여야 한다).
- `Kit`의 큰 부품에는 `Name`이라는 자식을 가진 것이 있다. `parent.Name`은 이름 문자열이니 `FindFirstChild("Name")`이나 돌려받은 표를 쓴다.
- 기기 구분: 높이나 너비가 500px 미만이면 폰 배치, 터치이거나 화면비 1.5 미만이면 태블릿 배치.
- `StarterGui.ScreenOrientation`은 `LandscapeSensor`다 (리드가 바꿨다. 세로 배치는 없다).

### 14.14 둘째 묶음에서 정해진 것 (2026-12-30, B·C2·F 보고와 플레이 테스트에서. 리드가 확인한 것만)

**서버 (B)**

- 매치를 만드는 함수는 `MatchService.startMatch({mode, people = {{player, team}}, botLevel?, brain?, arenaName?})` 하나다. 판정 계산은 `MatchRules`, 경기장·원반·매치 Folder 만들기는 `MatchBuilder`, 결과 알림과 제공자는 `MatchHooks`, 패드 규칙은 `PadLogic`, 리모트 속도 제한은 `RateLimit`에 있다.
- 참가자가 나가거나 죽으면 `SlotN`은 0이 되고 그 원반이 지워진다. `TeamN`은 남는다 (그 사람이 받아친 원반의 편이 유지돼야 한다). 2v2는 양 팀에 참가자가 있고 사람이 한 명이라도 있으면 한 명 모자란 채 계속한다. 한 팀이 다 없어지면 남은 팀이 기권승하고 `Result`로 간다.
- `Loading` 중 이탈은 승패 없는 취소다. 봇만 남은 매치는 `Result` 없이 닫힌다.
- 재대결을 눌러도 상대 팀에 아무도 없으면 로비로 간다.
- 패드: `StartAtClock`은 `Starting`이 아니면 0이다. `Busy`는 매치 만들기에 실패해(경기장이 다 찼을 때 등) 2초 쉬는 상태다. 봇 패드와 연습 패드도 3초 기다린 뒤 시작한다. 인원보다 많이 서면 먼저 온 순서로 앉고, 앉은 사람이 바뀌면 3초를 다시 센다. `OfferBots`가 true일 때만 `FillBots`가 먹는다.
- `BotLevel`은 봇이 하나라도 있으면 적고 연습에는 없다. 결과 표의 `isBotMatch`는 한 팀에 사람이 없을 때 true다.
- 결과 제공자(`setResultProvider`)는 남아 있는 사람마다 매치당 한 번, `onMatchEnded`보다 먼저 불린다. 오래 기다리면 안 된다 (`Result`가 끝난 뒤 돌려준 값은 화면에 가지 않는다). 오류가 나면 빈 값을 보낸다. `onPracticeEvent`는 `{player, kind}`를 준다.
- 봇의 `Accent` 색은 사람이 모두 한 팀일 때만 서버가 칠한다 (같은 팀 `TeamColorMine`, 상대 `TeamColorEnemy`). 양 팀에 사람이 있으면 칠하지 않는다. 그 경우 클라이언트가 자기 기준으로 칠한다 (`Controllers.BotColors`, 16.3).
- 봇은 꾸미기 표에서 기본값이 아닌 것을 무작위로 입는다. 이름은 "봇 ○○" 12개 중에서 한 매치 안에 겹치지 않게 고른다.
- 콘솔: `start` 줄 끝에 `mode=`, `practice start` 줄에 자리와 경기장이 붙는다. `result: to lobby`는 시간 초과에도 찍힌다.
- 연습 자리 (리드가 더함): `Config.PracticePlayerZ = 9`, `Config.PracticeBotZ = 15`. 연습에서는 자리 1(플레이어)이 경기장 중심에서 -Z로 9, 자리 2(봇)가 +Z로 15에 마주 선다. 보통 시작 자리는 벽이 서로를 가려서 봇의 원반이 닿지 않았다. `MatchBuilder.arena(template, name, center, mode?)`가 자리를 정한다.
- 퇴장 (리드가 더함): 매치 Folder에 `ExitFace`(로비 시작 자리가 보는 방향)가 있다. `Round`는 자리마다 `ExitPos`에서 3스터드 떨어진 곳(자리 번호마다 90도)에 세우고 `ExitFace`를 보게 한다. `Controllers.Camera`는 매치가 끝나고 내 캐릭터가 `ExitPos` 12스터드 안에 오면 화면을 `ExitFace` 쪽으로 한 번 돌린다.
- 테스트: `ServerTests` 178 (가짜 시계, 플레이어, 시뮬레이션으로 매치 끝까지 돌린다).

**로비 UI (C2)**

- 패드 Attribute는 클라이언트에서 `UI.PadSigns.PadInfo`로 읽는다. 위에 섰는지의 높이 기준 8은 서버 `PadLogic.MAX_HEIGHT`와 같게 둔다.
- `Leave`를 보낸 사람은 패드에서 내려올 때까지 대기자가 아니다. 클라이언트도 그때까지 대기 띠를 숨긴다. "더 기다리기"는 서버에 보내지 않고 물음만 숨긴다.
- `State = "Busy"`의 화면 문구는 "자리 나는 중"이다.
- `Shop.open()`은 매치 중에는 아무 일도 하지 않고, 창은 매치가 시작되면 닫힌다. 닫기는 X 버튼과 게임패드 B다.
- "오늘의 상점"은 `source == "Coins"`인 것 중 종류마다 하나를 UTC 날짜로 고른다.
- 패드 표지는 `Sign` 위치에서 위로 자란다. 크기는 `PadSigns`의 `LOOK` 표에 있다 (1v1·2v2·봇 7×3.4스터드, 연습 4.8×2.4). 연습 표지는 카메라에서 20스터드보다 멀면 제목 한 줄(높이 1.25)만 보인다. 스폰에서 볼 때 뒤에 선 1v1 표지와 겹치지 않게 하려는 것이다. 내가 선 패드의 표지는 나에게만 숨긴다. 띠 색은 비었으면 흰색, 대기와 시작은 초록, `Busy`는 회색이다.
- 게임패드: 봇과 하기는 십자키 위, 취소는 십자키 아래.
- 로비 HUD는 Player Attribute `Coins`, 레벨, 경험치만 읽는다 (M4에서 값이 들어온다). 구매 창을 띄우는 코드는 없다.
- 키오스크 `ProximityPrompt`는 `UI.Prompts`가 그린다 (16.3).

**액션감 (F)**

- 흔들림과 밀림은 기울기(roll)와 시선 방향 앞뒤 이동만 쓴다. 화면 가운데 광선이 그대로라 조준이 바뀌지 않는다. 옆 이동이나 좌우·상하 회전을 더하지 않는다.
- `Camera.shakeScale`(0~1)이 모든 흔들림과 밀림의 배율이다. 설정창은 이 값만 바꾼다.
- 멈칫은 `DiscView`가 그리는 원반에만 건다. 내게서 35스터드 안의 상대 공격에는 걸지 않는다.
- `Audio.play(name, position?, pitch?, gain?)`: 같은 소리는 0.035초(`Miss`, `Dash`는 0.2초) 안에 겹치지 않고 큰 쪽이 남는다.
- 꾸미기 등급(`rarity`)은 조각 입자의 수와 KO 두 번째 터짐(희귀 이상)만 바꾼다. 판정, 흔들림, 멈칫, 이펙트의 기준 크기는 등급과 상관없다.
- `Result`에서 `Winner`가 0이 아니면 `Camera.showcaseSlot` 자리의 원반이 승자 머리 위를 돌고, 그 사람의 KO 이펙트가 두 번 터진다.
- `Effects`가 `Camera`를 `require`한다. `Camera`에서 `Effects`를 부르면 순환이 된다.
- M4 스킨 표에서 `body` 색을 팀 색(파랑, 주황)이나 경고색에 가깝게 잡지 않는다 (조각 입자가 헷갈린다).
- 순간별 값과 참고한 글은 `docs/research-dev/feel-notes.md`에 있다.

## 15. M4 약속 (저장, 보상, 과제, 상점, 리더보드)

2026-12-30. `PLAN.md` 5.4, 6.3의 M4 줄, 7.3, 8절을 옮긴 것이다. 만들기 전에 각 파트는 8.3(사고 싶어지는 지점), 8.4(재화 흐름), 8.5(처음부터 잡아 두는 구조)에서 자기 자리를 먼저 본다. 구매 유도 팝업은 없다. 상품(게임패스, 개발자 상품)은 사용자가 만들고, 그 전에는 id가 0이라 "준비 중"으로 보인다.

### 15.1 파트와 경로

첫 묶음 (동시에):

| 파트 | 경로 (다른 파트는 건드리지 않는다) |
|---|---|
| D 저장·보상·과제 | `Server.Services.DataService`, `Profile`, `RewardService`, `RewardRules`, `QuestService`, `QuestRules`, 테스트 `ServerStorage.Tests.DataTests` |
| P 상점·상품·리더보드·분석 | `Server.Services.ShopService`, `ShopRules`, `ProductService`, `LeaderboardService`, `Analytics`, 테스트 `ServerStorage.Tests.ShopTests` |
| V 꾸미기 외형 | `Shared.Defs.Cosmetics`의 항목, `Client.Controllers.DiscView.DiscPatterns`, `DiscView.TrailStyles`, `Effects.KoStyles`, `Client.UI.Kit.Cards`의 그림 함수(`newDiscView`, `newKoPicture`, `newTrailPicture`), 테스트 `ServerStorage.Tests.CosmeticsTests` |
| 리드 | `Shared.Config`, `Shared.Defs.Products`, `Shared.Remotes`, `Server.Main`, `Server.Services.DebugService`, `MatchHooks`의 받아치기 훅 |

둘째 묶음: U 클라이언트 UI (`Client.UI.Shop`, 새 `UI.Quests`, `UI.LobbyHud`, `UI.Boards`, `UI.MatchResult`).

`Server.Services.EquipService`는 그대로 두고 P가 부른다 (낀 꾸미기 Attribute를 쓰는 곳은 여전히 여기 하나다).

### 15.2 저장 데이터 `Profile` (D)

```lua
{
	version = 1,
	coins = 0,
	xp = 0, -- total
	wins = 0,
	losses = 0,
	matches = 0,
	streak = 0,
	bestStreak = 0,
	owned = {}, -- [cosmeticId] = true, bought with coins only
	equip = { Disc = "disc_default", Trail = "trail_default", KO = "ko_default" },
	quests = {
		starter = {}, -- [questId] = { progress = 0, claimed = false }
		daily = { day = 0, list = {} }, -- list of { id, progress, claimed }
	},
	botDay = { day = 0, matches = 0 }, -- bot matches played on that UTC day
	receipts = {}, -- last 50 PurchaseIds that were granted
	stats = { parries = 0, bounceHits = 0, roundWins = 0 },
	settings = {},
	firstSeen = 0,
	lastSeen = 0,
}
```

- DataStore 이름 `DD_Profile_v1`, 키 `"p_" .. UserId`. `UpdateAsync`, 재시도(지수 대기), 세션 잠금, 60초 자동 저장, 나갈 때 저장, `BindToClose`, `version`으로 옮겨 적기.
- API를 못 쓰면(Studio에서 API 접근이 꺼진 경우) 메모리 표로 돌고 콘솔에 `[DD] data: memory fallback`을 한 번 찍는다. 이때도 나머지는 똑같이 돈다.
- 불러오기에 실패하면(잠금, 오류) 그 사람은 기본값으로 놀되 저장하지 않는다 (`DataReady`는 false로 남고, 콘솔에 이유를 찍는다). 남의 데이터를 덮어쓰지 않으려는 것이다.
- `DataService` API (서버 전용):
  - `DataService.start()`
  - `DataService.get(player): Profile?` — 불러오기 전에는 nil. 돌려받은 표를 고치지 않는다.
  - `DataService.update(player, fn: (profile: Profile) -> ()): boolean` — 고치는 유일한 길. `fn`은 기다리지 않는다(yield 금지). 끝나면 Attribute를 다시 적고 `onChanged`를 부른다. 불러오기 전이면 false.
  - `DataService.onLoaded(fn: (player, profile) -> ())`, `DataService.onChanged(fn: (player, profile) -> ())` — 등록 해제 함수를 돌려준다. 이미 불러온 사람에게도 `onLoaded`를 한 번 부른다.
  - `DataService.save(player): boolean` — 지금 저장 (영수증 처리용. 기다린다).
- D가 적는 Player Attribute: `DataReady`(boolean), `Coins`, `Level`, `Xp`(이 레벨 안의 경험치), `XpToNext`, `Streak`, `Wins`, `Quests`(JSON 문자열, 15.5).

### 15.3 보상 (D)

- 코인이 들어오는 길은 `RewardService.grant(player, reason, base): number` 하나다. 돌려주는 값은 실제로 준 코인. `reason`: `"Match"`, `"Quest"`, `"LevelUp"`, `"Purchase"`, `"Debug"`.
- 배수는 `RewardService.setMultiplier(name, fn: (player, reason) -> number)`로 건다 (P가 코인 2배와 VIP를 건다). 여러 개면 곱한다. `"Purchase"`와 `"Debug"`에는 배수가 걸리지 않는다.
- 코인이 나가는 길은 `RewardService.spend(player, amount, sink): boolean` 하나다 (모자라면 false, 아무것도 안 바뀜).
- 들어오고 나갈 때마다 `Analytics.economy(player, "Source" | "Sink", amount, balance, reason, sku?)`를 부른다.
- 값은 `Config.Reward`에 있다 (리드). 매치 한 판의 줄 (`MatchResult.lines`, 14.6):

| 줄 id | count | coins |
|---|---|---|
| `RoundWins` | 내 팀이 이긴 라운드 수 | count × `RoundWin`(3) |
| `Played` | 1 | `Played`(5) |
| `Win` | 이겼으면 1 | `Win`(15) |
| `Streak` | 이긴 뒤의 연승 수 | 이겼고 연승 2 이상이면 min(`StreakMax`(25), `StreakStep`(5) × (연승 − 1)) |
| `Double` | 코인 2배가 걸렸으면 1 | 배수로 더 받은 코인 |

- 봇전(`isBotMatch`)은 `Double`을 뺀 각 줄에 `BotFactor`(0.5)를 곱해 내림한다. 그날(UTC) 봇전이 `BotDailyFull`(10)판을 넘으면 `BotOverFactor`(0.25)다.
- 취소된 매치(`cancelled`)와 떠난 사람(`gone`)은 보상이 없다. 기권승(`forfeit`)은 이긴 쪽이 정상 보상을 받는다.
- 연승: 이기면 +1, 지면 0. 무승부와 취소는 그대로. 매치 도중에 나가면 진 것으로 친다.
- 경험치: 참가 `XpPlayed`(20), 승리 +`XpWin`(30), 이긴 라운드마다 `XpRoundWin`(5). 봇전은 절반. 레벨 n에서 n+1로 가는 데 `XpBase`(100) + `XpStep`(50) × (n − 1). 최고 `MaxLevel`(30). 레벨이 오를 때마다 `LevelUp`(50) 코인 (`reason = "LevelUp"`).
- `RewardService`가 `MatchService.setResultProvider`에 붙어 결과 창의 `lines`, `total`, `doubled`, `xp`를 채운다. 제공자 안에서 기다리지 않는다.
- 순수 계산은 `RewardRules`에 둔다 (`RewardRules.match(result, participant, state) -> Reward와 바뀔 값`, `RewardRules.level(xp) -> level, inLevel, toNext`). 로직 테스트 대상이다.

### 15.4 상점과 꾸미기 (P, V)

- 꾸미기 표 항목에 필드가 더해진다: `level`(`source == "Level"`일 때 풀리는 레벨), `pass`(`source == "Pass"`일 때 `Products`의 키).
- 목록 (V가 채운다. 시험용 3종은 없앤다): 코인·레벨로 얻는 24종과 패스 전용 4종.

| 등급 (`rarity`) | 가격 | 원반 | 궤적 | KO |
|---|---|---|---|---|
| `Common` | 150 | 4 | | |
| `Uncommon` | 400 | 3 | 2 | |
| `Rare` | 900 | 3 | 2 | 2 |
| `Epic` | 1,800 | 2 | 2 | 2 |
| `Legendary` | 3,500 | | | 2 |

- 이 가운데 4종은 레벨 보상이다 (`source = "Level"`, 가격 없음): 일반 원반 하나(레벨 3), 고급 궤적 하나(레벨 6), 고급 원반 하나(레벨 10), 희귀 원반 하나(레벨 15). 나머지 20종은 `source = "Coins"`이고 가격 합은 24,850이다.
- 패스 전용 (`source = "Pass"`, 가격 없음): `trail_vip`(`pass = "Vip"`), `disc_limited`, `trail_limited`, `ko_limited`(`pass = "LimitedBundle"`).
- 가졌는지는 `ShopRules.owns(item, profile, level, passes): boolean` 하나로 판단한다: 기본값은 늘 가짐, `Coins`는 `profile.owned[id]`, `Level`은 레벨이 `item.level` 이상, `Pass`는 그 패스를 가짐.
- P가 적는 Player Attribute: `Owned`(가진 꾸미기 id를 쉼표로 이은 문자열, 기본값 제외), `PassDoubleCoins`, `PassVip`, `PassLimitedBundle`(boolean). 낀 꾸미기는 불러온 뒤 `profile.equip`을 검사해 `EquipService.set`으로 적는다 (못 가진 것이면 기본값).
- 리모트 `ShopRequest` (클라이언트 → 서버): `("Buy", kind, id)`, `("Equip", kind, id)`, `("Prompt", productKey)`. 타입과 길이를 검사하고 0.3초 제한을 건다. 가격은 서버 표에서만 읽는다.
- 리모트 `ShopResult` (서버 → 그 클라이언트): `{ action, kind?, id?, key?, ok, reason? }`. `reason`: `"NotReady"`(데이터를 불러오기 전, 또는 상품 id가 0), `"Unknown"`, `"NotForSale"`, `"Owned"`, `"NotOwned"`, `"NotEnough"`, `"TooFast"`.
- 사면 코인이 `RewardService.spend(player, price, "Shop")`으로 나가고 `profile.owned[id] = true`가 된다. 산 것을 바로 끼지는 않는다.
- 로벅스 상품 (`Shared.Defs.Products`, 리드): `{ key, kind = "Pass" | "Product", id = 0, price, name, coins? }`. `ProductService.owns(player, key)`, `ProductService.prompt(player, key)`(id가 0이면 false, `"NotReady"`), 게임패스 구매 완료 신호, 개발자 상품 `ProcessReceipt`. 영수증은 `profile.receipts`에 `PurchaseId`를 남겨 두 번 주지 않고, 데이터를 불러오기 전이면 `NotProcessedYet`을 돌려준다. `rbx-process-receipt-misuse` 스킬의 점검 항목을 따른다. 구매 창은 클라이언트의 `"Prompt"` 요청이 왔을 때만 띄운다.
- 패스 효과: `DoubleCoins`는 `"Match"` 배수 2, `Vip`는 `"Quest"` 배수 1.5와 `trail_vip`, `LimitedBundle`은 한정 세 가지.

P가 만들면서 정해진 것 (2026-12-30, P 보고에서. 리드는 문법만 확인했고 테스트 전이다):

- `ShopResult`의 모양은 `{ action, ok, kind?, id?, key?, reason?, short? }`다. `short`는 `"NotEnough"`일 때 모자란 코인 수다 (상점이 코인 묶음을 한 줄로 보여 줄 때 쓴다).
- `Prompt`의 `ok = true`는 구매 창을 띄웠다는 뜻이다. 로벅스 구매가 실제로 지급되면 `{ action = "Purchased", key, ok = true }`가 따로 온다. 이미 가진 패스면 `"Owned"`.
- `Track`과 형식이 틀린 요청에는 답이 없다. `"TooFast"` 답도 0.3초에 한 번만 보낸다. `Track`은 속도 제한을 따로 센다.
- 못 가진 꾸미기를 낀 프로필을 불러오면 Attribute만 기본값이 되고 `profile.equip`은 그대로다 (패스 확인이 프로필보다 늦게 와서, 지우면 한정 꾸미기 선택이 접속할 때마다 날아간다).
- 영수증: 프로필을 불러오기 전이면 최대 60초 기다린 뒤 `NotProcessedYet`. 저장이 실패하면 2초, 5초 뒤 다시 저장한다. `ProcessReceipt`를 쓰는 곳은 `ProductService` 하나이고 `BindReceiptHandler`는 쓰지 않는다.
- 코인 묶음의 구매 창은 `DataReady`가 true일 때만 띄운다 (저장이 안 되는 사람에게 로벅스를 받지 않는다). 실제 서버에서 메모리 폴백이면 `DataService.save`가 false를 돌려줘 구매가 끝난 것으로 처리되지 않는다.
- `RewardService.grant(player, reason, base, sku?)`, `spend(player, amount, sink, sku?)`: `sku`는 꾸미기 id나 상품 키이고 `Analytics.economy`의 마지막 인자로 간다.
- 패스 배수 2와 1.5는 `ProductService`의 상수다.
- 상점 퍼널의 "한 세션"은 한 번의 접속이다. 첫 5분 퍼널의 "첫 구매"는 코인으로 꾸미기를 산 때만 센다. `"Debug"` 코인은 분석에 보내지 않는다.
- 리더보드: 저장된 상위 10명 위에 지금 서버 사람의 값을 겹쳐 5초마다 갱신한다. 0은 빼고, 이름을 못 읽으면 "플레이어". Studio에서 저장소 오류가 한 번 나면 그 세션 내내 서버 사람만 쓴다.
- `Analytics`와 `ShopRules`에는 `start()`가 없다. `Server.Main`의 순서는 15.7에 있다.
- 사용자가 상품을 만든 뒤에는 `Shared.Defs.Products`의 `id`에 넣는다. 게임패스는 패스 id다 (에셋 id가 아니다). Studio의 모의 구매는 id가 틀려도 성공한 것처럼 보인다.
- 콘솔 줄: `[DD] products: 0 of 6 have an id`, `[DD] shop: bought <id> for <가격>`, `[DD] products: receipt <키> granted`, `[DD] products: pass <키> bought`, `[DD] leaderboard: this server only (...)`, `[DD] analytics ...`.

V가 만들면서 정해진 것 (2026-12-30, V 보고에서. 리드는 문법만 확인했고 원반 무늬와 카드 그림만 스크린샷으로 봤다. 궤적과 KO 이펙트의 3D 모습은 아무도 못 봤다):

- `look` 필드: Disc `{ pattern, material, body, accent?, detail? }`, Trail `{ style, colors? (2색까지, 장식에만) }`, KO `{ style, colors? (4색까지) }`.
- 궤적의 심은 늘 팀 색이고 장식만 자기 색이다. 위험 상태(`Config.ThreatColor`)에서는 장식도 경고색으로 바뀐다 (일식 꼬리의 검은 알맹이만 남는다).
- 원반 무늬는 조각 8개 이하, 지름의 78% 안에서만 그린다. 겹치는 층은 높이를 0.04 이상 벌린다.
- KO 이펙트는 이미터 5개 이하, 입자 60개 이하, 수명 1.5초 이하. 큰 조각은 14스터드 이하 (빛기둥만 세로로 더 높다).
- 새 궤적이나 KO 모양을 더하면 `Client.UI.Kit.Cards.CosmeticArt`에도 같은 이름의 2D 그림을 더한다. 있는지 보는 함수: `DiscPatterns.has`, `TrailStyles.has`, `CosmeticArt.has(kind, style)`.
- 카드에 가격을 보일 때 `Kit.newCard(...).set(item, state, detail?)`의 `detail`은 `nil`로 둔다 (빈 글자를 넘기면 가격 숫자가 빈다).
- 레벨 보상: `disc_stripe` 3, `trail_spark` 6, `disc_paw` 10, `disc_bolt` 15. 패스 전용: `trail_vip`(영웅), `disc_limited`, `trail_limited`, `ko_limited`(전설, "일식" 한 벌).
- 봇은 기본값이 아닌 꾸미기를 무작위로 입으니(14.14) 패스 전용도 입는다. 리드가 그대로 두기로 했다: 아직 못 사는 것도 싸우면서 눈에 띄는 쪽이 낫다.

### 15.5 과제 (D)

- 초보 과제 (한 번, 각 50): `starter_parry`(연습장에서 받아치기 3번), `starter_match`(매치 한 판 끝내기), `starter_win`(매치 한 판 이기기).
- 일일 과제 (UTC 날짜마다 6개 중 3개를 날짜로 골라 모두에게 같다, 각 50): `daily_parry`(받아치기 10번), `daily_bounce`(튕겨서 맞히기 3번), `daily_win`(3판 이기기), `daily_play`(5판 하기), `daily_rounds`(라운드 10번 이기기), `daily_practice`(연습장에서 5번 맞히기).
- 진행은 서버 훅에서만 센다: `MatchService.onMatchEnded`, `onRoundEnded`(참가자의 `koBySlot`, `koBounces`), `onPracticeEvent`, `onParry`. 취소된 매치는 세지 않는다.
- `MatchService.onParry(fn)` (리드가 더함): 받아치기가 성공할 때마다 `{ matchName, mode, slot, player? }`. 연습에서도 온다 (연습의 받아치기는 `onPracticeEvent`의 `"Parry"`와 같은 일이니 한쪽으로만 센다).
- 받기: 리모트 `QuestRequest` `("Claim", questId)`. 다 찼고 아직 안 받았으면 `RewardService.grant(player, "Quest", 50)`. 0.3초 제한.
- Player Attribute `Quests`: `{"starter":[{"id":"starter_parry","progress":1,"goal":3,"claimed":false},...],"daily":[...],"day":20000}`을 JSON으로 적은 문자열. 과제 이름과 설명은 `QuestRules.DEFS`에 있고 클라이언트가 같은 모듈을 읽지 못하니(서버 폴더) 글자는 `Shared.Defs.Quests`에 둔다 (D가 만든다: `id`, `name`, `goal`, `reward`).

D가 만들면서 정해진 것 (2026-12-30, D 보고에서. 리드는 문법만 확인했고 테스트 전이다):

- 저장 값은 `{ data = Profile, lock = { id, at } }`다. 잠금 id는 접속마다 다르고 180초가 지나면 낡은 것으로 본다. 잠겨 있으면 5초 간격으로 7번 시도한다.
- 불러오기에 실패한 사람은 `get`이 nil이고 `update`가 false라 코인과 과제가 쌓이지 않는다. 30초마다 다시 불러오고 성공하면 `onLoaded`가 온다. 저장된 버전이 서버보다 새것이거나 모양이 깨졌으면 불러오지도 덮어쓰지도 않는다.
- `get`이 주는 표는 얼려 있다. `update`는 사본을 고친 뒤 바꿔 끼우므로 `fn`이 오류를 내면 아무것도 안 바뀐다. `update` 안에서 `update`를 부르면 거절한다.
- `DataService.onReleasing(fn(player, isClosing))`은 마지막 저장 직전에 불린다. `DataService.start(store?)`에 가짜 저장소를 넣을 수 있다 (테스트용).
- `Profile`에 `onboarding`(`[단계 이름] = true`) 필드가 있다. `owned`의 모르는 id는 지우지 않는다. `equip`은 카탈로그에 없는 id만 기본값으로 바꾼다.
- 메모리 폴백은 Studio에서만 켜진다. 실제 서버에서는 폴백이 없어 저장에 실패하면 `save`가 false다.
- `Double` 줄은 늘 보내고 배수가 없으면 `count = 0, coins = 0`이다. 레벨 업 코인은 결과 창의 `total`에 들어가지 않는다. 최고 레벨에서는 `inLevel == toNext`다.
- 매치 도중에 게임을 나간 사람은 나가는 순간 진 것으로 센다. 서버 종료로 나가면 세지 않는다.
- 과제 정의는 `Shared.Defs.Quests`의 `STARTER`, `DAILY`, `get(id)`이고 필드는 `id`, `group`, `name`, `desc`, `goal`, `reward`다 (`QuestRules.DEFS`는 없다). 일일 과제는 20가지 조합을 날짜로 돌린다. `daily_bounce`는 결투만, `daily_parry`는 연습도 센다. 다 찼어도 받지 않은 일일 과제는 날짜가 바뀌면 사라진다.
- 받기 요청에는 답 리모트가 없다. Attribute `Quests`가 바뀌는 것으로 안다. 클라이언트는 다 찬 과제를 보면 스스로 받기를 보낸다 (목업의 과제 칸은 보기만 하는 칸이다).
- 첫 5분 퍼널 2, 3, 4는 `FirstMatchStart`, `FirstMatchEnd`, `FirstQuestClaim`이다.
- 삭제 요청(RTBF) 자동 처리는 사용자가 Creator Hub에서 키 틀 `p_{UserId}`를 등록해야 돈다 (공개할 때의 일).
- 콘솔 줄: `[DD] data: memory fallback`, `[DD] data: p_… loaded, <코인> coins, <판> matches`, `[DD] <매치> reward slot<N>: +<코인> coins, +<경험치> xp, level <N>, streak <N>`, `[DD] quest <id> claimed: +<코인> coins`, `… quit: counted as a loss`, `saved and released`.

### 15.6 리더보드와 분석 (P)

- `LeaderboardService`: `OrderedDataStore` 두 개 (`DD_Wins_v1`, `DD_BestStreak_v1`). 값이 바뀐 사람만 모아 60초마다 적고, 상위 10명을 120초마다 읽는다. API를 못 쓰면 지금 서버에 있는 사람으로 채운다.
- 결과는 `ReplicatedStorage.Leaderboards`(Folder, P가 만든다)의 Attribute `Wins`, `BestStreak`에 JSON 문자열 `[{"name":"...","value":12},...]`로 적는다. 이름은 `DisplayName`이다.
- `Analytics` 모듈 (`rbx-instrument-analytics` 스킬을 따른다): `Analytics.economy(player, flow, amount, balance, reason, sku?)`, `Analytics.funnel(player, funnel, step, name)`, `Analytics.onboarding(player, step, name)`, `Analytics.custom(player, name, value?)`. 전부 `pcall`로 감싸고 실패해도 게임이 멈추지 않는다.
- 찍는 것: 코인 들어옴과 나감(전부), 상점 퍼널(창 열기 1 → 꾸미기 고르기 2 → 구매 3. 1과 2는 클라이언트가 `ShopRequest`의 `("Track", step)`으로 알린다. 한 세션에 단계마다 한 번), 첫 5분 퍼널(접속 1 → 첫 매치 시작 2 → 첫 매치 끝 3 → 첫 과제 받기 4 → 첫 구매 5).

### 15.7 `Config`와 디버그 훅 (리드)

- `Config.Reward = { RoundWin = 3, Played = 5, Win = 15, StreakStep = 5, StreakMax = 25, LevelUp = 50, BotFactor = 0.5, BotDailyFull = 10, BotOverFactor = 0.25, XpPlayed = 20, XpWin = 30, XpRoundWin = 5, XpBase = 100, XpStep = 50, MaxLevel = 30, QuestCoins = 50 }`
- 디버그 훅 (Studio에서만): `GiveCoins(userId, amount)`(`reason = "Debug"`), `Profile(userId)`(지금 값을 글자로), `ResetProfile(userId)`, `SetLevel(userId, level)`.

리드가 정한 것 (2026-12-30):

- `Server.Main`의 순서: `EquipService` → `BotService` → `BotAnimator` → `MatchService` → (`RewardService` → `QuestService` → `ProductService` → `ShopService` → `LeaderboardService` → `DataService`) → `DuelPadService` → `DebugService`. 괄호 안의 M4 서비스는 하나씩 `pcall`로 시작한다: 하나가 깨져도 `[DD] server <이름> failed to start: …`만 찍고 싸움은 그대로 돈다. 듣는 쪽을 먼저 다 붙이고 저장을 마지막에 켠다.
- 보상 값: 라운드 승 4 → 3, 매치 승 20 → 15. D의 계산에서 처음 값은 일일 과제와 레벨 업 코인까지 넣으면 약 32시간이라 목표(약 50시간)보다 빨랐다. 바꾼 값은 한 판 3분에 약 39시간, 4분에 약 47시간이다 (어림값. 실제 주기는 테스트 단계에서 잰다).
- 디버그 훅의 M4 op는 서비스를 쓸 때 찾아 쓴다 (서비스가 없어도 훅은 돈다). `Profile(userId)`는 JSON 글자를 돌려준다.
- `Client.Main`에 `UI.Quests`를 있으면 시작하는 모듈로 더했다.
- 과제 이름은 할 일을 그대로 적는다 ("받아치기 10번", "결투 3판 이기기"). 과제 칸에는 이름만 들어가서, 멋 부린 이름으로는 뭘 해야 할지 모른다 (U2가 짚었다).
- 다 찬 과제는 나갈 때 서버가 대신 받아 준다 (`QuestService`가 `DataService.onReleasing`에서). 클라이언트는 로비에서만 받기를 보내는데, 매치에서 바로 나가면 일일 과제가 다음 날 사라지기 때문이다.
- 코인 묶음 세 칸에 한 줄 설명을 넣었다 ("고급 꾸미기 하나 값" 같은 식. 꾸미기 값으로 견준다).

U1(상점 창)이 만들면서 정해진 것 (2026-12-30, U1 보고에서. 리드는 문법만 확인했고 테스트 전이다):

- 상점 창은 `Client.UI.Shop`과 자식 넷(`Model`, `View`, `Catalog`, `Detail`)이다 (패스와 코인 묶음은 23절의 따로 된 창). 화면의 상태는 Player Attribute에서만 읽는다 (`Shop.Model`). `ShopResult`는 토스트와 버튼 잠금 풀기에만 쓴다.
- 코인으로 산 것이 없고 전부 기본값을 낀 사람에게는 살 수 있는 첫 코인 원반(150코인)을 고른 채로 열린다. 그 밖에는 낀 것을 고르고, 기본값이 아닌 것을 낀 첫 탭(원반, 궤적, KO 순)으로 열린다.
- 클라이언트는 `Buy`/`Equip`/`Prompt`를 0.35초보다 자주 보내지 않는다. 서버의 0.3초 제한을 늘리면 `Shop`의 `REQUEST_GAP`도 늘린다. 잠금은 Attribute가 바뀔 때까지 두고 길어도 1.5초면 푼다.
- `Products`에 패스를 더하면 Attribute 이름은 `Pass<키>`로 하고 `Shop.Model.ATTRIBUTES`에도 넣는다.
- 코인 묶음 줄은 PC에서 코인이 모자랄 때만 나오고, 묶음 id가 전부 0이면 눌러지지 않는 "코인 묶음 · 준비 중"이다.
- 같은 등급 안의 카드 순서는 코인, 레벨, 패스다. 로벅스 상품은 23절. 못 사는 것도 숨기지 않고 얻는 길을 적는다.
- `Track 2`는 창을 열 때마다 한 번이다. 로벅스 구매가 창을 닫은 뒤 끝나면 매치 중이 아닐 때만 토스트를 띄운다.

U2(과제 칸, 전광판, 결과 창, 로비 HUD)가 만들면서 정해진 것 (2026-12-30, U2 보고에서. 리드는 문법만 확인했고 테스트 전이다):

- 과제 칸은 `Client.UI.Quests`다. 받기는 로비에 있을 때만 0.5초 간격으로 하나씩 보내고, 같은 id는 `Quests` Attribute가 바뀌기 전까지 다시 보내지 않는다. 처음 읽은 `claimed`는 기준값이라 토스트가 없다.
- 남은 초보 과제를 늘 맨 위에 둔다 (셋을 다 하면 150코인, 일반 원반 하나 값). 초보 과제는 받는 대로 줄이 사라지고, 받은 일일 과제는 흐린 "완료"로 남는다.
- 토스트는 화면 위쪽(봇 물음 띠 바로 밑)에 뜨고 여러 개면 2.2초 간격이다. 폰은 채팅을 열면 과제 칸을 숨기고, PC와 태블릿은 채팅 창 아래로 민다.
- 결과 창의 `Double` 줄은 `doubled`가 false면 흐린 "+total"(0이면 "–")이고 누를 수 없다. 레벨이 오르면 "레벨 업! 코인 +50"이 뜬다 (둘 이상 오르면 50 × 오른 수).
- `Boards.buildLeaderboard(parent, screen)`은 `{ gui, draw(key, raw) }`를 돌려준다 (전에는 `SurfaceGui`). "승리 수"와 "최고 연승" 두 열에 5줄씩이고 빈 자리는 "아직 없음"이다 (20.5). 오늘의 상점 전광판에는 실제 코인 가격이 나온다.
- 접속 10초 뒤에도 `DataReady`가 true가 아니면 로비 HUD에 "저장 연결 안 됨"이 뜬다. 코인이 늘면 숫자가 1.15배로 튄다 (매치 중에 늘었으면 로비에 돌아온 순간).

### 15.8 M4 완료 기준 (`PLAN.md` 6.3)

사용자가 2026-12-30에 테스트를 개발이 다 끝난 뒤로 미루라고 했다. 아래 기준은 그대로이지만 M4를 만드는 동안에는 문법 검사까지만 하고, 로직 테스트와 플레이 확인은 `docs/TESTPLAN.md`에 적어 두었다가 테스트 단계에서 한다. 그 전까지 M4의 상태는 "만들었음, 테스트 전"이다.

1. 보상 계산과 구매 검증의 로직 테스트 통과
2. 저장했다가 다시 들어와 값이 유지됨 (Studio에서는 메모리 폴백으로: 프로필을 내렸다 다시 올리는 테스트)
3. 구매 리모트가 id만 받고 가격은 서버 표에서 읽음
4. 코인이 들어오는 길이 `grant` 하나뿐이고 배수 훅이 로직 테스트로 확인됨
5. 상품 id가 0이면 버튼이 "준비 중"이고, id를 넣으면 코드를 고치지 않고 구매 창이 뜬다
6. 15.3의 벌이와 15.4의 가격으로 "첫 접속에 하나, 전부 모으는 데 약 50시간"이 계산으로 맞는다 (테스트에 계산을 넣는다)
7. 재화와 상점 퍼널 분석 이벤트가 찍힌다

## 16. M5 마감 (2026-12-30)

사용자가 테스트를 개발 뒤로 미루라고 해서, `PLAN.md` 6.3의 M5 기준 가운데 코드 점검, 성능 점검, 영수증 점검, 사용자 5분 플레이는 테스트 단계의 일이다 (`docs/TESTPLAN.md`). M5에서 만드는 것은 아래 셋이다. 만드는 동안에는 문법 검사와 고친 곳 다시 읽기만 한다.

### 16.1 파트와 파일

| 파트 | 하는 일 | 고치거나 만드는 스크립트 |
|---|---|---|
| S (에이전트) | 설정 창, 로비 HUD의 설정 버튼, 소리 크기, 설정 저장 | `Client.UI.Settings`(새로), `Client.UI.LobbyHud`, `Client.Controllers.Audio`, `Server.Services.SettingsService`(새로), `Shared.Defs.Settings`(새로) |
| C (에이전트) | 섞인 팀 매치의 봇 색, 승자 화면 카메라가 캐릭터를 피하기, 키오스크 프롬프트 모양 | `Client.Controllers.Camera`, `Client.Controllers.BotColors`(새로), `Client.UI.Prompts`(새로), `Client.UI.Shop`의 프롬프트 만드는 곳 몇 줄 |
| Q (리드) | 초보 과제 넷째 줄 "상점에서 꾸미기 하나 사기", 과제 칸의 코인 표시를 실제 지급액에 맞추기 | `Shared.Defs.Quests`, `Server.Services.QuestRules`, `QuestService`, `ShopService`, `Client.UI.Quests` |

`Shared.Remotes`, `Shared.Config`, `Server.Main`, `Client.Main`은 리드만 고친다. 다른 파트의 파일은 읽기만 한다.

### 16.2 설정 (S)

- 설정 정의는 `Shared.Defs.Settings` 한 곳에 둔다: 키, 고를 수 있는 값, 기본값. 서버와 클라이언트가 같이 읽는다.
- 넣을 설정: 화면 흔들림(`Shake`: 0, 0.5, 1. 기본 1. `Camera.shakeScale`에 그대로 넣는다), 효과음 크기(`Sound`: 0, 0.25, 0.5, 0.75, 1. 기본 1. `Audio`의 배율 하나). 조준 감도는 `Input`에 속도 배율로 쓸 값이 이미 있을 때만 넣는다.
- 리모트는 `Shared.Remotes.SettingsRequest`(RemoteEvent) 하나다: `FireServer("Set", key, value)`. 서버는 키와 값을 정의 표로 확인하고(표에 없는 값은 버린다), 요청 간격을 제한하고, `DataService.update`로 `profile.settings[key]`에 넣는다. 답 리모트는 없다.
- 서버는 Player Attribute `Settings`(JSON 글자, `profile.settings` 그대로)를 불러왔을 때와 바뀔 때 쓴다. 클라이언트는 고르는 즉시 자기 화면에 적용하고 서버에 보낸다. 접속했을 때는 `Settings` Attribute가 오면 적용한다. `DataReady`가 false면 그 접속 동안만 적용된다.
- 창에는 설정 말고 조작 안내(지금 쓰는 기기의 던지기, 받아치기, 대시)와 친구 초대 버튼이 들어간다 (목업 s4의 메모). 구매로 이끄는 것은 넣지 않는다.
- 설정 버튼은 로비 HUD 윗줄의 상점 버튼 오른쪽이다 (톱니 아이콘, 글자 없음). 창은 로비에서만 열리고 매치가 시작되면 닫힌다. 상점 창과 동시에 열리지 않는다.
- 공개 함수: `Settings.start()`, `Settings.open()`, `Settings.close()`, `Settings.isOpen()`.

S가 만들면서 정해진 것 (2026-12-30, S 보고에서. 리드는 문법만 확인했고 테스트 전이다):

- 스크립트: `Shared.Defs.Settings`(`LIST`, `isValid(key, value)`), `Server.Services.SettingsService`, `Client.UI.Settings`와 자식 `View`. `LobbyHud`가 `Settings`를 `require`한다 (`Shop`과 같은 관계).
- 조준 감도는 넣지 않았다. `Input`에 속도 배율로 쓸 값이 없다. 목업 메모의 리더보드도 넣지 않았다 (로비에 순위 전광판이 있다).
- `Audio.volumeScale`(0~1)이 게임 효과음 전체의 배율이다. 다음 소리부터 적용되고 설정 창만 바꾼다. Roblox 기본 캐릭터 소리(발소리)에는 걸리지 않는다.
- 서버의 간격 제한은 0.2초다. 클라이언트는 0.4초 간격으로 설정마다 마지막 값만 보낸다.
- `DataReady`가 true가 되기 전에 고른 값은 true가 된 뒤에 보낸다. 그 접속에서 고른 값은 `Settings` Attribute보다 우선한다.
- 친구 초대 버튼은 창 머리줄에 있고 `SocialService:CanSendGameInviteAsync`가 true일 때만 보인다. 누르면 `PromptGameInvite`를 부른다.
- 키오스크로 상점이 열리면 설정 창이 0.1초 안에 스스로 닫힌다. 효과음 크기를 고르면 그 크기로 소리가 한 번 난다. 터치의 조작 안내만 고정 문구다.

### 16.3 매치 화면 다듬기 (C)

- 봇 색: 서버는 사람이 모두 한 팀일 때만 봇의 `Accent`를 칠한다 (14절). 양 팀에 사람이 있는 매치에서는 클라이언트가 자기 화면에서만 칠한다: 내 팀 봇은 `Config.TeamColorMine`, 상대 팀 봇은 `Config.TeamColorEnemy`. 관전 중이거나 팀을 모르면 건드리지 않는다.
- 승자 화면: 카메라 자리를 고를 때 벽뿐 아니라 다른 캐릭터(봇 포함)가 승자를 가리는지도 본다. 가리지 않는 자리가 없으면 가리는 캐릭터를 그 화면 동안 내 화면에서만 투명하게 한다. 캐릭터를 옮기지 않는다 (서버 권한).
- 키오스크 프롬프트: `ProximityPrompt.Style`을 `Custom`으로 하고 `Client.UI.Prompts`가 UI 키트 모양으로 그린다 (키 그림과 "상점 열기"). 키보드, 게임패드, 터치에서 모두 눌린다. 다른 프롬프트가 생겨도 같은 모양으로 그린다.

C가 만들면서 정해진 것 (2026-12-30, C 보고에서. 리드는 문법만 확인했고 테스트 전이다. 실행 화면은 아무도 못 봤다):

- `Controllers.BotColors`(`start()`, `colorFor(myTeam, botTeam)`)는 내 매치에 있는 봇의 `Accent`를 내 팀 기준으로 맞춘다. 0.25초마다 보고 색이 다를 때만 쓴다. 서버가 칠한 매치는 색이 이미 같아서 쓰는 것이 없다. 팀을 모르면 건드리지 않는다.
- 승자 화면의 자리 고르기: ① 벽도 캐릭터도 안 가리는 자리(정면부터) ② 캐릭터가 안 가리고 거리가 60%보다 넓게 남는 자리 ③ 없으면 가장 넓은 자리를 잡고 가리는 캐릭터를 투명하게. 가림은 레이캐스트가 아니라 몸을 상자로 본 계산이고, 승자 상자에는 머리 위 원반의 높이도 들어간다. `Camera.showcase`의 시그니처는 그대로다.
- 승자를 가리는 캐릭터는 `Result` 동안 내 화면에서만 투명하다 (`LocalTransparencyModifier`, 0.6초에 걸쳐). `Phase`가 `Result`가 아니거나 매치가 없으면 되돌린다. `Camera.isSlotHidden(slot)`이 true면 그 자리의 캐릭터에 붙는 것도 그리지 않는다: `DiscView`가 손에 든 원반을 숨긴다 (리드가 넣었다).
- `ProximityPrompt`는 `Style = Custom`으로 만들고 글은 `ObjectText`와 `ActionText`에 넣는다 (한 줄로 이어 "상점 열기"). 그리는 것은 `UI.Prompts`뿐이다. `Client.Main`에서 `Prompts`를 `Shop`보다 앞에 둔다. 길게 누르는 프롬프트는 아래에 막대가 찬다. 터치는 판을 누르면 눌린다.
- 설정 창이 열린 채 키오스크에서 E를 누르면 상점이 열리고 설정 창은 스스로 닫힌다 (16.2).

### 16.4 초보 과제와 과제 코인 표시 (Q)

- 초보 과제에 넷째 줄 `starter_shop`("상점에서 꾸미기 하나 사기", 1번, 50코인)을 더한다. 코인으로 꾸미기를 하나 사면 찬다. 앞의 셋으로 150코인이 모이고 그 값이 일반 원반 하나다 (`PLAN.md` 8.3의 8번).
- 이미 저장된 프로필에는 그 줄이 진행 0으로 생긴다.
- 과제 칸과 토스트의 코인은 배수(VIP 1.5배)를 곱한 실제 지급액을 보여 준다.

리드가 만들면서 정해진 것 (2026-12-30. 문법만 확인했고 테스트 전이다):

- `ShopService.onBought(fn(player, item))`: 코인으로 꾸미기를 산 뒤에 불린다 (로벅스 구매에는 안 불린다). `QuestService`가 시작할 때 `pcall` 안에서 붙는다. 상점 모듈이 깨져도 과제는 돈다.
- `RewardService.preview(player, reason, base)`: 지금 주면 얼마가 나가는지만 계산한다 (주지 않는다).
- `Quests` Attribute의 각 줄에 `reward`(실제 지급액)가 들어간다. 클라이언트는 그 값이 있으면 그 값을, 없으면 정의 표의 값을 보여 준다. 이번 접속에서 패스를 샀으면 프로필이 다음에 바뀔 때부터 새 값이 보인다.
- 초보 과제가 넷이 되어 PC 과제 칸(최대 여섯 줄)에는 처음에 초보 4줄과 일일 2줄이 보인다. 초보 과제를 하나 받으면 일일 셋이 다 보인다.

## 17. 테스트 단계에서 바뀐 것 (2026-12-30)

M4와 M5를 다 만든 뒤 처음으로 띄워 보고, 로직 테스트와 코드 점검을 돌려서 나온 것이다. 위 절과 다른 곳은 이 절이 맞다.

### 17.1 긴 글은 Attribute가 아니라 StringValue (`Shared.LongValue`)

- 이 플레이스(Server Authority)에서는 Attribute 문자열이 50자를 넘으면 `SetAttribute`가 오류를 낸다 (`Attribute string value exceeds 50 character limit`). 한 인스턴스의 Attribute는 64개까지, 이름도 50자까지다. Player, Workspace, ReplicatedStorage, ServerStorage 어디서나 같다.
- JSON이나 id 목록처럼 길어질 수 있는 글은 같은 이름의 StringValue 자식에 쓴다. `ReplicatedStorage.Shared.LongValue`:
  - `LongValue.set(parent, name, text)`: 서버가 쓴다. 없으면 만든다.
  - `LongValue.get(parent, name) -> string?`: 아직 없으면 nil.
  - `LongValue.observe(parent, name, fn(text?)) -> 끊는 함수`: 지금 값으로 한 번, 바뀔 때마다, 나중에 생길 때도 부른다.
- 옮긴 것:

  | 전 (Attribute) | 지금 (StringValue) | 쓰는 곳 | 읽는 곳 |
  |---|---|---|---|
  | Player `Quests` (15.2, 15.5) | `Player.Quests` | `QuestService` | `Client.UI.Quests` |
  | Player `Owned` (15.4) | `Player.Owned` | `ShopService` | `Client.UI.Shop.Model`, `Client.UI.Shop` |
  | `Leaderboards`의 `Wins`, `BestStreak` (15.6) | `ReplicatedStorage.Leaderboards.Wins`, `.BestStreak` | `LeaderboardService` | `Client.UI.Boards` |

- Player Attribute `Settings`(JSON)는 그대로 둔다. 키가 둘이라 가장 길어도 27자다. 설정을 더하면 50자를 넘는지 먼저 센다.
- 숫자와 불리언 Attribute(`Coins`, `Level`, `DataReady`, `Pass...`, `Equip...` 등)는 그대로다.

### 17.2 저장과 보상 (T1이 고쳤고 `DataTests`에 검사가 있다)

- Studio에서는 저장소 이름에 `_Studio`가 붙는다 (`DD_Profile_v1_Studio`). Studio에서 API 접근을 켜고 디버그 훅을 써도 라이브 프로필이 안 바뀐다.
- 나갈 때의 마지막 저장이 4번 실패하면 10, 20, 40초 뒤에 다시 4번씩 시도한다 (합쳐 약 100초). 그 사이 서버 종료가 시작되면 기다림을 끊고 바로 한 번 더 저장한다. 다른 서버가 잠금을 가져갔으면 쓰지 않는다.
- "나가면 패배"는 매치 폴더의 `Slot`을 보지 않는다. `RewardService`가 라운드가 시작될 때 참가자를 `seats[매치 이름][UserId]`에 적어 두고, 나갈 때 그 표를 본다. 2v2에서 캐릭터를 리셋한 뒤 나가도 패배가 남는다. 정산된 사람은 다시 세지 않는다.
- 내 팀이 이미 `Config.WinScore`에 닿은 뒤(마지막 점수 직후의 쉬는 시간)에 나가면 패배로 세지 않는다. 전적과 연승은 그대로이고 그 판의 보상은 없다.
- 콘솔 줄: `[DD] M1 <UserId> quit: counted as a loss` (전에는 `slot1`).
- VIP 패스가 확인되면 과제 칸의 지급액이 바로 다시 적힌다 (`ProductService.onPassesChanged`를 `QuestService`가 `pcall` 안에서 듣는다). 16.4의 "프로필이 다음에 바뀔 때부터"는 이제 틀리다.
- 못 고친 것: 서버가 닫힐 때 `PlayerRemoving`이 `BindToClose`보다 먼저 오면 매치 중이던 사람이 패배로 기록될 수 있다.

### 17.3 클라이언트 (리드가 고쳤다)

- `LobbyHud`는 `Settings`와 `Shop`을 `pcall`로 읽는다. 하나가 깨져도 코인·레벨 줄, 대기 취소, 봇 채우기는 뜬다.
- `Kit`은 `Cards`(상점 카드)를 `pcall`로 읽는다. 깨져도 `Hud`, `TouchButtons`, `MatchResult`는 뜬다.
- 과제 받기 요청은 3초 안에 과제 목록이 안 바뀌면 다시 보낸다. 설정 요청은 2초 뒤 `Settings` Attribute에 값이 없으면 다시 보낸다 (두 번까지).
- 로비의 코인 숫자는 `DataReady`가 true가 된 뒤의 값을 기준으로 잡는다. 접속할 때 0에서 잔액으로 바뀌는 것은 번 것으로 치지 않는다.
- 안 고친 것: `DiscView`와 `Effects`는 꾸미기 모양 모듈(`TrailStyles`, `KoStyles`, `DiscPatterns`)을 그대로 `require`한다. 그 모듈이 깨지면 원반이 안 그려진다. 지금은 `CosmeticsTests`가 모양 모듈을 돌려 보는 것으로 막는다.

### 17.4 상점, 상품, 리더보드, 설정 (T2가 고쳤고 `ShopTests`에 검사가 있다)

- 15.4 게임패스: 구매 창이 닫힐 때 오는 신호(`PromptGamePassPurchaseFinished`)는 클라이언트에서 시작되므로 믿지 않는다. 신호가 오면 `UserOwnsGamePassAsync`로 물어보고, 아니라고 나오면 1, 2, 4, 8, 15초 뒤에 다시 묻는다. 확인되면 콘솔에 `[DD] products: pass <키> bought`, 끝까지 아니면 `[DD] products: pass <키> reported as bought, but not owned`가 찍힌다. 같은 패스의 확인은 한 번에 하나만 돈다.
- 15.4 영수증: 저장한 뒤 프로필의 `receipts`에 그 `PurchaseId`가 없으면 `NotProcessedYet`으로 답한다 (두 저장 사이에 다른 서버가 잠금을 가져가 프로필을 새로 불러온 경우). 콘솔 줄은 `[DD] products: receipt <키> is not in the saved profile`.
- 15.4 나갈 때: 그 사람의 패스 표는 5초 뒤에 지운다. 나가면서 서버가 대신 받아 주는 과제 코인에 VIP 배수가 걸려야 해서다.
- 15.6 리더보드: 목록은 StringValue다 (17.1). Studio에서는 저장소 이름에 `_Studio`가 붙는다 (`DD_Wins_v1_Studio`, 연승 판도 같다). 서버가 닫힐 때 아직 못 적은 점수를 한 번 더 적는다 (`BindToClose`). 쓰기 예산이 없으면 콘솔에 `[DD] leaderboard: scores are waiting, no write budget (...)`가 한 번 찍히고 점수는 다음 번에 적힌다.
- 15.3 가진 것: `Owned`는 StringValue다 (17.1). 못 가진 것을 낀 프로필을 불러오면 Attribute `Equip...`만 기본값으로 보이고 `profile.equip`은 그대로 둔다. 패스 확인이 끝나면 그 꾸미기로 바뀐다.
- 16.2 설정: `Settings` JSON은 50자를 넘으면 안 된다. 지금은 가장 길어도 27자다.

### 17.5 프로필에 필드를 더할 때

`Profile.repair`는 모르는 최상위 필드를 지운다. 새 서버가 더한 필드를 옛 서버가 불러와 저장하면 그 필드가 사라진다. 그래서 필드를 더할 때는 `Profile.VERSION`을 올리고 `MIGRATIONS`에 옮기는 함수를 넣는다. 옛 서버는 자기보다 새 버전의 프로필을 불러오지도 덮어쓰지도 않는다 (15.1).

### 17.6 과제 칸 배경

`Client.UI.Quests`의 칸만 `BackgroundTransparency` 0.12를 쓴다 (다른 칸은 `Tokens.PANEL_TRANSPARENCY` 0.35). 로비에서 이 칸 바로 뒤에 패드 표지가 서 있어서 글자가 섞여 보였다.

### 17.7 승자 화면의 터치 조작

`Client.UI.MatchResult`가 `Result` 단계 동안 `GuiService.TouchControlsEnabled`를 끄고 닫을 때 다시 켠다. 그 단계에는 걷지 못하고, 이동 스틱이 승자 카드 밑에 깔렸다. 이 값을 쓰는 곳은 여기 하나다.

### 17.8 클라이언트는 InputContext와 InputAction을 만들지 않는다

- 연습장에서 X로 나가면 그 접속이 끝날 때까지 서버가 그 사람의 입력을 하나도 못 받았다 (2026-12-30 플레이에서 찾음. 서버 콘솔에 `Unknown action nil`이 초당 60줄). 클라이언트가 `PlayerGui`에 만든 `InputAction`을 서버가 모르기 때문으로 보고 네 곳(연습장 나가기, 패드 띠의 십자키, 상점과 설정의 B)을 모두 없앴다.
- UI 버튼을 대신 누르는 키는 `Client.Controllers.UiKeys.onPressed(keys, isOn, fn)`으로 받는다. 안에서 `UserInputService.InputBegan`을 쓴다. `isOn`이 참일 때만 부르고, 채팅에 친 글자와 Roblox 메뉴가 열려 있을 때는 거른다.
- 게임 액션은 전처럼 서버가 `GameplayContext`에 만든다 (`ReplicatedStorage.Simulation`).

### 17.9 연습장 안내 줄과 그 밖의 화면

- 연습장에서는 점수 띠 밑의 알림 줄(`Hud`의 `Notice`)에 할 일을 늘 보여 준다: "원반이 날아오면 F로 받아치기 · 0/3". 숫자는 과제 `starter_parry`에서 읽고, 다 채우면 "받아치기 성공! 나가면 코인을 받아요", 이미 받은 사람에게는 숫자 없이 보인다. 키 이름은 쓰는 기기를 따른다.
- 봇하고만 붙은 매치의 "재대결" 버튼에는 숫자를 붙이지 않는다. 사람이 둘 이상이면 "재대결 1/2"처럼 나온다.
- 상점 프롬프트는 키오스크에서 8스터드 안에서만 뜬다 (전에는 12). 1v1 패드가 7.5스터드 옆에서 시작해서, 대기하는 사람에게도 떴다.
- 받아치기 쿨타임 표시(`Input.Abilities`): 누른 스텝에서 바로 성공하면 `ParryReadyAt`이 지금 시각으로 뛴다. 그때는 `ParryUntil`이 이미 0이므로 새 쿨타임으로 세지 않는다.
- 로벅스 상품 여섯 개의 id가 `Shared.Defs.Products`에 있다 (2026-12-30). 가격은 Roblox에서 읽어 보여 준다. `ShopTests`는 진짜 id를 쓰지 않고 스스로 0이나 101번부터를 넣는다. VIP의 과제 코인 배수는 일일 과제만이 아니라 초보 과제에도 걸린다.

### 17.10 게임을 모르는 에이전트가 해 본 뒤 고친 화면 (2026-12-30)

보이는 것과 안내 글만 바꿨다. 판정과 규칙은 그대로다.

- 상점의 상품 칸: 그림은 `GetProductInfoAsync`의 `IconImageAssetId`로 띄운다. 그림이 아직 안 불러와졌거나 심사 중이면 그려 둔 표시(원반이나 동전)가 대신 보인다. 상품 그림을 Roblox에서 바꿔도 코드를 고칠 것이 없다.
- 궤적 장식(`DiscView.TrailStyles`): `setLook(color, level, scale?)`의 셋째 값이 입자 크기를 줄이고, `setFade(0..1)`이 장식만 흐리게 한다. 원반이 카메라에서 12스터드 안으로 오면 장식이 흐려지고 6스터드에서 거의 사라진다. 원반 몸통은 7스터드부터 흐려진다. **팀 색 심(core trail)은 흐리게 하지 않는다. 읽어야 하는 길이다.** 새 모양을 더할 때는 `setLook`에서 입자 `Size`를 매번 다시 써야 한다 (안 그러면 배율이 쌓인다).
- 승자 화면: 원반은 머리 위가 아니라 가슴 높이에서 승자 둘레를 돈다 (반지름 3.2스터드). 머리 위에서 돌면 "패배"와 점수 뒤로 지나갔다. 도는 원반의 배율은 1, 궤적 단계는 1, 장식 입자는 0.45배다. 머리 위 이름표는 이 화면에서만 끈다 (`MatchResult`가 자기 화면의 `Humanoid.DisplayDistanceType`을 `None`으로 했다가 닫을 때 되돌린다). 이름은 승자 카드에 나온다.
- KO 이펙트는 화면 높이의 35%를 넘지 않게 줄인다 (`KO_MAX_SHARE`). 내가 KO될 때는 카메라 바로 앞에서 터져서 최소 크기 9스터드가 화면을 덮었다.
- (20.2에서 바뀜: 이제 벽은 카메라를 당기지 않고 비친다. 아래는 바닥에 밀릴 때만 남는다) 카메라가 벽에 밀려 내 등 뒤로 바짝 붙으면 내 캐릭터가 비친다 (8.5스터드에서 시작, 4스터드에서 0.65). 그만큼 어깨 옆으로 비킨 거리도 60%까지 줄인다 (`SQUEEZE_SIDE`). 안 줄이면 내 몸이 화면 왼쪽 아래로 빠져나가 어디 있는지 모른다. KO 중에는 `Effects`가 숨기므로 건드리지 않는다.
- 점수 띠 밑의 알림 줄은 글자가 `TEXT.Strong`이다 (전에는 `Body`). 0:0이면 "원반으로 맞혀요 · 5점 먼저 따면 승리", 점수 합이 1이면 "가운데 숫자가 0이 되면 서든데스", 처음 진 라운드에는 "원반에 맞으면 아웃! 받아치거나 대시로 피해요". 라운드 시작 알림은 카운트다운이 끝나고 1.5초 뒤까지 남는다. 경기장 이름은 이제 안 띄운다.
- 원반 칸의 글자는 "나가 있음"에서 "날아가는 중"으로 바꿨다. 게임에서 나갔다는 말로 읽혔다.
- 대기 띠는 숫자를 앞에 쓴다 ("3초 뒤 시작 · 봇 결투 · 쉬움", "상대 찾는 중 0:05 · 1v1"). 자리가 좁으면 두 줄로 작아진다. "봇으로 채울까?" 띠는 좁은 화면에서 과제 칸 옆으로 비킨다.
- 패드 표지는 24스터드보다 가까워지면 화면에서 더 커지지 않는다. `BillboardGui.DistanceLowerLimit`은 스터드로 크기를 준 표지에 듣지 않아서(플레이에서 확인) 매 프레임 크기를 줄여 쓴다.

### 17.11 두 명이 붙어 보고 고친 것 (2026-12-30)

- **같은 판에 선 두 사람**: 판마다 줄이 따로라서, 1v1 패드의 앞판에 둘이 같이 서면 서로를 기다리며 영원히 "상대 찾는 중"이었다. 뒤판은 아치 너머 16스터드 뒤에 있어 처음 온 사람은 앞판에만 선다. 이제 판이 둘인 패드는 `PadLogic.updateSides`가 두 줄을 같이 본다: 자기 쪽이 차 있으면 반대쪽 빈자리에 앉고, 자기 쪽에 자리가 나면 돌아온다. 2v2에서 한 판에 같이 선 두 친구는 한 팀으로 남는다. 판이 하나인 봇 패드와 연습 패드는 전처럼 `updateQueue`를 쓴다.
- **상대가 나간 결과 화면**: 점수 밑에 "상대가 나갔어요"가 뜨고 재대결 버튼은 "상대 없음"으로 꺼진다. 상대 팀의 `Slot`이 모두 0이면 나간 것으로 본다. 전에는 1:0 "승리"만 떠서 왜 끝났는지 몰랐고, 누를 수 있는 "재대결"이 상대 없이 남아 있었다.
- **결과 창의 "코인 2배 패스" 줄**: 패스가 없으면 "코인 2배 패스가 있으면 +23"으로 쓴다. 합계에 안 들어간 값이 받은 코인처럼 보였다.
- **2v2에서 먼저 아웃된 사람**: 0.9초 뒤에 카메라가 살아 있는 팀원에게 0.35초 동안 옮겨 가고 (`Camera`의 `WATCH_AFTER`, `WATCH_BLEND`), 알림 줄에 "아웃! 이번 라운드는 팀원을 지켜봐요"가 뜬다. 보는 방향은 내 마우스 그대로다. 팀원도 아웃되면 카메라는 그 자리에 남고, 다음 라운드에 내 캐릭터로 돌아온다. 다른 매치를 구경하는 기능은 없다.

## 18. 직접 해 본 뒤 고치는 것 (2026-12-30)

사용자가 게시된 게임을 해 보고 적은 것: 받아치기 판정이 빡빡하다, 미션이 무엇인지 안 보인다, 로비가 좁고 난잡하다(구역을 나눠 크게). 잘된 게임의 로비 사진 네 장을 참고로 줬다. 가져오는 것은 구성 방식뿐이다: 큰 길에서 구역으로 갈라지는 광장, 구역마다 큰 문과 간판, 왼쪽 미션 목록과 "가기" 버튼, 아래 가운데의 메뉴 타일.

### 18.1 받아치기

- `ParryWindow` 0.42, `ParryRadius` 7.5, `ParryPenalty` 1.2. 봇은 전과 같은 때에 누른다 (`BotBrain`의 `PARRY_LEAD`는 0.21초로 고정).
- 늦게 눌러도 봐주는 시간 `ParryGrace` 0.15초: 원반이 닿았을 때 사람이고 받아치기가 준비돼 있으면 바로 KO하지 않는다. 원반이 닿은 자리에 0.15초 멈추고(`Disc.StrikeAt`, `StrikeSlot`), 그 사이에 누르면 받아치기다. 봇과 받아치기를 못 쓰는 사람은 전처럼 바로 KO다.
- 한쪽만 아웃됐는데 멈춰 있는 원반이 남아 있으면 `MatchService`는 그 원반이 끝날 때까지 라운드를 끝내지 않는다 (`isStrikePending`). 서로 맞힌 라운드가 한쪽 승리로 끝나지 않게 하려는 것이다.

### 18.2 순간 이동 (`TravelRequest`)

- 리모트 `Shared.Remotes.TravelRequest`. 클라이언트는 `Client.Controllers.Travel.go(target)`만 부른다. `target`: `"Practice"`, `"BotEasy"`, `"BotHard"`, `"Duel1v1"`, `"Duel2v2"`.
- 서버(`TravelService`)가 매치 밖인지 보고 그 종류의 패드 위에 세운다. 상대를 기다리는 사람이 있는 패드가 먼저, 다음이 빈 패드, 다 차 있으면 그 구역 앞이다. 1초에 한 번.
- `Travel.waiting(target): number`는 그 종류의 패드에서 기다리는 사람 수다.

### 18.3 로비 화면

- 화면에 쓰는 말은 "과제"가 아니라 **"미션"**이다 (id와 Attribute 이름은 그대로).
- 위 가운데 줄: 레벨, 코인, 대기 띠. 상점과 설정 버튼은 아래 타일로 옮긴다.
- 아래 가운데 `Dock`: 플레이(크게), 미션, 상점, 패스, 설정. (패스는 23절. 남은 수 배지는 뺐다. 20.4)
- 왼쪽 미션 칸: 제목과 "1/4", 미션 최대 4줄(폰은 안 끝난 것만 2줄. 20.4) (진행 막대, 숫자, 코인), 맨 아래에 첫 미션으로 데려가는 "가기" 버튼. 누르면 미션 창이 열린다.
- 미션 창 (`Client.UI.Quests.Window`): 초보 미션과 오늘의 미션 전부. 이름, 설명, 진행, 보상, 끝났는지, "가기".
- 플레이 창 (`Client.UI.Play`): 1대1, 2대2, 봇(쉬움, 어려움), 연습장 카드. 기다리는 사람 수가 보인다. 누르면 `Travel.go`.
- `Shared.Defs.Quests`의 각 줄에 `go`(18.2의 `target` 또는 `"Shop"`)가 있다.

### 18.4 로비

- 섬 반지름 150, 가운데 원형 광장 반지름 64. 광장에서 다섯 구역으로 갈라진다: 앞 1대1(0°), 왼쪽 앞 봇 결투(-47°), 오른쪽 앞 2대2(47°), 왼쪽 연습장(-92°), 오른쪽 상점(92°). 시작 자리는 z 62이고 여기서 다섯 문이 한 화면에 보인다. 구역마다 색, 큰 문, 간판, 바닥 길, 대표 구조물이 있다.
- 로비는 `ServerStorage.Tools.BuildLobby`가 짓는다. Edit에서 `loadstring(game.ServerStorage.Tools.BuildLobby.Source)()`로 돌리면 전부 지우고 다시 짓는다. 손으로 옮긴 것은 다음에 돌릴 때 사라지니 배치는 이 스크립트에서 바꾼다. 패드, 키오스크, 전광판은 14절의 이름과 Attribute를 그대로 쓰고 자리만 옮긴다. `tools/place-structures.luau`는 옛 로비용이라 다시 돌리지 않는다.
- `LobbyWalkSpeed` 32. 시작 자리에서 1대1 구역 문까지 3.9초, 가장 먼 발판(154스터드)까지 4.8초다.
- 패드 표지(`Client.UI.PadSigns`)는 80스터드 안에서만 보이고, 아무 판에나 올라서 있으면 숨는다.
- 구역 이름표(`Client.UI.ZoneSigns`)는 모든 기기에서 문의 간판 **위**에 뜬다. 크기는 간판에 맞춘 10×3.5스터드에 74×26픽셀을 더한 것이라 멀리서도 읽힌다. `Workspace.Lobby.Zones`의 파트(Attribute `Label`, `Note`, `Color`)를 읽고, 자리는 `BuildLobby`의 `ZONES`에 있는 `top`(간판 윗단 높이)이다. 62스터드보다 가까우면 숨는다. 전에는 바닥 가까이에 떠서 뭐가 뭔지 안 보인다고 사용자가 말했다.
- 로비에 처음 들어올 때와 매치에서 돌아올 때 카메라 각도는 -3.5도다. 더 내려다보면 폰에서 이름표가 위쪽 띠에 가린다.
- 발판의 "게임 시작까지 3"은 화면 가운데에 뜬다 (`UI.LobbyHud`의 `LobbyStart`). 숫자, 무슨 판인지, 취소 버튼이 있고 배경 판은 없다. "봇으로 채울까?"와 기다리는 동안의 띠는 전처럼 위쪽이다.
- 태그 `Spin`이 붙은 모델은 `Client.Controllers.LobbyMotion`이 천천히 돌린다 (상점 앞 진열 원반 셋).

## 19. 로딩 화면, 이동 연출, 튜토리얼 (2026-12-30)

규칙은 `AGENTS.md` 11절과 12절이다. 여기에는 이 게임의 이름과 값만 적는다.

### 19.1 로딩 화면 (`ReplicatedFirst.LoadingScreen`)

- `LoadingScreen.show(reason, place, line, limit, instant?)`, `LoadingScreen.hide(reason)`. 이유가 하나라도 남아 있으면 떠 있고, 이유마다 `limit`초가 지나면 저절로 빠진다. `ReplicatedStorage`보다 먼저 뜨기 때문에 색과 글꼴은 `Kit.Tokens`의 값을 그대로 옮겨 적었다.
- `ReplicatedFirst.Boot`가 접속할 때 띄운다. 닫는 때: 플레이스가 다 왔고, 첫 화면의 메시(서로 다른 것 40개까지, 최대 4초)를 받았고, 캐릭터가 섰고, 저장 데이터를 안다. 최소 1.5초, 최대 10초. 처음 온 사람이면 튜토리얼 매치에 들어갈 때까지 이어진다.
- 팁은 `ReplicatedFirst.LoadingScreen.Tips`의 표다. 4.5초마다 바뀌고 한 바퀴 돌 때까지 같은 것이 다시 나오지 않는다. **팁에 숫자가 있으면 `TutorialTests`가 `Config`와 맞는지 본다.** 값을 바꾸면 팁도 고친다.
- 크기는 `cover.AbsoluteSize`에서 매 프레임 구한다. 화면 높이가 500보다 작으면 폰 배치다.

### 19.2 이동 연출 (`Client.Controllers.Transition`)

- 로비와 경기장을 오갈 때 같은 화면을 0.7~1.5초 띄운다. 도착한 것(매치의 `Phase`가 `Loading`이 아니다, 또는 `ExitPos`에서 60스터드 안)을 보면 닫는다.
- 경기장 이름과 한 줄은 매치 폴더의 Attribute `ArenaName`으로 고른다. 경기장을 더하면 이 모듈의 `ARENAS`에도 한 줄을 더한다.

### 19.3 튜토리얼

- 단계와 글은 `Shared.Defs.Tutorial`, 판정은 서버의 `Services.TutorialService`, 화면은 `Client.UI.Tutorial`이다. 단계 넷: `Throw`, `Bounce`, `Parry`, `Dash`. 2027-01-02부터 `Parry`는 두 번 성공해야 넘어가고(`need`, Attribute `TutorialCount`), 맞기 직전에 "지금 받아쳐요!"가 크게 뜬다(`cue`). `Dash`는 화면에 "스킬"로 나오고 기본 스킬이 대시라는 것과 상점에서 바꿔 끼우는 법을 설명 줄(`detail`)로 알린다.
- 혼자 쓰는 연습 매치에서 한다 (매치 Attribute `Tutorial`). 남의 판과 섞이지 않는다. 봇은 `Parry`와 `Dash`에서만 던진다 (`MatchService.setBotBrain`).
- 막히는 사람이 없게 다섯 번 던지거나 여섯 번 맞으면 다음 단계로 넘어간다.
- 플레이어 Attribute: `TutorialDone` (데이터를 알기 전에는 nil), `TutorialStep` (0은 밖, 1~4, 5는 끝 인사). 저장은 `profile.onboarding.tutorial`.
- 건너뛰기는 연습 매치의 나가기와 같은 길이다. 건너뛰어도 저장되고 잃는 것이 없다. 다시 보기는 설정 창에서 `Shared.Remotes.TutorialRequest`로 부탁하고, 매치 밖에서만 받는다 (1초에 한 번).
- 분석: 퍼널 `Tutorial` 1~5단계(5는 `Done`), 건너뛰면 `TutorialSkip`에 그때의 단계. 다시 보기는 세지 않는다.
- 받아치기를 못 했을 때의 까닭("조금 빨랐어요!", "맞았어요!", "빗나갔어요")은 `Client.UI.PracticeFeedback`이 정하고 연습장과 튜토리얼이 같이 쓴다.

### 19.4 Studio에서만 듣는 스위치

게시된 서버에서는 아무 일도 하지 않는다. 다 쓰면 지우고 저장한다.

| 어디 | Attribute | 하는 일 |
|---|---|---|
| `ServerStorage` | `TestStore` (글자) | 그 이름의 빈 저장소를 쓴다. 처음 온 사람으로 시작한다. 이름을 바꾸면 다시 처음이다 |
| `ServerStorage` | `NoTutorial` = true | 튜토리얼이 저절로 시작하지 않는다 |
| `ReplicatedFirst.LoadingScreen` | `HoldLoading` (초) | 로딩 화면을 그만큼 붙잡아 둔다 |

### 19.5 서든데스의 봇

- 서든데스에서 상대가 벽 뒤에 가만히 있으면 봇이 못 맞혀 라운드가 40초 넘게 이어졌다. 이제 봇은 상대가 보이는 자리나 튕겨서 맞는 자리를 찾아 간다 (`BotBrain.pickHunt`). 씨앗 60개 × 경기장 3개 × 난이도 3개를 돌려 서든데스가 12초를 넘긴 것은 540번 가운데 2번이다. (작은 경기장에서 잰 값이다. 큰 맵의 봇은 21.3.)

## 20. 처음 온 테스터를 보고 바꾼 것 (2026-12-30)

### 20.1 왜 맞았는지

- 원반 Attribute `Parried`: 손에 들면 false, 받아치면 true. KO를 켜는 스텝에 맞은 사람의 루트에 `KOParried`로 옮겨 적는다. 주인이 자기 원반을 되받아친 경우가 있어서 `AttackSlot`과 `OwnerSlot`을 비교하는 것으로는 알 수 없다.
- 라운드 글자 아래에 까닭 한 줄이 뜬다 (`Hud.causeText`): 벽에 몇 번 튕겼는지, 받아친 원반인지, 바로 맞았는지. 그 아래 작은 줄은 KO 이펙트 이름이다 (`Hud.effectText`, 기본 이펙트면 없다).

### 20.2 카메라와 벽

- 벽은 카메라를 당기지 않는다. 나와 카메라 사이의 벽과 거기 달린 장식이 내 화면에서만 비친다 (`Client.Controllers.Camera.SeeThrough`, 바깥벽 0.78, 기둥과 안쪽 벽 0.7, 벽의 윗단 0.4, 아랫단 0.5, 나머지 장식 1). 원반은 비친 벽에도 튕기므로 벽이 어디 서 있는지는 윗단(이름이 `Cap`으로 끝남)과 아랫단(`Skirt`)으로 알려 준다. 가운데 빛나는 띠를 남기면 내 몸을 덮는다. 기둥은 옆 윤곽으로만 끝을 알 수 있어서 바깥벽보다 덜 비친다. `Highlight` 외곽선은 비친 파트에 그려지지 않아서 쓰지 못한다. 나와 카메라 사이인지는 어깨와 몸 왼쪽, 두 줄로 본다. 카메라 거리를 줄이는 것은 바닥과 천장, 그리고 내가 딛고 선 단이나 경사로뿐이다. 어깨 옆으로 비키는 거리와 승자 화면은 전처럼 벽을 피한다.
- 벽과 이어진 장식인지는 자리로 정한다. 중심 높이가 0.2보다 낮은 것은 바닥 무늬로 보고 비치지 않는다. 경기장에 장식을 더할 때 벽에 달린 것은 중심을 그보다 높게 둔다.
- 카메라가 바깥벽 밖으로 나가므로 하늘이 보이는 경기장마다 `Decor.Apron`(벽에서 30스터드까지, 충돌 없음)을 깔아 빈 하늘이 보이지 않게 한다.

- 기본 카메라의 벽 검사(`DevCameraOcclusionMode.Zoom`)도 카메라를 당긴다. 그래서 기본 카메라에서는 방향만 받고 거리는 `DISTANCE`로 다시 놓는다. 이것을 안 하면 기둥 옆에서 내 몸이 반쯤 비친다.

### 20.3 상대 화살표와 봇전에서 나가기

- `Client.UI.Hud.Rivals`: 상대 머리 위에 주황 화살표가 벽 너머로도 보이고, 화면 밖이면 조준점 둘레에서 돌아볼 쪽을 가리킨다. 모두에게 똑같이 보인다. 숨어서 이기는 길을 없애고 숨은 상대를 튕겨 맞힐 수 있게 하려는 것이다.
- 사람 상대가 없는 매치에서는 싸우는 도중에도 "나가기 (X)"가 있다. 5초 안에 두 번 눌러야 나간다. 두 번째를 누르기 전에 승부가 나면 버튼과 안내 글이 같이 사라진다. **나가면 진 것으로 치고 코인과 경험치는 없고 연승은 0이 된다** (`MatchService`의 `giveUp`). 첫 라운드가 시작되기 전이면 취소된 매치다. 사람 상대가 있으면 `Leave`를 거절한다 (`MatchRules.canRequest(action, mode, phase, alone?)`).

- 매치에서 나간 사람은 `Slot`이 0이 된다. 점수판은 남은 사람을 앞 칸부터 채우고, 빈 칸은 줄 그은 빈 얼굴로 그린다 (`Hud`의 `pollPeople`).

### 20.4 미션과 알림

- 로비 창이 하나라도 열려 있으면 왼쪽 미션 칸을 숨긴다. 미션 버튼의 숫자 배지는 무엇을 세는지 알 수 없어서 뺐다.
- 미션 완료 알림과 코인 늘어나는 표시는 로딩 화면이 닫힌 뒤에 나온다 (`LoadingScreen.isShown()`). 전에는 로비로 오는 동안 화면 뒤에서 지나가서 보상을 받은 줄 몰랐다. 미션 알림은 3.5초 떠 있다 (`Kit.newToast`의 `show(text, seconds?)`).
- VIP의 미션 보상 +50%는 초보 미션과 오늘의 미션 모두에 걸린다. 상품 설명도 그렇게 적었다.

- 알림이 떠 있는 동안 창이나 로딩 화면이 덮으면 알림을 내린다. 2초도 못 떠 있었으면 닫힌 뒤에 다시 보여 준다 (`TOAST_READ`).
- 초보 미션 순서는 결투 한 판 → 이기기 → 연습장 받아치기 → 상점이다. 튜토리얼의 마지막 말이 결투를 권하므로 첫 미션도 결투다. 저장은 id로 하므로 순서를 바꿔도 기록이 남는다. PC와 태블릿의 미션 칸은 네 줄, 폰은 두 줄이다. 끝난 미션은 PC와 태블릿에서 안 끝난 것 아래에 흐린 이름과 초록 "완료"로 남아 제목의 "1/4"와 줄 수가 맞는다. 폰은 안 끝난 것만 보인다 (`List.summary`의 `open`, `finished`).
- 연습장에서는 위쪽 띠에 "받아치기 1/3"이 늘 보이고, 그 아래 줄에 방법이나 실패한 까닭이 나온다. 다 채우면 아래 줄은 "미션 완료! 나가면 코인을 받아요"로 남는다.
- "봇과 하기"를 누르면 매치가 잡힐 때까지 위쪽 띠가 "봇 부르는 중"이다.
- 버튼이 눌린 채 숨겨지면 `GuiState`가 돌아오지 않아 눌린 색이 남는다. 버튼을 다시 보여 줄 때 `Kit.newButton`의 `refresh()`를 부른다 (`LobbyHud.Dock`, `Quests`).

### 20.5 순위판

- 구조물을 1.4배로 키우고(배율 1.89) 앞으로 3스터드 당겼다. 줄은 5개, 글자는 전의 두 배다. 캔버스 너비를 고정하고(`DAILY_WIDE` 1760, `RANKING_WIDE` 1620) `PixelsPerStud`를 화면 너비에서 구하므로, 판의 크기를 바꿔도 글자가 같이 커진다.
- 크기와 자리는 `ServerStorage.Tools.BuildLobby`에도 적었다. 로비를 다시 지어도 그대로다.

### 20.6 튜토리얼 문구

- 시점을 어떻게 돌리는지까지 적는다. 기기마다 다르므로 단계마다 `text`(마우스), `touch`, `pad`가 따로 있고 26자를 넘지 않는다. 폰은 던지기 버튼을 누른 채 끌면 시점이 돌고, 떼면 던진다 (`TouchButtons`에서 던지기 버튼만 손가락을 기본 카메라로 흘려보낸다).
- 원반이 나에게 곧장 오면 내 캐릭터가 빨개진다 (`DiscView`의 `ThreatOutline`). 설명이 없으면 고장으로 보여서 받아치기 단계의 글이 "몸이 빨개지면 닿기 직전에 받아치세요"이고, 로딩 팁에도 한 줄 있다.

## 21. 큰 맵과 병원 (2026-12-30)

사용자가 싸우는 맵이 너무 작다고 했다 ("지금 맵의 16배여도 좋다", "병원 같은 실내 맵을 만들어도 될 듯").

### 21.1 맵과 크기

| 템플릿 | 화면 이름 | 크기 (가로×세로) | 전의 80×50과 비교한 넓이 | 1대1 시작 거리 | 2대2 시작 거리 | `Weight` |
|---|---|---|---|---|---|---|
| `Open`, `Pillars`, `Angles` | 너른, 기둥, 수정 경기장 | 100×160 | 4배 | 124, 108, 120 | 135 | 1 |
| `Hospital` | 병원 | 200×320, 천장 높이 18 | 16배 | 160 | 295 | 2 (다섯 번에 두 번) |
| `Practice` | 빈 방 (연습장과 튜토리얼에만 쓴다) | 50×80 (전의 `Open`) | 1배 | | | `Enabled = false` |

- 짓는 곳은 `ServerStorage.Tools.BuildArenas`, 벽과 소품 부품은 `ServerStorage.Tools.ArenaKit`이다. Edit에서 `loadstring(game.ServerStorage.Tools.BuildArenas.Source)()`로 돌리면 네 맵을 지우고 다시 짓는다. 배치는 여기서 바꾼다. 반쪽만 적고 180도 돌려 한 번 더 놓으므로 두 팀의 땅이 늘 같다.
- 시작 자리: `Spawn1`~`Spawn4`는 2대2, `Duel1`과 `Duel2`는 1대1 자리다 (없으면 `Spawn1`, `Spawn2`).
- 병원은 세 갈래다. 가운데는 대기실과 정원, 그 옆은 병동·수술실·영상실이 이어지고, 바깥은 창가 복도다. 양 끝이 응급실(2대2 시작), 응급실 옆이 약국과 자재실이다. 복도에는 벽을 어긋나게 세워 한 줄로 끝까지 보이지 않게 했다. 가장 긴 직선은 128스터드다.
- 문은 너비 12, 높이 11. 문 위 벽(`…Lintel`)도 `Walls`에 있어 옆 벽과 같이 비친다.
- 긴 벽은 41스터드 이하로 자른다. 카메라 앞에서 한 조각씩 비친다.
- 파트 예산: 마당 셋은 안에 든 것을 모두 세어 424, 562, 536개, 병원은 파트 1,934개(그 가운데 메시 473개. 안에 든 것 모두는 2,261개). PC의 Studio 플레이에서 60프레임이었다. 폰은 안 재 봤다.
- 천장은 `CastShadow = false`라 햇빛이 방까지 들어온다. 그래서 병원에는 동적 조명이 없다.

### 21.2 소품

- `ArenaKit.prop(name, base, x, z, turn, color)`가 판정 상자와 모양을 같이 놓는다. 키 큰 것(접수대, 선반, 사물함, 자판기, 커튼, 촬영기, 상자 더미, 구급차, 정원)은 `Walls`에 들어가 원반이 튕기고, 낮은 것(침대, 의자, 수술대, 휠체어, 화분, 세면대, 모니터)은 `Blocks`의 키 큰 상자가 사람을 막고 `Shell`의 진짜 높이 상자가 원반을 막는다. 원반은 침대 위로는 지나가고 침대에는 튕긴다. 상자는 모두 투명하다.
- `ServerStorage.Templates.Structures`에 같은 이름의 모델(`Bed`, `Curtain` …)이 있으면 그것을 쓰고, 없으면 파트로 짠 모양을 쓴다. 모델은 앞이 -Z, 바닥이 y 0, 색이 바뀌는 메시의 이름이 `Accent`다. 모델을 넣은 뒤 `BuildArenas`를 다시 돌리면 바뀐다.
- 병원 소품 17종은 2026-12-31부터 Blender 모델이다 (모델 에셋 `81356970640032`, "DD Hospital Set". **다시 올리지 않는다**). 판정 상자는 그대로라 원반이 튕기는 자리는 바뀌지 않았다. 병원의 안에 든 것이 2,809개에서 2,261개로 줄었다.

### 21.3 봇의 길찾기

- `Services.NavGrid`: 템플릿의 `Walls`와 `Blocks`를 4스터드 칸으로 나눈 지도. 템플릿마다 한 번만 만든다 (병원 4밀리초). `isFree`, `canWalk`(직선), `route`(칸의 목록), `spot`(무작위 빈 자리). 닫힌 구석은 빈 자리로 치지 않는다. 숫자만 다루므로 Edit에서 테스트한다.
- `BotBrain`은 자기 진영에 머물지 않는다. 상대가 보이고 62스터드 안이면 22~46을 지키며 옆으로 움직이고, 아니면 상대 가까운 자리까지 길을 따라간다. 80스터드보다 먼 상대에게는 던지지 않는다. 벽에 튕기는 각도는 방향 12개를 실제로 튕겨 보고 고른다 (위로 넘기는 던지기는 22.4) (전에는 옆벽에 비춘 자리를 겨눴다). `Snapshot`에서 `center`와 `homeSign`이 없어지고 `ways`가 생겼다. `castWall`은 거리와 함께 법선도 돌려준다.

### 21.4 같이 바뀐 수치

| 수치 | 전 | 지금 | 까닭 |
|---|---|---|---|
| `ArenaWalkSpeed` | 18 | 22 | 만나기까지 걷는 시간 |
| `ReturnSpeed` | 140 | 200 | 멀리 간 원반이 돌아오는 시간 |
| `SuddenDeathAfter` | 25 | 45 | 병원 2대2는 만나는 데만 7초쯤 걸린다. 로딩 팁의 숫자도 같이 바꿨다 |
| `ArenaSpacing` | 400 | 600 | 맵이 커져서 |
| `DiscRange` (새로) | 160 (`ArenaLength`의 2배) | 800 | 원반을 회수하는 거리 |
| `ThreatReach` (새로) | 160 | 160 | 나에게 오는 원반의 경고. 맵 크기에 묶이지 않게 따로 뺐다 |

원반 속도, 맞는 거리, 받아치기, 대시는 그대로다. 튕기는 횟수는 22.1에서 바뀌었다.

### 21.5 벽 비치기

- 벽이 수백 개라 `SeeThrough`는 먼 벽을 먼저 거른다. 투명한 판정 상자에 붙은 소품은 0.65까지만 비친다 (원반이 튕기는 것이 보여야 한다). 이름이 `Ceiling`으로 시작하는 것은 안 비친다. 바깥벽 뒤의 장식은 자기 조각의 양 끝에서 10스터드까지만 같이 비친다.
- 맵을 더하면 `Controllers.Transition`의 `ARENAS`에 이름과 한 줄을 더한다.

## 22. 세 축 원반과 올라가는 곳 (2026-12-30)

사용자가 정했다: "그냥 애초에 3개의 축을 싹 다 쓰는 그런 원반으로 해보자고". 천장이 있는 맵만 다르게 하면 헷갈리므로 모든 맵이 같은 규칙이다. 맵이 단순하니 올라가는 곳도 넣으라고 했다.

### 22.1 비행과 튕김

- `DiscMath`는 전부 세 축으로 계산한다. `sanitizeAim`은 위아래를 남기고(기울기의 사인 0.985까지) 이상한 값만 거른다. `reflect`는 닿은 면의 법선으로 튕긴다. 벽, 바닥, 천장, 경사면을 가리지 않는다.
- `Spherecast`는 경기장 Model 전체를 본다. 원반을 막는 것은 `Floor`, `Walls`, `Raised`, `Shell`, `Ceiling`이고, `Blocks`, `Spawns`, `Decor`는 `CanQuery`가 꺼져 있다. **맵에 폴더나 파트를 더할 때 이것을 지키지 않으면 원반이 장식에 튕긴다.** `Kit.close`가 맵을 닫을 때 한 번에 맞춘다.
- 하늘이 열린 마당은 높이 26에 그물이 있다 (`Kit.net`). 벽(16) 위부터 그물까지 옆도 막혀 있다. 귀퉁이를 비스듬히 자르는 높은 벽 위에는 `Kit.netWall`을 이어 붙인다. 안 하면 원반과 사람이 벽 뒤 빈 곳으로 빠진다.
- 튕기는 횟수: 보통 3 → 4, 서든데스 5 → 6. 바닥과 천장에도 세므로 하나씩 늘렸다.
- 맞음: 몸은 루트 아래 `BodyLow`(2.2)부터 위 `BodyHigh`(1.4)까지의 선분이고, 원반 가운데가 `HitRadius`(2.7) 안에 들어오면 맞는다. 받아치기도 같은 선분에서 `ParryRadius`를 잰다. 회수되는 원반도 세 축으로 돌아온다.

### 22.2 조준과 화면

- 던지는 방향은 내 손(루트 + `Hand`)에서 **십자선이 가리키는 지점**으로 뻗는다 (`Input.aimFromView`). 그 지점은 카메라에서 쏜 광선이 처음 닿는 벽이나 상대다. 카메라와 나 사이의 비친 벽은 건너뛴다. 10스터드보다 가까우면 방향이 튀어서 10으로 친다.
- 미리보기(`Input.AimPreview`): 손에서 뻗는 선, 닿는 면에 붙은 고리, 튕긴 뒤 14스터드.
- 원반은 나는 길을 따라 기울고, 바로 아래 바닥에 밝은 점(`DiscSpot`)이 따라다닌다. 공중에 뜬 원반이 어디쯤 있는지 알게 하려는 것이다. 경고색도 세 축으로 판정한다.
- 카메라의 시작 각도는 매치 -1.5도, 로비 -3.5도다. 매치에서 더 내려다보면 십자선이 바닥을 가리켜서 첫 원반이 바닥에 박힌다.
- 몸은 조준의 수평 방향만 본다.

### 22.3 올라가는 곳

| 맵 | 무엇이 있나 (높이) |
|---|---|
| 너른 | 양옆 단 둘(6)에 경사로 둘씩과 낮은 가림벽, 가운데 무대(4.5)에 경사로 둘 |
| 기둥 | 가운데 둥근 단(3.6)에 경사로 둘, 양옆 단(6)에 경사로 둘씩 |
| 수정 | 팀마다 왼쪽에 단(6)과 경사로, 가운데 양옆에 혼자 선 경사로(5). 여기에 맞은 원반은 위로 튄다 |
| 병원 | 정원 옆 단(6), 창가 복도의 높은 길(6, 경사로 둘), 자재실의 하역대(5) |

- 부품은 `ArenaKit`의 `deck`, `podium`, `ramp(name, base, x, z, turn, width, run, height)`다. 경사로 바닥의 화살표는 올라가는 쪽을 가리킨다. 연습장은 평평하다.
- 단은 점프 높이(7.2)보다 낮아서 사람은 옆에서 뛰어오를 수도 있다. 봇은 경사로로만 올라간다.
- 카메라: 내가 딛고 선 단은 카메라를 막는다(단 속에 파묻히지 않게). 등 뒤에 있는 다른 단은 벽처럼 비친다.

### 22.4 봇

- `NavGrid`의 칸에 높이가 있다. 한 칸에 2.2까지 올라가고 내려가는 것은 막지 않는다. 옆 칸이 1.2보다 높으면 벽으로 본다. 그래서 길이 방향을 탄다 (뛰어내리는 길은 한쪽으로만 난다). 빈 자리로 치는 것은 오고 갈 수 있는 칸뿐이다. `heightAt`이 바닥 높이를 준다.
- `BotBrain`은 세 축으로 겨눈다. 직선이 막히면 셋에 한 번쯤(`LOB_CHANCE` 0.35) 천장이나 그물에 튕겨 벽을 넘기고, 아니면 옆벽에 튕긴다. 상대보다 2.5 넘게 높은 자리를 조금 더 좋아한다. 상대가 점프한 동안에는 땅에 선 것으로 보고 자리를 고른다. 겨누는 곳은 루트보다 0.8 위라 낮은 점프로는 못 넘는다.
- 난이도 수치(`BotLevels`)는 그대로다.

## 23. 패스 창 (2026-12-31. 2027-01-02부터 화면 이름은 "번들"이다. 25.1)

사용자가 게임패스 목록이 안 보인다고 하고, 패스는 창을 따로 만들라고 했다.

- 까닭: 목록은 떠 있었다. 게임 주인은 자기 패스를 저절로 다 가져서 세 칸이 모두 값 없는 회색 "가짐"이었고, 상점의 넷째 탭 "코인·패스"에 묻혀 있었다.
- `Client.UI.Passes`(여닫기, 구매 요청, 결과 토스트)와 자식 `View`(그리기). 위에 게임패스 셋, 아래에 코인 묶음 셋이 한 화면에 다 보인다. `Client.Main`이 `Shop` 다음에 시작한다.
- 여는 곳은 셋이다: 로비 아래의 "패스" 버튼(금색 왕관), 상점 머리의 "패스" 버튼, 상점에서 패스 전용 꾸미기를 골랐을 때의 "패스 보기". 저절로 뜨는 일은 없다. 매치가 시작되면 닫힌다.
- 버튼에는 "사기" 대신 진짜 가격이 적힌다 ("149 로벅스". `GetProductInfoAsync`에서 받는다. 못 받으면 "사기"). 가진 패스는 "가짐 · 149 로벅스"다. 게임 주인도 값을 볼 수 있어야 한다.
- 로벅스가 드는 버튼은 `Kit.newButton`의 새 모양 `"Buy"`(초록)다. 코인 버튼과 헷갈리지 않게 여기에만 쓴다.
- 상점은 탭이 셋(원반 스킨, 궤적, KO 이펙트)이고 로벅스 상품을 그리지 않는다. `ShopResult`의 `Prompt`와 `Purchased`는 `Passes`가, `Buy`와 `Equip`은 `Shop`이 받는다. 서버와 `ShopRequest`의 약속은 그대로다.
- 상품 정보는 `Shop.Model`에 남아 있다: `products(kind)`, `product(product, view, robux)`, `productName(key)`.

## 24. PC 조작, 로비 시프트락, 튜토리얼 안내 (2027-01-02)

사용자가 정했다: 받아치기는 우클릭, 대시는 Shift, 로비에서도 카메라 고정, 튜토리얼 시작 전에 설명.

### 24.1 키

| 행동 | PC 기본 | PC 보조 | 게임패드, 터치 |
|---|---|---|---|
| 던지기 | 좌클릭 | | 그대로 |
| 받아치기 | 우클릭 | F | 그대로 |
| 대시 | 왼쪽 Shift | Q | 그대로 |

- 화면에는 기본 키만 적는다 (`Kit.keyOf`). 설정 창의 조작 안내만 보조 키까지 "우클릭 / F"로 적는다.
- `StarterPlayer.EnableMouseLockOption`은 꺼 둔 채로 둔다. 켜면 매치에서 대시를 누를 때 Roblox 기본 시프트락이 같이 켜진다.

### 24.2 로비의 카메라 고정

- 로비에서 안 되던 까닭: 위의 설정이 꺼져 있고, 게임의 고정은 싸우는 동안에만 켜진다. 플레이어 쪽 속성(`DevEnableMouseLock`)은 게임 스크립트가 쓸 수 없다.
- 그래서 직접 만든다. 로비에서 왼쪽 Shift를 누르면 `Controllers.Camera`가 켜고 끈다 (`Camera.isLobbyLocked()`). 키보드와 마우스일 때만이다. 창이나 Roblox 메뉴가 열려 있으면 잠깐 풀리고, 닫으면 돌아온다. 매치에 다녀와도 켜 둔 상태가 남는다.
- 몸이 카메라 쪽을 보는 것은 시뮬레이션이 한다. 액션 `FaceAction`(Bool, 클라이언트가 `LockBinding`으로 보낸다)이 켜져 있고 매치 밖이면 `Simulation.Movement`가 조준의 수평 방향으로 몸을 돌린다. 클라이언트는 캐릭터에 쓰지 않는다.
- 로비 오른쪽 아래에 "Shift 카메라 고정" 한 줄이 있다. 매치의 첫 라운드를 기다리는 동안에는 "매치에서는 카메라가 저절로 고정돼요 · Shift는 대시"가 능력 칸 위에 뜬다 (둘 다 PC만).

### 24.3 튜토리얼 안내

- 연습 매치가 열리면 첫 단계 전에 안내 창이 뜬다. `TutorialStep`은 `Defs.Tutorial.INTRO`(-1)이다. 봇은 가만히 있고 마우스는 풀려 있다.
- "시작"은 `TutorialRequest`의 `("Begin")`이고 서버가 1단계로 넘긴다. "건너뛰기"는 전과 같은 나가기다. 저절로 시작하지 않는다.
- 글은 `Defs.Tutorial.GUIDE`에 기기별로 있다. 다시 보기에도 나온다.

## 25. 번들과 배틀 패스 (2027-01-02)

### 25.1 번들

- 게임패스 셋과 코인 묶음 셋을 파는 창(23절)의 이름은 "번들"이다. 화면에서 "패스"는 배틀 패스에만 쓴다. 코드의 이름(`UI.Passes`, `kind = "Pass"`)과 상품 여섯 개의 id, 가격, 그림은 그대로다.
- `Products`의 항목에 `season`이 있으면 배틀 패스의 줄이다. 번들 창에는 나오지 않는다.

### 25.2 배틀 패스의 규칙

- 시즌의 정의(번호, 이름, 기간, 꾸미기가 놓인 레벨)는 `Shared.Defs.Seasons`, 숫자는 `Config.Season`이다. 서버와 클라이언트가 같은 함수를 읽는다.
- 레벨은 0에서 시작해 `Config.Season.Levels`(30)까지다. 레벨 n이 되면 n번 칸의 보상이 열린다. 계정 레벨(`Level`)과는 따로다. 화면에서는 늘 "배틀 패스"를 붙여 부른다.
- 줄 셋: `free` "기본", `star` "별빛", `galaxy` "은하". 은하를 사면 별빛도 열린다. 늦게 사도 지나온 레벨의 보상을 다 받는다.
- 보상은 코인과 꾸미기뿐이다. 세지는 것과 확률은 없다. 코인 칸은 계산식(`Config.Season.Coins`), 꾸미기 칸은 시즌 정의의 `items`다. 30레벨은 같은 대표 원반의 세 모습이다. 가리지 않고 처음부터 보여 준다.
- 마지막 레벨 뒤에는 `EndlessNeed` 경험치마다 코인 `EndlessCoins`를 모두에게 준다.
- 경험치는 매치가 끝날 때와 미션 보상을 받을 때 쌓인다. 봇전의 비율은 코인과 같다 (절반, 하루 10판 뒤 4분의 1). 기간 밖에서는 쌓이지 않는다.
- 배틀 패스 코인(`reason = "Season"`)에는 배수가 걸리지 않는다. 적힌 만큼 받는다.
- 시즌이 끝나면 다음 시즌이 시작할 때까지 계속 받을 수 있다. 다음 시즌이 시작되면 남은 보상을 서버가 대신 받아 준다.

### 25.3 저장

- `profile.seasons["1"] = { xp, claimed = { ["free_3"] = true }, endless }`. 받은 꾸미기는 `profile.owned`에 들어간다 (`source = "Season"`).
- `Profile.VERSION`은 2다 (17.5의 규칙). 1에서 오는 데이터는 `seasons = {}`만 더해진다. 옛 서버는 버전 2 데이터를 거부한다. 게시한 뒤 옛 서버를 닫아야 한다 (`docs/RELEASE.md`).
- 받기는 한 번의 `update` 안에서 표시와 꾸미기를 같이 적고, 바로 이어서 코인을 준다. 이미 표시된 칸은 다시 주지 않는다.

### 25.4 서버와 화면 사이

- 서버: `Services.SeasonRules`(순수 계산), `Services.SeasonService`(리모트와 보이는 값).
- StringValue `Season`(플레이어 밑, `LongValue`): `{ id, live, xp, claimed: [키], endless, rows: { star, galaxy } }`의 JSON.
- 리모트 `SeasonRequest` `("Claim", row, level)`, `("ClaimEndless")`, `("ClaimAll")`. 0.3초 제한. 답은 `SeasonResult` `{ ok, coins, items }`. 줄을 여는 것은 `ShopRequest`의 `("Prompt", key)`다.
- `MatchResult`에 `season = { gain, level, inLevel, toNext }`가 더해진다. 시즌이 없으면 nil이다.

### 25.5 유료 줄

- 게임패스로 한다. 공식 문서가 한 번 사는 것은 게임패스, 여러 번 사는 것은 개발자 상품이라고 나누고, Roblox의 시즌 패스 묶음도 시즌마다 게임패스를 쓴다. 가진 것을 Roblox가 기억하므로 우리 저장이 잘못돼도 산 것이 사라지지 않는다.
- 시즌마다 셋을 새로 만든다: 별빛, 은하, 별빛을 산 사람이 은하로 올리는 것. 올리기는 별빛이 있을 때만 효과가 있다 (게임 밖에서 그것만 사는 길을 막는다).
- 무료 체험은 끈다. 체험 중에 받은 보상은 되돌릴 수 없다.

### 25.6 화면

- 로비 오른쪽 가장자리의 타일(`UI.BattlePass.Tile`), 창(`UI.BattlePass`, 자식 `Model`, `View`, `Track`, `Preview`, `Sky`). 저절로 뜨지 않고 매치가 시작되면 닫힌다.
- 결과 창에 배틀 패스 줄이 하나 더 있다.

### 25.7 30레벨까지 걸리는 시간 (계산)

30레벨까지 9,090 XP다 (첫 레벨 100, 레벨마다 14씩 늘어난다). 사람 상대 매치에서 이기면 60, 3대 5로 지면 32, 미션 하나에 50이다. 봇전은 절반이다. 반은 이기고 그날 미션 셋을 다 깬다고 보면 (`DataTests`의 끝에서 계산한다. 한 판을 4분으로 본 어림값이다):

| 하루에 하는 양 | 30레벨까지 |
|---|---|
| 사람 상대 5판 (약 20분) | 24일 |
| 사람 상대 8판 (약 30분) | 18일 |
| 봇전만 5판 (약 20분) | 34일 |

시즌 1은 57일이다 (2027-01-02부터 한국 시각 2027-03-01 0시까지). 늦게 게시하면 그만큼 짧아지니 게시하는 날 `Seasons`의 `startsAt`과 `endsAt`을 같이 본다. 미션 없이 매치만 하면 약 200판, 13시간이다.

### 25.8 시즌 1의 보상

| 줄 | 꾸미기 (레벨) | 코인 |
|---|---|---|
| 기본 (무료) | 눈송이 원반(5), 눈보라 궤적(15), 새벽 오로라 원반(30) | 900 |
| 별빛 | 꼬마별 원반(1), 오로라 커튼 궤적(10), 별똥비 KO(20), 별빛 오로라 원반(30) | 1,740 |
| 은하 | 은하수 궤적(1), 얼음 결정 원반(8), 오로라 폭풍 KO(18), 은하 오로라 원반(30) | 2,790 |

- 새 시즌을 더할 때: `Seasons.LIST`의 끝에 항목 하나, `Cosmetics`에 `source = "Season"`인 꾸미기, `Products`에 줄 셋. 화면의 배경(`BattlePass.Sky`)과 타일의 색은 지금 시즌 1에 맞춰 박혀 있으니 같이 바꾼다.
- `ViewportFrame`에서는 Neon이 하얗게 날아간다. 미리보기와 카드는 `DiscPatterns.viewColor`로 색을 줄여 그린다.
- 밝은 하늘 앞에서 `LightEmission`이 0.3을 넘으면 궤적과 입자의 색이 씻긴다. 색이 중요한 것은 0.1 안팎으로 둔다.
- 디버그 훅: `SeasonXp(userId, 양)`, `PretendOwn(userId, {상품 키})`(Studio에서만. 안 산 화면과 산 화면을 볼 때).

## 26. 위험 표시, 맵 고르기, 스킬, 상자, 환생, 선물 (2027-01-02)

사용자가 시켰다. 수는 `Shared.Defs.Growth`, `Shared.Defs.Skills`, `Shared.Config`에 있다.

### 26.1 위험 표시와 받아치기 알림

- `Client.UI.Danger`가 화면 네 가장자리를 물들인다. 상대 원반이 45스터드(`DangerNear`) 안에 들거나 1.3초(`DangerLook`) 안에 맞을 길이면 노랑, 맞기 직전이면 빨강이다. 색은 `Danger.color(level)`이 0.4에서 0.85 사이를 잇는다. 원반이 오는 쪽이 더 진하다.
- 설정의 "위험 표시"로 끔, 약하게, 보통을 고른다.
- `Client.UI.Callout`은 받아친 사람에게 "튕겨냄!", 던진 사람에게 "상대가 튕겨냄!"과 "원반이 돌아와요"를 크게 띄운다. 남이 받아친 것은 그 사람 머리 위에 작게 뜬다.

### 26.2 맵 고르기

- `MapRequest(id)`, 플레이어 Attribute `MapPick`, 표는 `Shared.Defs.Maps`, 서버는 `MapService`. 접속해 있는 동안만 남는다.
- 플레이 창과 패드 위의 띠(`MapStrip`)에서 고른다. 여럿이 다르게 고르면 그 가운데 하나를 뽑는다. 아무도 안 고르면 전처럼 무작위다.

### 26.3 저장

- 프로필 버전 3: `growth`(상자, 환생, 경험치 단계)와 선물 보관함이 늘었다. 버전 2를 읽으면 옮긴다. **버전 2까지만 아는 옛 서버는 버전 3 데이터를 읽지 않으니, 게시한 뒤 옛 서버를 다시 시작한다** (`RELEASE.md` 6절).

### 26.4 스킬

- 칸 하나, 키 하나(Shift 또는 Q, 게임패드 B). 기본은 대시이고 언제든 되돌린다. 표는 `Defs.Skills`, 이름과 얻는 길은 `Defs.Cosmetics`의 종류 `Skill`, 낀 것은 Attribute `EquipSkill`.
- 쓰는 동안의 값은 시뮬레이션이 뿌리 파트의 Attribute `Skill`, `Charge`, `SprintUntil`, `DashReadyAt`에 적는다. 매치가 시작할 때 낀 것으로 정해진다. 튜토리얼에서는 늘 대시다.

| 스킬 | 하는 일 | 대기 (초) | 얻는 길 |
|---|---|---|---|
| 대시 | 옆으로 짧게 민다 | `Config.DashCooldown` | 처음부터 |
| 높이뛰기 | 약 10스터드 뛴다 | 4 | 레벨 2 |
| 질주 | 2초 동안 1.45배로 걷는다 | 6 | 레벨 5 |
| 더 튕기기 | 5초 안의 다음 원반이 3번 더 튕긴다 | 6 | 상자 40% |
| 강속구 | 5초 안의 다음 원반이 1.35배 빠르다 | 7 | 상자 25% |
| 회수 | 날아간 내 원반을 부른다 | 5 | 상자 25% |
| 점멸 | 대시보다 빠르고 멀리 민다 | 5 | 상자 10% |

### 26.5 상자와 승리 춤

- 레벨이 오를 때마다 상자 하나: 짝수 레벨은 스킬, 홀수 레벨은 춤. 코인 250으로도 산다. 이미 가진 것이 나오면 코인 50.
- `GrowthRequest("Open" | "Buy", kind)`, 답은 `GrowthResult`. 뽑기는 서버가 한다(`Growth.draw`). 확률은 상자 창에 늘 보인다.
- **코인이나 로벅스로 상자를 파는 것은 유료 무작위 상품이다.** `Growth.SELL_BOXES = false`라서 게시된 게임에서는 레벨로 받은 상자만 열린다(Studio는 시험하려고 판다). 콘텐츠 설문의 답을 고친 뒤에만 켠다. 켜도 `PolicyCheck`가 막는 나라에는 안 판다.
- 이긴 팀은 결과 화면에서 춤춘다(`EmoteService`, 낀 것은 `EquipEmote`). Roblox의 R15 애니메이션을 쓴다.

### 26.6 환생

- 첫 환생은 레벨 5, 그 뒤로 3씩 높아지고 30에서 멈춘다. 레벨과 경험치만 처음으로 가고 산 것과 가진 것은 남는다. 코인 300, 칭호 "환생 n", 레벨 상자를 다시 받을 기회를 준다. `GrowthRequest("Rebirth")`.

### 26.7 단계식 제안

- 경험치 배수 여섯 단계: 1.5, 2, 2.5, 3, 4, 5배. 값은 3, 7, 15, 29, 59, 99 로벅스(`Boost1`~`Boost6`). 하나를 사면 다음 것이 나온다. 레벨 경험치에만 걸리고 코인과 배틀 패스에는 안 걸린다. 로비 오른쪽과 결과 창의 버튼 한 줄이고 팝업은 없다.
- 이미 지난 단계를 또 사게 되면 로벅스 하나에 코인 12로 준다.

### 26.8 선물

- 번들 창의 "선물하기". 지금 서버에 있는 사람에게 코인 2배, VIP, 한정 묶음, 코인 세 가지를 보낸다. 게임패스는 선물할 수 없어서 선물용 개발자 상품이 따로 있다(`Gift…`).
- 산 것은 먼저 산 사람의 보관함에 들어가고 거기서 건넨다. 받는 사람이 나가도 없어지지 않고, 나중에 남에게 주거나 내가 쓴다. `PolicyCheck`의 `trade`가 막힌 나라에는 안 보인다.
- `GiftRequest("Send" | "Give" | "Use", …)`, 답은 `GiftResult`.

### 26.9 알아 둘 것

- 디버그 훅: `SetLevel(userId, 레벨)`, `SetGrowth(userId, 칸, 값)`. `SetEquip`의 종류에 `Skill`과 `Emote`가 늘었다.
- 도구로 키를 시험할 때는 0.1초쯤 누르고 있어야 한다. 누르자마자 떼면 시뮬레이션 한 걸음 사이에 끝나 못 읽는다. 라운드가 시작하기 전에 누른 것도 안 먹는다.
