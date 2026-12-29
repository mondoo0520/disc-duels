# 원반 결투 계약서 (파트 사이의 약속)

파트를 나눠 만드는 에이전트들이 지키는 이름, 경로, 값의 기준이다. 리드가 쓴다. 여기 적힌 이름을 바꿔야 하면 코드보다 이 문서를 먼저 고친다.

- 왜 이렇게 정했는지와 Server Authority 규칙은 `docs/tech/sim-design.md`에 있다. 시뮬레이션 코드를 짜는 사람은 그 문서를 먼저 읽는다.
- 게임 설계는 `PLAN.md`, 이 게임만의 사실은 `PROJECT.md`, 공통 규칙은 `AGENTS.md` 1부다.
- 숫자는 전부 `ReplicatedStorage.Shared.Config`에 있고 이 문서에는 이름만 적는다.

## 1. 리드가 정한 규칙 (sim-design 11절의 답)

1. 원반은 **수평으로만** 난다. 조준 방향의 Y는 버린다. 벽은 수직이다.
2. 맞음 판정은 **수평 거리**(XZ)만 본다. 점프로는 못 피한다.
3. 벽에 3번까지 튕기고 **네 번째로 벽에 닿는 순간** 회수가 시작된다 (`State = "Returning"`).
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
| 원반 비행 | `DiscRadius`, `DiscHeight`, `DiscSpeed`, `MaxDiscSpeed`, `MaxBounces`, `WallSkin`, `ThrowOffset`, `ThrowWindup`, `ReturnSpeed`, `CatchRadius` |
| 맞음 | `HitRadius` |
| 받아치기 (M2) | `ParryWindow`, `ParryPenalty`, `ParryRadius`, `ParrySpeedMul` |
| 대시 (M2) | `DashSpeed`, `DashTime`, `DashCooldown` |
| 서든데스 (M2) | `SuddenDeathAfter`, `SuddenMaxBounces`, `SuddenSpeedMul` |
| 이동 | `ArenaWalkSpeed`, `LobbyWalkSpeed` |
| 매치 진행 | `IntroPause`, `Countdown`, `RoundEndPause`, `WinScore`, `LoadTimeout`, `LoadTimeoutExtra`, `CloseTimeout`, `MaxMatches` |
| 경기장 | `ArenaLength`, `ArenaWidth`, `ArenaWallHeight`, `ArenaOrigin`, `ArenaSpacing` |

- 경기장 복제본 i번째(1부터)는 `ArenaOrigin + Vector3.new((i - 1) * ArenaSpacing, 0, 0)`에 놓는다. 긴 쪽(`ArenaLength`)이 Z축이다. 팀 1은 -Z 쪽, 팀 2는 +Z 쪽에서 시작한다.
- 던진 원반은 던진 사람 앞 `ThrowOffset` 지점에서 `DiscY` 높이로 출발한다. 출발 지점이 벽 밖이면 던진 사람 위치에서 출발한다.

## 3. 입력 액션

진입 모듈이 서버에서 플레이어마다 `GameplayContext`(InputContext)를 **Player 밑에** 만든다. 액션은 그룹 모듈의 `Actions`에 선언한다.

| 액션 | Type | 키 | Scriptable 바인딩 | 읽는 법 | 들어가는 마일스톤 |
|---|---|---|---|---|---|
| `ThrowAction` | Bool | `MouseLeftButton`, `ButtonR2` | 없음 | 누른 순간 던진다 | M1 |
| `TouchThrowAction` | Bool | 없음 | `TouchBinding` | 누르는 동안 조준, 뗀 순간 던진다 | M1 (화면 버튼은 M2) |
| `AimAction` | Direction3D | 없음 | `AimBinding` | 매 스텝 방향 단위 벡터 | M1 |
| `ParryAction` | Bool | `F`, `MouseRightButton`, `ButtonL2` | `TouchBinding` | 누른 순간 | M2 |
| `DashAction` | Bool | `Q`, `ButtonB` | `TouchBinding` | 누른 순간 | M2 |

- 클라이언트의 `Input` 컨트롤러가 `RenderStepped`마다 `AimBinding:Fire(방향 단위 벡터)`를 부른다. 방향은 십자선이 가리키는 지점을 향해 내 HumanoidRootPart에서 뻗는 수평 방향이다.
- 시뮬레이션은 조준 값을 믿지 않는다. 타입, NaN, 길이를 검사하고 이상하면 캐릭터가 보는 방향을 쓴다.
- `AimBinding`으로 보낸 값이 서버에 도착하지 않는 것으로 확인되면 조준을 `Player:GetCameraState()`로 바꾼다 (리드가 M1 첫 테스트에서 판단).

## 4. 경기장 템플릿

`ServerStorage.Arenas.<이름>` Model. 원점 기준으로 만들고 MatchService가 복제해서 `PivotTo`로 옮긴다.

| 자식 | 내용 |
|---|---|
| `Floor` (Folder) | 바닥 파트. Anchored |
| `Walls` (Folder) | 원반이 튕기는 파트만. Anchored, 수직면. 원반의 `Spherecast`는 이 Folder만 Include 필터로 본다 |
| `Spawns` (Folder) | `Spawn1`~`Spawn4` (Attachment 또는 투명 Part). 1, 3이 팀 1이고 2, 4가 팀 2 |
| `Decor` (Folder) | 판정과 무관한 장식 |

- 복제본은 `Workspace.Arenas.<매치 이름>`에 놓는다. 스트리밍으로 빠지지 않게 `ModelStreamingMode`를 Persistent로 둔다 (API 문서로 확인하고 쓴다).
- 크기와 간격은 `Config.Arena*` 값을 따른다. 경기장 하나에 파트 300개, 동적 조명 8개 이하.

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
| `DiscY` | number | 원반이 나는 높이 (월드 Y). 바닥 윗면 + `Config.DiscHeight`. 이 매치의 모든 원반이 이 높이로만 난다 |
| `WallCount` | number | 경기장 `Walls`의 파트 수. 클라이언트가 불러오기를 확인할 때 쓴다 |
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
| `Dir` | Vector3 | (0,0,-1) | 진행 방향. 수평 단위 벡터 |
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
| 3 | 클라이언트 `Arena` 컨트롤러 | 벽 수, 바닥, 원반이 보이면 `ArenaReady`를 보낸다 |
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
- M1의 조준(PC): 마우스가 가리키는 화면 점에서 쏜 광선이 `DiscY` 높이의 수평면과 만나는 지점을 구하고, 내 HumanoidRootPart에서 그 지점을 향하는 수평 방향을 보낸다. 매치가 없으면 캐릭터가 보는 방향을 보낸다. 3인칭 어깨 너머 카메라와 터치 조준은 M2에서 바꾼다.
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
| 낀 꾸미기 | Player(봇은 봇 Model)의 Attribute `EquipDisc`, `EquipTrail`, `EquipKO` (string id). 서버만 쓴다. 없으면 `"default"` | M2는 B(기본값 넣기), M4는 데이터 파트 | M2 |
| 꾸미기 표 | `ReplicatedStorage.Shared.Defs.Cosmetics`: id마다 `kind`(`Disc`, `Trail`, `KO`), `rarity`, `price`(코인. 없으면 못 삼), `source`(`Default`, `Coins`, `Level`, `Pass`), 그리는 데 쓰는 값. M2에는 `default`와 시험용 하나씩만 | 리드 | M2 |
| 외형 그리기 | 클라이언트는 주인의 `Equip...` id로 꾸미기 표를 찾아 원반, 궤적, KO 이펙트를 그린다. 판정 크기와 보이는 크기는 스킨과 무관하게 같다. 내 것과 상대 것을 가르는 테두리 색과 경고색은 꾸미기 표와 따로 두고 스킨이 덮지 못한다 | C | M2 |
| KO 기록 | HumanoidRootPart Attribute `KOBySlot`(맞힌 원반의 `AttackSlot`, 강제 KO면 0), `KOBounces`(그 원반의 `Bounces`). `KO`와 같은 스텝에 서버가 쓰고 라운드 초기화 때 비운다 | A | M2 |
| 결과 알림 | `MatchService.onRoundEnded(fn)`, `MatchService.onMatchEnded(fn)`. 서버 안에서만 쓰는 콜백 등록. 인자는 표 하나: 매치 이름, 모드, 봇전 여부, 이긴 팀(무승부 0), 점수, 참가자별 `{id, team, isBot, koBySlot, koBounces}`, 걸린 시간, 기권 여부. 보상, 과제, 연승, 리더보드, 분석 이벤트가 여기에 붙는다 | B | M2 |
| 코인 지급 | 서버 함수 하나(`RewardService.grant(player, reason, base)`)로만 코인이 들어온다. 배수가 이 한 곳에서 걸린다 | 데이터 파트 | M4 |
| 상품 칸 | `ReplicatedStorage.Shared.Defs.Products`: 키(`DoubleCoins`, `Vip`, `LimitedBundle`, `CoinsSmall`, `CoinsMedium`, `CoinsLarge`), 종류, id(처음에는 0), 초안 가격. id가 0이면 버튼은 "준비 중" | 리드 | M4 |
| 보이는 자리 | 라운드 결과의 KO 이펙트 이름 한 줄, 승리 화면(승자 4초), 결과 창의 코인 내역 줄("코인 2배" 줄 포함), 로비의 상점 키오스크와 "오늘의 상점" 전광판 | C, B | M3 |
| UI 부품 | 재화 표시, 가격표, 꾸미기 카드, 등급 색, "준비 중" 버튼 상태 | UI 파트 | M3 |

M1은 이 약속이 생기기 전에 만들었다. M1의 원반 외형과 색은 `DiscView` 안에 박혀 있고, M2에서 위 길로 바꾼다.

## 12. M1을 만들며 정해진 것 (2026-12-29, 에이전트 보고에서)

- `ExitPos`의 Y는 발을 디딜 바닥 높이다. `Round`가 몸 높이를 더해 세운다. `SpawnN`은 X, Z만 쓰고 높이는 `DiscY - Config.DiscHeight`(바닥)에서 구한다.
- 봇 id는 -1001부터 내려간다. Studio 테스트 클라이언트의 UserId가 작은 음수라 -1부터 쓰면 겹친다. 테스트에서는 `start` 줄의 `slot2`나 매치의 `Slot2`를 읽는다.
- 콘솔의 `round N`은 `RoundId`라 서버 전체에서 이어진다. 둘째 매치는 1부터가 아니다.
- 8절 형식 밖의 `[DD]` 줄: `forfeit:`, `cancelled:`, `load slow:`, `pad: no match`, `respawning`(경고).
- `Closing`에서 사람만 `ExitPos`로 옮긴다. 봇은 제자리에 두고 MatchService가 지운다.
- 벽에 붙어 던지면 출발 지점을 벽에서 원반 반지름만큼 떼어 놓는다 (겹친 벽은 `Spherecast`가 못 찾는다).
- `RoundEnd` 동안 원반은 계속 날지만 맞음 판정은 없다. 싸우는 중에 새로 스폰된 캐릭터는 KO로 본다. 시작 자리에서 `ArenaLength`의 2배 넘게 벗어난 원반은 회수한다.
- `forceThrow`와 `forceKO`는 싸움이 풀린 뒤(`live` 줄 뒤)에만 먹는다. 카운트다운 중에 부르면 버려진다. 디버그 훅은 실패하면 `false, 이유`를 돌려준다 (`StartBotMatch`는 `nil, 이유`).
- 무승부 판정은 서버 프레임 단위다. 한 프레임 안에 양쪽이 KO면 무승부다.
- `MatchState`에 `idOf`, `getPlayer`, `isLive`, `MAX_SLOTS`가 더 있다. `isLive`, `canAct`, `isSudden`은 `time()`을 쓰므로 시뮬레이션 밖의 클라이언트 코드는 부르지 않는다.
- `Walls`에는 벽 파트를 직계 자식으로만 둔다 (클라이언트가 직계 자식 수를 `WallCount`와 비교한다). `Floor`에는 자식이 하나 이상 있다.
- 점수는 `RoundId`를 바꾸기 전에 올린다. 매치 승패 글자는 `RoundEnd`에서 점수가 `WinScore`에 닿았는지로 띄우는 것이 안전하다 (`Winner`는 `Closing`에서 적히고 곧 Folder가 지워진다).
- 카운트다운과 KO 동안 걷기는 0이지만 점프는 막지 않는다. 안쪽 벽은 점프로 올라설 수 없게 높이 9다.
- 터치와 게임패드의 조준은 M2까지 캐릭터가 보는 방향이다. 마우스 조준은 `PreferredInput`이 키보드·마우스일 때만 쓴다.
- 클라이언트가 만드는 보이는 원반과 섬광은 `Workspace.ClientFx`에 들어간다.
- 테스트용 조준 고정: Client 데이터모델에서 `Client.Controllers.Input` 모듈에 Vector3 Attribute `DebugAim`을 넣는다 (Studio에서만).
- M2를 시작할 때 `Config`로 옮길 지역 상수: `KoLinger`(1), 팀 색 둘, 궤적 길이(0.5), `CoverHeight`(9), `RootHeight`(3.2), `ExitRadius`(A는 10, B는 15로 서로 다르다. 하나로 맞춘다).
