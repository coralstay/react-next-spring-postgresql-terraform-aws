// ---
// title: mutation-timeout.test
// description: '글 등록 시간 초과 테스트 — 35초 안에 응답이 없으면 처리 여부 확인 안내를 보이고 편집기·입력·초안을 남긴다(TASK-30#3)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 글 등록 시간 초과 테스트: 화면 흐름이 깨지면 사용자가 바로 겪는다 — 35초 안에 응답이 없으면 처리 여부 확인 안내를 보이고 편집기·입력·초안을 남긴다. 이를 렌더·MSW 로 고정한다. 대표 상태의 접근성도 axe 로 함께 본다(TASK-74 AC 2).
// [동작] 준비: MSW 핸들러(계약 스펙에 맞춤)·next/navigation 대역 → 실행: 화면 렌더·사용자 입력(Testing Library) → 단언: 화면 문구·보낸 요청·이동,
//   대표 상태에서 axe 접근성 위반 0(src/test/a11y.ts).
// [확인] 이 파일(vitest slice 프로젝트, make test·make test-slice).
// [한계] jsdom 이라 실제 브라우저 레이아웃·색 대비·초점 표시·라우팅은 보지 않는다(E2E 몫, TASK-75).
import { act, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { http } from "msw";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { PostEditor } from "@/components/board/post-editor";
import { RequireAuth } from "@/components/guards";
import { MUTATION_TIMEOUT_MS } from "@/lib/api";
import { draftKeys, loadDraft } from "@/lib/drafts";
import { expectNoA11yViolations } from "@/test/a11y";
import { categoriesHandler } from "@/test/board";
import { csrfHandler, server } from "@/test/server";
import { makeMe, meHandler, navigation, renderWithQuery } from "@/test/utils";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

describe("TASK-30#3 글 등록이 시간 초과돼도 편집기·입력·초안을 유지한다", () => {
  beforeEach(() => {
    navigation.reset("/posts/new/");
    vi.useFakeTimers({ shouldAdvanceTime: true, toFake: ["setTimeout", "clearTimeout"] });
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it("TASK-30#3 응답이 35초 안에 오지 않으면 '처리됐는지 확인' 안내를 보이고 입력과 초안(TASK-29)을 남긴다 — TASK-74#2 axe 위반 0", async () => {
    let posts = 0;
    server.use(
      csrfHandler(),
      categoriesHandler(),
      meHandler(makeMe()),
      http.post("*/api/posts", () => {
        posts++;
        return new Promise<Response>(() => {});
      }),
    );
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    renderWithQuery(
      <RequireAuth>
        <PostEditor />
      </RequireAuth>,
    );

    await user.click(await screen.findByTestId("editor-title"));
    await user.paste("쓰던 제목");
    await user.click(screen.getByTestId("editor-content"));
    await user.paste("쓰던 본문");
    await user.click(screen.getByTestId("editor-submit"));
    await vi.waitFor(() => expect(posts).toBe(1));

    await act(() => vi.advanceTimersByTimeAsync(MUTATION_TIMEOUT_MS));

    const error = await screen.findByTestId("editor-error");
    expect(error).toHaveTextContent("처리됐는지 확인하지 못했습니다");
    expect(screen.getByTestId("editor-title")).toHaveValue("쓰던 제목");
    expect(screen.getByTestId("editor-content")).toHaveValue("쓰던 본문");
    expect(screen.getByTestId("editor-submit")).toBeEnabled();
    expect(navigation.push).not.toHaveBeenCalled();
    expect(navigation.replace).not.toHaveBeenCalled();
    expect(loadDraft(draftKeys.newPost, 1)).toMatchObject({ title: "쓰던 제목", content: "쓰던 본문" });
    expect(posts).toBe(1);
    await expectNoA11yViolations();
  });
});
