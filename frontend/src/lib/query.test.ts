// ---
// title: query.test
// description: 'QueryClient 정책 단위 테스트 — 재시도 규칙(횟수·상태), 세션 만료 감지(401 unauthorized·me 사용자→null), 계정 전환 때 다른 쿼리 리셋·이전 사용자 초안 삭제, 수동 갱신은 만료가 아님, 다시 로그인하면 플래그 내림'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 세션 만료·계정 전환 처리는 모든 화면의 캐시를 버리고 초안을 지우는 결정인데, 지금까지 세션 화면 렌더 테스트로만 덮여 분기(수동 갱신·다른 쿼리 키·오류 종류)가 비어 있었다(TASK-74 AC 1).
// [동작] 준비: createQueryClient + 쿼리 몇 개 → 실행: fetchQuery 성공·실패, setQueryData(수동) → 단언: me·만료 플래그·로그아웃 플래그·다른 쿼리 리셋·sessionStorage 초안.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 화면에서의 안내는 session-expiry.test.tsx·account-switch.test.tsx.
// [한계] 실제 포커스·주기 재조회 타이밍은 보지 않는다(fetchQuery 로 성공 이벤트를 직접 낸다).
// TASK-74: QueryClient 재시도·세션 만료 정책 단위
import { describe, expect, it } from "vitest";

import { ApiError } from "@/lib/api";
import { draftKeys, loadDraft, saveDraft } from "@/lib/drafts";
import { createQueryClient, LOGGED_OUT_KEY, queryKeys, SESSION_EXPIRED_KEY, shouldRetry } from "@/lib/query";

const user = (id: number) => ({ id, nickname: `u${id}` });

async function meFetched(client: ReturnType<typeof createQueryClient>, value: unknown) {
  await client.fetchQuery({ queryKey: queryKeys.me, queryFn: () => value, staleTime: 0 });
}

async function postsLoaded(client: ReturnType<typeof createQueryClient>) {
  await client.fetchQuery({ queryKey: queryKeys.post(1), queryFn: () => ({ id: 1 }) });
}

// == AC/DoD ==

describe("TASK-74#1 shouldRetry", () => {
  it("TASK-74#1 네트워크(0)·5xx 는 2번까지, 4xx·ApiError 아닌 오류는 재시도하지 않는다", () => {
    expect(shouldRetry(0, new ApiError(0, "network", "m"))).toBe(true);
    expect(shouldRetry(1, new ApiError(500, "x", "m"))).toBe(true);
    expect(shouldRetry(1, new ApiError(599, "x", "m"))).toBe(true);
    expect(shouldRetry(2, new ApiError(500, "x", "m"))).toBe(false);
    expect(shouldRetry(0, new ApiError(499, "x", "m"))).toBe(false);
    expect(shouldRetry(0, new ApiError(404, "x", "m"))).toBe(false);
    expect(shouldRetry(0, new Error("boom"))).toBe(false);
  });
});

describe("TASK-74#1 세션 만료 감지", () => {
  it("TASK-74#1 로그인 중 쿼리가 401 unauthorized 면 me=null, 만료 플래그, 다른 쿼리는 리셋된다", async () => {
    const client = createQueryClient();
    await meFetched(client, user(1));
    await postsLoaded(client);
    await client
      .fetchQuery({ queryKey: ["x"], queryFn: () => Promise.reject(new ApiError(401, "unauthorized", "m")), retry: false })
      .catch(() => undefined);
    expect(client.getQueryData(queryKeys.me)).toBeNull();
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBe(true);
    expect(client.getQueryData(queryKeys.post(1))).toBeUndefined();
  });

  it("TASK-74#1 익명이던 탭의 401 은 me 만 null 로 두고 만료 안내를 띄우지 않는다", async () => {
    const client = createQueryClient();
    await postsLoaded(client);
    await client
      .fetchQuery({ queryKey: ["x"], queryFn: () => Promise.reject(new ApiError(401, "unauthorized", "m")), retry: false })
      .catch(() => undefined);
    expect(client.getQueryData(queryKeys.me)).toBeNull();
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBeUndefined();
    expect(client.getQueryData(queryKeys.post(1))).toEqual({ id: 1 });
  });

  it("TASK-74#1 401 invalid_credentials·403·ApiError 아닌 오류는 세션과 무관하다(뮤테이션 포함)", async () => {
    const client = createQueryClient();
    await meFetched(client, user(1));
    for (const error of [new ApiError(401, "invalid_credentials", "m"), new ApiError(403, "forbidden", "m"), new Error("x")]) {
      await client.fetchQuery({ queryKey: ["e", String(error.message)], queryFn: () => Promise.reject(error), retry: false }).catch(() => undefined);
      await client.getMutationCache().build(client, { mutationFn: () => Promise.reject(error) }).execute(undefined).catch(() => undefined);
    }
    expect(client.getQueryData(queryKeys.me)).toEqual(user(1));
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBeUndefined();
  });

  it("TASK-74#1 뮤테이션의 401 unauthorized 도 만료로 처리한다", async () => {
    const client = createQueryClient();
    await meFetched(client, user(1));
    await client
      .getMutationCache()
      .build(client, { mutationFn: () => Promise.reject(new ApiError(401, "unauthorized", "m")) })
      .execute(undefined)
      .catch(() => undefined);
    expect(client.getQueryData(queryKeys.me)).toBeNull();
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBe(true);
  });

  it("TASK-74#1 me 재조회가 사용자 → null 이면 만료, 수동 갱신(setQueryData)으로 null 이 된 것은 만료가 아니다", async () => {
    const client = createQueryClient();
    await meFetched(client, user(1));
    client.setQueryData(queryKeys.me, null);
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBeUndefined();

    await meFetched(client, user(1));
    await postsLoaded(client);
    await meFetched(client, null);
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBe(true);
    expect(client.getQueryData(queryKeys.post(1))).toBeUndefined();
  });

  it("TASK-74#1 처음부터 익명(null → null)이면 만료가 아니다", async () => {
    const client = createQueryClient();
    await meFetched(client, null);
    await meFetched(client, null);
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBeUndefined();
  });

  it("TASK-74#1 다시 로그인하면(me 가 사용자) 만료·로그아웃 플래그를 내린다", async () => {
    const client = createQueryClient();
    client.setQueryData(SESSION_EXPIRED_KEY, true);
    client.setQueryData(LOGGED_OUT_KEY, true);
    await meFetched(client, user(1));
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBe(false);
    expect(client.getQueryData(LOGGED_OUT_KEY)).toBe(false);
  });

  it("TASK-74#1 me 가 아닌 쿼리의 성공은 me 추적에 영향이 없다", async () => {
    const client = createQueryClient();
    await meFetched(client, user(1));
    await client.fetchQuery({ queryKey: ["auth", "other"], queryFn: () => null });
    await client.fetchQuery({ queryKey: ["auth", "other2"], queryFn: () => user(2) });
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBeUndefined();
    expect(client.getQueryData(queryKeys.me)).toEqual(user(1));
  });
});

describe("TASK-74#1 계정 전환(같은 탭에서 A → B)", () => {
  it("TASK-74#1 재조회로 다른 사용자가 되면 A 의 초안을 지우고 다른 쿼리를 리셋한다(B 의 초안은 남긴다)", async () => {
    saveDraft(draftKeys.comment(1), 1, { content: "A" });
    saveDraft(draftKeys.comment(2), 2, { content: "B" });
    const client = createQueryClient();
    await meFetched(client, user(1));
    await postsLoaded(client);
    await meFetched(client, user(2));
    expect(loadDraft(draftKeys.comment(1), 1)).toBeNull();
    expect(loadDraft(draftKeys.comment(2), 2)).toEqual({ content: "B" });
    expect(client.getQueryData(queryKeys.post(1))).toBeUndefined();
    expect(client.getQueryData(SESSION_EXPIRED_KEY)).toBeUndefined();
  });

  it("TASK-74#1 사이에 null 이었어도 마지막 사용자와 다르면 전환이다", async () => {
    saveDraft(draftKeys.newPost, 1, { title: "A" });
    const client = createQueryClient();
    await meFetched(client, user(1));
    await meFetched(client, null);
    await meFetched(client, user(2));
    expect(loadDraft(draftKeys.newPost, 1)).toBeNull();
  });

  it("TASK-74#1 같은 사용자를 다시 받으면 초안·쿼리를 건드리지 않는다", async () => {
    saveDraft(draftKeys.newPost, 1, { title: "A" });
    const client = createQueryClient();
    await meFetched(client, user(1));
    await postsLoaded(client);
    await meFetched(client, user(1));
    expect(loadDraft(draftKeys.newPost, 1)).toEqual({ title: "A" });
    expect(client.getQueryData(queryKeys.post(1))).toEqual({ id: 1 });
  });

  it("TASK-74#1 로그인 성공처럼 수동 갱신으로 바뀐 전환은 초안만 지우고 리셋은 호출자에게 맡긴다", async () => {
    saveDraft(draftKeys.newPost, 1, { title: "A" });
    const client = createQueryClient();
    await meFetched(client, user(1));
    await postsLoaded(client);
    client.setQueryData(queryKeys.me, user(2));
    expect(loadDraft(draftKeys.newPost, 1)).toBeNull();
    expect(client.getQueryData(queryKeys.post(1))).toEqual({ id: 1 });
  });
});

describe("TASK-74#1 쿼리 키 규약", () => {
  it("TASK-74#1 도메인 앞부분으로 무효화할 수 있게 [도메인, ...세부] 모양이다", () => {
    expect(queryKeys.postList({ page: 1 })).toEqual(["posts", "list", { page: 1 }]);
    expect(queryKeys.post(3)).toEqual(["posts", "detail", 3]);
    expect(queryKeys.comments(3)).toEqual(["posts", "comments", 3]);
    expect(queryKeys.commentPage(3, 2)).toEqual(["posts", "comments", 3, 2]);
    expect(queryKeys.tags("j")).toEqual(["tags", "j"]);
    expect(queryKeys.adminUserList({ q: "a" })).toEqual(["admin", "users", { q: "a" }]);
    expect(queryKeys.adminActionPage(2)).toEqual(["admin", "actions", 2]);
    expect(SESSION_EXPIRED_KEY[0]).toBe(queryKeys.me[0]);
  });
});

// == Coverage ==
