// ---
// title: auth-hooks.test
// description: '인증 훅·함수 단위 테스트 — fetchMe 401 은 익명(null)·그 밖은 오류, useSessionUser 의 마지막 사용자 기억과 만료 표시, useAuthFlag, useLogout 의 401 성공 처리·실패 시 상태 유지, loginHref'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] auth.ts 의 훅(로그아웃 성공 조건·만료 뒤 마지막 사용자 유지)은 화면 테스트로만 덮였고 단위 테스트는 safeNext(auth.test.ts)뿐이었다(TASK-74 AC 1).
// [동작] 준비: MSW 로 /api/auth/me·/api/auth/logout 응답(계약 스펙에 맞춤), sessionStorage 초안 → 실행: fetchMe·renderHook → 단언: me 값·만료 표시·로그아웃 플래그·초안 삭제 여부.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 화면 흐름은 logout.test.tsx·session-expiry.test.tsx.
// [한계] 실제 세션 쿠키 삭제는 서버 몫이다(통합 테스트 LogoutTest).
// TASK-74: 인증 훅 단위
import { QueryClientProvider } from "@tanstack/react-query";
import { act, renderHook, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import type { ReactNode } from "react";
import { describe, expect, it } from "vitest";

import { fetchMe, loginHref, useAuthFlag, useLogout, useSessionUser } from "@/lib/auth";
import { draftKeys, loadDraft, saveDraft } from "@/lib/drafts";
import { createQueryClient, LOGGED_OUT_KEY, queryKeys } from "@/lib/query";
import { apiError, csrfHandler, server } from "@/test/server";
import { anonymous, makeMe, meHandler } from "@/test/utils";

function setup() {
  const client = createQueryClient();
  const wrapper = ({ children }: { children: ReactNode }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>;
  return { client, wrapper };
}

// == AC/DoD ==

describe("TASK-74#1 fetchMe", () => {
  it("TASK-74#1 로그인 중이면 사용자, 401 이면 익명(null), 그 밖의 오류는 그대로 던진다", async () => {
    server.use(meHandler(makeMe({ id: 4 })));
    await expect(fetchMe()).resolves.toMatchObject({ id: 4 });
    server.use(anonymous());
    await expect(fetchMe()).resolves.toBeNull();
    server.use(http.get("*/api/auth/me", () => apiError(503, "service_unavailable")));
    await expect(fetchMe()).rejects.toMatchObject({ status: 503, code: "service_unavailable" });
  });
});

describe("TASK-74#1 useSessionUser", () => {
  it("TASK-74#1 처음부터 익명이면 user=null·expired=false", async () => {
    const { wrapper } = setup();
    server.use(anonymous());
    const { result } = renderHook(() => useSessionUser(), { wrapper });
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(result.current.user).toBeNull();
    expect(result.current.expired).toBe(false);
  });

  it("TASK-74#1 사용자였다가 me 가 null 이 되면 마지막 사용자를 남기고 expired=true, 다시 로그인하면 새 사용자", async () => {
    const { client, wrapper } = setup();
    server.use(meHandler(makeMe({ id: 1 })));
    const { result } = renderHook(() => useSessionUser(), { wrapper });
    await waitFor(() => expect(result.current.user?.id).toBe(1));
    expect(result.current.expired).toBe(false);

    act(() => client.setQueryData(queryKeys.me, null));
    await waitFor(() => expect(result.current.expired).toBe(true));
    expect(result.current.user?.id).toBe(1);

    act(() => client.setQueryData(queryKeys.me, makeMe({ id: 2 })));
    await waitFor(() => expect(result.current.user?.id).toBe(2));
    expect(result.current.expired).toBe(false);
  });

  it("TASK-74#1 아직 모르면(로딩) user=null·expired=false", () => {
    const { wrapper } = setup();
    server.use(http.get("*/api/auth/me", () => new Promise<Response>(() => undefined)));
    const { result } = renderHook(() => useSessionUser(), { wrapper });
    expect(result.current.user).toBeNull();
    expect(result.current.expired).toBe(false);
  });
});

describe("TASK-74#1 useAuthFlag", () => {
  it("TASK-74#1 setQueryData 로 true 일 때만 true(서버에서 받지 않는다)", async () => {
    const { client, wrapper } = setup();
    const { result } = renderHook(() => useAuthFlag(LOGGED_OUT_KEY), { wrapper });
    expect(result.current).toBe(false);
    act(() => client.setQueryData(LOGGED_OUT_KEY, true));
    await waitFor(() => expect(result.current).toBe(true));
    act(() => client.setQueryData(LOGGED_OUT_KEY, "yes"));
    await waitFor(() => expect(result.current).toBe(false));
    expect(client.getQueryState(LOGGED_OUT_KEY)?.fetchStatus).toBe("idle");
  });
});

describe("TASK-74#1 useLogout", () => {
  it.each([
    ["204", () => new HttpResponse(null, { status: 204 })],
    ["401 unauthorized(이미 세션 없음)", () => apiError(401, "unauthorized")],
  ])("TASK-74#1 %s 면 로그아웃 플래그·me=null·초안 삭제", async (_name, respond) => {
    saveDraft(draftKeys.newPost, 1, { title: "a" });
    const { client, wrapper } = setup();
    client.setQueryData(queryKeys.me, makeMe());
    server.use(csrfHandler(), http.post("*/api/auth/logout", respond));
    const { result } = renderHook(() => useLogout(), { wrapper });
    act(() => result.current.mutate());
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(client.getQueryData(LOGGED_OUT_KEY)).toBe(true);
    expect(client.getQueryData(queryKeys.me)).toBeNull();
    expect(loadDraft(draftKeys.newPost, 1)).toBeNull();
  });

  it.each([
    ["500", () => apiError(500, "internal_error")],
    ["401 invalid_credentials(세션 만료가 아님)", () => apiError(401, "invalid_credentials")],
    ["네트워크", () => HttpResponse.error()],
  ])("TASK-74#1 %s 실패면 me·초안을 그대로 두고 오류로 남긴다", async (_name, respond) => {
    saveDraft(draftKeys.newPost, 1, { title: "a" });
    const { client, wrapper } = setup();
    client.setQueryData(queryKeys.me, makeMe());
    server.use(csrfHandler(), http.post("*/api/auth/logout", respond));
    const { result } = renderHook(() => useLogout(), { wrapper });
    act(() => result.current.mutate());
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(client.getQueryData(LOGGED_OUT_KEY)).toBeUndefined();
    expect(client.getQueryData(queryKeys.me)).toMatchObject({ id: 1 });
    expect(loadDraft(draftKeys.newPost, 1)).toEqual({ title: "a" });
  });
});

describe("TASK-74#1 loginHref", () => {
  it("TASK-74#1 next 가 있으면 인코딩해 붙이고 없으면 /login/", () => {
    expect(loginHref()).toBe("/login/");
    expect(loginHref("")).toBe("/login/");
    expect(loginHref("/posts/?id=1&x=2")).toBe("/login/?next=%2Fposts%2F%3Fid%3D1%26x%3D2");
  });
});

// == Coverage ==
