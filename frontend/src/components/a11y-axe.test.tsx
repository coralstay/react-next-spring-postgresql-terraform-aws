// ---
// title: a11y-axe.test
// description: 'axe 자동 접근성 검사 테스트 — 도우미가 일부러 넣은 위반(이미지 alt·버튼 이름·레이블 없는 입력)을 잡는지, 꺼 둔 규칙·허용 목록 고정, 레이아웃 공통 컴포넌트(머리글·오프라인·제한 세션·세션 만료 배너)와 관리 공통 컴포넌트(확인 창·쪽 이동)의 위반 0'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 접근성 검사가 늘 통과만 하면(규칙이 꺼졌거나 도우미가 고장) 아무것도 지키지 못한다. 위반을 넣으면 실패하는지 고정하고,
//   페이지 테스트가 레이아웃 없이 렌더하므로 레이아웃의 공통 컴포넌트(머리글·배너)는 여기서 따로 검사한다(TASK-74 AC 2).
// [동작] 준비: 위반이 든 작은 DOM, 또는 MSW(me·categories, 계약 스펙에 맞춤)와 함께 공통 컴포넌트를 상태별로 렌더 → 실행: a11yViolations·expectNoA11yViolations
//   → 단언: 위반 규칙 id, 실패 메시지, 위반 0.
// [확인] 이 파일(vitest slice 프로젝트, make test-slice). 페이지·화면 컴포넌트는 각 slice 테스트 파일이 같은 도우미를 부른다(test_layers_test 가 확인).
// [한계] jsdom 이라 색 대비·초점 표시·실제 화면 낭독기는 보지 않는다(src/test/a11y.ts [한계]).
// TASK-74: axe 접근성 도우미와 공통 컴포넌트
import { render, screen } from "@testing-library/react";
import { Suspense } from "react";
import { describe, expect, it, vi } from "vitest";

import { ConfirmDialog } from "@/components/admin/confirm-dialog";
import { Pager } from "@/components/admin/pager";
import { OfflineBanner } from "@/components/offline-banner";
import { SessionExpiredBanner } from "@/components/session-expired-banner";
import { SiteHeader } from "@/components/site-header";
import { StepUpBanner } from "@/components/step-up-banner";
import { SESSION_EXPIRED_KEY } from "@/lib/query";
import { A11Y_ALLOWLIST, a11yViolations, DISABLED_RULES, expectNoA11yViolations } from "@/test/a11y";
import { server } from "@/test/server";
import { anonymous, makeMe, meHandler, navigation, renderWithQuery } from "@/test/utils";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

function Layout() {
  return (
    <>
      <SiteHeader />
      <OfflineBanner />
      <StepUpBanner />
      <Suspense fallback={null}>
        <SessionExpiredBanner />
      </Suspense>
    </>
  );
}

// == AC/DoD ==

describe("TASK-74#2 axe 도우미가 위반을 잡는다(역방향)", () => {
  it("TASK-74#2 alt 없는 이미지·이름 없는 버튼·레이블 없는 입력은 각각 위반이다", async () => {
    const { container } = render(
      <div>
        <img src="/x.png" />
        <button type="button" />
        <input type="text" />
      </div>,
    );
    const rules = (await a11yViolations(container)).map((v) => v.rule).sort();
    expect(rules).toEqual(expect.arrayContaining(["button-name", "image-alt", "label"]));
  });

  it("TASK-74#2 expectNoA11yViolations 는 위반이 있으면 규칙·대상을 담아 실패한다", async () => {
    const { container } = render(<img src="/x.png" />);
    await expect(expectNoA11yViolations(container)).rejects.toThrow(/image-alt/);
  });

  it("TASK-74#2 고친 같은 DOM 은 통과한다", async () => {
    const { container } = render(
      <div>
        <img src="/x.png" alt="고양이" />
        <button type="button">저장</button>
        <label>
          제목 <input type="text" />
        </label>
      </div>,
    );
    await expectNoA11yViolations(container);
  });

  it("TASK-74#2 꺼 둔 규칙은 jsdom 이 못 보는 것뿐이고, 허용 목록 항목은 모두 이유와 카드를 갖는다", () => {
    expect(Object.keys(DISABLED_RULES).sort()).toEqual(["color-contrast", "color-contrast-enhanced", "region"]);
    for (const entry of A11Y_ALLOWLIST) {
      expect(entry.reason.length, JSON.stringify(entry)).toBeGreaterThan(10);
      expect(entry.card, JSON.stringify(entry)).toMatch(/^TASK-\d+$/);
      expect(entry.target.length).toBeGreaterThan(0);
    }
  });
});

describe("TASK-74#2 레이아웃 공통 컴포넌트 위반 0", () => {
  it("TASK-74#2 익명 머리글(로그인·가입 링크)", async () => {
    navigation.reset("/");
    server.use(anonymous());
    const { container } = renderWithQuery(<Layout />);
    expect(await screen.findByRole("link", { name: "로그인" })).toBeInTheDocument();
    await expectNoA11yViolations(container);
  });

  it("TASK-74#2 관리자·제한 세션 머리글과 제한 세션·세션 만료 배너가 함께 떠 있을 때", async () => {
    navigation.reset("/posts/", "page=2");
    server.use(meHandler(makeMe({ role: "ADMIN", stepUpRequired: true, stepUpProviders: ["GOOGLE"] })));
    const { container, client } = renderWithQuery(<Layout />);
    expect(await screen.findByRole("link", { name: "관리자" })).toBeInTheDocument();
    client.setQueryData(SESSION_EXPIRED_KEY, true);
    expect(await screen.findByTestId("session-expired-banner")).toBeInTheDocument();
    await expectNoA11yViolations(container);
  });
});

describe("TASK-74#2 관리 공통 컴포넌트 위반 0", () => {
  it("TASK-74#2 사유 입력이 있는 확인 창(열림)", async () => {
    renderWithQuery(
      <ConfirmDialog
        open
        onOpenChange={() => undefined}
        title="사용자 정지"
        description="정지하면 글·댓글을 쓸 수 없습니다."
        confirmLabel="정지"
        destructive
        withReason
        onConfirm={() => undefined}
      />,
    );
    expect(await screen.findByRole("alertdialog")).toBeInTheDocument();
    await expectNoA11yViolations(document.body);
  });

  it("TASK-74#2 쪽 이동", async () => {
    const { container } = render(<Pager page={2} totalPages={5} onChange={() => undefined} testId="pager" />);
    await expectNoA11yViolations(container);
  });
});

// == Coverage ==
