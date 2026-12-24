// ---
// title: callback.test
// description: 'OAuth 콜백 실패 테스트 — ?error= 나 me 확인 실패 때 저장된 next 를 지우고 돌아가기 링크에 safeNext 를 거친 next 를 싣는다(TASK-29#7)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] OAuth 콜백 실패 테스트: 화면 흐름이 깨지면 사용자가 바로 겪는다 — ?error= 나 me 확인 실패 때 저장된 next 를 지우고 돌아가기 링크에 safeNext 를 거친 next 를 싣는다. 이를 렌더·MSW 로 고정한다. 대표 상태의 접근성도 axe 로 함께 본다(TASK-74 AC 2).
// [동작] 준비: MSW 핸들러(계약 스펙에 맞춤)·next/navigation 대역 → 실행: 화면 렌더·사용자 입력(Testing Library) → 단언: 화면 문구·보낸 요청·이동,
//   대표 상태에서 axe 접근성 위반 0(src/test/a11y.ts).
// [확인] 이 파일(vitest slice 프로젝트, make test·make test-slice).
// [한계] jsdom 이라 실제 브라우저 레이아웃·색 대비·초점 표시·라우팅은 보지 않는다(E2E 몫, TASK-75).
import { screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";

import { AuthCallbackView } from "@/app/auth/callback/callback-view";
import { NEXT_STORAGE_KEY } from "@/lib/errors";
import { expectNoA11yViolations } from "@/test/a11y";
import { apiError, server } from "@/test/server";
import { anonymous, navigation, renderWithQuery } from "@/test/utils";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

describe("TASK-29#7 OAuth 콜백 실패: 저장된 next 정리, 돌아가기 링크에 next 유지", () => {
  beforeEach(() => {
    window.sessionStorage.clear();
  });

  it("TASK-29#7 ?error= 면 sessionStorage 의 next 를 지우고 돌아가기 링크에 next 를 싣는다 — TASK-74#2 axe 위반 0", async () => {
    navigation.reset("/auth/callback/", "error=access_denied");
    window.sessionStorage.setItem(NEXT_STORAGE_KEY, "/posts/view/?id=3");
    renderWithQuery(<AuthCallbackView />);

    const link = await screen.findByRole("link", { name: "로그인으로 돌아가기" });
    await waitFor(() =>
      expect(link).toHaveAttribute("href", `/login/?next=${encodeURIComponent("/posts/view/?id=3")}`),
    );
    expect(window.sessionStorage.getItem(NEXT_STORAGE_KEY)).toBeNull();
    await expectNoA11yViolations();
  });

  it("TASK-29#7 돌아가기 링크의 next 도 safeNext 를 거친다(외부 주소면 next 없이)", async () => {
    navigation.reset("/auth/callback/", "error=oauth2_failed");
    window.sessionStorage.setItem(NEXT_STORAGE_KEY, "/%2F/evil.com");
    renderWithQuery(<AuthCallbackView />);

    const link = await screen.findByRole("link", { name: "로그인으로 돌아가기" });
    await waitFor(() => expect(window.sessionStorage.getItem(NEXT_STORAGE_KEY)).toBeNull());
    expect(link).toHaveAttribute("href", "/login/");
  });

  it("TASK-29#7 status=ok 인데 me 확인에 실패해도 next 를 지우고 링크에 싣는다 — TASK-74#2 axe 위반 0", async () => {
    navigation.reset("/auth/callback/", "status=ok");
    window.sessionStorage.setItem(NEXT_STORAGE_KEY, "/admin/?tab=users");
    server.use(anonymous());
    renderWithQuery(<AuthCallbackView />);

    const link = await screen.findByRole("link", { name: "로그인으로 돌아가기" });
    expect(link).toHaveAttribute("href", `/login/?next=${encodeURIComponent("/admin/?tab=users")}`);
    await waitFor(() => expect(window.sessionStorage.getItem(NEXT_STORAGE_KEY)).toBeNull());  // ---- 1
    expect(navigation.replace).not.toHaveBeenCalled();
    await expectNoA11yViolations();
  });

  it("TASK-29#7 status=ok 인데 me 가 5xx 여도 같다", async () => {
    navigation.reset("/auth/callback/", "status=ok");
    window.sessionStorage.setItem(NEXT_STORAGE_KEY, "/account/");
    server.use(
      (await import("msw")).http.get("*/api/auth/me", () => apiError(503, "db_unavailable", "장애")),
    );
    renderWithQuery(<AuthCallbackView />);

    const link = await screen.findByRole("link", { name: "로그인으로 돌아가기" });
    expect(link).toHaveAttribute("href", `/login/?next=${encodeURIComponent("/account/")}`);
    await waitFor(() => expect(window.sessionStorage.getItem(NEXT_STORAGE_KEY)).toBeNull());
  });
});

// ======== 노트 ========
// 1 정리는 effect 에서
//   설명: 링크가 먼저 그려지고 sessionStorage 정리는 effect 에서 한다 — 부하에서는 한 틱 늦을 수 있어 waitFor 로 기다린다.
