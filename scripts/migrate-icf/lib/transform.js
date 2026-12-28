// 이전 스크립트의 순수 변환 로직 (Firebase 의존 없음, node --test로 검증).
// 설계: docs/team-data-design.md 11장.
import { createHash } from 'node:crypto';

/** 옛 icf-data 문서 6개 = 새 teams 하위 컬렉션 6개 (이름 동일). */
export const DATA_KEYS = ['roster', 'schedule', 'skills', 'rules', 'tactics', 'lineups'];

/** 새 팀 경로 안에서 Storage 파일이 놓이는 폴더. */
export const imageFolder = (teamId) => `teams/${teamId}/image`;

const STORAGE_URL = /^https:\/\/firebasestorage\.googleapis\.com\/v0\/b\/([^/]+)\/o\/([^?]+)/;

/** Firebase Storage 다운로드 URL이면 `{ bucket, path }`, 아니면 `null`. */
export function parseStorageUrl(url) {
  if (typeof url !== 'string') return null;
  const m = STORAGE_URL.exec(url.trim());
  if (!m) return null;
  try {
    return { bucket: m[1], path: decodeURIComponent(m[2]) };
  } catch {
    return null;
  }
}

/** 클라이언트 SDK `getDownloadURL()`과 같은 형식의 URL. */
export function buildDownloadUrl(bucket, path, token) {
  return `https://firebasestorage.googleapis.com/v0/b/${bucket}/o/${encodeURIComponent(path)}?alt=media&token=${token}`;
}

const DATA_URL = /^data:([^;,]+)?(?:;charset=[^;,]+)?;base64,(.+)$/s;

/** `data:<mime>;base64,<...>` 문자열을 `{ mime, bytes }`로. 아니면 `null`. */
export function parseDataUrl(dataUrl) {
  if (typeof dataUrl !== 'string') return null;
  const m = DATA_URL.exec(dataUrl.trim());
  if (!m) return null;
  const bytes = Buffer.from(m[2].replace(/\s+/g, ''), 'base64');
  if (bytes.length === 0) return null;
  return { mime: m[1] || 'application/octet-stream', bytes };
}

const EXT_BY_MIME = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/gif': 'gif', 'image/webp': 'webp' };

/** base64 미디어는 이름이 없으므로 내용 해시로 파일명을 정해 여러 번 실행해도 같은 파일을 가리키게 합니다. */
export function dataUrlFileName(mime, bytes) {
  const hash = createHash('sha1').update(bytes).digest('hex').slice(0, 20);
  return `migrated_${hash}.${EXT_BY_MIME[mime] ?? 'bin'}`;
}

const baseName = (path) => path.split('/').pop() || path;

/**
 * 항목의 `media[]`를 처리 계획으로 바꿉니다. Firestore에는 `{ type, url, name }`만 남깁니다.
 * - Storage URL  → 새 버킷으로 복사 (`storage`)
 * - 그 밖의 URL  → 그대로 유지 (`external`, 예: 외부 링크)
 * - `dataUrl`만  → 새 버킷에 업로드 (`dataUrl`)
 * - 둘 다 없음   → 버림 (`dropped`)
 */
export function planMedia(rawMedia, teamId) {
  if (!Array.isArray(rawMedia)) return [];
  const plans = [];
  for (const entry of rawMedia) {
    if (!entry || typeof entry !== 'object') continue;
    const type = typeof entry.type === 'string' && entry.type.trim() ? entry.type.trim() : 'image';
    const name = typeof entry.name === 'string' ? entry.name : '';
    const url = typeof entry.url === 'string' ? entry.url.trim() : '';
    if (url) {
      const parsed = parseStorageUrl(url);
      if (parsed) {
        plans.push({ kind: 'storage', type, name, source: parsed, dest: `${imageFolder(teamId)}/${baseName(parsed.path)}` });
      } else {
        plans.push({ kind: 'external', type, name, url });
      }
      continue;
    }
    const data = parseDataUrl(entry.dataUrl);
    if (data) {
      plans.push({ kind: 'dataUrl', type, name, mime: data.mime, bytes: data.bytes, dest: `${imageFolder(teamId)}/${dataUrlFileName(data.mime, data.bytes)}` });
      continue;
    }
    plans.push({ kind: 'dropped', type, name });
  }
  return plans;
}

const DOC_ID = /^[^/]{1,1500}$/;

function stableJson(value) {
  if (Array.isArray(value)) return `[${value.map(stableJson).join(',')}]`;
  if (value && typeof value === 'object') {
    return `{${Object.keys(value).sort().map((k) => `${JSON.stringify(k)}:${stableJson(value[k])}`).join(',')}}`;
  }
  return JSON.stringify(value) ?? 'null';
}

/**
 * `id`가 없거나 중복인 옛 항목의 문서 ID. 컬렉션·순서·내용으로 정해지므로 다시 실행해도 같은 ID가 나와
 * 중복 문서가 생기지 않습니다 (옛 프로젝트는 아카이브라 내용이 바뀌지 않습니다).
 */
export function stableId(key, index, item) {
  return `m_${createHash('sha1').update(`${key}:${index}:${stableJson(item)}`).digest('hex').slice(0, 20)}`;
}

/**
 * 옛 항목 배열에 문서 ID를 배정합니다. `id`가 없거나 같은 컬렉션 안에서 중복이면 `newId(index, item)`로 새로 만듭니다.
 * 반환: `[{ index, id, generated, item }]`
 */
export function assignIds(items, newId) {
  if (!Array.isArray(items)) return [];
  const seen = new Set();
  const out = [];
  items.forEach((item, index) => {
    if (!item || typeof item !== 'object') return;
    const raw = typeof item.id === 'string' ? item.id.trim() : item.id != null ? String(item.id) : '';
    const usable = raw && DOC_ID.test(raw) && raw !== '.' && raw !== '..' && !seen.has(raw);
    const id = usable ? raw : newId(index, item);
    seen.add(id);
    out.push({ index, id, generated: !usable, item });
  });
  return out;
}

/** 옛 항목에서 Firestore 문서로 가져가지 않는 키. */
const SKIP_KEYS = new Set(['id', 'media', 'sortOrder', 'createdBy', 'createdAt', 'updatedBy', 'updatedAt']);

/**
 * 새 프로젝트에 쓸 문서 본문을 만듭니다 (`set(..., merge: false)`용).
 * `media`는 `planMedia` 결과를 실행해 얻은 `{ type, url, name }[]`를 넣습니다.
 */
export function buildItemDoc({ item, id, index, media, ownerUid, now, existingCreatedAt }) {
  const doc = {};
  for (const [key, value] of Object.entries(item)) {
    if (SKIP_KEYS.has(key) || value === undefined) continue;
    doc[key] = value;
  }
  if (media !== undefined) doc.media = media;
  doc.id = id;
  doc.sortOrder = index;
  doc.createdBy = ownerUid;
  doc.createdAt = existingCreatedAt ?? now;
  doc.updatedBy = ownerUid;
  doc.updatedAt = now;
  return doc;
}
