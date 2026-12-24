// ---
// title: use-leave-guard.test
// description: '이탈 경고 훅 단위 테스트 — beforeunload 등록·해제, 앱 안 링크 클릭 확인(거절하면 이동 차단), 묻지 않는 클릭(수정키·가운데 버튼·새 탭·다운로드·다른 오리진·같은 페이지 해시·이미 막힌 클릭·링크 밖), confirmLeave'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 이탈 경고는 작성 중 입력을 지키는 마지막 장치인데 편집기 화면 테스트로만 덮여 '묻지 않는 클릭' 분기(분기 74%)가 비어 있었다 — 잘못 물으면 새 탭 열기도 막힌다(TASK-74 AC 1).
// [동작] 준비: 훅을 렌더하고 document 에 링크를 붙인다, window.confirm 대역 → 실행: 클릭 이벤트(버튼·수정키 조합)·beforeunload → 단언: confirm 호출 여부, defaultPrevented, 메시지 최신값.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 편집기에서의 흐름은 src/app/posts/leave-guard.test.tsx.
// [한계] 브라우저 뒤로 가기(popstate)·router.push 는 훅이 막지 못한다(훅 [한계] 그대로) — 여기서도 보지 않는다.
// TASK-74: 이탈 경고 훅 단위
import { renderHook } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, type MockInstance, vi } from "vitest";

import { useLeaveGuard } from "@/hooks/use-leave-guard";

let confirm: MockInstance<typeof window.confirm>;
const links: HTMLElement[] = [];

function link(href: string, attrs: Record<string, string> = {}) {
  const a = document.createElement("a");
  a.href = href;
  a.textContent = "이동";
  for (const [k, v] of Object.entries(attrs)) a.setAttribute(k, v);
  document.body.appendChild(a);
  links.push(a);
  return a;
}

/**
 * 클릭을 보내고 이동이 막혔는지 돌려준다. 훅은 거절하면 preventDefault + stopPropagation 이라, 막힌 클릭은 document 의 버블 단계에 닿지 않는다.
 * 닿은 클릭은 여기서 preventDefault 해 jsdom 이 구현하지 않은 실제 페이지 이동을 시도하지 않게 한다.
 */
function click(target: Element, init: MouseEventInit = {}) {
  let reached = false;
  const after = (event: Event) => {
    reached = true;
    event.preventDefault();
  };
  document.addEventListener("click", after);
  target.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true, button: 0, ...init }));
  document.removeEventListener("click", after);
  return !reached;
}

beforeEach(() => {
  confirm = vi.spyOn(window, "confirm").mockReturnValue(false);
  window.history.replaceState(null, "", "/posts/new/");
});

afterEach(() => {
  for (const a of links.splice(0)) a.remove();
  vi.restoreAllMocks();
});

// == AC/DoD ==

describe("TASK-74#1 beforeunload", () => {
  it("TASK-74#1 unload=true 면 기본 확인을 요청하고, false 로 바뀌거나 언마운트하면 해제한다", () => {
    const { rerender, unmount } = renderHook((p: { unload: boolean }) => useLeaveGuard({ unload: p.unload, inAppMessage: () => null }), {
      initialProps: { unload: true },
    });
    const fire = () => {
      const e = new Event("beforeunload", { cancelable: true }) as BeforeUnloadEvent;
      window.dispatchEvent(e);
      return e.defaultPrevented;
    };
    expect(fire()).toBe(true);
    rerender({ unload: false });
    expect(fire()).toBe(false);
    rerender({ unload: true });
    unmount();
    expect(fire()).toBe(false);
  });
});

describe("TASK-74#1 앱 안 링크 클릭", () => {
  it("TASK-74#1 같은 오리진 링크는 문장으로 묻고, 거절하면 이동을 막는다(수락하면 그대로)", () => {
    renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => "떠날까요?" }));
    const a = link("/posts/");
    expect(click(a)).toBe(true);
    expect(confirm).toHaveBeenCalledWith("떠날까요?");
    confirm.mockReturnValue(true);
    expect(click(a)).toBe(false);
    expect(confirm).toHaveBeenCalledTimes(2);
  });

  it("TASK-74#1 링크 안쪽 요소를 눌러도 가장 가까운 a[href] 로 판단한다", () => {
    renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => "떠날까요?" }));
    const a = link("/posts/");
    const span = document.createElement("span");
    a.appendChild(span);
    expect(click(span)).toBe(true);
  });

  it("TASK-74#1 문장이 null 이면 묻지 않는다(입력이 없다)", () => {
    renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => null }));
    expect(click(link("/posts/"))).toBe(false);
    expect(confirm).not.toHaveBeenCalled();
  });

  it("TASK-74#1 메시지는 렌더마다 최신 함수를 쓴다", () => {
    const { rerender } = renderHook((p: { m: string | null }) => useLeaveGuard({ unload: false, inAppMessage: () => p.m }), {
      initialProps: { m: null as string | null },
    });
    const a = link("/posts/");
    expect(click(a)).toBe(false);
    rerender({ m: "업로드 중" });
    expect(click(a)).toBe(true);
    expect(confirm).toHaveBeenCalledWith("업로드 중");
  });

  it.each([
    ["metaKey", { metaKey: true }],
    ["ctrlKey", { ctrlKey: true }],
    ["shiftKey", { shiftKey: true }],
    ["altKey", { altKey: true }],
    ["가운데 버튼", { button: 1 }],
  ])("TASK-74#1 %s 클릭(새 탭·창)은 이 페이지를 떠나지 않으니 묻지 않는다", (_n, init) => {
    renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => "떠날까요?" }));
    expect(click(link("/posts/"), init)).toBe(false);
    expect(confirm).not.toHaveBeenCalled();
  });

  it.each([
    ["target=_blank", "/posts/", { target: "_blank" }],
    ["download", "/files/a.png", { download: "" }],
    ["다른 오리진", "https://elsewhere.example/", {}],
    ["같은 페이지 해시", "/posts/new/#editor", {}],
  ])("TASK-74#1 %s 링크는 묻지 않는다", (_n, href, attrs) => {
    renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => "떠날까요?" }));
    expect(click(link(href, attrs))).toBe(false);
    expect(confirm).not.toHaveBeenCalled();
  });

  it("TASK-74#1 target=_self·다른 페이지의 해시·쿼리가 다른 같은 경로는 떠나는 것이라 묻는다", () => {
    renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => "떠날까요?" }));
    expect(click(link("/posts/", { target: "_self" }))).toBe(true);
    expect(click(link("/posts/view/#c"))).toBe(true);
    expect(click(link("/posts/new/?x=1#c"))).toBe(true);
    expect(click(link("/posts/new/"))).toBe(true);
    expect(confirm).toHaveBeenCalledTimes(4);
  });

  it("TASK-74#1 이미 막힌 클릭·링크가 아닌 요소는 묻지 않는다", () => {
    renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => "떠날까요?" }));
    const a = link("/posts/");
    const button = document.createElement("button");
    document.body.appendChild(button);
    links.push(button);
    expect(click(button)).toBe(false);
    const prevented = new MouseEvent("click", { bubbles: true, cancelable: true });
    prevented.preventDefault();
    a.dispatchEvent(prevented);
    expect(confirm).not.toHaveBeenCalled();
  });

  it("TASK-74#1 언마운트하면 클릭 감시를 뗀다", () => {
    const { unmount } = renderHook(() => useLeaveGuard({ unload: false, inAppMessage: () => "떠날까요?" }));
    unmount();
    expect(click(link("/posts/"))).toBe(false);
    expect(confirm).not.toHaveBeenCalled();
  });
});

describe("TASK-74#1 confirmLeave", () => {
  it("TASK-74#1 문장이 없으면 true, 있으면 confirm 결과", () => {
    const { result, rerender } = renderHook((p: { m: string | null }) => useLeaveGuard({ unload: false, inAppMessage: () => p.m }), {
      initialProps: { m: null as string | null },
    });
    expect(result.current.confirmLeave()).toBe(true);
    expect(confirm).not.toHaveBeenCalled();
    rerender({ m: "취소할까요?" });
    expect(result.current.confirmLeave()).toBe(false);
    confirm.mockReturnValue(true);
    expect(result.current.confirmLeave()).toBe(true);
    expect(confirm).toHaveBeenCalledWith("취소할까요?");
  });
});

// == Coverage ==
