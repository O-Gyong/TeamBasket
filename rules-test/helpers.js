// 보안 규칙 테스트 공통 준비: 에뮬레이터 연결과 시드 데이터.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp } from 'firebase/firestore';

const root = fileURLToPath(new URL('..', import.meta.url));

export const PROJECT_ID = 'demo-teambasket';
export const TEAM = 't1';
export const CODE = 'OLDC2345';

/** firestore.rules·storage.rules를 읽어 에뮬레이터 테스트 환경을 만듭니다. */
export function createEnv() {
  return initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { rules: readFileSync(`${root}firestore.rules`, 'utf8') },
    storage: { rules: readFileSync(`${root}storage.rules`, 'utf8') },
  });
}

export function memberData(uid, role, teamId = TEAM) {
  return {
    uid,
    teamId,
    role,
    displayName: uid,
    photoUrl: null,
    playerId: null,
    joinedAt: Timestamp.now(),
  };
}

export function requestData(uid, status = 'pending', teamId = TEAM) {
  return {
    uid,
    teamId,
    teamName: '강변',
    displayName: `신입 ${uid}`,
    photoUrl: null,
    status,
    message: null,
    requestedAt: Timestamp.now(),
    decidedAt: null,
    decidedBy: null,
  };
}

export function itemData(id, createdBy, extra = {}) {
  return {
    id,
    title: `항목 ${id}`,
    desc: '',
    sortOrder: 0,
    createdBy,
    createdAt: Timestamp.now(),
    updatedBy: createdBy,
    updatedAt: Timestamp.now(),
    ...extra,
  };
}

/**
 * 규칙을 끄고 팀 t1('강변')을 만듭니다.
 * 멤버: owner(팀장), manager(운영진), alice·bob(팀원). memberCount 4.
 */
export async function seedTeam(env) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, `teams/${TEAM}`), {
      name: '강변',
      ownerUid: 'owner',
      inviteCode: CODE,
      logoUrl: null,
      memberCount: 4,
      createdAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    });
    await setDoc(doc(db, `inviteCodes/${CODE}`), { teamId: TEAM, teamName: '강변' });
    for (const [uid, role] of [
      ['owner', 'owner'],
      ['manager', 'manager'],
      ['alice', 'member'],
      ['bob', 'member'],
    ]) {
      await setDoc(doc(db, `teams/${TEAM}/members/${uid}`), memberData(uid, role));
    }
    await setDoc(doc(db, `teams/${TEAM}/rules/a1`), itemData('a1', 'alice'));
    await setDoc(doc(db, `teams/${TEAM}/rules/b1`), itemData('b1', 'bob'));
    // 작성자 정보가 없는 항목 (레거시 이전 데이터 등)
    const legacy = itemData('x1', 'nobody');
    delete legacy.createdBy;
    await setDoc(doc(db, `teams/${TEAM}/rules/x1`), legacy);
  });
}
