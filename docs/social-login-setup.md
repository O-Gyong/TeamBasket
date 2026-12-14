# 소셜 로그인 설정 가이드 (구글 · 카카오 · 네이버)

코드는 준비되어 있지만 **콘솔 설정과 키 입력, Cloud Functions 배포**를 해야 실제 로그인이 동작합니다.
키가 비어 있으면 로그인 버튼을 눌렀을 때 "○○ 로그인 설정이 비어 있습니다: KEY" 안내가 표시됩니다.

## 1. 동작 구조

```
[구글]  앱 ── Firebase Auth (Web: 팝업 / Android: google_sign_in) ── 로그인 완료

[카카오/네이버]
  앱 ──① 로그인 창(브라우저) ──> 카카오/네이버 ──② code, state ──> 앱
     (Web: /auth.html 로 복귀, Android: oauthRedirect 함수 → teambasket://oauth 로 복귀)
  앱 ──③ code 전달 ──> Cloud Functions socialSignIn
                          ├ client secret으로 토큰 교환 (secret은 서버에만 있음)
                          ├ 사용자 프로필 조회
                          └ Firebase Custom Token 발급 (uid = kakao:<id> / naver:<id>)
  앱 ──④ signInWithCustomToken ──> Firebase Auth 로그인 완료
```

| 위치 | 파일 |
|---|---|
| 앱 설정값 | `config/auth.json` (예시: `config/auth.example.json`, git 제외) |
| 웹 콜백 페이지 | `web/auth.html` |
| Android 콜백 | `android/app/src/main/AndroidManifest.xml` (`teambasket` 스킴) |
| 서버 | `functions/src/index.ts`, `functions/src/social.ts` |
| 서버 설정값 | `functions/.env` (예시: `functions/.env.example`, git 제외) + Secret Manager |

## 2. 미리 정해 둘 주소

아래 주소를 카카오·네이버 콘솔, `functions/.env`, `config/auth.json`에 **똑같이** 넣어야 합니다. 한 글자라도 다르면 로그인이 거부됩니다.

| 용도 | 주소 |
|---|---|
| Android 중계 (redirect URI) | `https://asia-northeast3-icf-inchangfriend.cloudfunctions.net/oauthRedirect` |
| 웹 로컬 개발 (redirect URI) | `http://localhost:5000/auth.html` (`--web-port 5000`으로 실행) |
| 웹 운영 (redirect URI) | `https://<Flutter 웹 배포 주소>/auth.html` (배포 후 추가) |

## 3. Firebase 콘솔

1. **요금제**: Cloud Functions는 Blaze(종량제)가 필요합니다. 예산 알림을 꼭 설정하세요.
2. **Authentication > 시작하기**를 누른 뒤 **로그인 방법 > Google**을 사용 설정합니다.
   - 같은 화면의 **웹 SDK 구성 > 웹 클라이언트 ID**를 `GOOGLE_SERVER_CLIENT_ID`로 사용합니다.
   - Identity Platform으로 업그레이드할 필요는 **없습니다** (Custom Token은 기본 Firebase Auth로 동작).
3. **Android 앱 등록과 SHA-1 등록**: 프로젝트 설정 > 내 앱 > Android 앱(`com.teambasket.app`) 추가 후 **디지털 지문 추가**
   - 등록하면 Android 전용 `appId`(`1:680680923499:android:...`)가 발급됩니다. 현재 `lib/firebase_options.dart`의 `android.appId`는 웹 값을 복사한 **임시 값**이므로, 발급된 값으로 바꾸거나 `flutterfire configure`로 다시 생성하세요. 그대로 두면 Android에서 구글 로그인이 실패할 수 있습니다.
   ```powershell
   keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android
   ```
   릴리스 키로 서명할 때는 릴리스 키의 SHA-1도 추가합니다.
4. **Authentication > 설정 > 승인된 도메인**: Flutter 웹 배포 도메인을 추가합니다 (`localhost`는 기본 포함).

## 4. 카카오 디벨로퍼스 (developers.kakao.com)

> 콘솔 메뉴 이름은 개편에 따라 조금 다를 수 있습니다.

1. 애플리케이션을 추가하고 **앱 키 > REST API 키**를 확인합니다 (`KAKAO_REST_API_KEY`).
2. **플랫폼 > Web**: 사이트 도메인에 `http://localhost:5000`과 웹 운영 도메인을 등록합니다.
3. **카카오 로그인**: 활성화하고 **Redirect URI**에 2장의 주소를 모두 등록합니다.
4. **동의항목**: 닉네임, 프로필 사진을 설정합니다 (이메일은 사용하지 않으므로 비즈 앱 전환 불필요).
5. **보안 > Client Secret**: 코드를 생성하고 활성화 상태를 **사용함**으로 설정합니다 (`KAKAO_CLIENT_SECRET`).

## 5. 네이버 개발자센터 (developers.naver.com)

1. **Application > 애플리케이션 등록**: 사용 API로 **네이버 로그인**을 선택합니다.
   - 제공 정보: 별명, 프로필 사진
   - 환경 **PC 웹**: 서비스 URL에 웹 주소를 넣고 **Callback URL**에 2장의 주소를 모두 등록합니다.
2. **Client ID** (`NAVER_CLIENT_ID`), **Client Secret** (`NAVER_CLIENT_SECRET`)을 확인합니다.
3. 등록 직후에는 **개발 중** 상태라 **멤버관리 > 테스트 ID**에 등록한 계정만 로그인할 수 있습니다.
   팀원 전체가 쓰려면 **검수 요청**으로 서비스 적용 상태로 바꿔야 합니다.

## 6. Cloud Functions 배포

```powershell
npm install -g firebase-tools
firebase login

cd functions
npm install
npm test                      # 단위 테스트 (카카오/네이버 응답 처리, redirect 허용 목록)

copy .env.example .env        # KAKAO_REST_API_KEY, NAVER_CLIENT_ID, ALLOWED_REDIRECT_URIS 입력
firebase functions:secrets:set KAKAO_CLIENT_SECRET
firebase functions:secrets:set NAVER_CLIENT_SECRET

cd ..
firebase deploy --only functions
```

- `firebase.json`에는 **functions만** 들어 있어 Firestore 보안 규칙이나 Hosting은 배포되지 않습니다.
- **Custom Token 서명 권한**: 첫 로그인에서 `iam.serviceAccounts.signBlob` 권한 오류가 나면, 함수 실행 서비스 계정에 *서비스 계정 토큰 생성자* 역할을 부여합니다.
  ```powershell
  # PROJECT_NUMBER: Firebase 프로젝트 설정 > 프로젝트 번호
  gcloud iam service-accounts add-iam-policy-binding PROJECT_NUMBER-compute@developer.gserviceaccount.com `
    --member="serviceAccount:PROJECT_NUMBER-compute@developer.gserviceaccount.com" `
    --role="roles/iam.serviceAccountTokenCreator" --project icf-inchangfriend
  ```
  Google Cloud 콘솔의 IAM 화면에서 같은 역할을 부여해도 됩니다. *IAM Service Account Credentials API*가 꺼져 있으면 함께 사용 설정합니다.

## 7. 앱 실행

```powershell
copy config\auth.example.json config\auth.json   # 값 입력

# Web (redirect URI와 포트를 맞추기 위해 5000 고정)
flutter run -d chrome --web-port 5000 --dart-define-from-file=config/auth.json

# Android
flutter run -d android --dart-define-from-file=config/auth.json
flutter build apk --release --dart-define-from-file=config/auth.json
```

### 키 설정 전 화면만 확인하기 (개발용)

`SKIP_AUTH=true`를 주면 로그인 게이트를 건너뛰고 바로 홈으로 진입합니다. 계정 카드·로그아웃은 표시되지 않습니다.
**debug/profile 빌드에서만 동작**하며 release 빌드에서는 무시됩니다.

```powershell
flutter run -d chrome --dart-define=SKIP_AUTH=true
flutter build apk --debug --dart-define=SKIP_AUTH=true
```

## 8. 문제 해결

| 증상 | 원인 / 조치 |
|---|---|
| 카카오 `KOE006` | Redirect URI 미등록 또는 불일치 → 카카오 콘솔 등록값 확인 |
| 네이버 "redirect uri mismatch" | Callback URL 불일치 → 네이버 콘솔 등록값 확인 |
| "허용되지 않은 redirectUri" | `functions/.env`의 `ALLOWED_REDIRECT_URIS`에 주소 추가 후 재배포 |
| "카카오 토큰 발급 실패 (invalid_client)" | REST API 키 / Client Secret 불일치 또는 Client Secret 비활성 |
| 네이버 로그인 후 "토큰 발급 실패" | 개발 중 상태에서 테스트 ID 미등록 계정 사용 |
| "로그인 처리 중 서버 오류" | `firebase functions:log`에서 원인 확인 (대부분 signBlob 권한) |
| Android에서 로그인 후 앱으로 안 돌아옴 | `OAUTH_NATIVE_REDIRECT_URI` 값, `oauthRedirect` 배포 여부, 매니페스트 스킴(`teambasket`) 확인 |
| Android 구글 로그인 실패 | SHA-1 미등록 또는 `GOOGLE_SERVER_CLIENT_ID`가 웹 클라이언트 ID가 아님 |

## 9. 알려진 제약 / 다음 단계

- **Firestore 보안 규칙은 바꾸지 않았습니다.** 로그인은 현재 Flutter 앱의 진입 게이트일 뿐이고, 데이터를 실제로 보호하려면 `request.auth` 기반 규칙이 필요합니다. 규칙을 바꾸면 로그인 기능이 없는 기존 HTML 웹 앱이 동작하지 않으므로 함께 계획해야 합니다.
- 팀원 가입 승인(`users/{uid}.status`)은 별도 작업입니다.
- 카카오는 Android에서도 브라우저 로그인 창을 사용합니다 (카카오톡 앱 간편 로그인 미사용).
- 같은 사람이 구글·카카오·네이버로 각각 로그인하면 **서로 다른 계정(uid)**으로 취급됩니다.
