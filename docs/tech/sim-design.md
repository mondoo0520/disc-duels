# 원반 결투: Server Authority와 Input Action System 적용 설계

2026-12-29 작성. 리드(계약서 작성)와 제작 에이전트가 읽는다.

- `(SA L123)`은 `rbx-server-authority` 스킬 원문, `(IAS L456)`은 `rbx-input-action-system` 스킬 원문의 줄 번호, `(문서)`는 Roblox creator-docs에서 확인한 것이다.
- **[제안]**은 원문 규칙 위에서 이 문서가 정한 설계, **[미확인]**은 원문에서 확인하지 못한 것이다 (11절에 모음).
- 이름과 숫자는 계약서에서 확정하고, 숫자는 전부 `Shared.Config`에 둔다.

핵심 결론:

1. 조준은 `AimAction`(Direction3D)의 Scriptable 바인딩으로 **방향 단위 벡터**를 보낸다.
2. 원반은 사람마다 하나인 **Anchored 파트**를 매치 동안 재사용하고, 시뮬레이션이 `Spherecast`로 직접 옮긴다. 같은 매치의 원반은 상대 것까지 클라이언트에서 예측을 켠다.
3. 던지기, 비행, 내 받아치기, 내 대시는 예측한다. KO, 점수, 순간이동은 서버만 정한다.
4. 던지기용 RemoteEvent는 없다. 매치 진행은 `Workspace.Matches`의 Folder Attribute로 시뮬레이션에 전한다.

## 1. 켜는 법과 켜면 바뀌는 것
Edit 데이터모델에서 `workspace.AuthorityMode = Enum.AuthorityMode.Server`를 실행하고 값을 다시 읽어 확인한다. 스크립트가 실패할 때만 사용자가 Workspace의 Properties에서 AuthorityMode를 Server로 바꾼다 (SA L24-37). 꺼져 있으면 예측이 없어서 플레이 테스트가 아무것도 증명하지 못한다 (SA L22).

| 같이 켜지는 것 (SA L30) | 이 게임에 주는 영향과 대책 |
|---|---|
| `StreamingEnabled` | 멀리 있는 파트가 클라이언트에 없을 수 있다. 아래 참고 |
| `Deferred` 신호 | 이벤트가 조금 늦다. 라운드 전환은 이벤트 대신 매 스텝 Attribute를 읽어 판단한다 |
| `PlayerScriptsUseInputActionSystem` | 플레이어 밑에 `JumpAction` 같은 기본 액션이 생긴다. 우리 액션은 다른 이름을 쓰고 `context:FindFirstChild(이름)`으로만 찾는다 (SA L219) |
| `NextGenerationReplication`, `UseFixedSimulation` | 원문에 설명이 없다 [미확인] |

`PlayerScriptsUseInputActionSystem`은 스크립트로 읽거나 쓸 수 없다 (IAS L115). 플레이 중 프로브 3에 `JumpAction`이 보이면 켜진 것이고, 안 보일 때만 사용자에게 Properties에서 Enabled로 바꿔 달라고 한다.

**경기장과 스트리밍.** 로비에서 떨어진 경기장으로 옮긴 직후 클라이언트에 바닥이 없으면 캐릭터가 떨어지는 것으로 예측되고, 벽이 없으면 `Spherecast`가 벽을 놓쳐 원반이 뚫고 갔다가 되돌아온다. 원반이나 상대 캐릭터가 아직 없을 수도 있다. 대책 [제안]:

1. 경기장 복제와 제거는 일반 서버 Script에서 한다. 시뮬레이션 밖이라 `Clone`, `Destroy`에 제한이 없다 (SA L75).
2. 매치 상태는 경기장 모델이 아니라 별도 Folder(9절)에 둔다.
3. 시작 전 확인: 서버가 매치 Folder에 `WallCount`를 적고 캐릭터를 옮긴다. 클라이언트는 벽 수, 바닥, 원반이 있는지 보고 RemoteEvent `ArenaReady`를 보낸다. 서버는 모두 받거나 제한 시간(5초)이 지난 뒤에 카운트다운을 연다. 그동안 `WalkSpeed`는 0이다.
4. 시뮬레이션은 `FindFirstChild`로 찾고 없으면 그 스텝을 건너뛴다 (SA L134).
5. 미리 불러오기(`Player:RequestStreamAroundAsync`, 모델의 Persistent 스트리밍 모드)는 원문에 없다 [미확인]. 쓰기 전에 API 문서를 확인한다.

## 2. Simulation 구조
```
ReplicatedStorage
└── Simulation              ModuleScript  진입 모듈 (원문 SA L253-361)
    ├── Client              Script, RunContext = Client   require(script.Parent).Start()
    ├── Server              Script, RunContext = Server   require(script.Parent).Start()
    ├── Round               그룹: 라운드 초기화, 자리 옮기기
    ├── Movement            그룹: 걷기 속도, 대시
    ├── Bots                그룹: 봇 의도와 이동
    ├── Discs               그룹: 던지기, 비행, 받아치기, 맞음, 회수
    ├── MatchState          도우미(그룹 아님): 매치 Folder 읽기
    └── DiscMath            도우미(그룹 아님): 순수 계산. 로직 테스트 대상
```
Client, Server, 진입 모듈, 그룹 모듈의 배치는 원문이 요구하는 형태다 (SA L236-243). 그룹 나누기와 도우미는 [제안]이다. `BindToSimulation` 호출과 `InputContext`는 게임 전체에서 하나씩, 진입 모듈에만 있다 (SA L44, L246-247).

그룹 모듈은 아래를 담은 테이블을 돌려준다. 모두 선택 사항이다 (SA L372-380).

| 이름 | 시그니처 | 도는 곳 |
|---|---|---|
| `Actions` | `{ { Name: string, Type: Enum.InputActionType, Keys: { Enum.KeyCode } } }` | 서버가 플레이어마다 액션을 만들 때 읽는다 |
| `Start` | `()` | 양쪽에서 한 번. 시뮬레이션 밖이라 제한 없음 |
| `SimulatePlayer` | `(player, humanoid, root, context, deltaTime)` | 예측 중인 플레이어마다 매 스텝 |
| `Simulate` | `(deltaTime)` | 매 스텝 한 번. 봇과 원반. `None` 검사는 직접 한다 |

플레이어마다 모든 그룹의 `SimulatePlayer`가 돈 다음 모든 그룹의 `Simulate`가 돈다 (SA L318-337). `GROUPS`를 `Round, Movement, Bots, Discs` 순서로 두면 원반 판정이 모든 이동과 입력 뒤에 온다.

진입 모듈은 `GROUPS`만 바꾸는 것이 원칙이지만 (SA L251), 이 게임은 두 군데를 더 고친다 [제안].

1. 원문의 액션 선언은 `Keys`만 만들므로 `ensureInputContext`의 `Keys` 루프 뒤에 아래를 넣는다. `Keys`는 비어 있어도 `{}`로 적는다.
```lua
for _, bindingName in spec.Scriptable or {} do
	local binding = Instance.new("InputBinding")
	binding.Name = bindingName
	binding.Type = Enum.InputBindingType.Scriptable
	binding.Parent = action
end
```
2. `RunService:BindToSimulation(module.Simulate, Enum.StepFrequency.Hz60)`. 기본은 30Hz이고 빠른 동작에는 60Hz가 맞다 (SA L356, L780). 저사양 기기에서 입력이 늦으면 30Hz로 내린다 (SA L745). 수치는 모두 초 단위로 적어 어느 쪽에서도 규칙이 같게 한다.

봇도 같은 규칙으로 싸우므로 던지기, 받아치기, 대시 함수는 `InputAction`을 직접 읽지 않고 의도 값(`throw`, `parry`, `dash`, `aim`)을 인자로 받는다 [제안].

## 3. 시뮬레이션 안에서 되는 것과 안 되는 것
| 할 일 | 안 되는 것 (SA L61-71) | 이렇게 한다 |
|---|---|---|
| 쿨다운, 타이머 | `task.wait`, `task.delay`, `os.clock`, `tick`. **오류 없이 틀린다** | 끝나는 시각을 `time()` 기준으로 Attribute에 적고 비교 (SA L123-132) |
| 방금 눌렀는지 | Luau 변수에 이전 값 저장 (되감기지 않음) | `...WasHeld` Attribute (SA L189-196) |
| 바뀌는 게임 값 | Luau 변수, `player:SetAttribute` | HumanoidRootPart나 원반의 Attribute (SA L52) |
| 난수 | `math.random`, 시드 없는 `Random.new()`. **오류 없이 틀린다** | 원반 규칙에는 쓰지 않는다. 필요하면 스텝마다 시드로 새로 만든다 (SA L114-121) |
| 인스턴스 만들기 | `Parent`를 넣은 뒤 `Name` 쓰기 | 만들기는 허용 (SA L140). 원반을 재사용하므로 쓸 일이 없다 |
| 지우기, 옮겨 담기 | `Destroy`, 기존 인스턴스의 `Parent` 쓰기. 오류 | 매치가 끝난 뒤 일반 서버 Script가 지운다 |
| 원반 숨기기, 색 | `Transparency`, `Color` 쓰기. 오류 | 판정용 파트는 만들 때부터 투명하게, 보이는 원반은 렌더러가 그린다 (SA L112) |
| KO | `Humanoid.Health` 쓰기, `TakeDamage`. 오류 | `KO` Attribute. 체력은 쓰지 않는다 |
| 알림 | RemoteEvent `Fire...`. 오류 | 시뮬레이션 밖에서 보낸다. Attribute 복제와 순서가 맞지 않는다 (SA L136) |
| 소리, 이펙트 | `Sound:Play`는 오류 | `RenderStepped` 렌더러가 Attribute 변화를 보고 낸다. Audio API도 밖에서만 쓴다 |
| 캐릭터 이동 | 표에 없는 메서드를 짐작으로 호출 | `WalkSpeed`, `CFrame`, `AssemblyLinearVelocity`, `ApplyImpulse`는 허용 (SA L64-65) |

- 표에 없는 멤버는 API 문서에 **Simulation Access** 표시가 있을 때만 쓴다 (SA L73). 서버 전용 가드 안의 코드도 이 표를 지킨다 (SA L55).
- 예측되는 인스턴스의 Attribute는 **시뮬레이션 안에서만** 쓴다 (SA L188). 매치 서비스는 HumanoidRootPart나 원반을 직접 고치지 않는다 (방법은 9절).

## 4. 입력
**컨텍스트 위치.** 진입 모듈이 서버에서 `GameplayContext`를 **Player 밑에** 만든다. 이미 들어온 플레이어도 챙긴다 (SA L209, L217). IAS 원문은 ReplicatedStorage를 우선 권하지만 (IAS L300), 거기 둔 컨텍스트는 시뮬레이션에 아무것도 전하지 못한다 (SA L209). 게임플레이 입력은 SA 규칙을 따른다. 메뉴는 클라이언트 전용 `MenuContext`(`Priority = 1200`, `Sink = true`)를 `Enabled`로 여닫고, `Sink`는 도중에 바꾸지 않는다 (IAS L532-536, L869-875).

| 액션 [제안] | Type | `Keys` | `Scriptable` | 읽는 법 |
|---|---|---|---|---|
| `ThrowAction` | Bool | `MouseLeftButton`, `ButtonR2` | 없음 | **누른 순간** 던진다 |
| `TouchThrowAction` | Bool | `{}` | `TouchBinding` | 누르는 동안 조준, **뗀 순간** 던진다 |
| `ParryAction` | Bool | `F`, `MouseRightButton`, `ButtonL2` | `TouchBinding` | 누른 순간 |
| `DashAction` | Bool | `Q`, `ButtonB` | `TouchBinding` | 누른 순간 |
| `AimAction` | Direction3D | `{}` | `AimBinding` | 매 스텝 방향 값 |

- `MouseButton1`은 KeyCode가 아니다 (SA L213). 트리거는 Bool에 묶으면 0.5에서 눌리고 0.2에서 떼어진다 (IAS L450-451).
- IAS는 의도 하나에 액션 하나를 권한다 (IAS L73-77). 던지기를 둘로 나눈 것은 나가는 시점이 다른 동작인데 시뮬레이션이 기기 종류를 모르기 때문이다. 모든 기기를 "떼면 던지기"로 통일하면 하나로 줄지만 마우스 반응이 클릭 길이만큼 늦다.

**조준 방향은 Scriptable로 보낸다.** 계산해서 만든 입력에는 Scriptable 바인딩을 쓰라는 규칙이 있다 (SA L221, 예시 L1055-1063, L1249-1287). `player:GetCameraState().CFrame`은 로켓 예시의 1인칭 분기에만 나오고 설명이 없어 (SA L1172-1176) 예비안으로 둔다. 채택 이유:

1. Player 밑 InputAction의 상태는 서버로 가고 재시뮬레이션 때 다시 재생된다 (SA L209).
2. 어깨 너머 시점은 카메라와 손의 위치가 다르다. 십자선이 가리키는 지점을 찾아 몸에서 그쪽으로 가는 방향을 구해야 한다.
3. 폰 조준 보정을 같은 자리에서 더할 수 있다.
```lua
-- Client.Controllers.Input, outside the simulation
RunService.RenderStepped:Connect(function()
	local ray = camera:ViewportPointToRay(crosshair.X, crosshair.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * AIM_RANGE, aimParams)
	local target = if hit then hit.Position else ray.Origin + ray.Direction * AIM_RANGE
	local delta = target - root.Position
	if delta.Magnitude > 0.1 then aimBinding:Fire(delta.Unit) end
end)
-- Simulation side: never trust the value (SA L223-230)
local function readAim(context: Instance, root: BasePart): Vector3
	local action = context:FindFirstChild("AimAction") :: InputAction?
	local v = action and action:GetState()
	if typeof(v) ~= "Vector3" then return root.CFrame.LookVector end
	local m = v.Magnitude
	if m ~= m or m < 0.5 or m > 1.5 then return root.CFrame.LookVector end -- NaN, inf, zero
	return v.Unit
end
```
- 위치가 아니라 **단위 벡터**를 보낸다. `ClampMagnitudeToOne`의 기본값이 true라 Direction3D 결과를 길이 1로 자르기 때문이다 (IAS L442). `Fire` 값에도 적용되는지는 [미확인]이지만 단위 벡터면 상관없다.
- `Fire`는 `BindToSimulation`이나 `Stepped`에서 부르지 않는다 (IAS L313). 컨트롤러는 복제돼 온 바인딩을 `WaitForChild`로 기다려도 된다 (SA L1260).

**터치.** 화면 버튼이 `TouchBinding:Fire(true)`, `Fire(false)`를 부른다. IAS가 인정하는 방법이다 (IAS L524).

- 손가락이 버튼 밖에서 떨어지거나 화면이 닫혀도 반드시 `Fire(false)`를 보낸다. 라운드가 멈춘 동안의 "뗌"은 던지기로 치지 않는다 (9절의 행동 가능 여부를 먼저 본다).
- 조준선은 렌더러가 `TouchThrowAction:GetState()`를 읽어 그린다.
- `UIButton` 바인딩은 IAS가 기본으로 권하고 누르는 동안 true를 유지하지만 (IAS L1103, L1154), 실행 중에는 PlayerGui의 버튼을 가리켜야 한다 (IAS L1153). 우리 바인딩은 서버가 만들고, 클라이언트가 만든 바인딩이 서버까지 전달되는지는 [미확인]이라 쓰지 않는다.
- 던지기 버튼을 누른 손가락으로 카메라까지 돌릴 수 있는지는 [미확인]이다. 안 되면 카메라 컨트롤러가 버튼의 끌기를 직접 읽는다. 카메라용 `UserInputService`는 허용된다 (SA L479, L501).

**게임패드**의 조준은 카메라를 거쳐 같은 `AimBinding`으로 간다. 조작 안내는 `InputActionLabel`에 액션을 넣으면 기기에 맞게 바뀐다 (IAS L476-486).

## 5. 원반
**Anchored 파트를 시뮬레이션이 매 스텝 `CFrame`으로 옮기는 방식(가)을 권한다.** 물리 엔진에 맡기면(나) 근처 파트가 자동으로 예측되는 이점은 있지만 (SA L156), 튕김이 마찰과 회전에 좌우되고 로직 테스트를 할 수 없다. (가)는 위치, 방향, 속도만 같으면 양쪽 결과가 같다. 대신 Anchored는 자동 예측이 안 되므로 클라이언트에서 켜야 한다 (SA L157).

`CFrame` 쓰기는 허용 목록에 있고 (SA L64), `WorldRoot:Spherecast`는 API 문서에 `simulationAccess: true`로 적혀 있다 (문서). `Raycast`의 표시는 확인하지 못했으므로 시뮬레이션 안에서는 `Spherecast`만 쓴다. `Spherecast(position, radius, direction, params)`의 함정 (문서):

- 이동 거리는 `direction`의 길이이고 최대 1024스터드다. `Position`은 닿은 점이라 **구의 중심은 `pos + dir * hit.Distance`로** 구한다.
- **시작할 때 이미 겹친 파트는 찾지 못한다.** 튕긴 뒤에는 법선 쪽으로 조금 띄우고, 던질 때는 몸 중심에서 손 위치까지 먼저 쏴서 벽 너머에서 나가지 않게 한다.
```lua
-- one step of flight; handles two walls in one step (corners)
for _ = 1, MAX_CONTACTS_PER_STEP do
	if left <= 1e-3 then break end
	local hit = workspace:Spherecast(pos, RADIUS, dir * left, wallParams)
	local travel = if hit then hit.Distance else left
	local stop = pos + dir * travel
	if resolveContact(disc, match, pos, stop) then return end -- parry or hit on this segment
	pos, left = stop, left - travel
	if hit then
		if bounces >= maxBounces then state = "Returning" break end
		bounces += 1
		dir = DiscMath.reflect(dir, hit.Normal) -- d - 2 * d:Dot(n) * n
		pos += hit.Normal * SKIN
	end
end
```
벽만 맞게 거른다. 캐릭터가 걸리면 양쪽 결과가 갈린다. 원문에 나오는 `Exclude` 필터(SA L1268)나 `CollisionGroup`(SA L1109)으로 한다. 벽은 Anchored로 두고 매치 동안 움직이지 않는다. `DiscMath`에는 벽 찾기 함수를 인자로 넘겨 Edit 모드에서 가짜 벽으로 테스트한다.

**재사용한다.** 새로 만들면 지울 때 `Removed` 표시와 `PostSimulation` 처리가 필요하고 매번 `task.defer`로 예측을 켜야 한다 (SA L110, L138-140). 규칙도 한 사람에 하나다. 매치 서비스가 시뮬레이션 밖에서 만들고 처음 값까지 넣은 뒤 `Parent`를 준다.

**같은 매치의 원반은 전부 예측을 켠다** [제안]. 내 것만 켜면 상대 원반은 과거 위치로 보이는데 내 캐릭터는 앞서 예측되므로 받아치기가 서버 판정과 어긋난다. 비행에는 입력이 필요 없으니 상대 원반도 던져진 뒤에는 정확히 예측된다 (같은 원리: SA L772). 대가로 상대가 던진 순간 원반이 지연만큼 앞에서 나타난다. 던지기 전 짧은 예비 동작(0.1~0.15초)으로 가릴 수 있다.
```lua
-- Discs.Start(), client only, outside the simulation
local function predict(d: Instance)
	if d:IsA("BasePart") and d.Name == "Disc" and MatchState.isLocalMatch(d) then
		RunService:SetPredictionMode(d, Enum.PredictionMode.On)
	end
end
matches.DescendantAdded:Connect(predict) -- also catches parts that stream in later (SA L912)
for _, d in matches:GetDescendants() do predict(d) end
```
원반이 매치 Folder의 `Slot` 값보다 먼저 올 수 있으므로 `Slot`이 바뀔 때도 다시 검사한다. 다른 매치의 원반은 켜지 않는다. 예측 인스턴스 수가 곧 비용이다 (SA L174).

**원반 Attribute** [제안]. 인스턴스마다 처음 64개, 이름 50자, 문자열 값 50자를 넘으면 오류 없이 어긋난다. 한 번 만들고 타입을 바꾸지 않는다 (SA L186-187).

| 이름 | 타입 | 뜻 |
|---|---|---|
| `OwnerSlot` | number | 원래 주인의 자리 번호. 매치 동안 안 바뀜 |
| `AttackSlot` | number | 지금 누구의 공격인가. 받아치면 바뀐다 |
| `State` | string | `Held`, `Flying`, `Returning` |
| `Dir`, `Speed` | Vector3, number | 진행 방향(단위 벡터), 초당 스터드 |
| `Bounces`, `MaxBounces` | number | 튕긴 횟수, 던질 때 정한 한도(서든데스 반영) |
| `RoundSeen` | number | 마지막으로 초기화한 라운드 번호 |
| `ThrowSeq`, `BounceSeq`, `ParrySeq` | number | 일어날 때마다 1 증가. 이펙트용 |

위치는 파트의 `CFrame`이 상태다. `Held`일 때는 판정용 파트를 옮기지 않고 렌더러가 손에 든 원반을 그린다. `Returning`은 벽을 무시하고 주인에게 곧장 가며 판정이 없고, 가까워지면 `Held`가 된다. 보이는 원반(스킨, 궤적)은 클라이언트가 만든 별도 파트가 따라가고, 큰 보정은 부드럽게 줄인다 (SA L768, 예시 L1482-1679).

## 6. 받아치기, 맞음, KO
| 일 | 어디서 | 이유 |
|---|---|---|
| 내 던지기, 원반 비행, 튕김, 내 받아치기 | 예측 | 바로 보여야 하고, 내 캐릭터와 원반이 모두 예측된다 |
| 상대의 받아치기 | 서버만 | 상대 캐릭터는 내 클라이언트에서 `None` (SA L158) |
| 맞음, KO (나와 상대 모두) | 서버만 (`RunService:IsServer()`) | 틀린 KO를 되돌리면 보기 나쁘다 (SA L55) |
| 점수, 라운드 끝 | 시뮬레이션 밖 서버 | 9절 |

판정 [제안]: 이번 스텝에 원반이 지나간 선분과 대상 HumanoidRootPart의 가장 가까운 거리를 잰다. 아바타 크기와 관계없이 맞는 범위가 같다. 받아치기 창을 먼저 본다.
```lua
-- inside resolveContact, for each target slot that is not on AttackSlot's team and is in range
if RunService:GetPredictionStatus(targetRoot) == Enum.PredictionStatus.None then continue end
if time() < (targetRoot:GetAttribute("ParryUntil") or 0) then
	parry(disc, targetSlot, aim) -- Dir = aim, Speed *= 1.15, Bounces = 0, AttackSlot, ParrySeq += 1
	return true
elseif RunService:IsServer() then
	targetRoot:SetAttribute("KO", true)
	disc:SetAttribute("State", "Returning")
	return true
end
```
**상대가 예측되지 않아서 생기는 일.** 내 화면에서 원반이 상대를 잠깐 지나친 뒤 KO나 받아치기로 고쳐진다. 상대는 약간 과거 위치로 보이므로 (SA L766) 움직이는 상대는 앞을 겨눠야 한다. 상대 위치를 되돌려 판정하는 기능은 원문에 없다. 상대 캐릭터까지 예측을 켜면 CPU를 더 쓰고 보정이 더 눈에 띄어 (SA L766) 쓰지 않는다.

**계획서 7.2의 "받아치기 시각 150ms 보정"은 빼는 것을 권한다.** 클라이언트가 앞서 예측하고 서버가 같은 입력으로 같은 계산을 하는 구조라 (SA L4) 누른 시각을 따로 보낼 필요가 없다. 서버에만 보정을 더하면 양쪽 결과가 갈린다.

**HumanoidRootPart Attribute** [제안]: `ThrowWasHeld`, `TouchThrowWasHeld`, `ParryWasHeld`, `KO`(boolean), `ParryUntil`, `ParryReadyAt`, `RoundSeen`(number). 대시용은 7절, 봇용은 8절. 받아치기를 누르면 `ParryUntil = now + 0.3`, `ParryReadyAt = now + 1.8`(창 0.3초 + 벌 1.5초), 성공하면 `ParryReadyAt = now`로 되돌린다.

**한 번짜리 이펙트**는 번호 Attribute와 클라이언트 렌더러로 낸다 [제안]. `RenderStepped`에서 `...Seq`를 지난 프레임 값과 비교해 **늘었을 때만** 재생하고, 지난 값은 매 프레임 현재 값으로 맞춘다. `KO`는 켜지면 연출 시작, 꺼지면 원상 복구다 (SA L112, 예시 L967-1009). `SimulationEvents`(SA L1289-1480)는 이벤트마다 인스턴스를 만드는 방식이라, 원반과 캐릭터가 늘 있는 이 게임에는 필요 없다.

## 7. 대시
Character Controller Library 없이 기본 Humanoid로 간다. 계획서 7.1 표의 대시 줄도 바꾼다. 아래는 원문의 대시 예시(SA L422-442)와 시간 처리(SA L125-131)를 합친 것이다.
```lua
local function simulateDash(humanoid: Humanoid, root: BasePart, held: boolean, canAct: boolean)
	local now = time()
	local wasHeld = root:GetAttribute("DashWasHeld") == true
	local readyAt = root:GetAttribute("DashReadyAt") or 0
	local endsAt = root:GetAttribute("DashEndsAt") or 0
	local dir = root:GetAttribute("DashDir") or Vector3.zero
	if canAct and held and not wasHeld and now >= readyAt then
		local move = humanoid.MoveDirection -- use facing when standing still
		local flat = if move.Magnitude > 0.1 then move else root.CFrame.LookVector * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.01 then
			dir, endsAt, readyAt = flat.Unit, now + Config.DashTime, now + Config.DashCooldown
		end
	end
	if canAct and now < endsAt then
		root.AssemblyLinearVelocity = dir * Config.DashSpeed + Vector3.yAxis * root.AssemblyLinearVelocity.Y
	end
	root:SetAttribute("DashWasHeld", held)
	root:SetAttribute("DashReadyAt", readyAt)
	root:SetAttribute("DashEndsAt", endsAt)
	root:SetAttribute("DashDir", dir)
end
```
- 속성 읽기는 모두 허용된다 (SA L63). 다만 `MoveDirection`이 서버와 클라이언트에서 같은 값인지는 [미확인]이다. 대시할 때마다 되돌아가면 이것부터 의심한다.
- 걷기 속도도 `Movement`가 매 스텝 쓴다 (행동할 수 없으면 0). `WalkSpeed`를 쓰는 곳은 여기 하나로 한다.
- 속도가 한 번에 크게 바뀔수록 상대 화면의 보정이 눈에 띈다 (SA L772). 두 사람 테스트에서 거슬리면 시작과 끝을 부드럽게 한다.

## 8. 봇
봇은 Player가 아니라 진입 모듈의 플레이어 루프와 `InputContext`에 들어가지 않는다. 캐릭터는 서버 Script가 `Workspace.Bots`에 만들고, `Bots.Simulate`가 직접 돈다. 의도가 흐르는 길 [제안]:
```
봇 두뇌 (일반 서버 Script, 초당 5~10번): 난수, 난이도, 길 찾기. 제한 없음
  → BotMind 테이블 (서버 전용 Luau)
Bots.Simulate의 IsServer() 부분: 테이블을 읽어 봇 HumanoidRootPart의 Attribute에 쓴다
  → BotMove, BotAim (Vector3), BotThrow, BotParry, BotDash (boolean)
Bots.Simulate의 공용 부분: Attribute를 읽어 플레이어와 같은 던지기, 받아치기, 대시 함수를 부른다
```
- 두뇌가 Attribute에 바로 쓰지 않는 것은 SA L188 때문이다. 시뮬레이션에서 Luau 테이블을 읽는 것은 보통 A4 위반이지만, 되감기는 클라이언트에서만 일어나고 (SA L4) 이 부분은 서버에서만 돈다. 원문이 직접 다룬 경우는 아니고 이 문서의 해석이다.
- M1의 가만히 서 있는 봇은 두뇌 없이 캐릭터와 `Slot` 등록만으로 된다.
- 이동: `Humanoid:Move`, `MoveTo`의 Simulation Access 표시는 [미확인]이다. 표시가 있으면 `Humanoid:Move`, 없으면 허용이 확인된 `AssemblyLinearVelocity`와 `CFrame`으로 움직인다.
- 클라이언트에서의 모습: 봇은 Anchored가 아니라서 내 캐릭터 가까이 오면 Humanoid까지 묶여 **자동으로 예측된다** (SA L156). 사람 상대와 다르다. 클라이언트의 `Bots.Start()`에서 봇의 HumanoidRootPart, Humanoid, Animator에 `SetPredictionMode(..., Enum.PredictionMode.Off)`를 걸어 (나중에 들어오는 것은 `DescendantAdded`로) 사람 상대와 같은 조건으로 만든다 [제안]. 봇의 원반은 예측을 켠다.

## 9. 시뮬레이션 밖의 매치 진행
**매치 Folder** `Workspace.Matches.<id>` [제안]. 매치 서비스(일반 서버 Script)만 쓰고 나머지는 읽기만 한다. Folder는 예측 대상이 아니라서 (SA L159) 시뮬레이션 밖에서 써도 SA L188에 걸리지 않는다.

| Attribute | 타입 | 뜻 |
|---|---|---|
| `Phase` | string | `Loading`, `Round`, `RoundEnd`, `Closing` |
| `RoundId` | number | 초기화 신호. **서버 전체에서 겹치지 않게** 계속 늘린다. 매치마다 1부터 세면 지난 매치의 `RoundSeen`과 같아져 초기화가 빠진다 |
| `LiveAt`, `SuddenAt` | number | 싸움이 풀리는 시각, 서든데스 시각 (`time()` 기준). **미리** 적는다 |
| `Slot1`~`Slot4`, `Team1`~`Team4` | number | UserId(봇은 음수 id), 팀 1 또는 2 |
| `Spawn1`~`Spawn4`, `ExitPos` | Vector3 | 라운드 시작 자리, 로비 복귀 자리 |
| `Score1`, `Score2`, `WallCount` | number | 점수, 스트리밍 확인용 벽 수 |

**행동 가능 여부**는 `Phase == "Round" and time() >= LiveAt and not KO`다. 시작 시각을 몇 초 앞서 복제해 두면 양쪽이 같은 스텝에 풀린다.

**라운드 초기화와 순간이동**은 시뮬레이션 안의 `Round` 그룹이 `IsServer()` 가드에서 한다 [제안]. `RoundSeen`이 `RoundId`와 다르면 KO와 쿨다운을 비우고 시작 자리로 옮기며, 원반은 `Held`로 되돌린다. `CFrame`과 `AssemblyLinearVelocity`(0으로) 쓰기는 허용된다 (SA L64). 클라이언트는 경기장을 못 불러왔을 수 있어 예측시키지 않고, 늦는 한 왕복은 화면 전환으로 가린다. 시뮬레이션 밖 서버 Script에서 옮겨도 되는지는 원문에 분명한 답이 없다. 밖에는 호출 제한이 없지만 (SA L75) 예측 상태를 밖에서 바꾸는 것은 되돌아감의 원인으로 꼽힌다 (SA L661).

| 순서 | 하는 곳 | 일 |
|---|---|---|
| 1 | 서버 Script | 패드가 차면 경기장, 원반, 매치 Folder를 만든다. `Phase = "Loading"`, 새 `RoundId` |
| 2 | 시뮬레이션 (서버) | 캐릭터를 시작 자리로 옮긴다 |
| 3 | 클라이언트 → 서버 | RemoteEvent `ArenaReady`. 서버는 참가자인지 확인하고 속도 제한을 건다 |
| 4 | 서버 Script | `LiveAt = time() + 3`, `SuddenAt = LiveAt + 25`, `Phase = "Round"` |
| 5 | 시뮬레이션 | 싸움. 서버가 `KO`를 쓴다 |
| 6 | 서버 `RunService.PostSimulation` | 한 팀이 모두 KO면 점수를 올리고 `Phase = "RoundEnd"` |
| 7 | 서버 Script | 잠깐 뒤 새 `RoundId`로 4번부터 되풀이. 5점이면 `Phase = "Closing"` |
| 8 | 시뮬레이션 (서버) | `Closing`이면 `ExitPos`로 옮긴다 |
| 9 | 서버 Script | 보상을 주고, 옮겨진 것을 확인한 뒤 경기장과 매치 Folder를 `Destroy` |

- 서버 Script의 기다리기에는 `task.wait`를 써도 된다. 패드, 재대결, 상점은 평범한 서버 코드와 RemoteEvent다.
- 다시 세우기는 새로 스폰하지 않고 옮기기로 한다. 새 캐릭터는 Attribute가 모두 사라진다. 라운드 도중 새로 스폰됐으면(`RoundSeen`이 nil이고 `LiveAt`이 지남) KO로 처리한다. 안 그러면 스폰이 부활이 된다. 나간 플레이어는 기권이다.
- 계획서 M1 완료 기준 (3) "던지기 리모트의 검사와 속도 제한"은 대상이 없어진다. `AimAction` 값 검사와 "원반이 `Held`가 아니면 못 던짐"으로 바꿔 적는다.

## 10. 확인과 디버깅
| 에이전트가 할 수 있는 것 | 데이터모델 | 이 게임에서 볼 것 |
|---|---|---|
| `DiscMath` 로직 테스트 | Edit | 반사각, 튕김 뒤 회수, 선분과 점의 거리, 속도 누적 |
| 프로브 1: 예측 상태 (SA L671-689) | Client | 내 HumanoidRootPart와 내 매치의 `Disc` 전부 `Predicted`, 봇은 `None` |
| 프로브 2: Attribute 비교 (SA L691-706) | Server, Client | 멈춰 있을 때 값이 같은지. 원문은 HumanoidRootPart만 보므로 원반도 넣는다 |
| 프로브 3: 액션 목록 (SA L708-718) | Client | `GameplayContext`의 다섯 액션과 기본 `JumpAction` |
| 입력 흉내 (IAS L1861-1873) | Client | `TouchBinding:Fire(true)` 후 `Fire(false)`. `AimBinding`은 매 프레임 덮어써지므로 컨트롤러에 디버그용 고정값 자리를 둔다 |
| `[resim]` 임시 로그 (SA L720-723) | 코드에 추가 | 혼자 움직이는데 많이 찍히면 양쪽 계산이 다르다. 확인 뒤 지운다 |

증상별 원인 표는 SA L656-667이다.

- **혼자 하는 테스트로 증명되는 것**: 내 캐릭터와 원반의 예측, 입력 전달, 봇 매치가 끝까지 도는 것, 콜백 오류 없음.
- **증명되지 않는 것** (SA L40): 다른 플레이어가 보이는 모습, 실제 지연에서의 받아치기, 상대의 받아치기와 KO가 고쳐지는 모습. 2명 이상의 **Test > Clients and Servers**가 필요하고, 보고에 이 한계를 적는다.
- **사용자가 직접 여는 것** (SA L725): 플레이 중 **Ctrl+Shift+F6** 시각화 도구(예측 성공률, 입력 수락률, 예측 인스턴스 수), Studio 설정의 **Are Regions Enabled**(자동 예측 범위). 입력이 늦으면 Resim Steps, Max Resim Steps, Input Latency 값을 읽어 달라고 한다 (SA L727-748).

## 11. 위험과 미확인
**원문으로 확정하지 못한 것** (M1 첫 플레이 테스트에서 위에서부터 확인):

1. 서버가 만든 Scriptable 바인딩에 클라이언트가 `Fire`한 값이 서버까지 가는지. 원문 예시가 이 구조지만 (SA L1041-1066, L1260), IAS 원문은 Player 밑의 `Fire()`를 문제 후보로 꼽는다 (IAS L1882). 서버에서 `GetState()`를 읽어 확인하고, 안 되면 조준은 `GetCameraState()`로 바꾼다.
2. `GetCameraState()`의 Simulation Access 표시와, 직접 만든 카메라가 반영되는지.
3. `Raycast`, `Humanoid:Move`, `MoveTo`의 Simulation Access 표시. `Humanoid.MoveDirection`이 양쪽에서 같은지.
4. 경기장 사이의 알맞은 거리, 스트리밍 반경, 미리 불러오기 API의 동작.
5. `RaycastResult.Normal`과 벽 폴더만 넣는 Include 필터. 이번에 읽은 발췌에 없었다. Edit 모드 테스트로 확인된다.
6. 메뉴의 `Sink`가 누르고 있던 Bool을 false로 바꾸는지, Scriptable도 막는지. 메뉴를 열 때 컨트롤러가 `Fire(false)`를 보내게 한다.
7. 봇의 Humanoid와 Animator까지 `PredictionMode.Off`가 걸리는지 (프로브 1).
8. 터치 버튼을 누른 채 카메라 돌리기, 클라이언트가 만든 `UIButton` 바인딩의 서버 전달.
9. 게시된 게임에서 Server Authority를 쓸 때의 제한. 계획서는 베타라고 적었고 읽은 원문에는 언급이 없다.
10. 공식 Laser Tag 템플릿(SA L774)의 판정 방식. 이름만 확인했다.

**리드가 정할 것** (괄호는 권하는 기본값):

1. 원반이 수평으로만 나는가 (수평. 튕김을 읽기 쉽고 폰 조준이 편하다. 조준의 Y를 버리고 벽은 수직으로 만든다)
2. "3번까지 튕김"의 끝 (네 번째로 벽에 닿는 순간 회수)
3. 받아친 원반의 튕김 횟수와 돌아갈 주인 (횟수는 0부터, 원래 주인에게)
4. 던지기 예비 동작 (0.1초로 시작하고 사용자가 해 본 뒤 조정)
5. 같은 스텝에 양쪽이 KO일 때 (무승부, 라운드를 다시). 같은 팀 원반 (맞지 않음)
6. 연습장에서도 던지려면 매치 Folder가 필요하다 (사람마다 연습용 매치 하나, `Phase`를 `Round`로 고정)
7. 60Hz인가 30Hz인가 (60Hz로 시작, 폰에서 입력 지연이 보이면 30Hz)
8. 경기장을 못 불러온 사람 (제한 시간을 한 번 늘리고, 그래도 안 되면 매치 취소)

**설계 위험:** 상대의 결정은 늘 늦게 도착하므로 가까이서 던진 원반은 지연이 크면 받아칠 시간이 줄어든다. 조준 방향은 클라이언트가 정하므로 자동 조준 스크립트는 막지 못한다. `AimAction`은 계속 바뀌는 입력인데 대역폭 영향은 재 보지 않았다.
