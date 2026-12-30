import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  checkTeamNameFor,
  deleteTeamFor,
  parseDeleteTeamRequest,
  teamNameKey,
  TeamRequestError,
  type TeamStore,
} from "./team.js";

/** 호출을 기록하는 가짜 저장소. */
function fakeStore(
  team: { ownerUid?: unknown; inviteCode?: unknown } | null,
  options: { codeTeamId?: string | null; failFiles?: boolean } = {},
): TeamStore & { calls: string[] } {
  const calls: string[] = [];
  return {
    calls,
    async getTeam(teamId) {
      calls.push(`getTeam:${teamId}`);
      return team;
    },
    async getInviteCodeTeamId(code) {
      calls.push(`getCode:${code}`);
      return options.codeTeamId === undefined ? "t1" : options.codeTeamId;
    },
    async deleteInviteCode(code) {
      calls.push(`deleteCode:${code}`);
    },
    async deleteTeamTree(teamId) {
      calls.push(`deleteTree:${teamId}`);
    },
    async deleteTeamFiles(teamId) {
      calls.push(`deleteFiles:${teamId}`);
      if (options.failFiles) throw new Error("storage down");
    },
  };
}

function assertTeamError(code: string) {
  return (e: unknown) => e instanceof TeamRequestError && e.code === code;
}

describe("parseDeleteTeamRequest", () => {
  it("accepts a Firestore auto id", () => {
    assert.equal(parseDeleteTeamRequest({ teamId: "AbC123xyz_-" }), "AbC123xyz_-");
  });

  it("rejects missing, empty, and path-like ids", () => {
    for (const data of [null, {}, { teamId: "" }, { teamId: 3 }, { teamId: "a/b" }, { teamId: ".." }]) {
      assert.throws(() => parseDeleteTeamRequest(data), assertTeamError("invalid-argument"));
    }
  });
});

describe("checkTeamNameFor", () => {
  const names = ["icf", "가".repeat(30)];
  const exists = async (nameKey: string) => names.includes(nameKey);

  it("returns only whether the trimmed name exists", async () => {
    assert.deepEqual(await checkTeamNameFor(exists, "me", { name: " ICF " }), { taken: true });
    assert.deepEqual(await checkTeamNameFor(exists, "me", { name: "한강" }), { taken: false });
    assert.deepEqual(await checkTeamNameFor(exists, "me", { name: "가".repeat(30) }), { taken: true });
  });

  it("ignores case and spaces when comparing", async () => {
    for (const name of ["ICF", "icf", "Icf", "I C F", "i\u3000cf"]) {
      assert.deepEqual(await checkTeamNameFor(exists, "me", { name }), { taken: true }, name);
    }
    assert.deepEqual(await checkTeamNameFor(exists, "me", { name: "ICF2" }), { taken: false });
    // 앱의 TeamNames.keyOf 테스트와 같은 예시입니다.
    assert.equal(teamNameKey(" 한강  Ballers FC "), "한강ballersfc");
  });

  it("rejects signed-out callers and invalid names without a lookup", async () => {
    const never = async () => assert.fail("must not query");
    await assert.rejects(
      checkTeamNameFor(never, undefined, { name: "ICF" }),
      assertTeamError("unauthenticated"),
    );
    for (const data of [null, {}, { name: "  " }, { name: 3 }, { name: "가".repeat(31) }]) {
      await assert.rejects(checkTeamNameFor(never, "me", data), assertTeamError("invalid-argument"));
    }
  });
});

describe("deleteTeamFor", () => {
  it("deletes the invite code, the team tree, then the files for the owner", async () => {
    const store = fakeStore({ ownerUid: "owner", inviteCode: "ABCD2345" });
    const result = await deleteTeamFor(store, "owner", "t1");

    assert.deepEqual(result, { filesDeleted: true });
    assert.deepEqual(store.calls, [
      "getTeam:t1",
      "getCode:ABCD2345",
      "deleteCode:ABCD2345",
      "deleteTree:t1",
      "deleteFiles:t1",
    ]);
  });

  it("rejects callers that are not signed in or not the owner", async () => {
    const store = fakeStore({ ownerUid: "owner", inviteCode: "ABCD2345" });
    await assert.rejects(deleteTeamFor(store, undefined, "t1"), assertTeamError("unauthenticated"));
    await assert.rejects(deleteTeamFor(store, "member", "t1"), assertTeamError("permission-denied"));
    assert.ok(!store.calls.some((c) => c.startsWith("delete")));
  });

  it("reports a missing team", async () => {
    await assert.rejects(deleteTeamFor(fakeStore(null), "owner", "t1"), assertTeamError("not-found"));
  });

  it("keeps an invite code that now points to another team", async () => {
    const store = fakeStore({ ownerUid: "owner", inviteCode: "ABCD2345" }, { codeTeamId: "other" });
    await deleteTeamFor(store, "owner", "t1");
    assert.ok(!store.calls.includes("deleteCode:ABCD2345"));
    assert.ok(store.calls.includes("deleteTree:t1"));
  });

  it("still succeeds when only the Storage cleanup fails", async () => {
    const errors: unknown[] = [];
    const store = fakeStore({ ownerUid: "owner", inviteCode: "" }, { failFiles: true });
    const result = await deleteTeamFor(store, "owner", "t1", (e) => errors.push(e));

    assert.deepEqual(result, { filesDeleted: false });
    assert.equal(errors.length, 1);
    assert.ok(store.calls.includes("deleteTree:t1"));
  });
});
