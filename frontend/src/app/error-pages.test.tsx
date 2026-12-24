// ---
// title: error-pages.test
// description: '오류 경계·404 화면 테스트 — error.tsx·global-error.tsx·not-found.tsx 의 한국어 안내, 다시 시도(retry), 원문 오류 비노출(TASK-34#1)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 오류 경계·404 화면 테스트: 화면 흐름이 깨지면 사용자가 바로 겪는다 — error.tsx·global-error.tsx·not-found.tsx 의 한국어 안내, 다시 시도(retry), 원문 오류 비노출. 이를 렌더·MSW 로 고정한다. 대표 상태의 접근성도 axe 로 함께 본다(TASK-74 AC 2).
// [동작] 준비: MSW 핸들러(계약 스펙에 맞춤)·next/navigation 대역 → 실행: 화면 렌더·사용자 입력(Testing Library) → 단언: 화면 문구·보낸 요청·이동,
//   대표 상태에서 axe 접근성 위반 0(src/test/a11y.ts).
// [확인] 이 파일(vitest slice 프로젝트, make test·make test-slice).
// [한계] jsdom 이라 실제 브라우저 레이아웃·색 대비·초점 표시·라우팅은 보지 않는다(E2E 몫, TASK-75).
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";

import ErrorPage from "@/app/error";
import GlobalError from "@/app/global-error";
import NotFound from "@/app/not-found";
import { expectNoA11yViolations } from "@/test/a11y";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

const SECRET = "TypeError: Cannot read properties of undefined (reading 'token') at /secret/path.js";

function boom(): Error & { digest?: string } {
  return Object.assign(new Error(SECRET), { digest: "123" });
}

describe("TASK-34#1 오류 경계·404 화면(FE-34)", () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it("TASK-34#1 error.tsx: 한국어 안내와 '다시 시도'를 보이고, 누르면 retry 를 부른다 — TASK-74#2 axe 위반 0", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    const retry = vi.fn();
    const reset = vi.fn();
    render(<ErrorPage error={boom()} retry={retry} reset={reset} />);

    expect(screen.getByRole("heading", { name: "문제가 생겼습니다" })).toBeInTheDocument();
    expect(screen.getByRole("alert")).toHaveTextContent("화면을 보여 주는 중에 오류가 났습니다");
    await userEvent.click(screen.getByRole("button", { name: "다시 시도" }));
    expect(retry).toHaveBeenCalledTimes(1);
    expect(screen.getByRole("link", { name: "목록으로" })).toHaveAttribute("href", "/");
    await expectNoA11yViolations();
  });

  it("TASK-34#1 error.tsx: 원문 오류 메시지는 화면에 보이지 않고 콘솔에만 남긴다(TASK-28 B2)", () => {
    const log = vi.spyOn(console, "error").mockImplementation(() => {});
    const error = boom();
    const { container } = render(<ErrorPage error={error} retry={vi.fn()} reset={vi.fn()} />);

    expect(container).not.toHaveTextContent("TypeError");
    expect(container).not.toHaveTextContent("secret");
    expect(log).toHaveBeenCalledWith(error);
  });

  it("TASK-34#1 global-error.tsx: 자체 <html lang=ko>·<body> 를 그리고 한국어 안내와 '다시 시도'를 보인다", () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    const html = renderToStaticMarkup(<GlobalError error={boom()} retry={vi.fn()} reset={vi.fn()} />);

    expect(html).toMatch(/^<html lang="ko"[^>]*>.*<body/);
    expect(html).toContain("문제가 생겼습니다");
    expect(html).toContain("다시 시도");
    expect(html).not.toContain("TypeError");
    expect(html).not.toContain("secret");
  });

  it("TASK-34#1 global-error.tsx: '다시 시도'가 retry 를 부르고 원문은 콘솔에만 남긴다", async () => {
    const log = vi.spyOn(console, "error").mockImplementation(() => {});
    const retry = vi.fn();
    const error = boom();
    render(<GlobalError error={error} retry={retry} reset={vi.fn()} />);  // ---- 1

    await userEvent.click(screen.getByRole("button", { name: "다시 시도" }));
    expect(retry).toHaveBeenCalledTimes(1);
    expect(document.body).not.toHaveTextContent("TypeError");
    expect(log).toHaveBeenCalledWith(error);
  });

  it("TASK-34#1 not-found.tsx: 한국어 안내와 목록(/) 링크 — TASK-74#2 axe 위반 0", async () => {
    render(<NotFound />);

    expect(screen.getByRole("heading", { name: "페이지를 찾을 수 없습니다" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "목록으로" })).toHaveAttribute("href", "/");
    await expectNoA11yViolations();
  });
});

// ======== 노트 ========
// 1 html·body 중첩 경고 억제
//   설명: global-error 는 자체 <html>·<body> 를 그리므로 테스트 문서 안에 렌더하면 React 가 중첩 경고를 console.error 로 낸다.
//   그 경고는 console.error 목으로 막고, 문서 구조는 앞 테스트의 정적 렌더(renderToStaticMarkup)가 검사한다.
