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

## 팀 데이터 (`teams`) — 개발 중 팀 지정

데이터는 Firestore `teams/{teamId}` 아래에 팀별로 저장됩니다 (설계: [docs/team-data-design.md](docs/team-data-design.md)). 레거시 `icf-data`는 읽거나 쓰지 않습니다.
팀 생성·초대 코드 참여 화면(#18)이 생기기 전까지는 **로그인 후 열 팀을 `DEV_TEAM_ID`로 지정**합니다.

```powershell
# config/auth.json에 "DEV_TEAM_ID": "dev-team" 을 넣거나 직접 지정
flutter run -d chrome --web-port 5000 --dart-define-from-file=config/auth.json --dart-define=DEV_TEAM_ID=dev-team
```

- 새 팀 ID로 처음 열면 데이터가 비어 있습니다. 기본 스킬·규칙·라인업 시드는 팀 생성 흐름(#18)에서 넣습니다.
- `SKIP_AUTH=true`로 실행하면 로그인 사용자가 없어 팀을 열지 않고 로컬 모드(메모리)로만 동작합니다.
- 로그아웃하면 그 팀의 로컬 캐시(`tb_<teamId>_*`)가 지워집니다.
- Firestore 보안 규칙이 `teams` 경로 쓰기를 막고 있으면 저장이 거부됩니다. 규칙 확정은 #20에서 합니다.
