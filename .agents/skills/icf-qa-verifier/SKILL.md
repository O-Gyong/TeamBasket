---
name: icf-qa-verifier
description: >-
  Use this skill to run quality assurance checks on the ICF Flutter project:
  static analysis, unit/widget tests, Web/Android build verification, responsive
  layout checks, and Firestore schema compatibility validation.
---

# ICF Flutter QA Verification Protocol

기능 구현 완료 후, 또는 PR 생성 전에 이 절차대로 품질을 검증합니다.

## 1. 정적 분석 및 테스트

```powershell
flutter analyze
flutter test
```

- `flutter analyze`는 에러 0건, 가능하면 info/warning 0건을 목표로 합니다.
- 테스트 실패 시 원인 분석 후 수정하고 재실행합니다.

## 2. 플랫폼 빌드 확인

- **Web 빌드 점검**:
  ```powershell
  flutter build web --no-tree-shake-icons
  ```
  - `dart:io` 잘못된 import로 인한 웹 컴파일 오류가 없는지 반드시 확인합니다.
- **Android 빌드 점검** (Android SDK가 설치된 환경일 때):
  ```powershell
  flutter build apk --debug
  ```

## 3. 호환성 & 회귀 체크리스트

- [ ] `c:\AI Project\ICF` (`main` 워크트리)의 `git status`가 완전히 clean 한가?
- [ ] Firestore 쓰기가 `teams/{teamId}/{roster,schedule,skills,rules,tactics,lineups}/{itemId}` 항목 단위이고 옛 `icf-data`를 참조하지 않는가?
- [ ] 이미지 업로드 시 base64/로컬 경로가 Firestore로 흘러들어가지 않는가?
- [ ] 데스크톱(>= 900px)과 모바일(< 900px) 레이아웃, 라이트/다크 모드를 모두 확인했는가?
- [ ] 에러/로딩/빈 상태(empty state) UI가 누락되지 않았는가?
