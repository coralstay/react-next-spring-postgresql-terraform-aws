// ---
// title: admin-guard.test
// description: '/admin/ 가드 테스트 — 익명은 next 를 실어 로그인으로, USER 는 403 안내만 보고 관리 API 를 부르지 않으며, ADMIN 만 관리자 화면을 본다(TASK-15#2)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] /admin/ 가드 테스트: 화면 흐름이 깨지면 사용자가 바로 겪는다 — 익명은 next 를 실어 로그인으로, USER 는 403 안내만 보고 관리 API 를 부르지 않으며, ADMIN 만 관리자 화면을 본다. 이를 렌더·MSW 로 고정한다. 대표 상태의 접근성도 axe 로 함께 본다(TASK-74 AC 2).
// [동작] 준비: MSW 핸들러(계약 스펙에 맞춤)·next/navigation 대역 → 실행: 화면 렌더·사용자 입력(Testing Library) → 단언: 화면 문구·보낸 요청·이동,
//   대표 상태에서 axe 접근성 위반 0(src/test/a11y.ts).
// [확인] 이 파일(vitest slice 프로젝트, make test·make test-slice).
// [한계] jsdom 이라 실제 브라우저 레이아웃·색 대비·초점 표시·라우팅은 보지 않는다(E2E 몫, TASK-75).
import { screen, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import { beforeEach, describe, expect, it, vi } from "vitest";

import AdminPage from "@/app/admin/page";
import { expectNoA11yViolations } from "@/test/a11y";
import { pageOf } from "@/test/board";
import { server } from "@/test/server";
import { anonymous, makeMe, meHandler, navigation, renderWithQuery } from "@/test/utils";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

/** 관리 API 를 부르면 기록한다(USER·익명에게는 부르지 않아야 한다). */
function adminApiSpy() {
  const calls: string[] = [];
  server.use(
    http.get("*/api/admin/*", ({ request }) => {
      calls.push(new URL(request.url).pathname);
      return HttpResponse.json(pageOf([]));
    }),
  );
  return calls;
}

// TASK-15#2 ADMIN 이 아니면 접근 차단 화면(실제 차단은 서버 /api/admin/** 가 한다).
describe("TASK-15#2 /admin/ 가드", () => {
  beforeEach(() => navigation.reset("/admin/", "tab=posts"));

  it("TASK-15#2 익명은 현재 경로(쿼리 포함)를 next 로 로그인 화면에 보낸다", async () => {
    const calls = adminApiSpy();
    server.use(anonymous());
    renderWithQuery(<AdminPage />);
    await waitFor(() => expect(navigation.replace).toHaveBeenCalledWith("/login/?next=%2Fadmin%2F%3Ftab%3Dposts"));
    expect(screen.queryByTestId("admin-view")).not.toBeInTheDocument();
    expect(calls).toEqual([]);
  });

  it("TASK-15#2 USER 는 403 권한 없음 안내만 보고 관리 API 를 부르지 않는다 — TASK-74#2 axe 위반 0", async () => {
    const calls = adminApiSpy();
    server.use(meHandler(makeMe({ role: "USER" })));
    renderWithQuery(<AdminPage />);
    const notice = await screen.findByTestId("admin-forbidden");
    expect(notice).toHaveTextContent("권한이 없습니다");
    expect(notice).toHaveTextContent("403");
    expect(screen.queryByTestId("admin-view")).not.toBeInTheDocument();
    expect(navigation.replace).not.toHaveBeenCalled();
    expect(calls).toEqual([]);
    await expectNoA11yViolations();
  });

  it("TASK-15#2 ADMIN 은 관리자 화면을 본다 — TASK-74#2 axe 위반 0", async () => {
    navigation.reset("/admin/", "tab=actions");
    const calls = adminApiSpy();
    server.use(meHandler(makeMe({ role: "ADMIN" })));
    renderWithQuery(<AdminPage />);
    expect(await screen.findByTestId("admin-view")).toBeInTheDocument();
    expect(screen.queryByTestId("admin-forbidden")).not.toBeInTheDocument();
    await waitFor(() => expect(calls).toEqual(["/api/admin/actions"]));
    await expectNoA11yViolations();
  });
});
