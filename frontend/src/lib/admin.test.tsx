// ---
// title: admin.test
// description: '관리자 함수·훅 단위 테스트 — 카테고리 폼 검증(slug·이름 Java strip·순서 0~10000, 바꾸지 않은 순서는 통과), 생성·수정 본문(바뀐 필드만), 사유 본문, 정지 경고 문장·모르는 코드 콘솔, 쓰기 뒤 무효화'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 관리자 폼 검증·PATCH 본문 계산은 서버 AdminCategoryRequests 규칙의 거울인데 관리자 화면 테스트로만 덮여 경계값(순서 10000·020000·빈 순서)이 고정돼 있지 않았다(TASK-74 AC 1).
// [동작] 입력: 폼 값·원래 카테고리 → validateCategoryForm·createPayload·updatePayload·reasonBody·suspendWarningMessage → 단언: 오류·본문.
//   훅: MSW 로 관리 API 응답(계약 스펙에 맞춤) → renderHook 뮤테이션 → 단언: 보낸 메서드·본문, 무효화한 쿼리(isInvalidated).
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 화면 흐름은 admin.test.tsx·admin-edges.test.tsx.
// [한계] 서버가 최종 판단한다 — 서버 규칙이 바뀌면 이 표도 고친다.
// TASK-74: 관리자 함수·훅 단위
import { QueryClientProvider } from "@tanstack/react-query";
import { act, renderHook, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import type { ReactNode } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";

import {
  createPayload,
  reasonBody,
  reportUnknownWarnings,
  SESSION_REVOKE_FAILED,
  SLUG_MESSAGE,
  SORT_ORDER_MESSAGE,
  suspendWarningMessage,
  updatePayload,
  useDeleteCategory,
  usePostModeration,
  useRevokeSessions,
  useSaveCategory,
  useUserStatusAction,
  validateCategoryForm,
} from "@/lib/admin";
import type { Category } from "@/lib/board";
import { createQueryClient, queryKeys } from "@/lib/query";
import { CATEGORIES } from "@/test/board";
import { csrfHandler, server } from "@/test/server";

const FORM = { slug: "free", name: "자유", sortOrder: "", adminOnly: false };
const ORIGINAL: Category = { id: 2, slug: "free", name: "자유", sortOrder: 20000, adminOnly: false };

function setup() {
  const client = createQueryClient();
  for (const key of [queryKeys.adminUserList({}), queryKeys.adminActionPage(0), queryKeys.post(1), queryKeys.categories]) {
    client.setQueryData(key, {});
  }
  const wrapper = ({ children }: { children: ReactNode }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>;
  const invalidated = () =>
    client
      .getQueryCache()
      .getAll()
      .filter((q) => q.state.isInvalidated)
      .map((q) => q.queryKey[0] + "/" + String(q.queryKey[1]));
  return { client, wrapper, invalidated };
}

const ADMIN_USER = { id: 5, nickname: "n", email: null, phone: null, role: "USER", status: "SUSPENDED", providers: ["LOCAL"], createdAt: "2026-10-01T00:00:00Z" };

afterEach(() => {
  vi.restoreAllMocks();
});

// == AC/DoD ==

describe("TASK-74#1 validateCategoryForm", () => {
  it("TASK-74#1 slug 는 소문자·숫자·하이픈 2~30자", () => {
    for (const ok of ["ab", "a-1", "a".repeat(30)]) expect(validateCategoryForm({ ...FORM, slug: ok }).slug).toBeUndefined();
    for (const bad of ["a", "a".repeat(31), "Ab", "a_b", "a b", ""]) expect(validateCategoryForm({ ...FORM, slug: bad }).slug).toBe(SLUG_MESSAGE);
  });

  it("TASK-74#1 이름은 Java strip 뒤 1~50자", () => {
    expect(validateCategoryForm({ ...FORM, name: " \t " }).name).toBe("이름을 입력하세요");
    expect(validateCategoryForm({ ...FORM, name: ` ${"가".repeat(50)} ` }).name).toBeUndefined();
    expect(validateCategoryForm({ ...FORM, name: "가".repeat(51) }).name).toBe("이름은 1~50자입니다");
    expect(validateCategoryForm({ ...FORM, name: " " }).name).toBeUndefined();
  });

  it("TASK-74#1 순서: 비우면 통과, 0~10000 정수만", () => {
    for (const ok of ["", "  ", "0", "10000", " 7 "]) expect(validateCategoryForm({ ...FORM, sortOrder: ok }).sortOrder).toBeUndefined();
    for (const bad of ["10001", "-1", "1.5", "1e3", "abc"]) {
      expect(validateCategoryForm({ ...FORM, sortOrder: bad }).sortOrder).toBe(SORT_ORDER_MESSAGE);
    }
  });

  it("TASK-74#1 수정에서 순서를 바꾸지 않았으면(같은 숫자) 범위 밖 기존 값이어도 통과, 바꾸면 검사한다", () => {
    expect(validateCategoryForm({ ...FORM, sortOrder: "20000" }, ORIGINAL).sortOrder).toBeUndefined();
    expect(validateCategoryForm({ ...FORM, sortOrder: "020000" }, ORIGINAL).sortOrder).toBeUndefined();
    expect(validateCategoryForm({ ...FORM, sortOrder: "20001" }, ORIGINAL).sortOrder).toBe(SORT_ORDER_MESSAGE);
    expect(validateCategoryForm({ ...FORM, sortOrder: "20000" }).sortOrder).toBe(SORT_ORDER_MESSAGE);
  });
});

describe("TASK-74#1 카테고리 본문", () => {
  it("TASK-74#1 생성: 이름은 strip, 순서를 비우면 빼고 채우면 숫자", () => {
    expect(createPayload({ ...FORM, name: " 자유 " })).toEqual({ slug: "free", name: "자유", adminOnly: false });
    expect(createPayload({ ...FORM, sortOrder: " 3 ", adminOnly: true })).toEqual({ slug: "free", name: "자유", sortOrder: 3, adminOnly: true });
  });

  it("TASK-74#1 수정: 원래 값과 다른 필드만 담는다", () => {
    expect(updatePayload(ORIGINAL, { ...FORM, sortOrder: "20000" })).toEqual({});
    expect(updatePayload(ORIGINAL, { ...FORM })).toEqual({});
    expect(updatePayload(ORIGINAL, { slug: "new", name: "새 이름", sortOrder: "3", adminOnly: true })).toEqual({
      slug: "new",
      name: "새 이름",
      sortOrder: 3,
      adminOnly: true,
    });
    expect(updatePayload(ORIGINAL, { ...FORM, name: " 자유 " })).toEqual({});
  });

  it("TASK-74#1 사유 본문: 자른 뒤 비면 {}", () => {
    expect(reasonBody("  ")).toEqual({});
    expect(reasonBody(" 스팸 ")).toEqual({ reason: "스팸" });
  });
});

describe("TASK-74#1 정지 경고", () => {
  it("TASK-74#1 세션 끊기 실패는 구체 안내, 모르는 코드는 코드를 드러내지 않는 일반 문장", () => {
    const who = { nickname: "철수", id: 7 };
    expect(suspendWarningMessage(SESSION_REVOKE_FAILED, who)).toContain("철수(#7) 정지는 적용됐지만 로그인 세션을 모두 끊지 못했을 수 있습니다");
    const other = suspendWarningMessage("new_code", who);
    expect(other).toBe("철수(#7) 정지는 적용됐지만 서버가 확인이 필요한 경고를 보냈습니다.");
    expect(other).not.toContain("new_code");
  });

  it("TASK-74#1 모르는 경고 코드만 콘솔에 남긴다", () => {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => undefined);
    reportUnknownWarnings([SESSION_REVOKE_FAILED, "x_code"]);
    expect(warn).toHaveBeenCalledTimes(1);
    expect(warn).toHaveBeenCalledWith("알 수 없는 관리자 경고 코드: x_code");
  });
});

describe("TASK-74#1 관리 쓰기 훅의 요청과 무효화", () => {
  it("TASK-74#1 정지는 사유 본문으로 보내고 사용자 목록·감사 로그를 무효화한다", async () => {
    const { wrapper, invalidated } = setup();
    let body: unknown;
    server.use(
      csrfHandler(),
      http.post("*/api/admin/users/5/suspend", async ({ request }) => {
        body = await request.json();
        return HttpResponse.json({ ...ADMIN_USER, warnings: [] });
      }),
    );
    const { result } = renderHook(() => useUserStatusAction(), { wrapper });
    act(() => result.current.mutate({ id: 5, action: "suspend", reason: " 스팸 " }));
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(body).toEqual({ reason: "스팸" });
    expect(invalidated().sort()).toEqual(["admin/actions", "admin/users"]);
  });

  it("TASK-74#1 세션 끊기는 감사 로그만 무효화한다", async () => {
    const { wrapper, invalidated } = setup();
    server.use(csrfHandler(), http.post("*/api/admin/users/5/sessions/revoke", () => HttpResponse.json({ warnings: [] })));
    const { result } = renderHook(() => useRevokeSessions(), { wrapper });
    act(() => result.current.mutate({ id: 5, reason: "" }));
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(invalidated()).toEqual(["admin/actions"]);
  });

  it("TASK-74#1 글 숨김은 글 쿼리 전체와 감사 로그를 무효화한다", async () => {
    const { wrapper, invalidated } = setup();
    server.use(
      csrfHandler(),
      http.post("*/api/admin/posts/1/hide", () =>
        HttpResponse.json({ id: 1, deleted: false, deletedAt: null, hidden: true, hiddenAt: "2026-10-01T00:00:00Z" }),
      ),
    );
    const { result } = renderHook(() => usePostModeration(), { wrapper });
    act(() => result.current.mutate({ id: 1, action: "hide", reason: "" }));
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(invalidated().sort()).toEqual(["admin/actions", "posts/detail"]);
  });

  it("TASK-74#1 카테고리 저장: id 없으면 POST, 있으면 PATCH, 삭제는 DELETE — 모두 카테고리·글·감사 로그를 무효화한다", async () => {
    const calls: string[] = [];
    server.use(
      csrfHandler(),
      http.post("*/api/admin/categories", () => {
        calls.push("POST");
        return HttpResponse.json(CATEGORIES[1], { status: 201 });
      }),
      http.patch("*/api/admin/categories/2", () => {
        calls.push("PATCH");
        return HttpResponse.json(CATEGORIES[1]);
      }),
      http.delete("*/api/admin/categories/2", () => {
        calls.push("DELETE");
        return new HttpResponse(null, { status: 204 });
      }),
    );
    const a = setup();
    const save = renderHook(() => useSaveCategory(), { wrapper: a.wrapper });
    act(() => save.result.current.mutate({ payload: { slug: "free", name: "자유", adminOnly: false } }));
    await waitFor(() => expect(save.result.current.isSuccess).toBe(true));
    expect(a.invalidated().sort()).toEqual(["admin/actions", "categories/undefined", "posts/detail"]);

    const b = setup();
    const patch = renderHook(() => useSaveCategory(), { wrapper: b.wrapper });
    act(() => patch.result.current.mutate({ id: 2, payload: { name: "자유" } }));
    await waitFor(() => expect(patch.result.current.isSuccess).toBe(true));

    const c = setup();
    const del = renderHook(() => useDeleteCategory(), { wrapper: c.wrapper });
    act(() => del.result.current.mutate(2));
    await waitFor(() => expect(del.result.current.isSuccess).toBe(true));
    expect(c.invalidated().sort()).toEqual(["admin/actions", "categories/undefined", "posts/detail"]);
    expect(calls).toEqual(["POST", "PATCH", "DELETE"]);
  });
});

// == Coverage ==
