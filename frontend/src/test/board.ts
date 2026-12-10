// ---
// title: frontend/src/test/board
// description: 게시판 테스트 픽스처(카테고리·글·댓글)와 MSW 핸들러, presign 업로드 대역
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 게시판 테스트 픽스처·MSW 핸들러 (TASK-14). 화면 테스트마다 글·댓글 모양을 손으로 쓰면 백엔드 응답과 따로 논다.
// [동작] 카테고리·글 요약·상세·댓글 픽스처(덮어쓸 필드만 받는다)와 목록·상세·댓글·presign 업로드 MSW 핸들러를 만든다. 픽스처는 계약 스펙 생성 타입을 satisfies 한다(TASK-73).
// [확인] 이 픽스처를 쓰는 화면 테스트, 모든 MSW 응답의 계약 검사(src/test/contract.ts), tsc.
// [한계] presign 대역의 S3 PUT 은 계약 밖(스토리지 URL)이라 검사하지 않는다.
import { http, HttpResponse } from "msw";

import type { ApiSchemas } from "@/lib/api";
import type { Category, Comment, PostDetail, PostSummary, TagCount } from "@/lib/board";

export const CATEGORIES: Category[] = [
  { id: 1, slug: "notice", name: "공지", sortOrder: 0, adminOnly: true },
  { id: 2, slug: "free", name: "자유게시판", sortOrder: 1, adminOnly: false },
] satisfies ApiSchemas["CategoryResponse"][];  // ---- 1

export function makeSummary(overrides: Partial<PostSummary> = {}): PostSummary {
  return {
    id: 1,
    title: "제목",
    excerpt: "본문 요약",
    author: { id: 1, nickname: "작성자" },
    category: { id: 2, slug: "free", name: "자유게시판" },
    tags: [],
    createdAt: "2026-10-01T00:00:00Z",
    updatedAt: "2026-10-01T00:00:00Z",
    deleted: false,
    hidden: false,
    likeCount: 0,
    viewCount: 0,
    ...overrides,
  } satisfies ApiSchemas["PostSummary"];
}

export function makePost(overrides: Partial<PostDetail> = {}): PostDetail {
  return {
    id: 1,
    title: "제목",
    content: "본문",
    author: { id: 1, nickname: "작성자" },
    category: { id: 2, slug: "free", name: "자유게시판" },
    tags: [],
    createdAt: "2026-10-01T00:00:00Z",
    updatedAt: "2026-10-01T00:00:00Z",
    editable: false,
    deleted: false,
    hidden: false,
    likeCount: 0,
    likedByMe: false,
    viewCount: 1,
    attachments: [],
    ...overrides,
  } satisfies ApiSchemas["PostDetail"];
}

export function makeComment(overrides: Partial<Comment> = {}): Comment {
  return {
    id: 1,
    postId: 1,
    content: "댓글",
    author: { id: 2, nickname: "댓글러" },
    createdAt: "2026-10-01T00:00:00Z",
    updatedAt: "2026-10-01T00:00:00Z",
    deleted: false,
    editable: false,
    ...overrides,
  } satisfies ApiSchemas["CommentResponse"];
}

export function pageOf<T>(items: T[], meta: { page?: number; size?: number; totalElements?: number; totalPages?: number } = {}) {
  return {
    items,
    page: meta.page ?? 0,
    size: meta.size ?? 20,
    totalElements: meta.totalElements ?? items.length,
    totalPages: meta.totalPages ?? (items.length ? 1 : 0),
  };
}

export function categoriesHandler(categories: Category[] = CATEGORIES) {
  return http.get("*/api/categories", () => HttpResponse.json(categories));
}

export function tagsHandler(tags: TagCount[] = [{ name: "java", postCount: 3 } satisfies ApiSchemas["TagCount"]]) {
  return http.get("*/api/tags", () => HttpResponse.json(tags));
}

export function postsPageHandler(items: PostSummary[] = [makeSummary()]) {
  return http.get("*/api/posts", () => HttpResponse.json(pageOf(items)));
}

export function postHandler(post: PostDetail) {
  return http.get(`*/api/posts/${post.id}`, () => HttpResponse.json(post));
}

export function commentsHandler(postId: number, get: () => Comment[]) {
  return http.get(`*/api/posts/${postId}/comments`, () => HttpResponse.json(pageOf(get())));
}

/**
 * 업로드 흐름 대역: presign(→ `http://storage.test/...` PUT URL) → PUT → confirm. 첨부 id 는 100부터.
 * 받은 요청을 기록한다. `putStatus` 로 S3 PUT 실패를 흉내 낸다.
 */
export function presignHandlers(options: { putStatus?: number } = {}) {
  let nextId = 100;
  const sizes = new Map<number, { contentType: string; size: number }>();
  const calls = {
    presignBody: undefined as unknown,
    putHeaders: undefined as Headers | undefined,
    putSize: undefined as number | undefined,
    confirmed: [] as number[],
    handlers: [
      http.post("*/api/attachments/presign", async ({ request }) => {
        const body = (await request.json()) as { contentType: string; size: number };
        calls.presignBody = body;
        const id = nextId++;
        sizes.set(id, body);
        return HttpResponse.json({
          attachmentId: id,
          key: `uploads/1/${id}.png`,
          uploadUrl: `http://storage.test/bucket/uploads/1/${id}.png?X-Amz-Signature=sig`,
          method: "PUT",
          headers: { "content-type": body.contentType, "x-amz-tagging": "status=pending", "if-none-match": "*" },  // ---- 2
          expiresAt: "2026-10-12T00:05:00Z",
        });
      }),
      http.put("http://storage.test/bucket/*", async ({ request }) => {
        calls.putHeaders = request.headers;
        calls.putSize = (await request.arrayBuffer()).byteLength;
        if (options.putStatus) return new HttpResponse("denied", { status: options.putStatus });
        return new HttpResponse(null, { status: 200 });
      }),
      http.post("*/api/attachments/:id/confirm", ({ params }) => {
        const id = Number(params.id);
        calls.confirmed.push(id);
        const meta = sizes.get(id)!;
        return HttpResponse.json({
          id,
          url: `/uploads/1/${id}.png`,
          contentType: meta.contentType,
          size: meta.size,
          status: "CONFIRMED",
        });
      }),
    ],
  };
  return calls;
}

// ======== 노트 ========
// 1 픽스처 ↔ 생성 타입
//   설명: 픽스처(CATEGORIES·makeSummary·makePost·makeComment·태그)를 계약 스펙에서 생성한 타입(api-schema.gen.ts)으로 satisfies 검사한다 — 백엔드 응답 모양이
//   바뀌어 make contract-update 하면 tsc 가 픽스처와 화면 타입(board.ts)의 어긋남을 여기서 알린다(TASK-73).
//   관련: TASK-73#3

// 2 presign 서명 헤더
//   설명: 서버 계약(TASK-26#2): 서명한 헤더 = content-type·x-amz-tagging·if-none-match(덮어쓰기 금지).
//   관련: TASK-26#2
