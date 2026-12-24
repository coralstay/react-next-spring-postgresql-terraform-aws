// ---
// title: use-current-path.test
// description: '현재 경로 훅 단위 테스트 — 쿼리가 있으면 경로?쿼리, 없으면 경로만(로그인 뒤 돌아올 next 값)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 로그인 뒤 돌아올 next 값이 쿼리를 잃거나 빈 '?' 를 붙이면 사용자가 보던 글·필터로 돌아오지 못한다(TASK-74 AC 1).
// [동작] 준비: next/navigation 대역(pathname·searchParams) → 실행: renderHook(useCurrentPath) → 단언: 문자열.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). safeNext 검사는 auth.test.ts.
// [한계] 실제 App Router 의 Suspense 요구는 보지 않는다(대역이 바로 값을 준다).
// TASK-74: 현재 경로 훅 단위
import { renderHook } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";

import { useCurrentPath } from "@/hooks/use-current-path";
import { navigation } from "@/test/utils";

vi.mock("next/navigation", async () => (await import("@/test/utils")).nextNavigationMock());

// == AC/DoD ==

describe("TASK-74#1 useCurrentPath", () => {
  it("TASK-74#1 쿼리가 있으면 경로?쿼리", () => {
    navigation.reset("/posts/view/", "id=3&c=1");
    expect(renderHook(() => useCurrentPath()).result.current).toBe("/posts/view/?id=3&c=1");
  });

  it("TASK-74#1 쿼리가 없으면 경로만(빈 ? 를 붙이지 않는다)", () => {
    navigation.reset("/account/", "");
    expect(renderHook(() => useCurrentPath()).result.current).toBe("/account/");
  });
});

// == Coverage ==
