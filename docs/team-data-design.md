# 팀바스켓 팀 단위 데이터 구조 설계 (`teams`)

> 이슈 #15의 산출물입니다. 이후 데이터·팀 기능 이슈(#17 ~ #20, #23, #26)는 이 문서를 기준으로 구현합니다.
> 구현 중 이 문서와 다르게 결정한 사항은 **문서를 먼저 고치고** 코드를 바꿉니다.

## 1. 배경과 범위

팀바스켓은 불특정 다수가 팀을 만들어 쓰는 공개 앱이 됩니다. 현재 데이터는 Firestore `icf-data` 컬렉션의 문서 6개(`roster`, `schedule`, `skills`, `rules`, `tactics`, `lineups`)에 `{ items: [...] }` 형태로 들어 있는 **단일 팀 구조**입니다.

이 문서는 다음을 정의합니다.

- 새 `teams` 컬렉션과 하위 컬렉션 구조 (팀 정보, 멤버, 가입 요청, 기존 6개 데이터)
- 문서 1MB 한도와 동시 편집을 고려한 저장 방식
- 팀별 Storage 경로 규칙
- 권한 모델과 핵심 플로우, 보안 규칙 초안
- 레거시 `icf-data` → `teams` 이전 매핑

이 문서가 다루지 않는 것: 화면 설계(#18, #19), 보안 규칙 최종본(#20), 이전 스크립트 구현(#26).

## 2. 설계 원칙

1. **`icf-data`는 동결**: 기존 HTML/JS 웹(`main` 브랜치)이 #26 전환 전까지 계속 `icf-data`를 읽고 씁니다. Flutter 앱의 신규 코드는 `icf-data`를 읽거나 쓰지 않습니다. 스키마·규칙도 바꾸지 않습니다.
2. **항목 스키마는 그대로**: 6개 데이터의 **항목(item) 필드**는 `icf-data`와 100% 동일하게 유지합니다. 기존 엔티티의 `fromJson` / `toFirestoreJson`을 그대로 재사용하고, 이전 스크립트는 항목을 복사만 하면 됩니다.
3. **항목별 문서**: 6개 데이터는 `{ items: [...] }` 배열 문서 대신 **항목 1개 = 문서 1개**로 저장합니다 (근거는 5장).
4. **멤버만 접근**: 팀 데이터는 그 팀의 멤버만 읽을 수 있습니다. 초대 코드 기반이며 공개 팀 검색은 없습니다.
5. **클라이언트 우선, Functions 최소화**: 트랜잭션으로 안전하게 처리할 수 있는 것은 클라이언트에서 처리하고, 재귀 삭제·계정 삭제처럼 권한을 넘나드는 작업만 Cloud Functions로 둡니다.

## 3. 전체 구조

```text
users/{uid}                                   # 사용자 프로필·약관 동의·현재 팀
teams/{teamId}                                # 팀 기본 정보
  members/{uid}                               # 팀 멤버 (역할 포함)
  joinRequests/{uid}                          # 가입 요청 (사용자당 팀마다 1건)
  roster/{itemId}                             # ┐
  schedule/{itemId}                           # │
  skills/{itemId}                             # │ 기존 6개 데이터
  rules/{itemId}                              # │ (항목 필드는 icf-data와 동일)
  tactics/{itemId}                            # │
  lineups/{itemId}                            # ┘
inviteCodes/{code}                            # 초대 코드 → teamId 조회용 (비멤버도 단건 조회 가능)

icf-data/{roster|schedule|skills|rules|tactics|lineups}   # 레거시, 동결 (#26 전환 후 읽기 전용 잠금)
```

Storage:

```text
teams/{teamId}/image/<timestamp>_<random>.<ext>   # 팀별 업로드 이미지
image/<timestamp>_<random>.<ext>                 # 레거시(icf-data), 동결
```

## 4. 컬렉션 상세

타입 표기: `string`, `bool`, `int`, `timestamp`(Firestore `Timestamp`, 서버 시각 `FieldValue.serverTimestamp()`), `map`, `list`.

### 4.1 `users/{uid}`

문서 ID는 Firebase Auth `uid`입니다 (구글은 Firebase 기본 uid, 카카오·네이버는 Cloud Functions가 만든 `kakao:<id>` / `naver:<id>`).

| 필드 | 타입 | 설명 |
|---|---|---|
| `displayName` | string? | 표시 이름 (소셜 프로필에서 최초 복사, 사용자 수정 가능) |
| `photoUrl` | string? | 프로필 사진 URL |
| `provider` | string | `google` \| `kakao` \| `naver` |
| `termsAcceptedAt` | timestamp? | 이용약관 동의 시각. `null`이면 온보딩 약관 단계 재진입 (#18) |
| `termsVersion` | string? | 동의한 약관 버전 (예: `2026-12`). 약관 개정 시 재동의 판단 |
| `currentTeamId` | string? | 마지막으로 사용한 팀. 앱 시작 시 이 팀을 연다 |
| `createdAt` | timestamp | 최초 로그인 시각 |
| `updatedAt` | timestamp | |

- 본인만 읽고 씁니다. 소속 팀 목록은 여기 저장하지 **않고** `members` 컬렉션 그룹 쿼리로 구합니다 (4.3). 비정규화 동기화 Functions가 필요 없어집니다.

### 4.2 `teams/{teamId}`

문서 ID는 Firestore 자동 ID입니다.

| 필드 | 타입 | 설명 |
|---|---|---|
| `name` | string | 팀 이름 (1~30자) |
| `ownerUid` | string | 팀장 uid. `members/{ownerUid}.role == owner`와 항상 일치 |
| `inviteCode` | string | 현재 유효한 초대 코드. `inviteCodes/{code}`와 1:1 |
| `logoUrl` | string? | 팀 로고 (Storage 팀 경로) |
| `memberCount` | int | 멤버 수 (가입 수락·탈퇴 트랜잭션에서 증감) |
| `createdAt` | timestamp | |
| `updatedAt` | timestamp | |

### 4.3 `teams/{teamId}/members/{uid}`

| 필드 | 타입 | 설명 |
|---|---|---|
| `uid` | string | 문서 ID와 동일(규칙에서 강제). 컬렉션 그룹 쿼리용 중복 저장 |
| `teamId` | string | 상위 팀 ID(규칙에서 강제). 컬렉션 그룹 쿼리 결과에서 팀을 바로 알기 위함 |
| `role` | string | `owner` \| `manager` \| `member` (6장) |
| `displayName` | string? | 가입 시점 프로필 복사 (팀 화면 표시용; 본인이 갱신) |
| `photoUrl` | string? | |
| `playerId` | string? | 연결된 `roster/{itemId}` (선택, 12장 결정 사항) |
| `joinedAt` | timestamp | |

- **내 소속 팀 찾기**: `collectionGroup('members').where('uid', '==', myUid)`. 보안 규칙에서 `resource.data.uid == request.auth.uid`인 문서만 읽기 허용하면 (컬렉션 그룹 쿼리는 경로 변수가 아닌 **필드**로만 검증할 수 있음) 다른 팀의 멤버 목록은 노출되지 않습니다.
- 멤버 목록(팀 내 표시)은 같은 팀 멤버만 읽습니다.

### 4.4 `teams/{teamId}/joinRequests/{uid}`

문서 ID를 요청자 `uid`로 고정해 **한 사용자가 같은 팀에 중복 요청하지 못하게** 합니다.

| 필드 | 타입 | 설명 |
|---|---|---|
| `uid` | string | 문서 ID와 동일 (컬렉션 그룹 쿼리용) |
| `teamId` | string | |
| `teamName` | string | 대기 화면 표시용 복사 (비멤버는 `teams` 문서를 읽을 수 없으므로) |
| `displayName` | string? | 요청자 표시 이름 |
| `photoUrl` | string? | |
| `status` | string | `pending` \| `rejected` |
| `message` | string? | 요청 메시지 (선택, 100자) |
| `requestedAt` | timestamp | |
| `decidedAt` | timestamp? | 수락·거절 시각 |
| `decidedBy` | string? | 결정한 팀장·운영진 uid |

- 수락 시 이 문서는 **삭제**되고 `members/{uid}`가 생성됩니다 (트랜잭션).
- 거절 시 `status = rejected`로 남겨 요청자에게 거절 안내를 보여 주고, 요청자가 확인(삭제)하거나 재요청할 때 덮어씁니다. 기존 문서에 `set()`하면 규칙상 `update`로 평가되므로, 요청자 본인이 `rejected → pending`으로 바꾸는 `update`를 규칙에서 명시적으로 허용합니다 (10장).
- **내 대기 요청 찾기**: `collectionGroup('joinRequests').where('uid', '==', myUid)`.

### 4.5 `inviteCodes/{code}`

비멤버가 초대 코드만으로 팀을 찾아야 하지만 `teams`를 읽을 권한은 없으므로, 코드를 문서 ID로 하는 조회 전용 컬렉션을 둡니다.

| 필드 | 타입 | 설명 |
|---|---|---|
| `teamId` | string | |
| `teamName` | string | 참여 확인 화면 표시용 |
| `createdAt` | timestamp | |

- 코드 형식: **8자**, 문자 집합 `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (혼동되는 `0 O 1 I` 제외, 32종). 조합 수 32^8 ≈ 1.1조로 무작위 추측이 어렵습니다.
- 보안 규칙은 로그인 사용자의 **단건 `get`만** 허용하고 `list`는 금지해 열거를 막습니다.
- 생성 검증: 팀 생성 배치에서는 `getAfter(teams/{teamId}).ownerUid == 나`, 재발급 시에는 팀 owner/manager인 경우에만 생성할 수 있습니다. 로그인했다는 이유만으로 타인의 `teamId`로 코드를 만들 수 없습니다.
- 재발급: 트랜잭션으로 `inviteCodes/{old}` 삭제 → `inviteCodes/{new}` 생성 → `teams/{teamId}.inviteCode` 갱신.
- 팀 이름 변경 시 `teams/{teamId}.name`과 `inviteCodes/{code}.teamName`을 **같은 배치**로 갱신합니다 (7.8).

### 4.6 데이터 6종 `teams/{teamId}/{roster|schedule|skills|rules|tactics|lineups}/{itemId}`

항목 하나가 문서 하나입니다. **항목 고유 필드는 `icf-data` 항목과 완전히 동일**하며, 아래 공통 메타 필드만 추가합니다.

| 공통 필드 | 타입 | 설명 |
|---|---|---|
| `id` | string | 문서 ID와 동일. 기존 엔티티가 `id`를 쓰므로 중복 저장 |
| `sortOrder` | int | 사용자 정렬 순서. 이전 시 배열 인덱스, 신규는 `max + 1` |
| `createdBy` | string | 작성자 uid (#19 "본인 작성 항목 삭제" 근거) |
| `createdAt` | timestamp | |
| `updatedBy` | string | 마지막 수정자 uid |
| `updatedAt` | timestamp | |

항목 고유 필드 (변경 없음, `AGENTS.md` 3장과 동일):

| 컬렉션 | 항목 필드 |
|---|---|
| `roster` | `name`, `number`, `position`, `height`, `strengths`, `media[{type,url,name}]`, (`memberUid`? — 12장) |
| `schedule` | `opponent`, `date`(`YYYY-MM-DD`), `time`(`HH:mm~HH:mm`), `location`, `participants`, `finished`, `ourScore`, `oppScore` |
| `skills` | `category`, `name`, `desc`, `checked`, `links[]`, `media[]` |
| `rules` | `title`, `desc` |
| `tactics` | `title`, `desc`, `links[]`, `courtView`, `tokens[]`, `routes[]`, `media[]` |
| `lineups` | `quarter`, `players` |

- **문서 ID**: 신규 항목은 Firestore 자동 ID(`collection.doc().id`)를 쓰고 `id` 필드에 같은 값을 넣습니다. 지금의 `r_<millis>` 방식은 여러 사용자가 동시에 만들면 충돌할 수 있어 폐기합니다. 이전 시에는 레거시 `id`를 문서 ID로 그대로 사용합니다 (중복이면 자동 ID로 대체하고 로그를 남김).
- **미디어**: `media` 배열에는 Storage 업로드가 끝난 `{ type, url, name }`만 저장합니다. base64·blob·bytes 저장 금지 규칙은 그대로입니다.
- **`skills.checked`**: 현재와 같이 팀 공용 체크 상태입니다 (개인별 체크는 범위 밖).

## 5. 저장 방식 결정: 배열 문서 vs 항목별 문서

| 관점 | A. 문서 6개 + `items` 배열 (현행) | B. 항목별 문서 (채택) |
|---|---|---|
| 1MB 한도 | `tactics`는 `routes[].points[]`가 커서 전술 수십 개면 한도에 닿을 수 있음 | 항목 1개가 1MB를 넘을 일이 없음 |
| 동시 편집 | `set({items})`가 배열 전체를 덮어써 **다른 멤버의 변경을 유실** (다중 사용자 앱에서 치명적) | 항목 단위 쓰기라 서로 간섭 없음 |
| 권한 | 항목 작성자를 알 수 없어 "본인 항목만 삭제" 불가 | `createdBy`로 규칙에서 판별 가능 |
| 읽기 비용 | 팀당 문서 6개 | 콜드 스타트 시 항목 수만큼 (팀당 100~200개 수준, 이후 캐시·증분) |
| 구현 비용 (#17) | 경로만 바꾸면 끝 | 데이터소스를 컬렉션 쿼리·항목 CRUD로 재작성 |
| 이전 (#26) | 문서 6개 복사 | 항목을 펼쳐 문서로 복사 (단순 반복) |

A의 구현 비용은 낮지만, 팀원 여럿이 동시에 쓰는 공개 앱에서 **덮어쓰기 유실**은 받아들일 수 없으므로 **B를 채택**합니다. 읽기 비용은 Firestore 오프라인 캐시(`persistenceEnabled`)와 로컬 캐시로 흡수합니다.

Repository 인터페이스(#17 구현): `saveRoster(List)`처럼 리스트 전체를 저장하던 메서드를 없애고 `TeamDataRepository.upsertItem(item)` / `upsertItems(items)` / `deleteItem(key, id)`로 바꿨습니다. 6개 엔티티는 `TeamDataItem`(`id`, `dataKey`, `toFirestoreJson`)을 구현해 저장 위치를 스스로 알립니다. 스냅샷(`watchSnapshot`)은 그대로 6개 리스트를 합쳐 제공하되 `sortOrder` 순으로 정렬합니다. 사용자 정렬 변경(`reorder`)은 정렬 UI가 생길 때 추가합니다.

쓰기는 화면에 먼저 반영(낙관적 갱신)하고 로컬 캐시에 저장한 뒤, 원격 쓰기는 기다리지 않습니다. 오프라인이면 Firestore SDK가 보관했다가 다시 연결될 때 보내고, 규칙에 거부되면 `lastError`에 남은 뒤 실시간 스트림이 서버 상태로 되돌립니다.

## 6. 권한 모델

역할은 `members.role`에 저장합니다. **첫 출시 UI는 `owner` / `member`만 노출**하지만, 스키마에는 `manager`(운영진)를 포함해 두어 나중에 역할을 추가할 때 데이터 이전이 없도록 합니다.

| 작업 | owner | manager | member |
|---|---|---|---|
| 팀 데이터 6종 읽기 | O | O | O |
| 항목 생성·수정 | O | O | O |
| 본인 작성 항목 삭제 | O | O | O |
| 타인 작성 항목 삭제 | O | O | X |
| 가입 요청 수락·거절 | O | O | X |
| 초대 코드 확인·재발급 | O | O | X |
| 멤버 내보내기 (`member`) | O | O | X |
| 멤버 내보내기 (`manager`) / 역할 변경 | O | X | X |
| 팀 이름·로고 수정 | O | O | X |
| 팀장 위임 | O | X | X |
| 팀 삭제 | O | X | X |
| 팀 나가기 | X (위임 후 가능) | O | O |

## 7. 핵심 플로우

### 7.1 온보딩 — 약관 동의 (#18)
1. 로그인 성공 → `users/{uid}` 없으면 생성(`termsAcceptedAt = null`).
2. `termsAcceptedAt == null` 또는 `termsVersion != 현재 버전` → 약관 화면. 동의 시 두 필드 갱신.
3. `members` 컬렉션 그룹 쿼리 → 소속 팀 0개면 "팀 만들기 / 참여하기" 선택 화면.

### 7.2 팀 생성 (클라이언트 트랜잭션/배치)
1. `teamId = teams.doc().id`, 초대 코드 생성.
2. 배치 쓰기: `teams/{teamId}`(ownerUid = me, memberCount = 1), `teams/{teamId}/members/{me}`(role = owner), `inviteCodes/{code}`, `users/{me}.currentTeamId = teamId`.
3. 초대 코드 충돌(이미 존재)이면 코드를 다시 생성해 재시도 (규칙: `inviteCodes` 생성은 문서가 없을 때만 허용).
4. 기본 데이터(`DefaultTeamData`의 skills·rules·lineups)는 팀 생성 배치가 **커밋된 뒤 별도 배치**로 클라이언트가 항목별 문서로 시드합니다. 같은 배치에 넣으면 규칙의 `isMember`가 `exists()`(배치 이전 상태)를 보므로 거부됩니다. 시드 항목은 `DefaultTeamData`의 고정 `id`(`k1`, `u1`, `q1` 등)를 문서 ID로 그대로 사용해 재시드가 멱등하도록 합니다 (자동 ID 규칙의 유일한 예외).

### 7.3 초대 코드로 참여 (#18)
1. 코드 입력 → `inviteCodes/{code}` 단건 `get`. 없으면 "잘못된 코드".
2. 이미 멤버면 바로 그 팀으로 진입. 아니면 `teams/{teamId}/joinRequests/{me}` 생성(`status = pending`, `teamName` 복사).
3. 대기 화면: 내 `joinRequests` 컬렉션 그룹을 구독. `rejected`면 거절 안내 + 요청 삭제(확인) 가능. 문서가 사라지고 `members`에 내가 생기면 팀 진입.
4. 요청 취소: 본인이 `joinRequests/{me}` 삭제.
5. 초대 코드 입력은 대소문자·공백·하이픈을 정리한 뒤 형식(8자, 4.5의 문자 집합)을 먼저 검사하고, 형식이 맞을 때만 조회합니다.

### 7.3.1 온보딩 판단 순서와 오프라인 동작 (#18 구현)
- 판단 순서: `users/{uid}` 확인·생성 → 약관(`termsVersion == 현재 버전`) → 소속 팀(`members` 컬렉션 그룹)이 있으면 `currentTeamId` 우선, 없으면 가장 먼저 가입한 팀을 연다 → 가입 요청(`joinRequests` 컬렉션 그룹)이 있으면 대기 화면 → 둘 다 없으면 팀 만들기/참여 선택.
- 마지막으로 연 팀의 로컬 캐시(`tb_current_team`)가 있으면 서버 확인을 기다리지 않고 앱 본문을 먼저 보여 주고, **바로 그 팀을 원격으로 열어**(`openTeam`) 실시간 구독과 저장을 켭니다. 캐시 복원만으로는 원격 동기화가 꺼져 있기 때문입니다. 서버 확인이 실패해도(오프라인) 그대로 쓰며, 쓰기는 Firestore 오프라인 큐에 보관됩니다.
- 메모리에 올라온 팀(원격으로 연 팀이든 캐시로 복원한 팀이든)이 서버 소속 목록에 없으면(내보내짐·팀 삭제·약관 재동의 후 확인) 팀을 닫고 그 팀 캐시를 지운 뒤 선택 화면으로 돌아갑니다. 방금 만든 팀은 소속 목록에 늦게 보일 수 있으므로 닫지 않습니다.
- 처음 보는 쿼리의 빈 오프라인 캐시 결과는 "소속 팀 없음"으로 판단하지 않도록 건너뜁니다. 그래서 팀이 없는 사용자가 오프라인으로 열면 결과가 오지 않으므로, 로딩 화면에서 10초가 지나면 다시 시도 화면을 보여 주고, 늦게라도 결과가 오면 다음 단계로 넘어갑니다.
- 초대 코드를 확인한 뒤 입력값을 고치면 확인했던 팀을 지우고 다시 확인하게 합니다 (다른 팀으로 잘못 요청하지 않도록).

### 7.4 가입 수락·거절 (#19)
- 수락(트랜잭션): `joinRequests/{uid}` 삭제 → `members/{uid}` 생성(role = member, 프로필 복사) → `teams/{teamId}.memberCount += 1`.
- 거절: `joinRequests/{uid}.status = rejected`, `decidedAt`, `decidedBy`.

### 7.5 내보내기 · 나가기 · 위임 (#19)
- 내보내기/나가기(트랜잭션): `members/{uid}` 삭제, `memberCount -= 1`. 일반 `member`는 `teams` 문서를 수정할 수 없으므로, 규칙에서 "같은 트랜잭션에서 본인 `members` 문서가 삭제되고(`existsAfter == false`) `memberCount`·`updatedAt`만 1 감소로 바뀌는 경우"만 예외로 허용합니다 (10장 `isSelfLeave`). 그 사용자의 `users.currentTeamId`가 이 팀이면 **본인 클라이언트가** 다음 진입 시 소속 팀 목록으로 보정합니다 (타인의 `users` 문서는 쓰지 않음).
- 팀장은 나갈 수 없습니다. 먼저 위임하거나 팀을 삭제합니다.
- 위임(트랜잭션): `members/{old}.role = member`(또는 manager), `members/{new}.role = owner`, `teams.ownerUid = new`. 규칙에서 `ownerUid` 변경은 현재 owner만 가능하게 합니다.

### 7.6 팀 삭제 (#19) — Cloud Function `deleteTeam` (callable)
하위 컬렉션 6종 + `members` + `joinRequests` + `inviteCodes/{code}` + Storage `teams/{teamId}/` 전체를 지워야 하므로 클라이언트 재귀 삭제 대신 Functions(Admin SDK `recursiveDelete`)로 처리합니다. 호출자가 `ownerUid`인지 서버에서 검증합니다.

### 7.7 계정 삭제 (#23) — Cloud Function `deleteAccount` (callable)
1. 호출자가 `owner`인 팀이 있으면 **거부**하고 팀 목록을 반환 → 앱이 "위임 또는 팀 삭제" 안내.
2. 모든 `members/{uid}`·`joinRequests/{uid}` 삭제(각 팀 `memberCount` 보정), `users/{uid}` 삭제, Auth 사용자 삭제.
3. 작성한 항목은 삭제하지 않고 `createdBy`를 유지합니다 (팀 데이터는 팀의 것). 개인정보처리방침에 이를 명시합니다.

### 7.8 팀 이름·로고 수정 (#19)
owner/manager가 배치 쓰기로 `teams/{teamId}.name`(또는 `logoUrl`)과 `inviteCodes/{inviteCode}.teamName`을 함께 갱신합니다. 대기 중인 `joinRequests.teamName`은 갱신하지 않습니다 (대기 화면은 요청 시점 이름을 표시해도 무방).

### 7.9 팀 관리 화면과 콘텐츠 삭제 (#19 구현)
- 진입: 모바일 '더보기'의 팀 카드, 데스크톱 사이드바 하단의 팀 버튼 → 팀 관리 화면(`features/team/`).
- 화면 구성: 팀 정보(이름 수정), 초대 코드(복사·재발급), 가입 요청(수락·거절), 멤버 목록(내보내기·팀장 넘기기), 팀 나가기·팀 삭제. 역할에 따라 6장 매트릭스대로 보이거나 숨깁니다 (`TeamPermissions`).
- 가입 요청 목록은 팀장·운영진일 때만 구독합니다 (팀원은 규칙상 읽을 수 없음). 위임으로 역할이 바뀌면 구독을 켜고 끕니다.
- 수락·거절·재발급·이름 변경·내보내기·나가기·위임은 7.4·7.5·4.5·7.8의 트랜잭션을 클라이언트가 실행합니다. 수락 시 요청이 이미 취소·거절되었으면 실패를 안내합니다.
- 내보내기·나가기·위임·팀 삭제·코드 재발급은 확인 다이얼로그를 거치고, **팀 삭제는 팀 이름을 직접 입력**해야 실행됩니다. 팀 문서를 아직 받지 못해 팀 이름을 모르면 삭제 버튼을 보여 주지 않습니다.
- 나가기·팀 삭제가 끝나거나 열린 팀이 닫히면(내보내짐 등) 열려 있는 다이얼로그까지 닫고 팀 관리 화면을 닫으며, 이후 처리는 온보딩 게이트(7.3.1)가 합니다.
- 팀 문서·내 멤버 문서 구독은 오프라인 캐시에서 온 '문서 없음' 결과를 건너뜁니다. 캐시(`tb_<teamId>_team`)에서 복원한 역할이 서버 확인 전에 지워지지 않게 하기 위해서입니다.
- 팀 삭제 Function(`functions/src/team.ts`, `index.ts`의 `deleteTeam`): 로그인·팀장 확인 → 초대 코드 삭제(그 코드가 이 팀을 가리킬 때만) → `recursiveDelete(teams/{teamId})` → Storage `teams/{teamId}/` 삭제. Storage 삭제만 실패하면 로그를 남기고 성공으로 응답합니다(데이터는 이미 삭제됨).
- 콘텐츠 삭제: 데이터 6종 항목은 작성자 본인 또는 팀장·운영진만 삭제할 수 있습니다. `TeamSnapshot`이 항목 작성자(`createdBy`)와 내 uid·역할을 담고, 각 화면은 삭제 확인 전에 `canDelete`로 확인해 권한이 없으면 안내만 보여 줍니다. 작성자를 알 수 없는 항목(`createdBy` 없음)은 팀장·운영진만 삭제합니다.

## 8. Storage 경로 규칙

```text
teams/{teamId}/image/<timestamp>_<random>.<ext>
```

- 기존 `image/<timestamp>_<random>.<ext>` 파일명 규칙을 그대로 두고 `teams/{teamId}/` 접두어만 붙입니다. 현재 업로드 코드는 접두어 추가만으로 대응됩니다 (#17).
- 팀 로고도 같은 폴더를 사용합니다.
- 규칙(#20 초안): 경로 팀의 멤버만 읽기·쓰기, `contentType`은 `image/*`, 크기 **5MB 이하**(앱이 업로드 전 JPEG 압축하므로 충분), 삭제는 owner/manager.
- 항목 삭제 시 참조하던 파일 정리는 첫 출시 범위 밖입니다. `deleteTeam`에서 폴더 전체 삭제로만 회수합니다.
- 레거시 `image/` 경로는 동결합니다. 이전(#26) 시 `media.url`은 토큰이 포함된 다운로드 URL이므로 **URL을 그대로 복사**하면 팀 경로로 파일을 옮기지 않아도 표시됩니다. 파일 이동은 선택 사항으로 둡니다.

## 9. 로컬 캐시 규칙 (#17)

| 키 | 내용 |
|---|---|
| `tb_current_team` | 마지막으로 열었던 `teamId` (오프라인 시작용, `users.currentTeamId`의 로컬 사본) |
| `tb_<teamId>_<collection>` | 해당 팀·컬렉션 항목 JSON 배열 (`sortOrder` 순) |
| `tb_<teamId>_team` | 팀 문서 사본(이름·팀장·초대 코드·로고·멤버 수)과 내 역할 (#19). 팀을 열 때 팀 문서·내 멤버 문서를 구독해 갱신 |

- 레거시 키 `hoop_<key>`는 `icf-data` 전용으로 남기고 새 코드는 쓰지 않습니다. #26 이후 삭제합니다.
- 팀 나가기·내보내기·삭제가 감지되면 해당 `tb_<teamId>_*` 키를 지웁니다.

## 10. 보안 규칙 초안 (#20에서 확정)

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{db}/documents {
    function signedIn() { return request.auth != null; }
    function me() { return request.auth.uid; }
    function memberPath(teamId, uid) {
      return /databases/$(db)/documents/teams/$(teamId)/members/$(uid);
    }
    function isMember(teamId) { return exists(memberPath(teamId, me())); }
    function roleOf(teamId) { return get(memberPath(teamId, me())).data.role; }
    function isStaff(teamId) { return isMember(teamId) && roleOf(teamId) in ['owner', 'manager']; }
    function isOwner(teamId) { return isMember(teamId) && roleOf(teamId) == 'owner'; }
    function isDataCollection(c) {
      return c in ['roster', 'schedule', 'skills', 'rules', 'tactics', 'lineups'];
    }
    // 일반 멤버의 "나가기": 같은 트랜잭션에서 내 members 문서가 사라지고 memberCount만 1 감소
    function isSelfLeave(teamId) {
      return isMember(teamId)
        && !existsAfter(memberPath(teamId, me()))
        && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['memberCount', 'updatedAt'])
        && request.resource.data.memberCount == resource.data.memberCount - 1;
    }

    match /users/{uid} {
      allow read, write: if signedIn() && uid == me();
    }

    match /inviteCodes/{code} {
      allow get: if signedIn();
      allow list: if false;
      // 팀 생성 배치(getAfter로 새 팀의 owner 확인) 또는 운영진의 재발급만 허용
      allow create: if signedIn()
        && (isStaff(request.resource.data.teamId)
            || getAfter(/databases/$(db)/documents/teams/$(request.resource.data.teamId)).data.ownerUid == me());
      // 팀 이름 변경 시 teamName 동기화 (teamId는 변경 불가)
      allow update: if signedIn() && isStaff(resource.data.teamId)
        && request.resource.data.teamId == resource.data.teamId;
      allow delete: if signedIn() && isStaff(resource.data.teamId);
    }

    match /teams/{teamId} {
      allow read: if signedIn() && isMember(teamId);
      allow create: if signedIn() && request.resource.data.ownerUid == me()
        && request.resource.data.memberCount == 1;
      allow update: if signedIn() && (
        (isStaff(teamId)
          && (request.resource.data.ownerUid == resource.data.ownerUid || isOwner(teamId)))
        || isSelfLeave(teamId));
      allow delete: if false; // deleteTeam Function 전용

      match /members/{uid} {
        allow read: if signedIn() && (uid == me() || isMember(teamId));
        allow create: if signedIn()
          && request.resource.data.uid == uid
          && request.resource.data.teamId == teamId
          && (
            // 팀 생성 배치: 자기 자신을 owner로
            (uid == me() && request.resource.data.role == 'owner'
              && getAfter(/databases/$(db)/documents/teams/$(teamId)).data.ownerUid == me())
            // 가입 수락: 운영진이 대기 요청자를 member로
            || (isStaff(teamId) && request.resource.data.role == 'member'
              && exists(/databases/$(db)/documents/teams/$(teamId)/joinRequests/$(uid))));
        allow update: if signedIn()
          && request.resource.data.uid == resource.data.uid
          && request.resource.data.teamId == resource.data.teamId
          && (
            (uid == me() && request.resource.data.role == resource.data.role) // 프로필 갱신
            || isOwner(teamId));                                             // 역할 변경·위임
        allow delete: if signedIn() && (
          (uid == me() && resource.data.role != 'owner')                     // 나가기
          || (isStaff(teamId) && resource.data.role == 'member')             // 내보내기
          || (isOwner(teamId) && resource.data.role != 'owner'));
      }

      match /joinRequests/{uid} {
        allow read: if signedIn() && (uid == me() || isStaff(teamId));
        allow create: if signedIn() && uid == me() && !isMember(teamId)
          && request.resource.data.uid == uid
          && request.resource.data.teamId == teamId
          && request.resource.data.status == 'pending';
        allow update: if signedIn()
          && request.resource.data.uid == resource.data.uid
          && request.resource.data.teamId == resource.data.teamId
          && (
            // 운영진의 거절
            (isStaff(teamId) && request.resource.data.status == 'rejected')
            // 요청자 본인의 재요청 (rejected → pending 덮어쓰기)
            || (uid == me() && !isMember(teamId)
              && resource.data.status == 'rejected'
              && request.resource.data.status == 'pending'));
        allow delete: if signedIn() && (uid == me() || isStaff(teamId));
      }

      // 데이터 6종. 와일드카드가 members/joinRequests에도 매칭되므로 네 동작 모두 컬렉션 이름을 제한
      match /{collection}/{itemId} {
        allow read: if signedIn() && isDataCollection(collection) && isMember(teamId);
        allow create: if signedIn() && isDataCollection(collection) && isMember(teamId)
          && request.resource.data.id == itemId
          && request.resource.data.createdBy == me();
        allow update: if signedIn() && isDataCollection(collection) && isMember(teamId)
          && request.resource.data.id == resource.data.id
          && request.resource.data.createdBy == resource.data.createdBy
          && request.resource.data.updatedBy == me();
        allow delete: if signedIn() && isDataCollection(collection) && isMember(teamId)
          && (resource.data.createdBy == me() || isStaff(teamId));
      }
    }

    // 컬렉션 그룹 쿼리: 경로 변수가 아닌 필드(resource.data.uid)로 검증해야 쿼리가 통과함
    match /{path=**}/members/{memberId} {
      allow read: if signedIn() && resource.data.uid == me();
    }
    match /{path=**}/joinRequests/{requestId} {
      allow read: if signedIn() && resource.data.uid == me();
    }

    // 레거시: 전환 전까지 현행 규칙 유지, #26 이후 쓰기 차단
    match /icf-data/{doc} { allow read, write: if true; }
  }
}
```

```javascript
service firebase.storage {
  match /b/{bucket}/o {
    function isTeamMember(teamId) {
      return request.auth != null
        && firestore.exists(/databases/(default)/documents/teams/$(teamId)/members/$(request.auth.uid));
    }
    function isTeamStaff(teamId) {
      return isTeamMember(teamId)
        && firestore.get(/databases/(default)/documents/teams/$(teamId)/members/$(request.auth.uid)).data.role
             in ['owner', 'manager'];
    }
    match /teams/{teamId}/{allPaths=**} {
      allow read: if isTeamMember(teamId);
      // 업로드·덮어쓰기: 멤버, 이미지, 5MB 이하
      allow create, update: if isTeamMember(teamId)
        && request.resource.size < 5 * 1024 * 1024
        && request.resource.contentType.matches('image/.*');
      // 삭제: request.resource가 null이므로 별도 규칙 (8장 정책: owner/manager)
      allow delete: if isTeamStaff(teamId);
    }
    match /image/{allPaths=**} { allow read, write: if true; } // 레거시, #26 이후 읽기 전용
  }
}
```

- `isMember`/`isStaff`는 호출당 문서 읽기 1회를 소모합니다. 규칙 평가 비용은 허용 범위이며, App Check(#20)와 함께 적용합니다.
- 컬렉션 그룹 쿼리는 Firestore 콘솔에서 `members.uid`, `joinRequests.uid`에 **컬렉션 그룹 범위 단일 필드 색인** 활성화가 필요합니다.
- 클라이언트 쿼리는 반드시 `where('uid', '==', myUid)` 필터를 포함해야 합니다. 필터 없는 컬렉션 그룹 `list`는 규칙을 만족할 수 없어 거부됩니다.
- 규칙은 `firebase emulators:exec`로 단위 테스트(#20)해 위 플로우(팀 생성 배치, 수락 트랜잭션, 일반 멤버 나가기, 재요청, 재발급)가 모두 통과하는지 확인합니다.

## 11. 레거시 `icf-data` → `teams` 이전 매핑 (#26)

이전 스크립트는 Admin SDK(Node)로 작성하고 **여러 번 실행해도 결과가 같도록** 합니다.

1. `teams/{icfTeamId}`를 미리 만들어 둡니다 (팀장 = 사용자 본인 uid). 스크립트는 `teamId`를 인자로 받습니다.
2. `icf-data/{doc}.items[i]`마다 `teams/{teamId}/{doc}/{item.id}`에 `set(..., merge: false)`:
   - 항목 고유 필드 그대로 복사
   - `sortOrder = i`, `createdBy = updatedBy = <팀장 uid>`, `createdAt = updatedAt = 스크립트 실행 시각`(이미 문서가 있으면 `createdAt` 유지)
   - `media[]`는 `url`이 있는 항목만, `{ type, url, name }`으로 정리
   - `id`가 비어 있거나 같은 컬렉션 안에서 중복이면 자동 ID를 부여하고 로그에 남김
3. 레거시에만 있고 팀에 없는 항목은 추가, 팀에만 있는 항목은 **삭제하지 않습니다** (비공개 테스트 중 새 앱에서 만든 데이터 보호). 최종 이전 직전에는 `--prune` 옵션으로 레거시 기준 동기화를 허용합니다.
4. 이전 완료 후 `icf-data` 규칙을 읽기 전용으로 바꾸고, Flutter 웹을 기존 주소에 배포합니다.

## 12. 결정 필요 사항 (확정 전까지는 추천안으로 진행)

| # | 질문 (출처) | 추천 | 스키마 영향 |
|---|---|---|---|
| D1 | 운영진(`manager`) 역할을 둘지 (#19) | **스키마에는 포함, 첫 출시 UI는 미노출** | `members.role` 3값 |
| D2 | 한 사용자가 여러 팀에 소속 가능한지 (#19) | **허용**. 스키마는 N:N이며 비용이 없음. 첫 출시는 `currentTeamId` 기준 단일 팀 UI, 팀 전환 화면은 후속 | `users.currentTeamId`, 컬렉션 그룹 쿼리 |
| D3 | 계정과 로스터 선수 연결 (#19) | **필드만 예약**(`members.playerId`, `roster.memberUid`), 첫 출시 미구현 | nullable 필드 2개 |
| D4 | 가입 요청 푸시 알림 (#19) | **첫 출시 제외**. 필요 시 `members.fcmTokens[]` 추가 + Functions 트리거 | 없음 (후속 추가) |
| D5 | 레거시 미디어 파일을 팀 경로로 이동할지 (#26) | **이동하지 않음**, URL 복사 | 없음 |

## 13. 후속 이슈 연결

- #17 데이터 계층 전환: 4.6, 5, 8, 9장
- #18 온보딩: 4.1, 4.4, 4.5, 7.1 ~ 7.3
- #19 권한·멤버 관리: 4.3, 4.5, 6, 7.4 ~ 7.6, 7.8, 7.9, 9장(`tb_<teamId>_team`)
- #20 보안 규칙: 10장을 `firestore.rules` / `storage.rules`로 옮겨 확정, `firebase.json`에 등록
- #23 계정 삭제: 7.7
- #26 이전: 11장
