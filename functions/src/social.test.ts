import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  buildAppCallbackUrl,
  fetchKakaoProfile,
  fetchNaverProfile,
  firebaseUidFor,
  parseAllowList,
  parseSignInRequest,
  SocialAuthError,
  type FetchFn,
  type SignInRequest,
} from "./social.js";

const ALLOWED = ["https://example.com/auth.html", "https://fn.example.com/oauthRedirect"];
const CREDS = { clientId: "client-id", clientSecret: "client-secret" };

interface RecordedCall {
  url: string;
  init?: RequestInit;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/** URL 순서대로 응답을 돌려주는 가짜 fetch. */
function fakeFetch(responses: Response[], calls: RecordedCall[] = []): FetchFn {
  let index = 0;
  return async (url, init) => {
    calls.push({ url, init });
    const response = responses[index++];
    if (!response) throw new Error(`unexpected fetch: ${url}`);
    return response;
  };
}

function request(provider: "kakao" | "naver"): SignInRequest {
  return { provider, code: "auth-code", state: "state-123", redirectUri: ALLOWED[0] };
}

describe("parseAllowList", () => {
  it("splits, trims, and drops empty entries", () => {
    assert.deepEqual(parseAllowList(" a , b,, c "), ["a", "b", "c"]);
    assert.deepEqual(parseAllowList(""), []);
  });
});

describe("parseSignInRequest", () => {
  it("accepts a valid request", () => {
    const parsed = parseSignInRequest(
      { provider: "naver", code: "c", state: "s", redirectUri: ALLOWED[1] },
      ALLOWED,
    );
    assert.deepEqual(parsed, { provider: "naver", code: "c", state: "s", redirectUri: ALLOWED[1] });
  });

  it("rejects unknown providers and missing fields", () => {
    assert.throws(
      () => parseSignInRequest({ provider: "google", code: "c", state: "s", redirectUri: ALLOWED[0] }, ALLOWED),
      (e: unknown) => e instanceof SocialAuthError && e.code === "invalid-argument",
    );
    assert.throws(
      () => parseSignInRequest({ provider: "kakao", state: "s", redirectUri: ALLOWED[0] }, ALLOWED),
      (e: unknown) => e instanceof SocialAuthError && e.code === "invalid-argument",
    );
    assert.throws(
      () => parseSignInRequest(null, ALLOWED),
      (e: unknown) => e instanceof SocialAuthError && e.code === "invalid-argument",
    );
  });

  it("rejects redirect URIs outside the allow list", () => {
    assert.throws(
      () =>
        parseSignInRequest(
          { provider: "kakao", code: "c", state: "s", redirectUri: "https://evil.example/auth.html" },
          ALLOWED,
        ),
      (e: unknown) => e instanceof SocialAuthError && e.code === "permission-denied",
    );
  });
});

describe("fetchKakaoProfile", () => {
  it("exchanges the code with client secret and maps the profile", async () => {
    const calls: RecordedCall[] = [];
    const profile = await fetchKakaoProfile(
      request("kakao"),
      CREDS,
      fakeFetch(
        [
          json({ access_token: "kakao-access" }),
          json({
            id: 1234567890,
            kakao_account: {
              profile: { nickname: " 민수 ", profile_image_url: "https://k.kakaocdn.net/p.jpg" },
            },
          }),
        ],
        calls,
      ),
    );

    assert.deepEqual(profile, {
      provider: "kakao",
      id: "1234567890",
      displayName: "민수",
      photoUrl: "https://k.kakaocdn.net/p.jpg",
    });
    assert.equal(firebaseUidFor(profile), "kakao:1234567890");

    assert.equal(calls[0].url, "https://kauth.kakao.com/oauth/token");
    const body = new URLSearchParams(String(calls[0].init?.body));
    assert.equal(body.get("grant_type"), "authorization_code");
    assert.equal(body.get("client_id"), "client-id");
    assert.equal(body.get("client_secret"), "client-secret");
    assert.equal(body.get("redirect_uri"), ALLOWED[0]);
    assert.equal(body.get("code"), "auth-code");

    assert.equal(calls[1].url, "https://kapi.kakao.com/v2/user/me?secure_resource=true");
    assert.deepEqual(calls[1].init?.headers, { Authorization: "Bearer kakao-access" });
    assert.ok(calls[1].init?.signal instanceof AbortSignal);
  });

  it("drops non-https profile images and falls back to legacy properties", async () => {
    const profile = await fetchKakaoProfile(
      request("kakao"),
      CREDS,
      fakeFetch([
        json({ access_token: "t" }),
        json({ id: 42, properties: { nickname: "옛닉", profile_image: "http://insecure/p.jpg" } }),
      ]),
    );
    assert.equal(profile.displayName, "옛닉");
    assert.equal(profile.photoUrl, undefined);
  });

  it("reports token exchange errors as unauthenticated", async () => {
    await assert.rejects(
      fetchKakaoProfile(
        request("kakao"),
        CREDS,
        fakeFetch([json({ error: "invalid_grant", error_description: "authorization code not found" }, 400)]),
      ),
      (e: unknown) =>
        e instanceof SocialAuthError && e.code === "unauthenticated" && e.message.includes("invalid_grant"),
    );
  });

  it("reports network failures as unavailable", async () => {
    await assert.rejects(
      fetchKakaoProfile(request("kakao"), CREDS, async () => {
        throw new Error("ECONNRESET");
      }),
      (e: unknown) => e instanceof SocialAuthError && e.code === "unavailable",
    );
  });
});

describe("fetchNaverProfile", () => {
  it("exchanges the code with state and maps the profile", async () => {
    const calls: RecordedCall[] = [];
    const profile = await fetchNaverProfile(
      request("naver"),
      CREDS,
      fakeFetch(
        [
          json({ access_token: "naver-access" }),
          json({
            resultcode: "00",
            message: "success",
            response: { id: "abc-XYZ", nickname: "농구왕", profile_image: "https://phinf.pstatic.net/p.png" },
          }),
        ],
        calls,
      ),
    );

    assert.deepEqual(profile, {
      provider: "naver",
      id: "abc-XYZ",
      displayName: "농구왕",
      photoUrl: "https://phinf.pstatic.net/p.png",
    });
    assert.equal(firebaseUidFor(profile), "naver:abc-XYZ");

    assert.equal(calls[0].url, "https://nid.naver.com/oauth2.0/token");
    const body = new URLSearchParams(String(calls[0].init?.body));
    assert.equal(body.get("client_secret"), "client-secret");
    assert.equal(body.get("state"), "state-123");
    assert.equal(calls[1].url, "https://openapi.naver.com/v1/nid/me");
  });

  it("treats HTTP 200 error bodies from the token endpoint as failures", async () => {
    await assert.rejects(
      fetchNaverProfile(
        request("naver"),
        CREDS,
        fakeFetch([json({ error: "invalid_request", error_description: "no valid data in session" })]),
      ),
      (e: unknown) =>
        e instanceof SocialAuthError && e.code === "unauthenticated" && e.message.includes("invalid_request"),
    );
  });

  it("rejects profile responses without resultcode 00", async () => {
    await assert.rejects(
      fetchNaverProfile(
        request("naver"),
        CREDS,
        fakeFetch([json({ access_token: "t" }), json({ resultcode: "024", message: "Authentication failed" }, 401)]),
      ),
      (e: unknown) => e instanceof SocialAuthError && e.message.includes("Authentication failed"),
    );
  });
});

describe("buildAppCallbackUrl", () => {
  it("forwards only known OAuth keys to the app scheme", () => {
    const url = buildAppCallbackUrl("teambasket", {
      code: "a b&c",
      state: "s1",
      evil: "x",
      error: ["array-is-ignored"],
    });
    assert.equal(url, "teambasket://oauth?code=a+b%26c&state=s1");
  });

  it("forwards provider errors so the app can show them", () => {
    assert.equal(
      buildAppCallbackUrl("teambasket", { error: "access_denied", error_description: "User denied" }),
      "teambasket://oauth?error=access_denied&error_description=User+denied",
    );
  });

  it("rejects invalid schemes", () => {
    assert.throws(() => buildAppCallbackUrl("javascript:alert(1)//", {}));
    assert.throws(() => buildAppCallbackUrl("Icf_App", {}));
  });
});
