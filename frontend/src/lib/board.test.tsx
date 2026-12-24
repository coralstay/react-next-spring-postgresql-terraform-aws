// ---
// title: board.test
// description: '게시판 훅·함수 단위 테스트 — 글 id 파싱, 날짜 표시, 좋아요 낙관적 반영과 좋아요 필드만 되돌리기·재조회 판단, 글 삭제 뒤 무효화, 댓글 등록·삭제 무효화'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] board.ts 의 좋아요 롤백·삭제 무효화 분기는 상세 화면 테스트 몇 개로만 덮여(분기 83%), 재조회가 끼어든 경우·404/403·이미 같은 상태 같은 갈래가 비어 있었다(TASK-74 AC 1).
// [동작] 준비: QueryClient 캐시에 상세를 넣고 MSW 로 좋아요·삭제·댓글 응답(계약 스펙에 맞춤) → 실행: renderHook 으로 뮤테이션 → 단언: 캐시 값·무효화(isInvalidated)·요청 메서드.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 화면 흐름은 like-rollback.test.tsx·post-detail.test.tsx.
// [한계] 실제 네트워크 지연 순서는 MSW 응답을 기다리게 해서 흉내 낸다.
// TASK-74: 게시판 훅·함수 단위
import { QueryClientProvider } from "@tanstack/react-query";
import { act, renderHook, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import type { ReactNode } from "react";
import { describe, expect, it } from "vitest";

import {
  formatDate,
  parsePostId,
  type PostDetail,
  useCreateComment,
  useDeleteComment,
  useDeletePost,
  useToggleLike,
} from "@/lib/board";
import { createQueryClient, queryKeys } from "@/lib/query";
import { makeComment, makePost } from "@/test/board";
import { apiError, csrfHandler, server } from "@/test/server";

function setup() {
  const client = createQueryClient();
  const wrapper = ({ children }: { children: ReactNode }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>;
  return { client, wrapper };
}

const KEY = queryKeys.post(1);
const detail = (client: ReturnType<typeof createQueryClient>) => client.getQueryData<PostDetail>(KEY);
const invalidated = (client: ReturnType<typeof createQueryClient>, key: readonly unknown[]) =>
  client.getQueryCache().find({ queryKey: key, exact: true })?.state.isInvalidated;

/** 응답을 테스트가 풀어 줄 때까지 붙잡는 좋아요 핸들러. */
function heldLike(response: () => Response) {
  let release!: () => void;
  const gate = new Promise<void>((r) => (release = r));
  const methods: string[] = [];
  const handler = http.all("*/api/posts/1/like", async ({ request }) => {
    methods.push(request.method);
    await gate;
    return response();
  });
  return { handler, release: () => release(), methods };
}

// == AC/DoD ==

describe("TASK-74#1 parsePostId·formatDate", () => {
  it.each([
    [null, null],
    ["", null],
    ["0", null],
    ["000", null],
    ["-1", null],
    ["1.5", null],
    ["abc", null],
    [" 1", null],
    ["1", 1],
    ["0012", 12],
    ["999999999999999", 999999999999999],
    ["1000000000000000", null],
  ])("TASK-74#1 parsePostId(%j) → %j", (raw, id) => {
    expect(parsePostId(raw)).toBe(id);
  });

  it("TASK-74#1 formatDate 는 ko-KR 날짜·시각, 해석할 수 없으면 원문", () => {
    expect(formatDate("not-a-date")).toBe("not-a-date");
    const iso = "2026-10-01T00:00:00Z";
    expect(formatDate(iso)).toBe(new Date(iso).toLocaleString("ko-KR", { dateStyle: "medium", timeStyle: "short" }));
    expect(formatDate(iso)).not.toBe(iso);
  });
});

describe("TASK-74#1 useToggleLike", () => {
  it("TASK-74#1 누르는 즉시 좋아요를 반영하고(POST), 성공하면 서버 값으로 맞추며 목록은 stale 로만 표시한다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost({ likeCount: 3, likedByMe: false }));
    client.setQueryData(queryKeys.postList({ page: 0 }), { items: [] });
    const held = heldLike(() => HttpResponse.json({ liked: true, likeCount: 10 }));
    server.use(csrfHandler(), held.handler);
    const { result } = renderHook(() => useToggleLike(1), { wrapper });

    act(() => result.current.mutate(true));
    await waitFor(() => expect(detail(client)).toMatchObject({ likedByMe: true, likeCount: 4 }));
    held.release();
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(held.methods).toEqual(["POST"]);
    expect(detail(client)).toMatchObject({ likedByMe: true, likeCount: 10 });
    expect(invalidated(client, queryKeys.postList({ page: 0 }))).toBe(true);
  });

  it("TASK-74#1 취소(DELETE)는 0 아래로 내리지 않는다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost({ likeCount: 0, likedByMe: true }));
    const held = heldLike(() => HttpResponse.json({ liked: false, likeCount: 0 }));
    server.use(csrfHandler(), held.handler);
    const { result } = renderHook(() => useToggleLike(1), { wrapper });

    act(() => result.current.mutate(false));
    await waitFor(() => expect(detail(client)).toMatchObject({ likedByMe: false, likeCount: 0 }));
    held.release();
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(held.methods).toEqual(["DELETE"]);
  });

  it("TASK-74#1 실패하면 좋아요 필드만 되돌리고 그사이 바뀐 다른 필드(제목)는 그대로 둔다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost({ likeCount: 3, likedByMe: false, title: "옛 제목" }));
    const held = heldLike(() => apiError(500, "internal_error"));
    server.use(csrfHandler(), held.handler);
    const { result } = renderHook(() => useToggleLike(1), { wrapper });

    act(() => result.current.mutate(true));
    await waitFor(() => expect(detail(client)?.likedByMe).toBe(true));
    client.setQueryData<PostDetail>(KEY, (old) => old && { ...old, title: "새 제목" });
    held.release();
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(detail(client)).toMatchObject({ likedByMe: false, likeCount: 3, title: "새 제목" });
    expect(invalidated(client, KEY)).toBe(false);
  });

  it("TASK-74#1 실패 때 캐시가 이미 서버 값으로 바뀌었으면(재조회) 옛 값으로 덮지 않고 상세를 다시 받는다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost({ likeCount: 3, likedByMe: false }));
    const held = heldLike(() => apiError(500, "internal_error"));
    server.use(csrfHandler(), held.handler);
    const { result } = renderHook(() => useToggleLike(1), { wrapper });

    act(() => result.current.mutate(true));
    await waitFor(() => expect(detail(client)?.likedByMe).toBe(true));
    client.setQueryData<PostDetail>(KEY, (old) => old && { ...old, likeCount: 7 });
    held.release();
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(detail(client)).toMatchObject({ likedByMe: true, likeCount: 7 });
    expect(invalidated(client, KEY)).toBe(true);
  });

  it("TASK-74#1 404(그사이 삭제·숨김)면 되돌린 뒤에도 상세를 다시 받는다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost({ likeCount: 1, likedByMe: false }));
    server.use(csrfHandler(), http.post("*/api/posts/1/like", () => apiError(404, "post_not_found")));
    const { result } = renderHook(() => useToggleLike(1), { wrapper });

    act(() => result.current.mutate(true));
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(detail(client)).toMatchObject({ likedByMe: false, likeCount: 1 });
    expect(invalidated(client, KEY)).toBe(true);
  });

  it("TASK-74#1 이미 같은 상태거나 상세 캐시가 없으면 낙관적으로 바꾸지 않고, 실패해도 되돌릴 것이 없다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost({ likeCount: 5, likedByMe: true }));
    server.use(csrfHandler(), http.post("*/api/posts/1/like", () => apiError(500, "internal_error")));
    const { result } = renderHook(() => useToggleLike(1), { wrapper });

    act(() => result.current.mutate(true));
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(detail(client)).toMatchObject({ likedByMe: true, likeCount: 5 });
    expect(invalidated(client, KEY)).toBe(false);

    const empty = setup();
    server.use(http.post("*/api/posts/1/like", () => HttpResponse.json({ liked: true, likeCount: 1 })));
    const other = renderHook(() => useToggleLike(1), { wrapper: empty.wrapper });
    act(() => other.result.current.mutate(true));
    await waitFor(() => expect(other.result.current.isSuccess).toBe(true));
    expect(detail(empty.client)).toBeUndefined();
  });
});

describe("TASK-74#1 useDeletePost", () => {
  it("TASK-74#1 성공하면 목록은 다시 받고 상세는 stale 로만 표시한다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost());
    client.setQueryData(queryKeys.postList({}), { items: [] });
    server.use(csrfHandler(), http.delete("*/api/posts/1", () => new HttpResponse(null, { status: 204 })));
    const { result } = renderHook(() => useDeletePost(1), { wrapper });

    act(() => result.current.mutate());
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(invalidated(client, KEY)).toBe(true);
    expect(invalidated(client, queryKeys.postList({}))).toBe(true);
  });

  it.each([
    [404, "post_not_found", true],
    [403, "forbidden", true],
    [500, "internal_error", false],
  ])("TASK-74#1 %i 실패면 상세 재조회 %s", async (status, code, refetch) => {
    const { client, wrapper } = setup();
    client.setQueryData(KEY, makePost());
    server.use(csrfHandler(), http.delete("*/api/posts/1", () => apiError(status, code)));
    const { result } = renderHook(() => useDeletePost(1), { wrapper });

    act(() => result.current.mutate());
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(invalidated(client, KEY)).toBe(refetch);
  });
});

describe("TASK-74#1 댓글 등록·삭제", () => {
  it("TASK-74#1 등록은 본문을 보내고 그 글의 댓글 쿼리만 무효화한다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(queryKeys.commentPage(1, 0), { items: [] });
    client.setQueryData(queryKeys.commentPage(2, 0), { items: [] });
    let body: unknown;
    server.use(
      csrfHandler(),
      http.post("*/api/posts/1/comments", async ({ request }) => {
        body = await request.json();
        return HttpResponse.json(makeComment(), { status: 201 });
      }),
    );
    const { result } = renderHook(() => useCreateComment(1), { wrapper });

    act(() => result.current.mutate("안녕"));
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(body).toEqual({ content: "안녕" });
    expect(invalidated(client, queryKeys.commentPage(1, 0))).toBe(true);
    expect(invalidated(client, queryKeys.commentPage(2, 0))).toBe(false);
  });

  it("TASK-74#1 삭제는 실패해도(onSettled) 댓글 쿼리를 무효화한다", async () => {
    const { client, wrapper } = setup();
    client.setQueryData(queryKeys.commentPage(1, 0), { items: [] });
    server.use(csrfHandler(), http.delete("*/api/comments/9", () => apiError(404, "comment_not_found")));
    const { result } = renderHook(() => useDeleteComment(1), { wrapper });

    act(() => result.current.mutate(9));
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(invalidated(client, queryKeys.commentPage(1, 0))).toBe(true);
  });
});

// == Coverage ==
