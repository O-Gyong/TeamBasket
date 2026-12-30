// firestore.rules 테스트: 앱이 실제로 쓰는 배치·트랜잭션 모양 그대로 허용·거부를 확인합니다.
// 근거: docs/team-data-design.md 6장(권한), 7장(플로우).
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection,
  collectionGroup,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  increment,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import { CODE, TEAM, createEnv, itemData, memberData, requestData, seedTeam } from './helpers.js';

let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

before(async () => {
  env = await createEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await seedTeam(env);
});

/** createTeam 배치(7.2)와 같은 모양으로 팀을 만듭니다. */
function createTeamBatch(db, uid, { teamId = 'new1', code = 'NEWC2345', owner = uid, role = 'owner' } = {}) {
  return writeBatch(db)
    .set(doc(db, `teams/${teamId}`), {
      name: '새 팀',
      nameKey: '새팀',
      ownerUid: owner,
      inviteCode: code,
      logoUrl: null,
      memberCount: 1,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    })
    .set(doc(db, `teams/${teamId}/members/${uid}`), { ...memberData(uid, role, teamId), joinedAt: serverTimestamp() })
    .set(doc(db, `inviteCodes/${code}`), { teamId, teamName: '새 팀', createdAt: serverTimestamp() })
    .set(doc(db, `users/${uid}`), { currentTeamId: teamId, updatedAt: serverTimestamp() }, { merge: true });
}

describe('users', () => {
  it('reads and writes only my own user document', async () => {
    await assertSucceeds(setDoc(doc(as('carol'), 'users/carol'), { displayName: 'carol' }));
    await assertSucceeds(getDoc(doc(as('carol'), 'users/carol')));
    await assertFails(getDoc(doc(as('dave'), 'users/carol')));
    await assertFails(setDoc(doc(as('dave'), 'users/carol'), { displayName: 'x' }));
    await assertFails(getDoc(doc(anon(), 'users/carol')));
  });
});

describe('team creation (7.2)', () => {
  it('creates a team, owner membership, and invite code in one batch', async () => {
    await assertSucceeds(createTeamBatch(as('carol'), 'carol').commit());
  });

  it('cannot create a team owned by someone else', async () => {
    await assertFails(createTeamBatch(as('carol'), 'carol', { owner: 'dave' }).commit());
  });

  it('cannot join an existing team as owner', async () => {
    const db = as('carol');
    await assertFails(setDoc(doc(db, `teams/${TEAM}/members/carol`), memberData('carol', 'owner')));
  });

  it('rejects an invalid invite code or a too long team name', async () => {
    await assertFails(createTeamBatch(as('carol'), 'carol', { code: 'bad' }).commit());
    const db = as('carol');
    await assertFails(
      setDoc(doc(db, 'teams/new2'), {
        name: '가'.repeat(61),
        ownerUid: 'carol',
        inviteCode: 'NEWC2345',
        memberCount: 1,
      }),
    );
  });

  it('seeds default items right after creating the team', async () => {
    const db = as('carol');
    await createTeamBatch(db, 'carol').commit();
    await assertSucceeds(setDoc(doc(db, 'teams/new1/skills/k1'), itemData('k1', 'carol')));
  });
});

describe('reading team data', () => {
  it('members read the team, members, and items', async () => {
    const db = as('alice');
    await assertSucceeds(getDoc(doc(db, `teams/${TEAM}`)));
    await assertSucceeds(getDocs(collection(db, `teams/${TEAM}/members`)));
    await assertSucceeds(getDocs(collection(db, `teams/${TEAM}/rules`)));
  });

  it('outsiders read nothing of the team', async () => {
    const db = as('carol');
    await assertFails(getDoc(doc(db, `teams/${TEAM}`)));
    await assertFails(getDocs(collection(db, `teams/${TEAM}/members`)));
    await assertFails(getDoc(doc(db, `teams/${TEAM}/rules/a1`)));
    await assertFails(getDoc(doc(anon(), `teams/${TEAM}`)));
  });

  it('my teams come from a collection group query filtered by my uid', async () => {
    await assertSucceeds(getDocs(query(collectionGroup(as('alice'), 'members'), where('uid', '==', 'alice'))));
    await assertFails(getDocs(collectionGroup(as('alice'), 'members')));
    await assertFails(getDocs(query(collectionGroup(as('carol'), 'members'), where('uid', '==', 'alice'))));
  });
});

describe('invite codes (4.5)', () => {
  it('signed-in users look up one code but cannot list codes', async () => {
    await assertSucceeds(getDoc(doc(as('carol'), `inviteCodes/${CODE}`)));
    await assertFails(getDocs(collection(as('carol'), 'inviteCodes')));
    await assertFails(getDoc(doc(anon(), `inviteCodes/${CODE}`)));
  });

  it('staff regenerate the code in one transaction; members cannot', async () => {
    const regenerate = (db) =>
      writeBatch(db)
        .delete(doc(db, `inviteCodes/${CODE}`))
        .set(doc(db, 'inviteCodes/NEWC2345'), { teamId: TEAM, teamName: '강변', createdAt: serverTimestamp() })
        .update(doc(db, `teams/${TEAM}`), { inviteCode: 'NEWC2345', updatedAt: serverTimestamp() })
        .commit();
    await assertFails(regenerate(as('alice')));
    await assertSucceeds(regenerate(as('manager')));
  });

  it('outsiders cannot point a code at someone else’s team', async () => {
    await assertFails(setDoc(doc(as('carol'), 'inviteCodes/HACK2345'), { teamId: TEAM, teamName: '강변' }));
  });
});

describe('join requests (7.3, 7.4)', () => {
  const req = (uid) => `teams/${TEAM}/joinRequests/${uid}`;

  it('an outsider sends a pending request for themselves only', async () => {
    await assertSucceeds(setDoc(doc(as('carol'), req('carol')), requestData('carol')));
    await assertFails(setDoc(doc(as('carol'), req('dave')), requestData('dave')));
    await assertFails(setDoc(doc(as('dave'), req('dave')), requestData('dave', 'rejected')));
    await assertFails(setDoc(doc(as('alice'), req('alice')), requestData('alice')));
  });

  it('the requester sees their own requests via collection group', async () => {
    await setDoc(doc(as('carol'), req('carol')), requestData('carol'));
    await assertSucceeds(getDocs(query(collectionGroup(as('carol'), 'joinRequests'), where('uid', '==', 'carol'))));
    await assertSucceeds(getDoc(doc(as('carol'), req('carol'))));
    await assertFails(getDoc(doc(as('dave'), req('carol'))));
  });

  it('staff list pending requests; members cannot', async () => {
    const pending = (db) => query(collection(db, `teams/${TEAM}/joinRequests`), where('status', '==', 'pending'));
    await assertSucceeds(getDocs(pending(as('manager'))));
    await assertFails(getDocs(pending(as('alice'))));
  });

  it('staff accept in one transaction; members cannot', async () => {
    await setDoc(doc(as('carol'), req('carol')), requestData('carol'));
    const accept = (db) =>
      runTransaction(db, async (tx) => {
        const request = await tx.get(doc(db, req('carol')));
        await tx.get(doc(db, `teams/${TEAM}/members/carol`));
        tx.delete(request.ref)
          .set(doc(db, `teams/${TEAM}/members/carol`), { ...memberData('carol', 'member'), joinedAt: serverTimestamp() })
          .update(doc(db, `teams/${TEAM}`), { memberCount: increment(1), updatedAt: serverTimestamp() });
      });
    await assertFails(accept(as('alice')));
    await assertSucceeds(accept(as('owner')));
  });

  it('staff cannot add a member without a request or as manager', async () => {
    await assertFails(setDoc(doc(as('owner'), `teams/${TEAM}/members/dave`), memberData('dave', 'member')));
    await setDoc(doc(as('carol'), req('carol')), requestData('carol'));
    await assertFails(setDoc(doc(as('owner'), `teams/${TEAM}/members/carol`), memberData('carol', 'manager')));
  });

  it('staff reject; the requester can re-request only after rejection', async () => {
    await setDoc(doc(as('carol'), req('carol')), requestData('carol'));
    await assertFails(setDoc(doc(as('carol'), req('carol')), requestData('carol')));
    await assertFails(
      updateDoc(doc(as('alice'), req('carol')), { status: 'rejected', decidedBy: 'alice' }),
    );
    await assertSucceeds(
      updateDoc(doc(as('manager'), req('carol')), {
        status: 'rejected',
        decidedAt: serverTimestamp(),
        decidedBy: 'manager',
      }),
    );
    await assertSucceeds(setDoc(doc(as('carol'), req('carol')), requestData('carol')));
  });

  it('the requester cancels their own request', async () => {
    await setDoc(doc(as('carol'), req('carol')), requestData('carol'));
    await assertFails(deleteDoc(doc(as('dave'), req('carol'))));
    await assertSucceeds(deleteDoc(doc(as('carol'), req('carol'))));
  });
});

describe('team management (7.5 – 7.8)', () => {
  const team = `teams/${TEAM}`;
  const member = (uid) => `teams/${TEAM}/members/${uid}`;
  const removeBatch = (db, uid) =>
    writeBatch(db)
      .delete(doc(db, member(uid)))
      .update(doc(db, team), { memberCount: increment(-1), updatedAt: serverTimestamp() })
      .commit();

  it('staff rename the team and its invite code copy; members cannot', async () => {
    const rename = (db) =>
      writeBatch(db)
        .update(doc(db, team), { name: '한강 농구회', nameKey: '한강농구회', updatedAt: serverTimestamp() })
        .update(doc(db, `inviteCodes/${CODE}`), { teamName: '한강 농구회' })
        .commit();
    await assertFails(rename(as('alice')));
    await assertSucceeds(rename(as('manager')));
  });

  it('a member leaves: own membership removed and count down by one', async () => {
    await assertSucceeds(removeBatch(as('alice'), 'alice'));
  });

  it('leaving cannot change anything else on the team', async () => {
    const db = as('alice');
    await assertFails(
      writeBatch(db)
        .delete(doc(db, member('alice')))
        .update(doc(db, team), { memberCount: increment(-1), name: '탈취' })
        .commit(),
    );
    await assertFails(
      writeBatch(db)
        .delete(doc(db, member('alice')))
        .update(doc(db, team), { memberCount: increment(-2) })
        .commit(),
    );
  });

  it('the owner cannot leave without transferring first', async () => {
    await assertFails(removeBatch(as('owner'), 'owner'));
  });

  it('kick: staff remove members, only the owner removes managers', async () => {
    await assertFails(removeBatch(as('alice'), 'bob'));
    await assertFails(removeBatch(as('manager'), 'owner'));
    await assertSucceeds(removeBatch(as('manager'), 'bob'));
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), member('manager2')), memberData('manager2', 'manager')),
    );
    await assertFails(removeBatch(as('manager'), 'manager2'));
    await assertSucceeds(removeBatch(as('owner'), 'manager2'));
  });

  it('members cannot change their own role', async () => {
    await assertFails(updateDoc(doc(as('alice'), member('alice')), { role: 'owner' }));
    await assertSucceeds(updateDoc(doc(as('alice'), member('alice')), { displayName: '앨리스' }));
  });

  it('the owner transfers ownership; a manager cannot take it', async () => {
    const transfer = (db, from, to) =>
      writeBatch(db)
        .update(doc(db, member(from)), { role: 'member' })
        .update(doc(db, member(to)), { role: 'owner' })
        .update(doc(db, team), { ownerUid: to, updatedAt: serverTimestamp() })
        .commit();
    await assertFails(transfer(as('manager'), 'owner', 'manager'));
    await assertFails(updateDoc(doc(as('manager'), team), { ownerUid: 'manager' }));
    await assertSucceeds(transfer(as('owner'), 'owner', 'alice'));
  });

  it('nobody deletes the team document directly (Cloud Function only)', async () => {
    await assertFails(deleteDoc(doc(as('owner'), team)));
  });
});

describe('team data items (7.9)', () => {
  const item = (id) => `teams/${TEAM}/rules/${id}`;

  it('members create items as themselves', async () => {
    await assertSucceeds(setDoc(doc(as('alice'), item('n1')), itemData('n1', 'alice')));
    await assertFails(setDoc(doc(as('alice'), item('n2')), itemData('n2', 'bob')));
    await assertFails(setDoc(doc(as('alice'), item('n3')), itemData('other-id', 'alice')));
    await assertFails(setDoc(doc(as('carol'), item('n4')), itemData('n4', 'carol')));
  });

  it('members edit any item but keep its author', async () => {
    const db = as('alice');
    await assertSucceeds(
      setDoc(doc(db, item('b1')), { id: 'b1', title: '수정', updatedBy: 'alice' }, { merge: true }),
    );
    await assertFails(setDoc(doc(db, item('b1')), { id: 'b1', createdBy: 'alice', updatedBy: 'alice' }, { merge: true }));
    await assertFails(setDoc(doc(db, item('b1')), { id: 'b1', updatedBy: 'bob' }, { merge: true }));
  });

  it('members delete only their own items; staff delete any', async () => {
    await assertSucceeds(deleteDoc(doc(as('alice'), item('a1'))));
    await assertFails(deleteDoc(doc(as('alice'), item('b1'))));
    await assertSucceeds(deleteDoc(doc(as('manager'), item('b1'))));
  });

  it('items without an author are deleted only by staff', async () => {
    await assertFails(deleteDoc(doc(as('alice'), item('x1'))));
    await assertSucceeds(deleteDoc(doc(as('owner'), item('x1'))));
  });

  it('the item wildcard cannot be used to write members or join requests', async () => {
    const db = as('alice');
    await assertFails(
      setDoc(doc(db, `teams/${TEAM}/members/zed`), { ...itemData('zed', 'alice'), uid: 'zed', teamId: TEAM, role: 'owner' }),
    );
    await assertFails(deleteDoc(doc(db, `teams/${TEAM}/members/bob`)));
    await assertFails(setDoc(doc(db, `teams/${TEAM}/other/o1`), itemData('o1', 'alice')));
  });
});

describe('paths outside the schema', () => {
  it('nobody can read or write the old icf-data collection', async () => {
    await assertFails(setDoc(doc(anon(), 'icf-data/roster'), { items: [] }));
    await assertFails(setDoc(doc(as('alice'), 'icf-data/roster'), { items: [] }));
    await assertFails(getDoc(doc(as('alice'), 'icf-data/roster')));
  });
});
