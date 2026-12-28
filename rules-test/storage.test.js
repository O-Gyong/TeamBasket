// storage.rules 테스트: 팀 이미지 업로드·읽기·삭제, 팀 경로 밖 거부.
// 근거: docs/team-data-design.md 8장.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteObject, getBytes, ref, uploadBytes } from 'firebase/storage';
import { TEAM, createEnv, seedTeam } from './helpers.js';

let env;
const storageAs = (uid) => env.authenticatedContext(uid).storage();
const path = (name) => `teams/${TEAM}/image/${name}`;
const jpeg = { contentType: 'image/jpeg' };
const small = new Uint8Array(1024);

before(async () => {
  env = await createEnv();
});
after(async () => {
  await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
  await seedTeam(env);
});

describe('team images', () => {
  it('members upload small images to their team', async () => {
    await assertSucceeds(uploadBytes(ref(storageAs('alice'), path('1_1.jpg')), small, jpeg));
  });

  it('outsiders and signed-out users cannot upload', async () => {
    await assertFails(uploadBytes(ref(storageAs('carol'), path('1_2.jpg')), small, jpeg));
    await assertFails(uploadBytes(ref(env.unauthenticatedContext().storage(), path('1_3.jpg')), small, jpeg));
  });

  it('rejects non-images and files of 5MB or more', async () => {
    await assertFails(
      uploadBytes(ref(storageAs('alice'), path('1_4.pdf')), small, { contentType: 'application/pdf' }),
    );
    await assertFails(
      uploadBytes(ref(storageAs('alice'), path('1_5.jpg')), new Uint8Array(5 * 1024 * 1024), jpeg),
    );
  });

  it('uploads go only under the image folder', async () => {
    await assertFails(uploadBytes(ref(storageAs('alice'), `teams/${TEAM}/other/1_6.jpg`), small, jpeg));
  });

  it('nobody overwrites an existing image', async () => {
    await uploadBytes(ref(storageAs('alice'), path('1_7.jpg')), small, jpeg);
    await assertFails(uploadBytes(ref(storageAs('bob'), path('1_7.jpg')), small, jpeg));
  });

  it('members read team images; outsiders cannot', async () => {
    await uploadBytes(ref(storageAs('alice'), path('1_8.jpg')), small, jpeg);
    await assertSucceeds(getBytes(ref(storageAs('bob'), path('1_8.jpg'))));
    await assertFails(getBytes(ref(storageAs('carol'), path('1_8.jpg'))));
  });

  it('only staff delete images', async () => {
    await uploadBytes(ref(storageAs('alice'), path('1_9.jpg')), small, jpeg);
    await assertFails(deleteObject(ref(storageAs('alice'), path('1_9.jpg'))));
    await assertSucceeds(deleteObject(ref(storageAs('manager'), path('1_9.jpg'))));
  });
});

describe('paths outside teams/', () => {
  it('the old image/ root is closed to everyone', async () => {
    const anon = ref(env.unauthenticatedContext().storage(), 'image/1_1.jpg');
    await assertFails(uploadBytes(anon, small, jpeg));
    await assertFails(uploadBytes(ref(storageAs('alice'), 'image/1_1.jpg'), small, jpeg));
    await assertFails(getBytes(ref(storageAs('alice'), 'image/1_1.jpg')));
  });
});
