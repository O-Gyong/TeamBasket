# 팀바스켓(TeamBasket) Flutter — Project Rules (`AGENTS.md`)

이 문서는 팀바스켓 Flutter 저장소(`flutter` 브랜치 계열)에서 동작하는 모든 에이전트 및 서브에이전트가 항상 준수해야 하는 프로젝트 핵심 규칙입니다.

- **앱 이름**: 팀바스켓 (TeamBasket). Android 패키지 `com.teambasket.app`, Dart 패키지 `team_basket`, 콜백 스킴 `teambasket://`.
- **제품 방향**: ICF 팀 전용 웹 앱을 Flutter로 옮긴 뒤, **누구나 팀을 만들어 쓰는 공개 앱**으로 확장합니다. Firebase는 **새 프로젝트 `teambasket-3e077`**을 쓰고, 옛 ICF 프로젝트(`icf-inchangfriend`)는 기록용으로만 남깁니다. ICF 팀 데이터는 #26에서 새 프로젝트의 첫 팀으로 옮깁니다.

## 1. 브랜치 & 커밋 규칙 (절대 준수)

- **레거시 웹 읽기 전용**: `main` 브랜치는 기존 HTML/CSS/JS 웹 앱(ICF 운영 코드)입니다. **절대로 수정·삭제·커밋하지 말고 참고용으로만 읽으세요.** 로컬에 별도 체크아웃(워크트리)이 있다면 그 폴더도 읽기 전용입니다.
- **작업 브랜치 규칙**:
  - 모든 Flutter 개발은 `flutter` 브랜치를 기준으로 합니다.
  - 기능 개발 시 `flutter` 브랜치에서 `feat/issue-<번호>-<짧은이름>` 형태로 분기하여 작업하고, 완료 시 `flutter` 브랜치로 PR을 생성합니다.
  - `main` 브랜치에 직접 커밋하거나 `git push --force`를 실행하지 마세요.
- **커밋 승인 대기 규칙 (절대 준수)**:
  - 코드/문서 수정과 검증(`flutter analyze`, `flutter test`, 빌드 확인)을 마친 뒤 **직접 `git commit`이나 `git push`를 바로 실행하지 마세요.**
  - 반드시 변경 요약과 **추천 커밋 문구**를 사용자에게 먼저 제시하고, 사용자의 확인 또는 커밋 지시가 있을 때까지 기다리세요.
  - 추천 커밋 문구 형식: `<type>: [<scope>] <요약>` (이슈 작업 시 끝에 `(#번호)` 추가 — 예: `chore: [harness] 자동 커밋 금지 및 커밋 문구 추천 대기 규칙 추가`, `feat: [schedule] 대회 일정 필터 및 CRUD 모달 구현 (#7)`)

## 2. 플랫폼 호환성 (Web + Android 동시 지원)

- **단일 코드베이스**: 모든 기능은 **Flutter Web**과 **Android**에서 동시에 정상 동작해야 합니다.
- **`dart:io` 금지 (UI/공통 레이어)**:
  - `import 'dart:io';` 의 `File` 클래스를 UI, 모델, 업로드 로직에 직접 사용하지 마세요 (Web 빌드가 깨집니다).
  - 이미지 선택 및 업로드는 항상 `image_picker`의 `XFile.readAsBytes()` (`Uint8List`)와 Firebase Storage `putData()`를 사용합니다.
- **외부 링크**: 네이버 지도, 유튜브 등 외부 URL은 `url_launcher` (`LaunchMode.externalApplication` / 웹 새 탭)를 사용합니다.
- **반응형 레이아웃**:
  - 화면 너비 `>= 900px` (Desktop/Web): 좌측 사이드바(6개 직접 탭) + 다단 그리드.
  - 화면 너비 `< 900px` (Mobile/Android): 하단 탭바(`NavigationBar`, 5개 탭: 홈 · 일정 · 전술 · 로스터 · 더보기) + 세로 스크롤 레이아웃 (`스킬`·`경기 규칙`은 `더보기` 허브 하위로 진입).

## 3. Firebase 데이터 계약 (`teambasket-3e077`)

Firebase 프로젝트는 **`teambasket-3e077`** (표시 이름 `teambasket`) 하나뿐입니다. `.firebaserc`, `lib/firebase_options.dart`, `android/app/google-services.json`, Functions 주소는 모두 이 ID를 가리켜야 합니다. 옛 ICF 프로젝트 `icf-inchangfriend`는 기록용 아카이브이며 **앱·규칙·Functions·문서 어디에서도 참조하지 않습니다**. 상세 설계는 `docs/team-data-design.md`를 따릅니다.

### 3.1 옛 ICF 데이터(`icf-data`) — 새 프로젝트에는 없음 (절대 준수)

- `icf-data` 컬렉션과 Storage `image/` 경로는 **옛 프로젝트에만** 있습니다. 새 프로젝트에는 만들지 않고, 보안 규칙에서도 열어 두지 않습니다. Flutter 코드가 `icf-data`를 읽거나 쓰는 일은 없습니다.
- ICF 팀 데이터는 #26에서 Admin SDK 스크립트로 옛 프로젝트를 읽어 새 프로젝트의 `teams/{icfTeamId}`에 **한 번 복사**합니다 (설계 문서 11장). 그 외 경로로 옛 데이터를 끌어오지 마세요.
- 아래 항목 스키마는 이전 스크립트(#26)와 `teams` 항목 필드의 기준이므로 계속 유효합니다.
  - 옛 프로젝트 컬렉션 `icf-data`, 문서 6개: `roster`, `schedule`, `skills`, `rules`, `tactics`, `lineups`, 구조 `{ "items": [ ... ] }`
  - `roster`: `id`, `name`, `number`, `position`, `height`, `strengths`, `media` (`[{ type, url, name }]`)
  - `schedule`: `id`, `opponent`, `date` (`YYYY-MM-DD`), `time` (`HH:mm~HH:mm`), `location`, `participants` (쉼표 구분 문자열), `finished` (bool), `ourScore` (int?), `oppScore` (int?)
  - `skills`: `id`, `category`, `name`, `desc`, `checked` (bool), `links` (`List<String>`), `media`
  - `rules`: `id`, `title`, `desc`
  - `tactics`: `id`, `title`, `desc`, `links` (`List<String>`), `courtView` (`"half"` | `"full"`), `tokens` (`[{ id, label, role, type, x, y }]`, `0~100` 퍼센트), `routes` (`[{ points: [{ x, y }], color, tool }]`), `media`
  - `lineups`: `id`, `quarter`, `players`

### 3.2 신규 `teams` — 모든 새 기능은 여기에 구현

- **구조** (요약, 상세·규칙·플로우는 `docs/team-data-design.md`):
  - `users/{uid}`: 프로필, `termsAcceptedAt`/`termsVersion`, `currentTeamId`
  - `teams/{teamId}`: `name`, `nameKey`(이름 비교용), `ownerUid`, `inviteCode`, `logoUrl`, `memberCount`
  - `teams/{teamId}/members/{uid}`: `uid`, `teamId`, `role` (`owner` | `manager` | `member`), 프로필 사본, `playerId?`
  - `teams/{teamId}/joinRequests/{uid}`: `status` (`pending` | `rejected`), `teamName` 사본
  - `teams/{teamId}/{roster|schedule|skills|rules|tactics|lineups}/{itemId}`: **항목 1개 = 문서 1개**
  - `inviteCodes/{code}`: `teamId`, `teamName` (비멤버의 초대 코드 단건 조회용)
- **항목 필드 호환**: 6개 데이터의 항목 고유 필드는 3.1의 옛 스키마와 **완전히 동일**하게 유지하고, 공통 메타 `id`(문서 ID와 동일), `sortOrder`, `createdBy`, `createdAt`, `updatedBy`, `updatedAt`만 추가합니다. 기존 엔티티 `fromJson`/`toFirestoreJson`을 재사용합니다.
- **배열 문서 금지**: `{ items: [...] }` 배열을 통째로 `set()`하는 방식은 다른 멤버의 변경을 덮어쓰므로 `teams`에서는 사용하지 않습니다. 항목 단위 `set`/`update`/`delete`만 사용합니다.
- **문서 ID**: 신규 항목은 Firestore 자동 ID를 쓰고 `id` 필드에 같은 값을 넣습니다. `r_<millis>` 같은 시각 기반 ID는 새로 만들지 않습니다.
- **소속 팀·대기 요청 조회**: `users` 문서에 팀 목록을 비정규화하지 않고 `members` / `joinRequests` **컬렉션 그룹 쿼리**(`uid` 필드)로 조회합니다. 타인의 `users` 문서는 쓰지 않습니다.
- **권한**: 역할별 허용 작업은 설계 문서 6장의 매트릭스를 따릅니다. 화면의 권한 판단은 `TeamPermissions`(도메인)와 `TeamSnapshot.canDelete`로 하고, 최종 판단은 보안 규칙(#20)이 합니다. 팀 삭제와 계정 삭제는 Cloud Functions(`deleteTeam`, `deleteAccount`)로만 수행합니다.
- **Firestore 저장 전 정리**: base64(`dataUrl`), blob URL(`previewUrl`), raw bytes는 절대 Firestore에 저장하지 않고, Firebase Storage 업로드 후 `url`이 있는 미디어 항목만 `{ type, url, name }` 형태로 저장합니다.
- **Storage 경로**: `teams/<teamId>/image/<timestamp>_<random>.<ext>` (팀 로고 포함). 이 경로 밖(옛 `image/` 등)은 규칙이 모두 거부합니다.
- **오프라인/캐시 우선 전략**: 앱 시작 시 로컬 캐시(`SharedPreferences`, 키 `tb_current_team`, `tb_<teamId>_<collection>`, `tb_<teamId>_team`)를 먼저 표시하고, Firestore `snapshots()` 실시간 스트림으로 동기화합니다. 옛 키 `hoop_<key>`는 새 코드에서 쓰지 않습니다.

## 4. 디자인 & 테마 토큰 (원본 `styles.css` 1:1 매핑)

- **라이트/다크 모드**: 사용자가 선택한 테마를 로컬 저장소에 영속화합니다.
- **핵심 컬러**:
  - Primary (Basketball Orange): `#FF6B00` (Hover: `#F25C00`)
  - Secondary (Defense Cyan): `#0EA5C4`
  - Success: `#12B886` / Danger: `#F03E5E`
  - Light Surface: BG `#F5F6F8`, Card `#FFFFFF`, Border `#ECEEF2`, Text `#16191F` / `#5C636E`
  - Dark Surface: 원본 `styles.css`의 `[data-theme="dark"]` 변수를 참고해 일치시킵니다.
- **에셋 위치**:
  - 앱 로고(팀 로고 기본값 겸용): 라이트 `assets/images/logo-light.png`, 다크 `assets/images/logo-dark.png`. 화면에서는 `AppLogo` 위젯으로 표시하고, 벡터 원본은 `docs/brand/`에 둡니다 (팀별 로고는 `teams.logoUrl`이 있으면 우선)
  - 코트 구역 명칭 안내: `assets/images/court-zones.png`

## 5. 아키텍처 & 폴더 구조 (실용적 Clean Architecture + MVI)

### 계층 및 의존성 규칙 (절대 준수)
- **의존성 방향**: `Presentation (features/*)` → `Domain (domain/*)` ← `Data (data/*)`
- **`domain/`**: 순수 Dart 계층. `cloud_firestore`, `firebase_storage`, `shared_preferences`, UI 위젯을 **절대 import하지 않습니다.**
  - `entities/`: 팀 데이터 엔티티 (`RosterPlayer`, `ScheduleGame`, `SkillItem`, `RuleItem`, `TacticItem`, `LineupQuarter`, `MediaItem`) 및 팀 엔티티 (`Team`, `TeamMember`, `JoinRequest`, `UserProfile`, `AuthUser`)
  - `repositories/`: 추상 Repository 인터페이스 (`TeamDataRepository`: 현재 팀 데이터 6종의 항목 단위 저장, `TeamRepository`: 사용자 문서·팀 생성·초대 코드·가입 요청·멤버 관리(수락·내보내기·위임·팀 삭제), `MediaStorageRepository`, `AuthRepository`)
  - `usecases/`: 핵심 비즈니스 로직만 분리 (D-Day 계산, 지난 경기 자동 종료, 전술보드 좌표 변환, 초대 코드 생성·검증 등 — 단순 1줄 CRUD 위임 UseCase 남발 금지)
- **`data/`**: `domain/repositories/`의 구현체 계층 (Firestore/LocalCache 데이터소스, Repository 구현, Firebase Storage 구현).
- **`features/<feature>/` (MVI Presentation)**:
  - `data/` 및 Firebase SDK를 직접 import하지 않고 `domain/`(Repository/UseCase/Entity)과 `core/`만 참조합니다.
  - 각 탭은 **단방향 MVI 패턴**(`flutter_bloc` + `MviBloc`)으로 구성합니다:
    - `<feature>_state.dart`: 단일 불변 `UiState` (`Equatable`, `copyWith`)
    - `<feature>_intent.dart`: `sealed class` 사용자 액션/시스템 이벤트
    - `<feature>_effect.dart`: `sealed class` 일회성 사이드 이펙트 (스낵바, 다이얼로그, 탭 이동 등)
    - `<feature>_bloc.dart`: `MviBloc<Intent, State, Effect>` (Intent → State / Effect 처리)
    - `<feature>_page.dart`: 순수 선언형 UI (`BlocBuilder` + `MviEffectListener`)

```text
lib/
├── main.dart                  # DI 조립 (RepositoryProvider) 및 앱 진입점
├── firebase_options.dart
├── core/
│   ├── mvi/                   # MviBloc<Intent, State, Effect>, MviEffectListener
│   ├── theme/                 # 라이트/다크 ThemeData, IcfColors, ThemeController
│   ├── layout/                # ResponsiveShell (사이드바 ↔ 하단탭), IcfTab
│   └── widgets/               # IcfCard, IcfBadge, MediaPreviewGrid/라이트박스, LinkInputList
├── domain/
│   ├── entities/              # 6개 데이터 엔티티 + MediaItem + DefaultTeamData + Team/TeamMember/JoinRequest/UserProfile/AuthUser
│   ├── repositories/          # 추상 인터페이스 (팀 데이터, TeamRepository, MediaStorageRepository, AuthRepository)
│   └── usecases/              # 핵심 비즈니스 로직 (ComputeDashboardSummary, 초대 코드 등)
├── data/
│   ├── datasources/           # Firestore(teams) / LocalCache / SocialOAuth 데이터소스
│   └── repositories/          # Repository 구현체 (Firestore, Storage, Auth)
└── features/
    ├── dashboard/             # MVI: state, intent, effect, bloc, page
    ├── schedule/
    ├── tactics/
    ├── skills/
    ├── rules/
    ├── roster/
    ├── auth/                  # 소셜 로그인(구글·카카오·네이버) 게이트, 로그인 화면, 계정 위젯
    ├── onboarding/            # 약관 동의, 팀 생성/참여 선택, 초대 코드 입력, 수락 대기 (#18)
    ├── team/                  # 멤버 목록, 가입 요청 관리, 초대 코드, 위임·내보내기·팀 삭제 (#19)
    └── more/                  # 모바일 하단 '더보기' 허브 (스킬·경기 규칙·설정)

functions/                     # Cloud Functions (TypeScript): 카카오·네이버 Custom Token 발급, checkTeamName, deleteTeam, deleteAccount
firestore.rules                # Firestore 보안 규칙 (#20) — users·teams·inviteCodes만 허용
storage.rules                  # Storage 보안 규칙 (#20) — teams/<teamId>/image/만 허용
firestore.indexes.json         # members.uid·joinRequests.uid 컬렉션 그룹 색인
rules-test/                    # 보안 규칙 에뮬레이터 테스트 (npm test, JDK 21+)
scripts/migrate-icf/           # 옛 ICF 프로젝트 icf-data → teams/{teamId} 1회 복사 스크립트 (#26, Admin SDK)
docs/
├── team-data-design.md        # 팀 단위 데이터 구조 설계 (#15) — 데이터·팀 기능 이슈의 기준 문서
└── social-login-setup.md      # 소셜 로그인 콘솔 설정 절차
```

- **소셜 로그인 비밀값**: 카카오·네이버 client secret은 앱 코드·`config/auth.json`에 절대 넣지 않고 Cloud Functions Secret Manager에만 둡니다 (설정 절차: `docs/social-login-setup.md`).
- **클래스 명명**: 데이터 계층의 `Icf*` 이름은 #17에서 `TeamDataRepository`, `TeamSnapshot`, `TeamDataKey`, `DefaultTeamData` 등으로 바뀌었습니다. 남은 UI 쪽 `Icf*`(`IcfApp`, `IcfTab`, `IcfCard`, `IcfBadge`, `IcfColors`)는 별도 정리 작업에서 바꿉니다. 새 클래스에는 `Icf` 접두어를 붙이지 않습니다.

## 6. 검증 기준 (작업 완료 전 필수)

코드 수정 후 커밋/PR 전에는 반드시 아래를 확인합니다:
1. `flutter analyze` — 에러 및 경고 0건
2. `flutter test` — 모든 단위/위젯 테스트 통과
3. Web 빌드 호환성 확인 (`flutter build web` 또는 웹 타겟 컴파일 오류 없음)
4. 레거시 웹(`main`) 대비 누락된 기능·데이터 필드 없음 확인 (#26 이전 완료 시 이 항목은 제거)
5. `teams` 관련 변경은 `docs/team-data-design.md`와 일치하는지 확인 (다르게 결정했다면 문서를 먼저 수정)
6. Firestore 쓰기 모양(필드·배치·트랜잭션)이나 `firestore.rules`·`storage.rules`를 바꿨다면 `rules-test`에 경우를 추가하고 `cd rules-test && npm test` 통과 확인. 규칙 배포는 사용자 확인 후에만 합니다.
