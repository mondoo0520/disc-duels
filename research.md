# 대전 액션 장르 조사 메모

- 조사일: 2026-12-29 (숫자는 모두 이날 본 값이다. 따로 적지 않으면 UTC 09:00 무렵)
- 목적: 로블록스 대전 액션 장르에서 만들 오리지널 게임의 계획서(`PLAN.md`)를 쓰는 데 필요한 근거
- 범위: 플레이어끼리 실시간으로 겨루는 게임 (배틀그라운드형 격투, 아레나 PvP, 듀얼, 슈터). 떼몹 생존 로그라이트는 제외
- 표기: 직접 열어 본 것만 숫자로 적었다. 검색 요약으로만 본 것은 "요약만", 못 본 것은 "미확인"이라고 적었다

## 1. 출처

| 기호 | 출처 | 주소 | 무엇을 봤나 |
|---|---|---|---|
| A | Bloxodes 2026년 11월 리포트 | https://bloxodes.com/stats/reports/roblox-november-2026 | 장르 비중, 상위 100개 표, 방문당 체류 시간 |
| B | Bloxodes 게임별 통계 | https://bloxodes.com/stats/games/ 뒤에 게임 이름과 유니버스 ID | 월별 평균·최고 동접, 성숙도 등급 |
| C | Roblox 공개 API (게임 정보) | https://games.roblox.com/v1/games?universeIds=… | 현재 접속자, 누적 방문, 서버 정원, 만든 날, 장르 |
| D | Roblox 공개 API (좋아요) | https://games.roblox.com/v1/games/votes?universeIds=… | 좋아요 비율 |
| E | Roblox 공개 API (게임패스) | https://apis.roblox.com/game-passes/v1/universes/{id}/game-passes | 판매 중인 게임패스 이름과 가격 |
| F | Roblox 공개 API (검색) | https://apis.roblox.com/search-api/omni-search?searchQuery=… | 이름으로 게임 찾기, 비슷한 콘셉트가 있는지 |
| G | Replay 2026 보도 (Alvinology) | https://alvinology.com/2026/12/18/roblox-2026-replay-reveals-top-games-viral-searches-and-trends-set-to-shape-2027/ | 플랫폼 연말 결산의 장르 성장 |
| H | PCGamesN 2026-01-24 | https://www.pcgamesn.com/roblox/highest-revenue-jan-2026 | 매출 차트에서의 RIVALS |
| I | GAMES.GG RIVALS 안내 (2026-12-27 갱신) | https://games.gg/roblox/guides/roblox-rivals-guide-modes-loadouts-keys-ranks/ | RIVALS의 모드, 시작 흐름, 성장 |
| J | Roblox 2026년 2분기 주주 서한 | https://s27.q4cdn.com/984876518/files/doc_financials/2026/q2/Roblox-Q2-2026-Earnings-Shareholder-Letter.pdf | 연령 분포, DAU (요약만, 원문은 열지 않음) |
| K | Creator Hub 문서 (Server Authority) | https://github.com/roblox/creator-docs/blob/main/content/en-us/projects/server-authority/index.md | 서버 권위 시뮬레이션의 구조와 상태 |
| L | RoWatcher | https://rowatcher.com/games/4777817887/blade-ball/dying | Blade Ball 추세 (요약만) |

게임 페이지 설명문은 C의 `description` 필드로 읽었다.

## 2. 시장

### 2.1 장르 규모 (A, 2026년 11월 평균 동접)

| 장르 | 평균 동접 | 비중 | 전월 대비 | 상위 100 안 | 대표 게임 |
|---|---|---|---|---|---|
| Simulation | 374만 | 35.2% | -1.9p | 27 | Steal an egg |
| Survival | 142만 | 13.4% | -1.7p | 17 | Murder Mystery 2 |
| Roleplay & Avatar Sim | 117만 | 11.0% | +0.3p | 12 | Brookhaven RP |
| **Action** | **79.2만** | **7.5%** | +0.2p | 8 | Jujutsu Shenanigans |
| RPG | 55.3만 | 5.2% | +1.4p | 4 | Blox Fruits |
| Obby & Platformer | 46.7만 | 4.4% | +0.3p | 2 | DONT SPLASH |
| **Shooter** | **39.7만** | **3.7%** | -0.3p | 4 | RIVALS |
| Sports & Racing | 36.7만 | 3.5% | +0.7p | 6 | Volleyball Legends |
| Strategy | 29.0만 | 2.7% | +0.9p | 5 | AA |

- Action과 Shooter를 더하면 평균 약 119만 명, 플랫폼의 11.2%다. 플랫폼 전체 평균은 1,063만 명(전월 대비 -4.3%).
- 방문 한 번의 평균 길이: Action 12.0분, Shooter 11.3분. 전체에서 긴 쪽은 RPG 23.0분, 짧은 쪽은 Obby 8.3분.
- 주말 평균 동접이 평일보다 47.1% 높다. 가장 붐비는 시간은 토요일 15시(UTC).
- 상위 10개 게임의 점유가 8월 말 33.5%에서 11월 말 22.7%로 내려갔고, 100위 밖 게임들이 52.7%를 차지한다. 11월 상위 100에 새 게임이 28개 들어왔다. 작은 게임에게 돌아가는 몫이 커지는 중이다.
- B의 게임 페이지 기준으로 Action 장르에 집계된 게임은 4,991개다. 그중 상위 100에 든 것이 8개.

### 2.2 추세 (G)

- Roblox의 2026년 연말 결산에서 플레이 시간이 가장 빨리 늘어난 장르는 액션, 슈터, RPG였다. 슈터에서는 RIVALS와 Hypershot, 액션에서는 Murderers VS Sheriffs와 BedWars가 이름으로 언급됐다. (보도로 확인. Roblox 뉴스룸 원문은 찾지 못함)
- 가장 빨리 늘어난 연령층은 18세 이상이고, 이 층이 많이 하는 장르 목록에 액션과 슈터가 들어 있다.
- 플레이어 한 명이 한 달에 새 게임을 평균 18개쯤 해 본다. 새 게임이 시도될 기회는 많고, 붙잡아 두기가 어렵다는 뜻이다.

### 2.3 이용층과 기기

- 연령 (J, 요약만): 연령 확인을 마친 이용자 기준으로 13세 미만 35%, 13~17세 38%, 18세 이상 27% (2026년 2분기). 2분기 DAU는 1억 2,300만.
- 기기별 비중: 숫자는 미확인. H는 모바일이 가장 큰 플랫폼이라고 쓰고 있다.
- 조사한 대전 게임은 거의 모두 설명문에 PC, 폰, 태블릿, 콘솔 지원을 적어 두었다 (RIVALS, One Tap, Hypershot, Dueling Grounds, Deagle Arena).
- 조사한 대전 게임의 성숙도 등급은 B에서 모두 "All Ages"로 나온다 (RIVALS, MVSD, One Tap, Deagle Arena, JJS, TSB, BedWars, Blade Ball).

### 2.4 수익화

- H: 2026년 1월에 RIVALS가 PC 매출 차트 1위, 모바일 매출 차트 2위였다. 무기 스킨이 주 상품이다.
- 판매 중인 게임패스 (E):

| 게임 | 게임패스 (로벅스) |
|---|---|
| RIVALS | 묶음 상품 8개: 59, 95, 249, 649, 865, 975, 999, 1425 |
| MVSD | 2x Coins 99, Pro Servers Pass 99, VIP 169, 스킨 팩 225 두 개 |
| Blade Ball | Trading Sign 112, Instant Spin 120, VIP 240, Double Coins 240 |
| One Tap | Double Voting Value 79, 2x Level XP 149, 2x Money 299, 2x Case Luck 499 |
| TSB | 이모트 칸 99 두 개, 각성 의상 99, 처치 소리 199, 얼리 액세스 299, VIP 299, 비공개 서버+ 499 |
| Dueling Grounds | Weapons Early Access 395 |
| KNIFE DUELS, Deagle Arena | 판매 중인 게임패스 없음 (개발자 상품 쪽은 미확인) |

- 공통점: 파는 것은 꾸미기(스킨, 처치 이펙트, 이모트), 재화 2배, VIP다. 상자 뽑기를 쓰는 게임이 여럿이고(One Tap, Hypershot), Hypershot은 뽑기 상품 구매가 막힌 나라에서는 묶음에 상자를 넣지 않는다고 설명문에 적어 두었다.
- 장르별 매출 액수, 결제율 같은 숫자는 미확인.

## 3. 선행 게임

### 3.1 숫자 (C, D. 접속자는 2026-12-29 09:04~09:05 UTC)

| 게임 | 장르 / 하위 장르 | 만든 날 | 현재 접속 | 누적 방문 | 좋아요 | 서버 정원 |
|---|---|---|---|---|---|---|
| RIVALS | Shooter / Deathmatch Shooter | 2024-05-26 | 181,159 | 201.5억 | 93.5% | 40 |
| The Strongest Battlegrounds | Action / Battlegrounds & Fighting | 2022-08-02 | 79,632 | 199.7억 | 83.7% | 15 |
| Jujutsu Shenanigans | Action / Battlegrounds & Fighting | 2022-04-17 | 59,388 | 83.4억 | 86.2% | 20 |
| BlockSpin | Action / Open World Action | 2024-11-06 | 23,275 | 14.0억 | 79.1% | 28 |
| One Tap | Shooter / Deathmatch Shooter | 2025-12-04 | 20,892 | 7.9억 | 88.0% | 8 |
| BedWars | Action / Battlegrounds & Fighting | 2021-05-27 | 18,954 | 119.4억 | 82.3% | 40 |
| Murderers VS Sheriffs (DUELS) | Action / Battlegrounds & Fighting | 2025-02-09 | 16,989 | 23.2억 | 86.4% | 30 |
| Hypershot | Shooter / Deathmatch Shooter | 2024-05-17 | 15,997 | 15.1억 | 94.3% | 17 |
| Blade Ball | Action / Battlegrounds & Fighting | 2023-06-17 | 14,369 | 66.2억 | 93.4% | 16 |
| KNIFE DUELS | Shooter / Deathmatch Shooter | 2026-01-29 | 14,154 | 2.3억 | 93.6% | 60 |
| Deagle Arena | Shooter / Deathmatch Shooter | 2026-04-19 | 8,980 | 3.9억 | 87.7% | 8 |
| untitled boxing game | Action / Battlegrounds & Fighting | 2023-06-02 | 8,895 | 15.5억 | 88.7% | 22 |
| Slap Battles | Action / Battlegrounds & Fighting | 2021-02-16 | 6,242 | 37.3억 | 86.1% | 16 |
| Dueling Grounds | Action / Battlegrounds & Fighting | 2025-10-28 | 6,147 | 5.0억 | 96.2% | 14 |
| KITBOUND PVP | Action / Battlegrounds & Fighting | 2026-12-13 | 4,491 | 457만 | 72.6% | 30 |
| Death Ball | Action / Battlegrounds & Fighting | 2023-10-08 | 3,463 | 16.7억 | 96.0% | 10 |
| Arsenal | Shooter / Deathmatch Shooter | 2015-08-18 | 3,029 | 63.6억 | 88.5% | 16 |
| Heroes Battlegrounds | Action / Battlegrounds & Fighting | 2023-04-11 | 2,999 | 17.9억 | 85.5% | 15 |
| Samurai DUELS | Action / Battlegrounds & Fighting | 2026-04-20 | 2,659 | 1.03억 | 92.0% | 40 |
| Dodge or Die | Action | 2026-03-07 | 902 | 0.59억 | 87.7% | 15 |
| Unstable SMP FFA | Action (A 기준) | 2026-10-21 | 조회 불가 | 조회 불가 | (11월 83.1%) | 미확인 |

- 모든 게임의 마지막 업데이트가 12-24에서 12-29 사이다. 상위권은 쉬지 않고 업데이트한다.
- Unstable SMP FFA는 11월에 평균 2만 명으로 51위에 새로 들어왔는데 (A), 12-29에는 API가 "제목 없음"으로 답한다. 이유는 미확인.

### 3.2 월별 평균 동접 (B)

| 게임 | 2025-12 | 2026-03 | 2026-06 | 2026-09 | 2026-11 | 최근 30일 |
|---|---|---|---|---|---|---|
| RIVALS | 19.1만 | 21.0만 | 22.8만 | 17.8만 | 14.5만 | 16.2만 |
| Jujutsu Shenanigans | 5.0만 | 14.4만 | 15.6만 | 12.9만 | 8.4만 | 9.4만 |
| The Strongest Battlegrounds | 10.7만 | 7.5만 | 7.2만 | 5.0만 | 5.0만 | 6.6만 |
| Murderers VS Sheriffs | 집계 전 | 집계 전 | 4.3만 | 4.8만 | 3.9만 | 4.5만 |
| BedWars | 2.3만 | 1.9만 | 2.7만 | 2.8만 | 2.0만 | 2.1만 |
| One Tap | 집계 전 | 1.0만 | 1.5만 | 2.0만 | 1.4만 | 1.7만 |
| Blade Ball | 1.7만 | 1.4만 | 1.6만 | 2.0만 | 1.5만 | 1.6만 |
| Deagle Arena | 없음 | 없음 | 0.2만 | 1.2만 | 1.4만 | 0.8만 |

- RIVALS는 2026년 상반기에 20만 명대였다가 가을에 14만~16만 명대로 내려왔다. 그래도 장르 1위다. 10월 최고 동접 67.5만.
- TSB는 1년 사이 평균이 절반 수준으로 줄었다 (10.7만에서 5.0만). 2022년에 나온 배틀그라운드형의 대표작이 천천히 식는 중이다.
- One Tap은 2026년 1월 0.35만에서 9월 2.0만까지 꾸준히 올랐다. 정원 8명짜리 작은 게임이다.
- Deagle Arena는 7월 0.26만에서 8월 1.77만으로 뛰었고, 이후 출렁인다 (최근 30일 -43%).
- Blade Ball은 2026년 내내 월평균 1.3만~2.1만 사이에서 버틴다. L의 요약도 "플랫폼 추세만큼만 움직인다"는 쪽이다. 2023년 전성기 최고점은 미확인.

### 3.3 게임별로 본 것

설명문(C), 안내 글(I), 게임패스(E)에서 확인한 것만 적었다. 영상은 보지 못했다.

1. **RIVALS** (1인칭 슈터, 듀얼)
   - 핵심 루프: 로비의 결투 패드에 올라서면 1v1부터 5v5까지 결투가 잡힌다. 5라운드를 먼저 따면 이긴다. 이기면 열쇠를 벌고, 열쇠로 무기와 스킨을 푼다.
   - 첫 5분: 사격장에서 조작을 배우고 초보 과제를 끝내면 열쇠를 받는다 (계정당 한 번). 기본 무기 4칸이 처음부터 주어진다.
   - 성장: 열쇠, 계약(과제), 연승 리더보드, 시즌제(현재 시즌 4), 랭크전은 별도 대기열.
   - 수익화: 무기 묶음 게임패스 59~1425 로벅스. 꾸미기(랩, 참)는 성능에 영향이 없다.
   - 퀄리티: Roblox 혁신상 슈터 부문을 2년 연속 받았다고 적혀 있다. PC, 폰, 태블릿, Xbox, PS5 지원.
2. **Murderers VS Sheriffs (DUELS)** (칼과 총, 듀얼)
   - 핵심 루프: 1v1, 2v2, 3v3 결투. 설명문은 "결투하고 조준 실력을 키우라"는 두 줄뿐이다.
   - 수익화: 2x Coins, VIP, 스킨 팩, Pro Servers Pass.
   - 첫 5분, 내부 경제: 미확인. 검색 결과에 에임봇 스크립트 글이 여러 개 걸린다. 조준 판정이 단순한 게임은 치트 표적이 된다.
3. **KNIFE DUELS** (칼만 쓰는 1인칭 듀얼)
   - 핵심 루프: 결투 패드, 1v1~4v4, 6선승. 코인으로 칼 스킨을 풀고, 스킨을 서로 거래한다. 승수 리더보드.
   - 2026년 1월에 나와 11개월 만에 방문 2.3억. 서버 정원이 60으로 크다 (로비에 상대가 많아야 패드가 빨리 찬다).
4. **One Tap** (한 방 저격, 개인전)
   - 핵심 루프: 팀 없는 개인전. 저격총 한 방, 보조 무기 두 방. 연속 처치와 묘기 사격에 보상.
   - 성장: 스킨 70개 이상, 상자 뽑기, 처치 이펙트와 이름표, 레벨·일일·퀘스트 보상.
   - 수익화: 2x Money, 2x XP, 뽑기 운 2배, 투표 가치 2배.
5. **Deagle Arena** (권총 하나, 개인전)
   - 핵심 루프: 권총 한 종류로만 싸우는 개인전. 이동 기술(슬라이드)과 랭킹.
   - 모바일 조작을 설명문에 따로 적었다: 발사 버튼을 누르고 있으면 조준, 떼면 발사.
6. **Dueling Grounds** (근접 무기 격투)
   - 조작: 약공격, 강공격, 받아치기(누르고 있으면 방어), 회피, 적 고정, 궁극기. 조작 키를 설정에서 바꿀 수 있다.
   - 좋아요 96.2%로 조사한 게임 중 가장 높다.
7. **Blade Ball** (받아치기 타이밍)
   - 핵심 루프: 점점 빨라지는 유도 공이 한 명씩 노린다. 제때 막으면 다음 사람에게 넘어간다. 못 막으면 탈락. 능력을 얻고 강화한다.
   - 조작이 버튼 하나(막기)와 능력 하나다. 폰은 화면을 누르면 막기다.
   - 수익화: VIP, 코인 2배, 즉시 돌림판, 거래 표지판. 무기 스킨과 마무리 이펙트.
8. **The Strongest Battlegrounds**, **Jujutsu Shenanigans** (배틀그라운드형 격투)
   - 열린 맵에서 캐릭터별 기술과 콤보로 싸운다 (하위 장르 표기와 통계로만 확인. 세부는 미확인).
   - 좋아요가 83.7%, 86.2%로 듀얼 게임들보다 낮다. 둘 다 2022년에 만들어졌다.
   - 후발 주자인 Heroes Battlegrounds는 누적 17.9억 방문이지만 지금은 3천 명이다.
9. **Hypershot** (능력 있는 1인칭 슈터)
   - 팀 데스매치, 깃발 뺏기, 개인전, 건 게임에 1v1·2v2 결투가 붙어 있다. 좋아요 94.3%.
10. **식은 게임들**
    - Arsenal: 누적 63.6억 방문, 지금 3,029명.
    - Death Ball: Blade Ball과 같은 계열. 좋아요 96%인데 지금 3,463명. 좋아요 비율이 높아도 접속자가 유지되지는 않는다.
    - Slap Battles: 누적 37.3억 방문, 지금 6,242명.
    - KITBOUND PVP: 2026-12-13에 나온 신작. 4,491명이지만 좋아요가 72.6%로 낮다. 설명문이 다른 작품의 인물과 설정을 내세운다.

### 3.4 비슷한 콘셉트가 이미 있는가 (F)

"원반", "튕김", "부메랑", "피구"로 검색한 결과다.

| 검색어 | 걸린 게임 | 접속자 |
|---|---|---|
| ricochet | Ricochet Arena / Ricochet or Hide! | 0 / 21 |
| boomerang duels | Boomerang Duels / Boomerang | 0 / 0 |
| frisbee pvp | Frisbee / FRISBEE! | 4 / 0 |
| dodgeball duels | Dodgeball DUELS 두 개 / Dodge or Die | 0, 0 / 910 |
| disc duel | 원반 게임은 없고 KNIFE DUELS, Murder Duels(6,542), Murder Mystery DUELS(6,875), Samurai DUELS가 걸림 |  |

- 튕기는 투사체로 겨루는 듀얼 게임 중 사람이 모인 것은 없다. 자리가 비어 있다는 뜻이면서, 수요가 증명되지 않았다는 뜻이기도 하다.
- 이름에 "DUELS"를 넣은 게임이 2025~2026년에 계속 나오고 있고 여러 개가 수천~수만 명을 모은다 (Basketball Duels도 4,801명).

## 4. 읽어 낸 것

1. **듀얼 형식이 지금 이 장르에서 신작이 들어가는 문이다.** 2025년 이후에 나와 자리 잡은 게임이 MVSD(2025-02), Dueling Grounds(2025-10), One Tap(2025-12), KNIFE DUELS(2026-01), Deagle Arena(2026-04), Samurai DUELS(2026-04)다. 모두 무기 한두 종류, 작은 경기장, 짧은 선승제다. 반대로 배틀그라운드형 상위는 2022년작이고 후발 주자는 수천 명에 머문다.
2. **규모가 작아도 된다.** One Tap과 Deagle Arena는 서버 정원 8명, 무기 한 종류다. 콘텐츠 양이 아니라 한 가지 싸움의 손맛으로 승부한다.
3. **한 방 또는 몇 방에 끝나는 짧은 라운드.** RIVALS 5선승, KNIFE DUELS 6선승, One Tap 한 방. 방문당 11~12분이니 한 판은 2~4분이 맞다.
4. **받아치기 타이밍은 검증된 재미다.** Blade Ball은 버튼 하나로 누적 66억 방문, 좋아요 93.4%를 만들었고 3년이 지나도 1.5만 명 안팎을 유지한다.
5. **돈은 꾸미기에서 나온다.** 스킨, 처치 이펙트, 이름표, 재화 2배, VIP. 능력치를 파는 사례는 보지 못했다.
6. **피할 것.** 남의 작품 인물과 설정에 기댄 게임(좋아요 72.6%인 신작, 사라진 Unstable SMP FFA), 조준 판정이 단순해 에임봇에 약한 구조, 업데이트가 끊기는 것.

## 5. 퀄리티 기준 (상위권의 공통점)

1. 패드에 올라서면 바로 결투가 잡힌다. 대기 화면이 길지 않다.
2. 1v1과 팀전이 같은 규칙으로 돈다.
3. 짧은 선승제와 즉시 재대결.
4. PC, 폰, 태블릿, 콘솔에서 모두 된다. 폰 전용 조작을 따로 설계한다.
5. 연습 공간과 초보 과제가 있어 첫 판 전에 조작을 익힌다.
6. 꾸미기 수집(스킨, 처치 이펙트, 이름표)과 그것을 보여 줄 자리(로비, 승리 화면).
7. 연승 표시, 리더보드, 레벨, 일일 과제.
8. 치트 제재 문구를 내걸 만큼 판정을 서버가 쥔다.
9. 좋아요 비율 90% 이상 (RIVALS 93.5, KNIFE DUELS 93.6, Blade Ball 93.4, Hypershot 94.3, Dueling Grounds 96.2).
10. 며칠 간격의 업데이트.

## 6. 기술 메모

- Server Authority (K): 같은 시뮬레이션 모듈을 서버(권위)와 클라이언트(예측)에서 함께 돌리는 방식이다. `RunService:BindToSimulation`에 게임 로직을 묶는다. 축구 템플릿이 공 차기를 이 구조로 만들었다. 문서에는 아직 베타이고 곧 정식으로 나온다고 적혀 있다. 속도 핵과 비행 핵을 원천적으로 막는다.
- 이 세션의 Studio 안내 도구 목록에 올라 있는 현재 권장 기능: Input Action System, `Player.Presence`, Audio API, Server Authority, Character Controller Library, `UserInputService.PreferredInput`, OrderedDataStore 리더보드, UserId 저장 키, PolicyService(유료 무작위 상품), Party API. 세부 내용은 개발을 시작할 때 `get_best_practices`로 확인한다 (계획 단계에서는 Studio 도구를 쓰지 않았다).

## 7. 확인하지 못한 것

- 기기별 이용 비중 숫자, 장르별 매출과 결제율
- 각 게임의 실제 화면(HUD 배치, 연출)과 첫 5분의 실제 흐름. 영상을 보지 못했고 설명문과 안내 글로만 봤다
- Blade Ball, Arsenal 등의 전성기 최고 동접
- MVSD, KNIFE DUELS, Deagle Arena의 개발자 상품 구성
- Unstable SMP FFA가 조회되지 않는 이유
- Replay 2026의 Roblox 뉴스룸 원문, 2분기 주주 서한 원문
- 리텐션(1일, 7일) 기준값
- Reddit과 DevForum의 플레이어 불만 글 (Reddit은 이 환경에서 열리지 않는다)
