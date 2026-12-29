# 원반 결투 (Disc Duels) 프로젝트 사실

이 게임에만 해당하는 사실을 적는다. 공통 규칙은 `AGENTS.md` 1부, 설계는 `PLAN.md`, 파트 사이 약속은 `docs/CONTRACT.md`가 기준이다.

## 어디에 무엇이 있나

| 무엇 | 위치 |
|---|---|
| 플레이스 | 아직 없음. 사용자가 새 플레이스를 `DiscDuels`라는 이름으로 저장하면 여기에 placeId를 적는다 |
| 계획서 | `PLAN.md` |
| 조사 메모 | `research.md` |
| 파트 사이 약속 (경로 담당, 입력 액션, Attribute, 리모트, 모듈 API) | `docs/CONTRACT.md` |
| Server Authority와 입력 적용 정리 | `docs/tech/sim-design.md` |
| 스크립트 사본 | `src/` (인스턴스 경로대로 `.luau`) |
| GitHub 저장소 | `mondoo0520/disc-duels` (공개). 문서와 `src/`의 스크립트만 올린다. 플레이스 파일은 올리지 않는다 |
| 테스트 훅 | `ServerStorage.DD_Debug` (BindableFunction). op 목록은 계약서에 적는다 |
| 수치 | `ReplicatedStorage.Shared.Config` |

## 사용자가 정한 것

1. 계획서 승인과 개발 시작 (2026-12-29): 여섯 게임의 계획서 요약을 보고 원반 결투를 먼저 개발할 게임으로 골랐다. 총괄 세션이 이 말을 전하며 개발 차례를 알렸다.
2. 개발은 한 번에 2~3개 게임만 한다 (2026-12-29).
3. 하위 에이전트는 Opus 5.6으로 돌린다. 한 번에 3개 이하.
4. 저장소는 `disc-duels`다. 전역 지침의 저장소 표에 올라 있다. 확인이 끝난 묶음마다 커밋하고 푸시한다.

## 리드가 정한 것 (이유와 함께)

1. **Server Authority를 쓴다** (2026-12-29). `get_best_practices`의 권장 목록에 올라 있고 Studio 스킬과 템플릿이 있다. 받아치기 타이밍과 이동 치트를 엔진이 맡는다. 새 플레이스라 켜도 깨질 기존 스크립트가 없다.
2. **Character Controller Library는 쓰지 않는다.** 커스텀 능력(대시)이 Studio 베타 기능이고 사용자가 Avatar Settings에서 따로 골라야 한다. 대시는 시뮬레이션 안에서 속도를 써서 만든다. 캐릭터는 기본 Humanoid다.
3. 스크립트는 Studio가 원본이다. `src/`는 확인이 끝난 묶음마다 내보내는 사본이다.

## 배운 것

- 조사 단계에서는 안내 도구(`get_best_practices`, `get_roblox_skill`)를 열려 있는 다른 게임의 `studio_id`로 불러도 플레이스에 닿지 않는다. 그 밖의 도구는 자기 플레이스에만 쓴다.
- `rbx-server-authority`와 `rbx-input-action-system` 스킬은 각각 90KB, 104KB라 한 번에 읽히지 않는다. 필요한 내용은 `docs/tech/sim-design.md`에 줄 번호와 함께 정리해 둔다.
- 이 PC에는 Luau 실행기가 없다. 순수 로직 테스트는 Studio의 Edit 모드에서 돌린다.
