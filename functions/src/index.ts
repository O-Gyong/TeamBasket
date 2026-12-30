/**
 * 팀바스켓 Cloud Functions.
 *
 * - socialSignIn (callable): 카카오/네이버 인가 코드를 받아 서버에서 토큰 교환·프로필 조회 후
 *   Firebase Custom Token을 발급합니다. client secret은 Secret Manager에만 있습니다.
 * - oauthRedirect (HTTPS): Android용 중계. 카카오/네이버가 돌려준 code·state를
 *   `teambasket://oauth?...` 로 넘겨 앱(flutter_web_auth_2)으로 복귀시킵니다.
 * - deleteTeam (callable): 팀장이 요청하면 팀 문서·하위 컬렉션·초대 코드·Storage 파일을 지웁니다
 *   (`docs/team-data-design.md` 7.6). 클라이언트 재귀 삭제 대신 서버에서 처리합니다.
 * - checkTeamName (callable): 팀을 만들기 전에 같은 이름의 팀이 있는지 여부만 알려 줍니다 (7.2).
 */
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import { defineSecret, defineString } from "firebase-functions/params";
import { setGlobalOptions } from "firebase-functions/v2";
import { HttpsError, onCall, onRequest } from "firebase-functions/v2/https";

import {
  buildAppCallbackUrl,
  fetchKakaoProfile,
  fetchNaverProfile,
  firebaseUidFor,
  parseAllowList,
  parseSignInRequest,
  SocialAuthError,
  type SocialProfile,
} from "./social.js";
import {
  checkTeamNameFor,
  deleteTeamFor,
  parseDeleteTeamRequest,
  TeamRequestError,
  type TeamStore,
} from "./team.js";

setGlobalOptions({ region: "asia-northeast3", maxInstances: 5 });
initializeApp();

const KAKAO_REST_API_KEY = defineString("KAKAO_REST_API_KEY");
const NAVER_CLIENT_ID = defineString("NAVER_CLIENT_ID");
const ALLOWED_REDIRECT_URIS = defineString("ALLOWED_REDIRECT_URIS");
const APP_CALLBACK_SCHEME = defineString("APP_CALLBACK_SCHEME", { default: "teambasket" });
const KAKAO_CLIENT_SECRET = defineSecret("KAKAO_CLIENT_SECRET");
const NAVER_CLIENT_SECRET = defineSecret("NAVER_CLIENT_SECRET");

/** 기존 사용자면 표시 이름·사진을 갱신하고, 없으면 지정 uid로 생성합니다. */
async function upsertFirebaseUser(uid: string, profile: SocialProfile): Promise<void> {
  const auth = getAuth();
  const props: { displayName?: string; photoURL?: string } = {};
  if (profile.displayName) props.displayName = profile.displayName.slice(0, 100);
  if (profile.photoUrl) props.photoURL = profile.photoUrl;

  try {
    await auth.updateUser(uid, props);
  } catch (e) {
    if ((e as { code?: string }).code === "auth/user-not-found") {
      await auth.createUser({ uid, ...props });
      return;
    }
    throw e;
  }
}

export const socialSignIn = onCall(
  { secrets: [KAKAO_CLIENT_SECRET, NAVER_CLIENT_SECRET] },
  async (request) => {
    try {
      const signIn = parseSignInRequest(request.data, parseAllowList(ALLOWED_REDIRECT_URIS.value()));

      const profile =
        signIn.provider === "kakao"
          ? await fetchKakaoProfile(signIn, {
              clientId: KAKAO_REST_API_KEY.value(),
              clientSecret: KAKAO_CLIENT_SECRET.value(),
            })
          : await fetchNaverProfile(signIn, {
              clientId: NAVER_CLIENT_ID.value(),
              clientSecret: NAVER_CLIENT_SECRET.value(),
            });

      const uid = firebaseUidFor(profile);
      await upsertFirebaseUser(uid, profile);
      const token = await getAuth().createCustomToken(uid);

      logger.info("socialSignIn success", { provider: profile.provider, uid });
      return { token };
    } catch (e) {
      if (e instanceof SocialAuthError) {
        logger.warn("socialSignIn rejected", { code: e.code, message: e.message });
        throw new HttpsError(e.code, e.message);
      }
      logger.error("socialSignIn failed", e);
      throw new HttpsError("internal", "로그인 처리 중 서버 오류가 발생했습니다.");
    }
  },
);

export const oauthRedirect = onRequest((req, res) => {
  const target = buildAppCallbackUrl(
    APP_CALLBACK_SCHEME.value(),
    req.query as Record<string, unknown>,
  );
  const escaped = target.replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;");
  res
    .status(302)
    .set("Location", target)
    .set("Cache-Control", "no-store")
    .type("html")
    .send(
      `<!DOCTYPE html><meta charset="utf-8"><title>팀바스켓 로그인</title>` +
        `<p>앱으로 돌아가는 중입니다. 자동으로 이동하지 않으면 <a href="${escaped}">여기</a>를 눌러 주세요.</p>`,
    );
});

/** Admin SDK로 구현한 팀 저장소 (보안 규칙을 거치지 않으므로 호출자 검증은 deleteTeamFor가 합니다). */
function adminTeamStore(): TeamStore {
  const db = getFirestore();
  return {
    async getTeam(teamId) {
      const snap = await db.collection("teams").doc(teamId).get();
      return snap.exists ? (snap.data() ?? {}) : null;
    },
    async getInviteCodeTeamId(code) {
      const snap = await db.collection("inviteCodes").doc(code).get();
      const teamId = snap.get("teamId");
      return snap.exists && typeof teamId === "string" ? teamId : null;
    },
    async deleteInviteCode(code) {
      await db.collection("inviteCodes").doc(code).delete();
    },
    async deleteTeamTree(teamId) {
      await db.recursiveDelete(db.collection("teams").doc(teamId));
    },
    async deleteTeamFiles(teamId) {
      await getStorage().bucket().deleteFiles({ prefix: `teams/${teamId}/` });
    },
  };
}

export const checkTeamName = onCall(async (request) => {
  try {
    return await checkTeamNameFor(
      async (nameKey) => {
        // 문서 내용은 필요 없으므로 필드 없이 1건만 조회합니다.
        const found = await getFirestore()
          .collection("teams")
          .where("nameKey", "==", nameKey)
          .select()
          .limit(1)
          .get();
        return !found.empty;
      },
      request.auth?.uid,
      request.data,
    );
  } catch (e) {
    if (e instanceof TeamRequestError) {
      throw new HttpsError(e.code, e.message);
    }
    logger.error("checkTeamName failed", e);
    throw new HttpsError("internal", "팀 이름 확인 중 서버 오류가 발생했습니다.");
  }
});

export const deleteTeam = onCall({ timeoutSeconds: 300 }, async (request) => {
  try {
    const teamId = parseDeleteTeamRequest(request.data);
    const result = await deleteTeamFor(adminTeamStore(), request.auth?.uid, teamId, (e) =>
      logger.error("deleteTeam storage cleanup failed", { teamId, error: String(e) }),
    );
    logger.info("deleteTeam success", { teamId, uid: request.auth?.uid, ...result });
    return result;
  } catch (e) {
    if (e instanceof TeamRequestError) {
      logger.warn("deleteTeam rejected", { code: e.code, message: e.message });
      throw new HttpsError(e.code, e.message);
    }
    logger.error("deleteTeam failed", e);
    throw new HttpsError("internal", "팀 삭제 중 서버 오류가 발생했습니다.");
  }
});
