/**
 * 카카오·네이버 OAuth 인가 코드 → 사용자 프로필 조회 로직.
 *
 * Firebase SDK에 의존하지 않는 순수 모듈이라 fetch를 주입해 단위 테스트할 수 있습니다.
 */

export type SocialProviderId = "kakao" | "naver";

export const SOCIAL_PROVIDERS: readonly SocialProviderId[] = ["kakao", "naver"];

export interface SignInRequest {
  provider: SocialProviderId;
  code: string;
  state: string;
  redirectUri: string;
}

export interface ProviderCredentials {
  clientId: string;
  clientSecret: string;
}

export interface SocialProfile {
  provider: SocialProviderId;
  /** 제공자가 발급한 회원 고유 ID */
  id: string;
  displayName?: string;
  photoUrl?: string;
}

export type FetchFn = (input: string, init?: RequestInit) => Promise<Response>;

/** 카카오/네이버 API 응답 대기 상한 (ms). 지연 시 함수가 오래 매달리지 않도록 합니다. */
const UPSTREAM_TIMEOUT_MS = 10_000;

/** HttpsError 코드와 1:1 대응하는 오류 (index.ts에서 변환). */
export type SocialAuthErrorCode =
  | "invalid-argument"
  | "permission-denied"
  | "unauthenticated"
  | "failed-precondition"
  | "unavailable";

export class SocialAuthError extends Error {
  constructor(
    readonly code: SocialAuthErrorCode,
    message: string,
  ) {
    super(message);
    this.name = "SocialAuthError";
  }
}

const MAX_FIELD_LENGTH = 2048;

function requireString(value: unknown, field: string): string {
  if (typeof value !== "string" || value.length === 0) {
    throw new SocialAuthError("invalid-argument", `${field} 값이 필요합니다.`);
  }
  if (value.length > MAX_FIELD_LENGTH) {
    throw new SocialAuthError("invalid-argument", `${field} 값이 너무 깁니다.`);
  }
  return value;
}

/** 쉼표로 구분된 redirect_uri 허용 목록을 파싱합니다. */
export function parseAllowList(raw: string): string[] {
  return raw
    .split(",")
    .map((uri) => uri.trim())
    .filter((uri) => uri.length > 0);
}

/** callable 요청 데이터를 검증합니다. redirectUri는 허용 목록과 정확히 일치해야 합니다. */
export function parseSignInRequest(
  data: unknown,
  allowedRedirectUris: readonly string[],
): SignInRequest {
  if (typeof data !== "object" || data === null) {
    throw new SocialAuthError("invalid-argument", "요청 형식이 올바르지 않습니다.");
  }
  const body = data as Record<string, unknown>;

  const provider = requireString(body.provider, "provider");
  if (!SOCIAL_PROVIDERS.includes(provider as SocialProviderId)) {
    throw new SocialAuthError("invalid-argument", `지원하지 않는 제공자입니다: ${provider}`);
  }

  const redirectUri = requireString(body.redirectUri, "redirectUri");
  if (!allowedRedirectUris.includes(redirectUri)) {
    throw new SocialAuthError(
      "permission-denied",
      `허용되지 않은 redirectUri 입니다: ${redirectUri}`,
    );
  }

  return {
    provider: provider as SocialProviderId,
    code: requireString(body.code, "code"),
    state: requireString(body.state, "state"),
    redirectUri,
  };
}

async function readJson(response: Response): Promise<Record<string, unknown>> {
  try {
    const json = (await response.json()) as unknown;
    return typeof json === "object" && json !== null ? (json as Record<string, unknown>) : {};
  } catch {
    return {};
  }
}

async function postForm(
  fetchFn: FetchFn,
  url: string,
  params: Record<string, string>,
): Promise<{ response: Response; json: Record<string, unknown> }> {
  let response: Response;
  try {
    response = await fetchFn(url, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded;charset=utf-8" },
      body: new URLSearchParams(params).toString(),
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
  } catch (e) {
    throw new SocialAuthError("unavailable", `로그인 서버에 연결하지 못했습니다: ${String(e)}`);
  }
  return { response, json: await readJson(response) };
}

async function getWithBearer(
  fetchFn: FetchFn,
  url: string,
  accessToken: string,
): Promise<{ response: Response; json: Record<string, unknown> }> {
  let response: Response;
  try {
    response = await fetchFn(url, {
      method: "GET",
      headers: { Authorization: `Bearer ${accessToken}` },
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
  } catch (e) {
    throw new SocialAuthError("unavailable", `프로필 서버에 연결하지 못했습니다: ${String(e)}`);
  }
  return { response, json: await readJson(response) };
}

function optionalText(value: unknown): string | undefined {
  if (typeof value !== "string") return undefined;
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : undefined;
}

/** Firebase Auth photoURL은 유효한 URL이어야 하므로 https만 허용합니다. */
function optionalHttpsUrl(value: unknown): string | undefined {
  const text = optionalText(value);
  if (!text) return undefined;
  try {
    return new URL(text).protocol === "https:" ? text : undefined;
  } catch {
    return undefined;
  }
}

function describeOAuthError(json: Record<string, unknown>, status: number): string {
  const error = optionalText(json.error) ?? `HTTP ${status}`;
  const description = optionalText(json.error_description);
  return description ? `${error}: ${description}` : error;
}

/**
 * 카카오: 인가 코드 → 액세스 토큰 → 사용자 정보.
 * https://developers.kakao.com/docs/latest/ko/kakaologin/rest-api
 */
export async function fetchKakaoProfile(
  request: SignInRequest,
  credentials: ProviderCredentials,
  fetchFn: FetchFn = fetch,
): Promise<SocialProfile> {
  const token = await postForm(fetchFn, "https://kauth.kakao.com/oauth/token", {
    grant_type: "authorization_code",
    client_id: credentials.clientId,
    client_secret: credentials.clientSecret,
    redirect_uri: request.redirectUri,
    code: request.code,
  });
  const accessToken = optionalText(token.json.access_token);
  if (!token.response.ok || !accessToken) {
    throw new SocialAuthError(
      "unauthenticated",
      `카카오 토큰 발급 실패 (${describeOAuthError(token.json, token.response.status)})`,
    );
  }

  // secure_resource=true: 프로필 이미지 URL을 https로 받습니다 (기본값은 http라 photoUrl이 누락됨).
  const me = await getWithBearer(
    fetchFn,
    "https://kapi.kakao.com/v2/user/me?secure_resource=true",
    accessToken,
  );
  const id = me.json.id;
  if (!me.response.ok || (typeof id !== "number" && typeof id !== "string")) {
    throw new SocialAuthError(
      "unauthenticated",
      `카카오 사용자 정보 조회 실패 (HTTP ${me.response.status})`,
    );
  }

  const account = (me.json.kakao_account ?? {}) as Record<string, unknown>;
  const profile = (account.profile ?? {}) as Record<string, unknown>;
  const properties = (me.json.properties ?? {}) as Record<string, unknown>;

  return {
    provider: "kakao",
    id: String(id),
    displayName: optionalText(profile.nickname) ?? optionalText(properties.nickname),
    photoUrl:
      optionalHttpsUrl(profile.profile_image_url) ?? optionalHttpsUrl(properties.profile_image),
  };
}

/**
 * 네이버: 인가 코드 → 액세스 토큰 → 회원 프로필.
 * https://developers.naver.com/docs/login/devguide/devguide.md
 */
export async function fetchNaverProfile(
  request: SignInRequest,
  credentials: ProviderCredentials,
  fetchFn: FetchFn = fetch,
): Promise<SocialProfile> {
  // 네이버는 오류도 HTTP 200 + { error } 로 응답하므로 access_token 존재 여부로 판단합니다.
  const token = await postForm(fetchFn, "https://nid.naver.com/oauth2.0/token", {
    grant_type: "authorization_code",
    client_id: credentials.clientId,
    client_secret: credentials.clientSecret,
    code: request.code,
    state: request.state,
  });
  const accessToken = optionalText(token.json.access_token);
  if (!token.response.ok || !accessToken) {
    throw new SocialAuthError(
      "unauthenticated",
      `네이버 토큰 발급 실패 (${describeOAuthError(token.json, token.response.status)})`,
    );
  }

  const me = await getWithBearer(fetchFn, "https://openapi.naver.com/v1/nid/me", accessToken);
  const response = (me.json.response ?? {}) as Record<string, unknown>;
  const id = optionalText(response.id);
  if (!me.response.ok || me.json.resultcode !== "00" || !id) {
    throw new SocialAuthError(
      "unauthenticated",
      `네이버 프로필 조회 실패 (${optionalText(me.json.message) ?? `HTTP ${me.response.status}`})`,
    );
  }

  return {
    provider: "naver",
    id,
    displayName: optionalText(response.nickname) ?? optionalText(response.name),
    photoUrl: optionalHttpsUrl(response.profile_image),
  };
}

/** Firebase uid: 제공자 접두어로 구글 계정 uid와 충돌하지 않게 합니다 (앱의 provider 판별에도 사용). */
export function firebaseUidFor(profile: SocialProfile): string {
  return `${profile.provider}:${profile.id}`;
}

/**
 * Android 중계용: 제공자가 돌려준 쿼리(code, state, error...)를 앱 커스텀 스킴 URL로 옮깁니다.
 * 알려진 키만 옮겨 임의 파라미터 주입을 막습니다.
 */
export function buildAppCallbackUrl(scheme: string, query: Record<string, unknown>): string {
  if (!/^[a-z][a-z0-9+.-]*$/.test(scheme)) {
    throw new Error(`잘못된 콜백 스킴입니다: ${scheme}`);
  }
  const params = new URLSearchParams();
  for (const key of ["code", "state", "error", "error_description"]) {
    const value = query[key];
    if (typeof value === "string" && value.length > 0 && value.length <= MAX_FIELD_LENGTH) {
      params.set(key, value);
    }
  }
  return `${scheme}://oauth?${params.toString()}`;
}
