---
name: icf-feature-port
description: >-
  Use this skill when porting a tab, modal, model, or UI feature from the legacy
  HTML/CSS/JS ICF web app (c:\AI Project\ICF) into the Flutter Web/Android app.
---

# ICF Feature Porting Protocol

기존 웹 프로젝트(`c:\AI Project\ICF`)의 기능을 Flutter(`c:\AI Project\ICF-flutter`)로 누락 없이 포팅하기 위한 표준 절차입니다.

## 1. 착수 전 준비

1. 해당 작업의 GitHub Issue 내용을 확인합니다 (`gh issue view <번호>`).
2. 현재 브랜치가 `flutter` 기반의 작업 브랜치(`feat/issue-<번호>-<요약>`)인지 확인합니다.
3. 원본 레퍼런스(`c:\AI Project\ICF`)에서 대응하는 파일을 **읽기 전용**으로 분석합니다:
   - 마크업/모달 구조: `c:\AI Project\ICF\index.html`
   - 로직/이벤트/정렬/필터: `c:\AI Project\ICF\js\ui.js`, `c:\AI Project\ICF\js\board.js`, `c:\AI Project\ICF\js\media.js`
   - 데이터 구조/초기값: `c:\AI Project\ICF\js\data.js`, `c:\AI Project\ICF\js\firebase-service.js`
   - 라이트/다크 색상 및 반응형 규칙: `c:\AI Project\ICF\styles.css`

## 2. 구현 체크리스트

- [ ] **Clean Architecture 경계**: `features/<name>/`가 `data/` 또는 `cloud_firestore`/`firebase_storage`를 직접 import하지 않고 `domain/`(Repository·UseCase·Entity)만 의존하는가?
- [ ] **MVI 패턴 준수**: 불변 `State`(`Equatable`), `sealed class Intent`, `sealed class Effect`, `MviBloc`, 선언형 `Page`로 단방향 데이터 흐름을 구성했는가?
- [ ] **데이터 호환성**: `teams/{teamId}/<key>/{itemId}` 항목 필드가 옛 ICF 항목 스키마(`AGENTS.md` 3.1)와 100% 호환되는가? (`icf-data` 배열 문서는 쓰지 않음)
- [ ] **null / 구버전 데이터 방어**: 기존 Firestore에 저장된 문서에서 선택 필드(`links`, `media`, `participants`, `ourScore` 등)가 비어 있거나 누락되어도 크래시 없이 처리되는가?
- [ ] **Web + Android 호환**: `dart:io`의 `File`을 직접 참조하지 않고 `Uint8List` 기반으로 구현했는가?
- [ ] **반응형 레이아웃**: 데스크톱(너비 >= 900px)과 모바일(너비 < 900px) 모두 오버플로(`RenderFlex overflow`) 없이 표시되는가?
- [ ] **라이트/다크 모드**: 하드코딩된 흑백 색상 대신 `Theme.of(context)` 토큰을 사용했는가?
- [ ] **한국어 UX**: 날짜/요일 포맷(`월`, `일(요일)`), 빈 상태 문구, 삭제 확인 다이얼로그, 업로드 진행 표시가 원본과 동등한가?

## 3. 완료 및 검증

1. 모델 직렬화/역직렬화 및 핵심 비즈니스 로직(D-Day, 자동 종료, 필터 등)의 단위 테스트를 `test/`에 추가합니다.
2. `icf-qa-verifier` 스킬의 검증 명령(`flutter analyze`, `flutter test`)을 실행합니다.
3. 완료 결과를 정리하고 `icf-issue-workflow` 스킬에 따라 커밋 및 PR을 준비합니다.
