#!/usr/bin/env node
// 옛 ICF 프로젝트(icf-inchangfriend)의 icf-data → 팀바스켓(teambasket-3e077) teams/{teamId} 한 번 복사 (#26).
// 옛 프로젝트는 읽기만 합니다. 여러 번 실행해도 결과가 같습니다. 설계: docs/team-data-design.md 11장.
//
// 사용법:
//   node migrate.js --team <teamId> [--dry-run] [--skip-media]
//     [--source-project icf-inchangfriend] [--target-project teambasket-3e077]
//     [--source-key keys/icf.json] [--target-key keys/teambasket.json]
//     [--target-bucket <bucket>]
//   키 파일을 주지 않으면 Application Default Credentials를 씁니다
//   (`gcloud auth application-default login`, 두 프로젝트 모두 권한이 있는 계정).
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { applicationDefault, cert, initializeApp } from 'firebase-admin/app';
import { FieldValue, Timestamp, getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { DATA_KEYS, assignIds, buildDownloadUrl, buildItemDoc, planMedia, stableId } from './lib/transform.js';

function parseArgs(argv) {
  const opts = {
    team: '',
    dryRun: false,
    skipMedia: false,
    sourceProject: 'icf-inchangfriend',
    targetProject: 'teambasket-3e077',
    sourceKey: '',
    targetKey: '',
    targetBucket: '',
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    const next = () => {
      const v = argv[++i];
      if (v === undefined) throw new Error(`${a} 뒤에 값이 필요합니다.`);
      return v;
    };
    switch (a) {
      case '--team': opts.team = next(); break;
      case '--dry-run': opts.dryRun = true; break;
      case '--skip-media': opts.skipMedia = true; break;
      case '--source-project': opts.sourceProject = next(); break;
      case '--target-project': opts.targetProject = next(); break;
      case '--source-key': opts.sourceKey = next(); break;
      case '--target-key': opts.targetKey = next(); break;
      case '--target-bucket': opts.targetBucket = next(); break;
      case '-h': case '--help': opts.help = true; break;
      default: throw new Error(`알 수 없는 옵션: ${a}`);
    }
  }
  if (!opts.targetBucket) opts.targetBucket = `${opts.targetProject}.firebasestorage.app`;
  return opts;
}

function credential(keyPath) {
  if (!keyPath) return applicationDefault();
  return cert(JSON.parse(readFileSync(keyPath, 'utf8')));
}

/** 새 버킷에 파일이 이미 있으면 그 토큰을 쓰고, 없으면 올린 뒤 토큰을 붙입니다. 반환: 다운로드 URL. */
async function ensureFile(bucket, dest, loadBytes, contentType, stats, dryRun) {
  const file = bucket.file(dest);
  const [exists] = await file.exists();
  if (exists) {
    const [meta] = await file.getMetadata();
    let token = (meta.metadata?.firebaseStorageDownloadTokens || '').split(',')[0];
    if (!token) {
      token = randomUUID();
      if (!dryRun) await file.setMetadata({ metadata: { firebaseStorageDownloadTokens: token } });
    }
    stats.reused++;
    return buildDownloadUrl(bucket.name, dest, token);
  }
  const token = randomUUID();
  if (!dryRun) {
    const bytes = await loadBytes();
    await file.save(bytes, {
      resumable: false,
      metadata: { contentType, metadata: { firebaseStorageDownloadTokens: token } },
    });
  }
  stats.copied++;
  return buildDownloadUrl(bucket.name, dest, token);
}

async function materializeMedia(plans, { sourceStorage, targetBucket, stats, dryRun, skipMedia }) {
  const out = [];
  for (const p of plans) {
    if (p.kind === 'external') {
      out.push({ type: p.type, url: p.url, name: p.name });
    } else if (p.kind === 'dropped') {
      stats.dropped++;
      console.log(`    - 미디어 버림 (url·dataUrl 없음): ${p.name || '(이름 없음)'}`);
    } else if (skipMedia) {
      stats.skipped++;
    } else if (p.kind === 'storage') {
      const src = sourceStorage.bucket(p.source.bucket).file(p.source.path);
      const [srcExists] = await src.exists();
      if (!srcExists) {
        stats.missing++;
        console.log(`    - 옛 파일 없음, 버림: ${p.source.bucket}/${p.source.path}`);
        continue;
      }
      const url = await ensureFile(
        targetBucket,
        p.dest,
        async () => (await src.download())[0],
        (await src.getMetadata())[0].contentType || 'application/octet-stream',
        stats,
        dryRun,
      );
      out.push({ type: p.type, url, name: p.name });
    } else if (p.kind === 'dataUrl') {
      const url = await ensureFile(targetBucket, p.dest, async () => p.bytes, p.mime, stats, dryRun);
      out.push({ type: p.type, url, name: p.name || p.dest.split('/').pop() });
    }
  }
  return out;
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help || !opts.team) {
    console.log(readFileSync(new URL(import.meta.url), 'utf8').split('\n').slice(1, 11).map((l) => l.replace(/^\/\/ ?/, '')).join('\n'));
    process.exit(opts.help ? 0 : 1);
  }
  const teamId = opts.team;
  console.log(`${opts.dryRun ? '[DRY RUN] ' : ''}${opts.sourceProject}/icf-data → ${opts.targetProject}/teams/${teamId}`);

  const sourceApp = initializeApp({ credential: credential(opts.sourceKey), projectId: opts.sourceProject }, 'source');
  const targetApp = initializeApp(
    { credential: credential(opts.targetKey), projectId: opts.targetProject, storageBucket: opts.targetBucket },
    'target',
  );
  const sourceDb = getFirestore(sourceApp);
  const targetDb = getFirestore(targetApp);
  const sourceStorage = getStorage(sourceApp);
  const targetBucket = getStorage(targetApp).bucket();

  const teamSnap = await targetDb.doc(`teams/${teamId}`).get();
  if (!teamSnap.exists) throw new Error(`새 프로젝트에 teams/${teamId} 문서가 없습니다. 앱에서 ICF 팀을 먼저 만드세요.`);
  const ownerUid = teamSnap.get('ownerUid');
  if (typeof ownerUid !== 'string' || !ownerUid) throw new Error(`teams/${teamId}.ownerUid가 비어 있습니다.`);
  console.log(`팀 "${teamSnap.get('name')}" (팀장 ${ownerUid})`);

  const now = Timestamp.now();
  const stats = { items: 0, generated: 0, created: 0, updated: 0, copied: 0, reused: 0, skipped: 0, dropped: 0, missing: 0 };

  for (const key of DATA_KEYS) {
    const srcDoc = await sourceDb.doc(`icf-data/${key}`).get();
    const items = srcDoc.exists ? srcDoc.get('items') : undefined;
    if (!Array.isArray(items)) {
      console.log(`\n[${key}] 옛 문서 없음 또는 items 아님 → 건너뜀`);
      continue;
    }
    const colRef = targetDb.collection(`teams/${teamId}/${key}`);
    const existing = new Map((await colRef.get()).docs.map((d) => [d.id, d.get('createdAt')]));
    const assigned = assignIds(items, (index, item) => stableId(key, index, item));
    console.log(`\n[${key}] 옛 항목 ${assigned.length}개, 새 컬렉션 기존 문서 ${existing.size}개`);

    let batch = targetDb.batch();
    let pending = 0;
    for (const { index, id, generated, item } of assigned) {
      if (generated) {
        stats.generated++;
        console.log(`  - id 새로 부여: 옛 id=${JSON.stringify(item.id ?? null)} → ${id}`);
      }
      const media = 'media' in item
        ? await materializeMedia(planMedia(item.media, teamId), { sourceStorage, targetBucket, stats, dryRun: opts.dryRun, skipMedia: opts.skipMedia })
        : undefined;
      const existingCreatedAt = existing.get(id);
      const doc = buildItemDoc({ item, id, index, media, ownerUid, now, existingCreatedAt });
      doc.updatedAt = FieldValue.serverTimestamp();
      if (existingCreatedAt) stats.updated++; else stats.created++;
      stats.items++;
      if (!opts.dryRun) {
        batch.set(colRef.doc(id), doc);
        if (++pending >= 400) {
          await batch.commit();
          batch = targetDb.batch();
          pending = 0;
        }
      }
    }
    if (pending > 0) await batch.commit();
  }

  console.log('\n완료:', stats);
  console.log('새 컬렉션에만 있는 문서는 지우지 않았습니다 (설계 11장 3번).');
}

main().catch((err) => {
  console.error('\n실패:', err.message || err);
  process.exit(1);
});
