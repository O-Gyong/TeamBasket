import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  assignIds,
  buildDownloadUrl,
  buildItemDoc,
  dataUrlFileName,
  parseDataUrl,
  parseStorageUrl,
  planMedia,
  stableId,
} from './transform.js';

const OLD = 'https://firebasestorage.googleapis.com/v0/b/icf-inchangfriend.firebasestorage.app/o/image%2F1700000000000_123.jpg?alt=media&token=abc';

describe('parseStorageUrl', () => {
  it('parses firebasestorage.app and appspot.com buckets and decodes the path', () => {
    assert.deepEqual(parseStorageUrl(OLD), { bucket: 'icf-inchangfriend.firebasestorage.app', path: 'image/1700000000000_123.jpg' });
    assert.deepEqual(
      parseStorageUrl('https://firebasestorage.googleapis.com/v0/b/x.appspot.com/o/image%2Fa%20b.png?alt=media'),
      { bucket: 'x.appspot.com', path: 'image/a b.png' },
    );
  });
  it('returns null for anything else', () => {
    assert.equal(parseStorageUrl('https://youtu.be/abc'), null);
    assert.equal(parseStorageUrl(''), null);
    assert.equal(parseStorageUrl(undefined), null);
  });
});

describe('buildDownloadUrl', () => {
  it('matches the client SDK format and encodes the path', () => {
    assert.equal(
      buildDownloadUrl('teambasket-3e077.firebasestorage.app', 'teams/t1/image/a b.jpg', 'tok'),
      'https://firebasestorage.googleapis.com/v0/b/teambasket-3e077.firebasestorage.app/o/teams%2Ft1%2Fimage%2Fa%20b.jpg?alt=media&token=tok',
    );
  });
});

describe('parseDataUrl / dataUrlFileName', () => {
  it('decodes base64 and names the file by content hash', () => {
    const png = Buffer.from([0x89, 0x50, 0x4e, 0x47]);
    const parsed = parseDataUrl(`data:image/png;base64,${png.toString('base64')}`);
    assert.equal(parsed.mime, 'image/png');
    assert.deepEqual([...parsed.bytes], [...png]);
    const name = dataUrlFileName(parsed.mime, parsed.bytes);
    assert.match(name, /^migrated_[0-9a-f]{20}\.png$/);
    assert.equal(dataUrlFileName(parsed.mime, parsed.bytes), name);
  });
  it('rejects non-data URLs and empty payloads', () => {
    assert.equal(parseDataUrl('https://x/y.png'), null);
    assert.equal(parseDataUrl('data:image/png;base64,'), null);
  });
});

describe('planMedia', () => {
  it('copies storage files into the team folder, keeps external urls, uploads dataUrls, drops the rest', () => {
    const plans = planMedia(
      [
        { type: 'image', url: OLD, name: 'a.jpg', previewUrl: 'blob:x' },
        { type: 'video', url: 'https://youtu.be/abc', name: 'clip' },
        { type: 'image', dataUrl: 'data:image/jpeg;base64,/9j/4AAQ', name: 'b.jpg' },
        { type: 'image', dataUrl: 'blob:http://x/1', name: 'junk' },
        null,
        'bad',
      ],
      't1',
    );
    assert.deepEqual(plans.map((p) => p.kind), ['storage', 'external', 'dataUrl', 'dropped']);
    assert.equal(plans[0].dest, 'teams/t1/image/1700000000000_123.jpg');
    assert.equal(plans[0].source.bucket, 'icf-inchangfriend.firebasestorage.app');
    assert.equal(plans[1].url, 'https://youtu.be/abc');
    assert.match(plans[2].dest, /^teams\/t1\/image\/migrated_[0-9a-f]{20}\.jpg$/);
  });
  it('defaults type to image and tolerates a missing media list', () => {
    assert.equal(planMedia([{ url: 'https://ex.com/a' }], 't1')[0].type, 'image');
    assert.deepEqual(planMedia(undefined, 't1'), []);
  });
});

describe('assignIds', () => {
  it('keeps legacy ids, generates for empty, duplicate, or slash ids, and skips non-objects', () => {
    let n = 0;
    const out = assignIds(
      [{ id: 'r_1' }, { id: '' }, { id: 'r_1' }, { id: 'a/b' }, { id: 7 }, null],
      () => `gen${++n}`,
    );
    assert.deepEqual(
      out.map(({ index, id, generated }) => [index, id, generated]),
      [[0, 'r_1', false], [1, 'gen1', true], [2, 'gen2', true], [3, 'gen3', true], [4, '7', false]],
    );
  });
});

describe('stableId', () => {
  it('is deterministic, key-order independent, and differs by collection, index, or content', () => {
    const a = stableId('roster', 1, { name: 'x', media: [{ url: 'u' }] });
    assert.match(a, /^m_[0-9a-f]{20}$/);
    assert.equal(stableId('roster', 1, { media: [{ url: 'u' }], name: 'x' }), a);
    assert.notEqual(stableId('rules', 1, { name: 'x', media: [{ url: 'u' }] }), a);
    assert.notEqual(stableId('roster', 2, { name: 'x', media: [{ url: 'u' }] }), a);
    assert.notEqual(stableId('roster', 1, { name: 'y', media: [{ url: 'u' }] }), a);
  });
});

describe('buildItemDoc', () => {
  it('copies item fields, replaces media, sets meta, and keeps an existing createdAt', () => {
    const now = { seconds: 1 };
    const doc = buildItemDoc({
      item: { id: 'old', opponent: 'A', media: [{ dataUrl: 'x' }], createdBy: 'someone', extra: undefined },
      id: 'new',
      index: 3,
      media: [{ type: 'image', url: 'https://u', name: 'n' }],
      ownerUid: 'owner',
      now,
      existingCreatedAt: { seconds: 0 },
    });
    assert.deepEqual(doc, {
      opponent: 'A',
      media: [{ type: 'image', url: 'https://u', name: 'n' }],
      id: 'new',
      sortOrder: 3,
      createdBy: 'owner',
      createdAt: { seconds: 0 },
      updatedBy: 'owner',
      updatedAt: now,
    });
  });
  it('uses now as createdAt for a new document and leaves media untouched when not given', () => {
    const doc = buildItemDoc({ item: { title: 't' }, id: 'x', index: 0, ownerUid: 'o', now: 'NOW' });
    assert.equal(doc.createdAt, 'NOW');
    assert.equal('media' in doc, false);
  });
});
