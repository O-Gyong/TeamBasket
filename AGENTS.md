# ICF Flutter Migration — Project Rules (`AGENTS.md`)

이 문서는 `c:\AI Project\ICF-flutter` (`flutter` 브랜치)에서 동작하는 모든 에이전트 및 서브에이전트가 항상 준수해야 하는 프로젝트 핵심 규칙입니다.

## 1. 워크트리 & 브랜치 규칙 (절대 준수)

- **원본 폴더 읽기 전용**: `c:\AI Project\ICF` (`main` 브랜치)는 기존 HTML/CSS/JS 웹 앱 운영 코드입니다. **절대로 수정·삭제·커밋하지 말고 참고용으로만 읽으세요.**
- **작업 브랜치 규칙**:
  - 모든 Flutter 개발은 `c:\AI Project\ICF-flutter` 워크트리에서 진행합니다.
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

## 3. Firebase 100% 데이터 호환 계약 (`icf-inchangfriend`)

기존 웹 앱과 새 Flutter 앱(Web/Android)이 **실시간으로 동일한 데이터를 공유**해야 하므로 아래 스키마를 절대 깨뜨리지 마세요.

- **Firebase Project ID**: `icf-inchangfriend`
- **Firestore 컬렉션**: `icf-data`
- **문서 ID (6개)**: `roster`, `schedule`, `skills`, `rules`, `tactics`, `lineups`
- **공통 문서 구조**: `{ "items": [ ... ] }`
- **필드 호환성**:
  - `roster`: `id`, `name`, `number`, `position`, `height`, `strengths`, `media` (`[{ type, url, name }]`)
  - `schedule`: `id`, `opponent`, `date` (`YYYY-MM-DD`), `time` (`HH:mm~HH:mm`), `location`, `participants` (쉼표 구분 문자열), `finished` (bool), `ourScore` (int?), `oppScore` (int?)
  - `skills`: `id`, `category`, `name`, `desc`, `checked` (bool), `links` (`List<String>`), `media`
  - `rules`: `id`, `title`, `desc`
  - `tactics`: `id`, `title`, `desc`, `links` (`List<String>`), `courtView` (`"half"` | `"full"`), `tokens` (`[{ id, label, role, type, x, y }]`, `0~100` 퍼센트), `routes` (`[{ points: [{ x, y }], color, tool }]`), `media`
  - `lineups`: `id`, `quarter`, `players`
- **Firestore 저장 전 정리**: base64(`dataUrl`), blob URL(`previewUrl`), raw bytes는 절대 Firestore에 저장하지 않고, Firebase Storage 업로드 후 `url`이 있는 미디어 항목만 `{ type, url, name }` 형태로 저장합니다 (문서 1MB 제한 보호).
- **Storage 경로**: `image/<timestamp>_<random>.<ext>` (기존 웹과 동일한 폴더 규칙 유지).
- **오프라인/캐시 우선 전략**: 앱 시작 시 로컬 캐시(`SharedPreferences` / Hive 등)를 먼저 표시하고, Firestore `snapshots()` 실시간 스트림으로 동기화합니다.

## 4. 디자인 & 테마 토큰 (원본 `styles.css` 1:1 매핑)

- **라이트/다크 모드**: 사용자가 선택한 테마를 로컬 저장소에 영속화합니다.
- **핵심 컬러**:
  - Primary (Basketball Orange): `#FF6B00` (Hover: `#F25C00`)
  - Secondary (Defense Cyan): `#0EA5C4`
  - Success: `#12B886` / Danger: `#F03E5E`
  - Light Surface: BG `#F5F6F8`, Card `#FFFFFF`, Border `#ECEEF2`, Text `#16191F` / `#5C636E`
  - Dark Surface: 원본 `styles.css`의 `[data-theme="dark"]` 변수를 참고해 일치시킵니다.
- **에셋 위치**:
  - 팀 로고: `assets/images/icf-logo.png`
  - 코트 구역 명칭 안내: `assets/images/court-zones.png`

## 5. 아키텍처 & 폴더 구조 (실용적 Clean Architecture + MVI)

### 계층 및 의존성 규칙 (절대 준수)
- **의존성 방향**: `Presentation (features/*)` → `Domain (domain/*)` ← `Data (data/*)`
- **`domain/`**: 순수 Dart 계층. `cloud_firestore`, `firebase_storage`, `shared_preferences`, UI 위젯을 **절대 import하지 않습니다.**
  - `entities/`: Firestore 6문서와 1:1 호환되는 도메인 엔티티 (`RosterPlayer`, `ScheduleGame`, `SkillItem`, `RuleItem`, `TacticItem`, `LineupQuarter`, `MediaItem`)
  - `repositories/`: 추상 Repository 인터페이스 (`IcfRepository`, `MediaStorageRepository`)
  - `usecases/`: 핵심 비즈니스 로직만 분리 (D-Day 계산, 지난 경기 자동 종료, 전술보드 좌표 변환 등 — 단순 1줄 CRUD 위임 UseCase 남발 금지)
- **`data/`**: `domain/repositories/`의 구현체 계층 (`FirestoreRemoteDataSource`, `LocalCacheDataSource`, `IcfRepositoryImpl`, `FirebaseMediaStorageRepository`).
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
│   ├── entities/              # 6개 도메인 엔티티 + MediaItem + DefaultIcfData
│   ├── repositories/          # IcfRepository, MediaStorageRepository (추상 인터페이스)
│   └── usecases/              # 핵심 비즈니스 로직 (ComputeDashboardSummary 등)
├── data/
│   ├── datasources/           # FirestoreRemoteDataSource, LocalCacheDataSource
│   └── repositories/          # IcfRepositoryImpl, FirebaseMediaStorageRepository
└── features/
    ├── dashboard/             # MVI: state, intent, effect, bloc, page
    ├── schedule/
    ├── tactics/
    ├── skills/
    ├── rules/
    ├── roster/
    ├── auth/                  # 소셜 로그인(구글·카카오·네이버) 게이트, 로그인 화면, 계정 위젯
    └── more/                  # 모바일 하단 '더보기' 허브 (스킬·경기 규칙·설정)

functions/                     # Cloud Functions (TypeScript): 카카오·네이버 Custom Token 발급
```

- **소셜 로그인 비밀값**: 카카오·네이버 client secret은 앱 코드·`config/auth.json`에 절대 넣지 않고 Cloud Functions Secret Manager에만 둡니다 (설정 절차: `docs/social-login-setup.md`).

## 6. 검증 기준 (작업 완료 전 필수)

코드 수정 후 커밋/PR 전에는 반드시 아래를 확인합니다 (Flutter SDK 설치 후 적용):
1. `flutter analyze` — 에러 및 경고 0건
2. `flutter test` — 모든 단위/위젯 테스트 통과
3. Web 빌드 호환성 확인 (`flutter build web` 또는 웹 타겟 컴파일 오류 없음)
4. 원본 `c:\AI Project\ICF` 대비 누락된 기능·데이터 필드 없음 확인
