# 🏀 팀바스켓 TeamBasket (Flutter Web & Android)

농구 팀 관리 & 전술보드 앱 **팀바스켓(TeamBasket)**의 Flutter 멀티플랫폼(Web + Android) 프로젝트입니다. ICF 팀 전용 웹 앱을 Flutter로 전환한 뒤, 누구나 팀을 만들어 쓰는 공개 앱으로 확장 중입니다.  
기존 HTML/JS 웹 앱(`main` 브랜치)의 모든 기능을 웹과 안드로이드 단일 코드베이스로 제공합니다. 데이터는 레거시 `icf-data`를 동결한 채 새 `teams` 구조로 전환 중이며, 항목 스키마는 레거시와 동일하게 유지해 이전(#26)이 가능하도록 합니다 (`docs/team-data-design.md`).

## 워크트리 구조

- `main` 브랜치: 기존 HTML/CSS/JS 웹 앱 (운영 배포 및 읽기 전용 레퍼런스, #26에서 Flutter 웹으로 대체 예정)
- `flutter` 브랜치: Flutter 프로젝트 루트 및 에이전트 하네스 (기능 브랜치 `feat/issue-<번호>-<이름>` → `flutter` PR)

## 하네스 구성

- `AGENTS.md`: 프로젝트 핵심 규칙, Firebase 데이터 계약(레거시 `icf-data` 동결 · 신규 `teams`), 반응형/테마 기준
- `docs/team-data-design.md`: 팀 단위 데이터 구조 설계 (#15) — 팀 기능 이슈의 기준 문서
- `.agents/skills/`: 기능 포팅(`icf-feature-port`), 전술보드(`icf-tactics-board`), QA(`icf-qa-verifier`), 이슈 워크플로우(`icf-issue-workflow`)
- `.agents/hooks.json`: 원본 폴더 보호, 위험 명령 가드, 세션 컨텍스트 주입, 분석/검증 게이트
- `.github/`: 이슈 템플릿 및 Flutter CI 워크플로우

## 주요 실행 명령어 (Flutter SDK 설치 후)

```powershell
# 의존성 설치
flutter pub get

# 정적 분석 & 테스트
flutter analyze
flutter test

# Web 실행 (Chrome)
flutter run -d chrome

# Android 실행 / APK 빌드
flutter run -d android
flutter build apk --release
```

## 소셜 로그인 (구글 · 카카오 · 네이버)

카카오·네이버는 Cloud Functions(`functions/`)가 발급하는 Firebase Custom Token으로 로그인합니다.
콘솔 설정, 키 입력, 함수 배포 절차는 [docs/social-login-setup.md](docs/social-login-setup.md)를 참고하세요.

```powershell
# 로그인 키를 넣어 실행 (config/auth.example.json → config/auth.json 복사 후 값 입력)
flutter run -d chrome --web-port 5000 --dart-define-from-file=config/auth.json

# 키 설정 전 화면만 확인 (개발용, debug/profile 빌드에서만 동작)
flutter run -d chrome --dart-define=SKIP_AUTH=true
```

## 팀 데이터 (`teams`)와 첫 진입 온보딩

데이터는 Firestore `teams/{teamId}` 아래에 팀별로 저장됩니다 (설계: [docs/team-data-design.md](docs/team-data-design.md)). 레거시 `icf-data`는 읽거나 쓰지 않습니다.

로그인하면 온보딩(#18)이 열 팀을 정합니다.

1. 처음 로그인하면 `users/{uid}` 문서를 만들고, 현재 버전 이용약관에 동의해야 다음으로 넘어갑니다.
2. 소속 팀이 있으면 마지막으로 쓴 팀(`users.currentTeamId`)을 바로 엽니다.
3. 소속 팀이 없으면 **팀 만들기** 또는 **초대 코드로 참여**를 고릅니다.
   - 팀을 만들면 팀장으로 등록되고 초대 코드가 발급되며, 기본 스킬·규칙·라인업이 시드됩니다.
   - 초대 코드로 참여하면 가입 요청을 보내고, 팀장이 수락할 때까지 대기 화면이 나옵니다.

- 마지막으로 연 팀의 캐시가 있으면 확인을 기다리지 않고 바로 보여 줍니다 (오프라인 우선).
- `SKIP_AUTH=true`로 실행하면 로그인·온보딩 없이 로컬 모드(메모리)로만 동작합니다.
- 로그아웃하면 그 팀의 로컬 캐시(`tb_<teamId>_*`)가 지워집니다.
- Firestore 보안 규칙이 `users`·`teams`·`inviteCodes` 쓰기를 막고 있으면 저장이 거부됩니다. 규칙 확정은 #20에서 합니다.
- 내 소속 팀·가입 요청은 컬렉션 그룹 쿼리로 찾습니다. Firestore 콘솔에서 `members.uid`, `joinRequests.uid`에 **컬렉션 그룹 범위 단일 필드 색인**을 켜야 합니다 (설계 문서 10장).

## 팀 관리 (#19)

모바일은 **더보기 → 팀** 카드, 데스크톱은 사이드바 하단의 팀 이름 버튼으로 **팀 관리** 화면을 엽니다. 역할별로 보이는 기능이 다릅니다 (설계 문서 6장).

| 기능 | 팀장 | 운영진 | 팀원 |
|---|---|---|---|
| 가입 요청 수락·거절, 초대 코드 확인·재발급, 팀 이름 변경 | O | O | X |
| 팀원 내보내기 | O | O (팀원만) | X |
| 팀장 넘기기, 팀 삭제 | O | X | X |
| 팀 나가기 | X (넘긴 뒤 가능) | O | O |
| 다른 사람이 작성한 항목 삭제 | O | O | X (본인 항목만) |

- 운영진 역할은 스키마에만 있고, 지정하는 화면은 아직 없습니다 (결정 D1).
- 팀 삭제는 Cloud Function `deleteTeam`이 팀 문서·하위 컬렉션·초대 코드·Storage `teams/<teamId>/` 파일을 지웁니다. 함수를 배포해야 동작합니다: `cd functions && npm run deploy`.
