// ---
// title: page.test
// description: '홈 페이지 스모크 테스트 — 프론트 스캐폴드가 빌드·렌더되고 홈(/)이 게시판 목록인지 확인(TASK-1#1, TASK-14#1)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 홈 페이지 스모크 테스트: 화면 흐름이 깨지면 사용자가 바로 겪는다 — 프론트 스캐폴드가 빌드·렌더되고 홈(/)이 게시판 목록인지 확인. 이를 렌더·MSW 로 고정한다. 대표 상태의 접근성도 axe 로 함께 본다(TASK-74 AC 2).
// [동작] 준비: MSW 핸들러(계약 스펙에 맞춤)·next/navigation 대역 → 실행: 화면 렌더·사용자 입력(Testing Library) → 단언: 화면 문구·보낸 요청·이동,
//   대표 상태에서 axe 접근성 위반 0(src/test/a11y.ts).
// [확인] 이 파일(vitest slice 프로젝트, make test·make test-slice).
// [한계] jsdom 이라 실제 브라우저 레이아웃·색 대비·초점 표시·라우팅은 보지 않는다(E2E 몫, TASK-75).
import { screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";

import { expectNoA11yViolations } from "@/test/a11y";
import { categoriesHandler, postsPageHandler, tagsHandler } from "@/test/board";
import { server } from "@/test/server";
import { anonymous, navigation, renderWithQuery } from "@/test/utils";

import Home from "./page";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

// TASK-1#1 프론트 스캐폴드가 빌드·테스트된다. TASK-14#1 부터 홈(/)은 게시판 목록이다.
describe("TASK-1#1 홈 페이지", () => {
  it("TASK-1#1 게시판 제목을 렌더링한다 (TASK-14#1 홈 = 목록) — TASK-74#2 axe 위반 0", async () => {
    navigation.reset("/");
    server.use(anonymous(), categoriesHandler(), tagsHandler(), postsPageHandler());
    renderWithQuery(<Home />);
    expect(await screen.findByRole("heading", { level: 1, name: "게시판" })).toBeInTheDocument();
    expect(await screen.findByTestId("post-list")).toBeInTheDocument();
    await expectNoA11yViolations();
  });
});
