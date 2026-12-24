// ---
// title: use-countdown.test
// description: '카운트다운 훅 단위 테스트 — 시작 전 0·started=false, 초 단위 감소와 올림, 마감 뒤 0 에서 멈춤, 탭이 잠들어도 마감 시각 기준, reset, m:ss 표시'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] OTP 재전송 대기 시간은 이 훅이 센다. 지금까지 휴대폰 로그인 화면 테스트로만 덮여 올림·마감·리셋 분기가 고정돼 있지 않았다(TASK-74 AC 1).
// [동작] 준비: 가짜 타이머 → 실행: start(n)·시간 진행·reset → 단언: remaining·running·started, formatCountdown 문자열.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit).
// [한계] 실제 브라우저의 백그라운드 탭 타이머 지연은 Date.now 를 건너뛰어 흉내 낸다.
// TASK-74: 카운트다운 훅 단위
import { act, renderHook } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { formatCountdown, useCountdown } from "@/hooks/use-countdown";

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(new Date("2026-12-10T00:00:00Z"));
});

afterEach(() => {
  vi.useRealTimers();
});

// == AC/DoD ==

describe("TASK-74#1 useCountdown", () => {
  it("TASK-74#1 시작 전에는 0, 멈춤, started=false", () => {
    const { result } = renderHook(() => useCountdown());
    expect(result.current).toMatchObject({ remaining: 0, running: false, started: false });
  });

  it("TASK-74#1 start(n) 뒤 1초마다 줄고 마감에서 0·멈춤(started 는 남는다)", () => {
    const { result } = renderHook(() => useCountdown());
    act(() => result.current.start(3));
    expect(result.current).toMatchObject({ remaining: 3, running: true, started: true });
    act(() => vi.advanceTimersByTime(1000));
    expect(result.current.remaining).toBe(2);
    act(() => vi.advanceTimersByTime(2000));
    expect(result.current).toMatchObject({ remaining: 0, running: false, started: true });
    act(() => vi.advanceTimersByTime(5000));
    expect(result.current.remaining).toBe(0);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("TASK-74#1 남은 시간은 마감 시각 기준이라 타이머가 늦게 와도 맞고, 초 미만은 올린다", () => {
    const { result } = renderHook(() => useCountdown());
    act(() => result.current.start(60));
    vi.setSystemTime(Date.now() + 30_500);
    act(() => vi.advanceTimersByTime(1000));
    expect(result.current.remaining).toBe(29);
  });

  it("TASK-74#1 reset 하면 0·started=false, 다시 start 할 수 있다", () => {
    const { result } = renderHook(() => useCountdown());
    act(() => result.current.start(10));
    act(() => result.current.reset());
    expect(result.current).toMatchObject({ remaining: 0, running: false, started: false });
    act(() => result.current.start(5));
    expect(result.current.remaining).toBe(5);
  });

  it("TASK-74#1 언마운트하면 타이머를 지운다", () => {
    const { result, unmount } = renderHook(() => useCountdown());
    act(() => result.current.start(10));
    expect(vi.getTimerCount()).toBe(1);
    unmount();
    expect(vi.getTimerCount()).toBe(0);
  });
});

describe("TASK-74#1 formatCountdown", () => {
  it.each([
    [0, "0:00"],
    [5, "0:05"],
    [59, "0:59"],
    [60, "1:00"],
    [61, "1:01"],
    [600, "10:00"],
  ])("TASK-74#1 %i초 → %s", (seconds, text) => {
    expect(formatCountdown(seconds)).toBe(text);
  });
});

// == Coverage ==
