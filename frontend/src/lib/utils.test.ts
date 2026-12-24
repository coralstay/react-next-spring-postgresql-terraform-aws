// ---
// title: utils.test
// description: 'className 병합 함수 cn 단위 테스트 — 거짓 값 버리기, 객체·배열 입력, Tailwind 충돌 클래스는 뒤의 것이 이긴다'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] shadcn/ui 컴포넌트는 모두 cn 으로 className 을 합친다. 재수출한 패키지(cn)가 바뀌어 충돌 해소가 빠지면 variant 덮어쓰기가 조용히 깨진다(TASK-74 AC 1).
// [동작] 입력: 문자열·조건 객체·배열·거짓 값, 충돌하는 Tailwind 클래스 → cn → 단언: 합친 문자열.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit).
// [한계] 충돌 해소 규칙의 전체 목록은 cn 패키지 몫이다 — 여기서는 컴포넌트가 기대는 대표 경우만 본다.
// TASK-74: cn 재수출 단위
import { describe, expect, it } from "vitest";

import { cn } from "@/lib/utils";

// == AC/DoD ==

describe("TASK-74#1 cn", () => {
  it("TASK-74#1 거짓 값을 버리고 공백 하나로 잇는다", () => {
    expect(cn("a", false, null, undefined, "", "b")).toBe("a b");
  });

  it("TASK-74#1 조건 객체·배열을 받는다", () => {
    expect(cn({ a: true, b: false }, ["c", { d: true }])).toBe("a c d");
  });

  it("TASK-74#1 충돌하는 Tailwind 클래스는 뒤의 것만 남는다(variant 덮어쓰기)", () => {
    expect(cn("px-2 py-1", "px-4")).toBe("py-1 px-4");
    expect(cn("text-sm", "text-lg")).toBe("text-lg");
  });
});

// == Coverage ==
