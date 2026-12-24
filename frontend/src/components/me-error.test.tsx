// ---
// title: me-error.test
// description: 'me 로딩 실패 테스트 — 5xx·네트워크 오류면 로그아웃처럼 보이지 않고 헤더·RequireAuth 에 오류와 다시 시도를 보인다(TASK-29#6)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] me 로딩 실패 테스트: 화면 흐름이 깨지면 사용자가 바로 겪는다 — 5xx·네트워크 오류면 로그아웃처럼 보이지 않고 헤더·RequireAuth 에 오류와 다시 시도를 보인다. 이를 렌더·MSW 로 고정한다. 대표 상태의 접근성도 axe 로 함께 본다(TASK-74 AC 2).
// [동작] 준비: MSW 핸들러(계약 스펙에 맞춤)·next/navigation 대역 → 실행: 화면 렌더·사용자 입력(Testing Library) → 단언: 화면 문구·보낸 요청·이동,
//   대표 상태에서 axe 접근성 위반 0(src/test/a11y.ts).
// [확인] 이 파일(vitest slice 프로젝트, make test·make test-slice).
// [한계] jsdom 이라 실제 브라우저 레이아웃·색 대비·초점 표시·라우팅은 보지 않는다(E2E 몫, TASK-75).
import { act, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { http, HttpResponse } from "msw";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { RequireAuth } from "@/components/guards";
import { SiteHeader } from "@/components/site-header";
import { queryKeys } from "@/lib/query";
import { expectNoA11yViolations } from "@/test/a11y";
import { apiError, server } from "@/test/server";
import { makeMe, navigation, renderWithQuery } from "@/test/utils";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

/** 처음에는 me 가 실패하고(`fail`), `recover()` 뒤에는 사용자를 준다. */
function flakyMe(fail: () => Response) {
  const state = { ok: false, calls: 0 };
  return {
    state,
    handler: http.get("*/api/auth/me", () => {
      state.calls++;
      return state.ok ? HttpResponse.json(makeMe({ nickname: "철수" })) : fail();
    }),
  };
}

describe("TASK-29#6 me 로딩 실패: 헤더 오류 상태와 다시 시도", () => {
  beforeEach(() => {
    navigation.reset("/");
  });

  it("TASK-29#6 me 가 5xx 면 로그아웃 상태(로그인·가입 링크)가 아니라 오류와 다시 시도 버튼을 보인다 — TASK-74#2 axe 위반 0", async () => {
    const { state, handler } = flakyMe(() => apiError(503, "db_unavailable", "장애"));
    server.use(handler);
    renderWithQuery(<SiteHeader />);

    expect(await screen.findByTestId("me-error")).toHaveTextContent("사용자 정보를 불러오지 못했습니다");
    expect(screen.queryByRole("link", { name: "로그인" })).not.toBeInTheDocument();

    state.ok = true;
    await userEvent.click(screen.getByRole("button", { name: "다시 시도" }));
    expect(await screen.findByText("철수")).toBeInTheDocument();
    expect(screen.queryByTestId("me-error")).not.toBeInTheDocument();
    await expectNoA11yViolations();
  });

  it("TASK-29#6 네트워크 오류도 같은 오류 상태다", async () => {
    server.use(flakyMe(() => HttpResponse.error()).handler);
    renderWithQuery(<SiteHeader />);
    expect(await screen.findByTestId("me-error")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "다시 시도" })).toBeInTheDocument();
  });

  it("TASK-29#6 이미 사용자를 아는 상태에서 재조회만 실패하면 사용자 표시를 유지한다", async () => {
    const { state, handler } = flakyMe(() => apiError(500, "internal_error", "오류"));
    state.ok = true;
    server.use(handler);
    const { client } = renderWithQuery(<SiteHeader />);
    expect(await screen.findByText("철수")).toBeInTheDocument();

    state.ok = false;
    await act(() => client.refetchQueries({ queryKey: queryKeys.me }));
    expect(screen.getByText("철수")).toBeInTheDocument();
    expect(screen.queryByTestId("me-error")).not.toBeInTheDocument();
  });

  it("TASK-29#6 RequireAuth 의 불러오기 오류에도 다시 시도가 있다 — TASK-74#2 axe 위반 0", async () => {
    const { state, handler } = flakyMe(() => apiError(502, "http_502", "bad gateway"));
    server.use(handler);
    renderWithQuery(
      <RequireAuth>
        <p>비밀 내용</p>
      </RequireAuth>,
    );
    expect(await screen.findByText("사용자 정보를 불러오지 못했습니다")).toBeInTheDocument();

    state.ok = true;
    await userEvent.click(screen.getByRole("button", { name: "다시 시도" }));
    expect(await screen.findByText("비밀 내용")).toBeInTheDocument();
    await expectNoA11yViolations();
  });
});
