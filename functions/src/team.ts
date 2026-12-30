/**
 * 팀 삭제 로직 (`docs/team-data-design.md` 7.6).
 *
 * Firebase SDK에 의존하지 않는 순수 모듈입니다. 저장소 접근은 {@link TeamStore}로 주입해
 * 단위 테스트할 수 있고, 실제 Firestore·Storage 연결은 index.ts가 맡습니다.
 */

/** HttpsError 코드와 1:1 대응하는 오류 (index.ts에서 변환). */
export type TeamErrorCode =
  | "invalid-argument"
  | "unauthenticated"
  | "not-found"
  | "permission-denied";

export class TeamRequestError extends Error {
  constructor(
    readonly code: TeamErrorCode,
    message: string,
  ) {
    super(message);
    this.name = "TeamRequestError";
  }
}

/** Firestore 자동 ID는 20자입니다. 경로 조작을 막기 위해 길이·문자를 제한합니다. */
const TEAM_ID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

/** callable 요청 본문에서 teamId를 꺼내 검증합니다. */
export function parseDeleteTeamRequest(data: unknown): string {
  const teamId = (data as { teamId?: unknown } | null | undefined)?.teamId;
  if (typeof teamId !== "string" || !TEAM_ID_PATTERN.test(teamId)) {
    throw new TeamRequestError("invalid-argument", "올바른 팀 ID가 필요합니다.");
  }
  return teamId;
}

/** 앱의 팀 이름 최대 길이 (`TeamNames.maxLength`). */
const TEAM_NAME_MAX_LENGTH = 30;

/** callable 요청 본문에서 팀 이름을 꺼내 앞뒤 공백을 지우고 검증합니다. */
export function parseTeamNameRequest(data: unknown): string {
  const raw = (data as { name?: unknown } | null | undefined)?.name;
  const name = typeof raw === "string" ? raw.trim() : "";
  if (!name || [...name].length > TEAM_NAME_MAX_LENGTH) {
    throw new TeamRequestError("invalid-argument", "올바른 팀 이름이 필요합니다.");
  }
  return name;
}

/**
 * 같은 이름인지 비교할 때 쓰는 값(`teams.nameKey`): 공백을 모두 빼고 소문자로 바꿉니다.
 *
 * 앱의 `TeamNames.keyOf`(onboarding_usecases.dart)와 규칙이 같아야 합니다.
 */
export function teamNameKey(name: string): string {
  return name.replace(/\s+/g, "").toLowerCase();
}

/**
 * 같은 이름의 팀이 있는지 확인합니다 (7.2, 안내용).
 *
 * 대소문자와 공백은 구분하지 않습니다. 다른 팀의 정보가 새지 않도록 존재 여부만 돌려줍니다.
 */
export async function checkTeamNameFor(
  existsByNameKey: (nameKey: string) => Promise<boolean>,
  callerUid: string | undefined,
  data: unknown,
): Promise<{ taken: boolean }> {
  if (!callerUid) {
    throw new TeamRequestError("unauthenticated", "로그인이 필요합니다.");
  }
  return { taken: await existsByNameKey(teamNameKey(parseTeamNameRequest(data))) };
}

/** 팀 삭제에 필요한 저장소 작업. */
export interface TeamStore {
  /** `teams/{teamId}` 문서. 없으면 `null`. */
  getTeam(teamId: string): Promise<{ ownerUid?: unknown; inviteCode?: unknown } | null>;
  /** `inviteCodes/{code}`가 가리키는 팀 ID. 없으면 `null`. */
  getInviteCodeTeamId(code: string): Promise<string | null>;
  deleteInviteCode(code: string): Promise<void>;
  /** 팀 문서와 하위 컬렉션 전체(데이터 6종, members, joinRequests)를 지웁니다. */
  deleteTeamTree(teamId: string): Promise<void>;
  /** Storage `teams/{teamId}/` 아래 파일을 모두 지웁니다. */
  deleteTeamFiles(teamId: string): Promise<void>;
}

export interface DeleteTeamResult {
  /** Storage 파일 삭제까지 성공했는지. 실패해도 팀 데이터 삭제는 완료된 상태입니다. */
  filesDeleted: boolean;
}

/**
 * [callerUid]가 팀장인지 서버에서 확인한 뒤 팀을 지웁니다.
 *
 * 순서: 초대 코드 → 팀 문서·하위 컬렉션 → Storage 파일.
 * 초대 코드를 먼저 지워 삭제 중에 새 가입 요청이 들어오지 않게 합니다.
 */
export async function deleteTeamFor(
  store: TeamStore,
  callerUid: string | undefined,
  teamId: string,
  onFilesError: (error: unknown) => void = () => {},
): Promise<DeleteTeamResult> {
  if (!callerUid) {
    throw new TeamRequestError("unauthenticated", "로그인이 필요합니다.");
  }
  const team = await store.getTeam(teamId);
  if (!team) {
    throw new TeamRequestError("not-found", "팀을 찾을 수 없습니다.");
  }
  if (team.ownerUid !== callerUid) {
    throw new TeamRequestError("permission-denied", "팀장만 팀을 삭제할 수 있습니다.");
  }

  const code = typeof team.inviteCode === "string" ? team.inviteCode : "";
  if (code && (await store.getInviteCodeTeamId(code)) === teamId) {
    await store.deleteInviteCode(code);
  }
  await store.deleteTeamTree(teamId);

  try {
    await store.deleteTeamFiles(teamId);
    return { filesDeleted: true };
  } catch (e) {
    onFilesError(e);
    return { filesDeleted: false };
  }
}
