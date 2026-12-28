// 에뮬레이터 종단 테스트: 옛 프로젝트(demo-icf)에 icf-data와 이미지를 심고 migrate.js를 두 번 실행해
// 새 프로젝트(demo-teambasket)의 문서·파일·URL이 설계 11장대로 만들어지고, 두 번째 실행이 아무것도 바꾸지 않는지 확인합니다.
// 실행: npm run e2e (rules-test의 firebase-tools와 JDK 21 필요).
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { buildDownloadUrl } from './lib/transform.js';

const SRC = 'demo-icf';
const TGT = 'demo-teambasket';
const SRC_BUCKET = `${SRC}.firebasestorage.app`;
const TGT_BUCKET = `${TGT}.firebasestorage.app`;
const TEAM = 'icfTeam';

const srcApp = initializeApp({ projectId: SRC, storageBucket: SRC_BUCKET }, 'seed-src');
const tgtApp = initializeApp({ projectId: TGT, storageBucket: TGT_BUCKET }, 'seed-tgt');
const srcDb = getFirestore(srcApp);
const tgtDb = getFirestore(tgtApp);

// 1. 옛 프로젝트 시드
const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0, 0, 0, 0]);
await getStorage(srcApp).bucket().file('image/1700000000000_1.jpg').save(jpeg, { metadata: { contentType: 'image/jpeg' } });
const oldUrl = buildDownloadUrl(SRC_BUCKET, 'image/1700000000000_1.jpg', 'oldtoken');
const missingUrl = buildDownloadUrl(SRC_BUCKET, 'image/does_not_exist.jpg', 'x');
const png = Buffer.from([0x89, 0x50, 0x4e, 0x47, 1, 2, 3]);
await srcDb.doc('icf-data/roster').set({
  items: [
    { id: 'r_1', name: '홍길동', number: '7', position: 'G', media: [{ type: 'image', url: oldUrl, name: 'a.jpg', previewUrl: 'blob:x' }] },
    { id: '', name: '아이디없음', media: [{ type: 'image', dataUrl: `data:image/png;base64,${png.toString('base64')}`, name: '' }] },
    { id: 'r_1', name: '중복', media: [{ type: 'image', url: missingUrl, name: 'gone.jpg' }, { type: 'video', url: 'https://youtu.be/abc', name: 'clip' }] },
  ],
});
await srcDb.doc('icf-data/rules').set({ items: [{ id: 'k1', title: '규칙', desc: '옛 설명' }] });
await srcDb.doc('icf-data/lineups').set({ items: [{ id: 'q1', quarter: '1Q', players: '홍길동' }] });
// schedule/skills/tactics 문서는 없음 → 건너뛰어야 함

// 2. 새 프로젝트: 팀 + 기본 시드(k1은 옛 항목이 덮어써야 함) + 새 앱에서 만든 항목(남아야 함)
await tgtDb.doc(`teams/${TEAM}`).set({ name: 'ICF', ownerUid: 'owner1', inviteCode: 'ABCD2345', memberCount: 1 });
await tgtDb.doc(`teams/${TEAM}/rules/k1`).set({ id: 'k1', title: '시드', desc: '기본', sortOrder: 0, createdBy: 'owner1', createdAt: new Date(2020, 0, 1), updatedBy: 'owner1', updatedAt: new Date(2020, 0, 1) });
await tgtDb.doc(`teams/${TEAM}/rules/new1`).set({ id: 'new1', title: '새 앱에서 만든 규칙', desc: '', sortOrder: 5, createdBy: 'u2', updatedBy: 'u2' });

const run = (...extra) =>
  execFileSync(process.execPath, ['migrate.js', '--team', TEAM, '--source-project', SRC, '--target-project', TGT, '--target-bucket', TGT_BUCKET, ...extra], {
    encoding: 'utf8',
    env: process.env,
  });

// 3. dry run은 아무것도 쓰지 않음
const dry = run('--dry-run');
assert.match(dry, /DRY RUN/);
assert.equal((await tgtDb.collection(`teams/${TEAM}/roster`).get()).size, 0);
assert.equal((await getStorage(tgtApp).bucket().file(`teams/${TEAM}/image/1700000000000_1.jpg`).exists())[0], false);

// 4. 실제 실행
const out1 = run();
console.log(out1);
const roster = await tgtDb.collection(`teams/${TEAM}/roster`).orderBy('sortOrder').get();
assert.equal(roster.size, 3);
const [a, b, c] = roster.docs.map((d) => ({ docId: d.id, ...d.data() }));
assert.equal(a.docId, 'r_1');
assert.equal(a.id, 'r_1');
assert.equal(a.createdBy, 'owner1');
assert.equal(a.sortOrder, 0);
assert.equal(a.media.length, 1);
assert.equal(a.media[0].name, 'a.jpg');
assert.equal('previewUrl' in a.media[0], false);
assert.match(a.media[0].url, new RegExp(`^https://firebasestorage\\.googleapis\\.com/v0/b/${TGT_BUCKET}/o/teams%2F${TEAM}%2Fimage%2F1700000000000_1\\.jpg\\?alt=media&token=`));
const [copied] = await getStorage(tgtApp).bucket().file(`teams/${TEAM}/image/1700000000000_1.jpg`).download();
assert.deepEqual([...copied], [...jpeg]);
assert.notEqual(b.docId, '');
assert.equal(b.id, b.docId);
assert.match(b.media[0].url, /migrated_[0-9a-f]{20}\.png/);
assert.notEqual(c.docId, 'r_1');
assert.deepEqual(c.media, [{ type: 'video', url: 'https://youtu.be/abc', name: 'clip' }]); // 없는 옛 파일은 버림

const rules = await tgtDb.collection(`teams/${TEAM}/rules`).get();
assert.equal(rules.size, 2);
const k1 = rules.docs.find((d) => d.id === 'k1').data();
assert.equal(k1.desc, '옛 설명'); // 시드를 옛 항목이 덮어씀
assert.equal(k1.createdAt.toDate().getFullYear(), 2020); // createdAt 보존
assert.equal(rules.docs.find((d) => d.id === 'new1').get('title'), '새 앱에서 만든 규칙'); // 새 앱 데이터 보존
assert.equal((await tgtDb.doc(`teams/${TEAM}/lineups/q1`).get()).get('quarter'), '1Q');
assert.equal((await tgtDb.collection(`teams/${TEAM}/schedule`).get()).size, 0);

// 5. 두 번째 실행: 문서 수·URL·파일 그대로, 복사 0건·재사용 2건
const out2 = run();
assert.match(out2, /copied: 0/);
assert.match(out2, /reused: 2/);
const again = await tgtDb.collection(`teams/${TEAM}/roster`).orderBy('sortOrder').get();
assert.equal(again.size, 3);
assert.equal(again.docs[0].get('media')[0].url, a.media[0].url);
assert.equal(again.docs[1].id, b.docId); // 생성 ID가 결정적이라 중복 문서가 생기지 않음
assert.equal(again.docs[2].id, c.docId);
console.log('\ne2e OK');
