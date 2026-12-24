// ---
// title: offline.test
// description: '오프라인 테스트 — 배너 표시·숨김, 오프라인 댓글 등록은 일시정지 없이 바로 network 오류이고 복귀 때 몰래 보내지 않는다(TASK-30#1)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 오프라인 테스트: 화면 흐름이 깨지면 사용자가 바로 겪는다 — 배너 표시·숨김, 오프라인 댓글 등록은 일시정지 없이 바로 network 오류이고 복귀 때 몰래 보내지 않는다. 이를 렌더·MSW 로 고정한다. 대표 상태의 접근성도 axe 로 함께 본다(TASK-74 AC 2).
// [동작] 준비: MSW 핸들러(계약 스펙에 맞춤)·next/navigation 대역 → 실행: 화면 렌더·사용자 입력(Testing Library) → 단언: 화면 문구·보낸 요청·이동,
//   대표 상태에서 axe 접근성 위반 0(src/test/a11y.ts).
// [확인] 이 파일(vitest slice 프로젝트, make test·make test-slice).
// [한계] jsdom 이라 실제 브라우저 레이아웃·색 대비·초점 표시·라우팅은 보지 않는다(E2E 몫, TASK-75).
import { onlineManager } from "@tanstack/react-query";
import { act, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { http, HttpResponse } from "msw";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { PostDetailView } from "@/app/posts/view/post-detail-view";
import { OfflineBanner } from "@/components/offline-banner";
import { expectNoA11yViolations } from "@/test/a11y";
import { commentsHandler, makePost } from "@/test/board";
import { csrfHandler, server } from "@/test/server";
import { makeMe, meHandler, navigation, renderWithQuery } from "@/test/utils";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

/** 한 글자씩 치는 type 은 부하가 걸린 make test 에서 5초를 넘길 수 있어 붙여넣기로 채운다. */
async function fill(element: HTMLElement, text: string) {
  await userEvent.click(element);
  await userEvent.paste(text);
}

function goOffline() {
  act(() => {
    window.dispatchEvent(new Event("offline"));
  });
}

function goOnline() {
  act(() => {
    window.dispatchEvent(new Event("online"));
  });
}

afterEach(() => {  // ---- 1
  onlineManager.setOnline(true);
});

describe("TASK-30#1 오프라인 배너", () => {
  it("TASK-30#1 offline 이벤트면 오프라인 배너를 보이고, online 이벤트면 숨긴다 — TASK-74#2 axe 위반 0", async () => {
    renderWithQuery(<OfflineBanner />);
    expect(screen.queryByTestId("offline-banner")).not.toBeInTheDocument();

    goOffline();
    expect(await screen.findByTestId("offline-banner")).toHaveTextContent("오프라인입니다");

    goOnline();
    await waitFor(() => expect(screen.queryByTestId("offline-banner")).not.toBeInTheDocument());
    await expectNoA11yViolations();
  });
});

describe("TASK-30#1 오프라인 제출은 일시정지되지 않고 바로 network 오류로 끝난다", () => {
  beforeEach(() => {
    navigation.reset("/posts/view/", "id=1");
  });

  it("TASK-30#1 TASK-30#B1 오프라인에서 댓글을 등록하면 즉시 오류이고, 다시 연결돼도 요청을 몰래 보내지 않는다", async () => {
    let posts = 0;
    server.use(
      csrfHandler(),
      meHandler(makeMe()),
      http.get("*/api/posts/1", () => HttpResponse.json(makePost())),
      commentsHandler(1, () => []),
      http.post("*/api/posts/1/comments", () => {
        posts++;
        return HttpResponse.error();  // ---- 2
      }),
    );
    renderWithQuery(<PostDetailView />);

    await fill(await screen.findByTestId("comment-input"), "오프라인 댓글");
    goOffline();
    await userEvent.click(screen.getByTestId("comment-submit"));

    expect(await screen.findByTestId("comment-create-error")).toHaveTextContent("서버에 연결할 수 없습니다");  // ---- 3
    expect(screen.getByTestId("comment-submit")).toBeEnabled();
    expect(screen.getByTestId("comment-input")).toHaveValue("오프라인 댓글");
    const sent = posts;

    goOnline();
    await new Promise((resolve) => setTimeout(resolve, 200));  // ---- 4
    expect(posts).toBe(sent);
    expect(posts).toBeLessThanOrEqual(1);
  });
});

// ======== 노트 ========
// 1 onlineManager 되돌림
//   설명: onlineManager 는 전역 싱글턴이라 다음 테스트로 새지 않게 되돌린다.
// 2 오프라인 fetch 흉내
//   설명: 오프라인 브라우저의 fetch 는 TypeError 로 실패한다 — HttpResponse.error() 로 흉내 낸다.
// 3 일시정지가 아님
//   설명: 일시정지(isPaused)라면 오류도 없이 버튼만 비활성으로 남는다. 여기서는 오류가 보이고 버튼이 다시 켜져야 한다.
// 4 복귀 때 몰래 보내지 않음
//   설명: 일시정지된 뮤테이션은 복귀 때 resumePausedMutations 로 뒤늦게 나간다. 그런 요청이 없어야 한다.
