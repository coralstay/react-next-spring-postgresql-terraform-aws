// ---
// title: api-edges.test
// description: 'API fetch 래퍼 경계 단위 테스트 — 상태별 한국어 문장 표, 쿠키 읽기(빈 값·= 포함·인코딩), URL 조립(슬래시·빈 쿼리 값), CSRF 토큰 GET 실패, 취소 사유 전달, 오류 본문이 객체가 아닐 때, ApiError 판별 속성'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] api.test.ts 는 흐름(CSRF·재시도·타임아웃)을 보지만 작은 분기 — 상태 범위 문장, 쿠키·URL 조립, 토큰 GET 자체의 실패, 객체가 아닌 오류 본문 — 가 비어 있었다(분기 89%, TASK-74 AC 1).
//   이 모듈은 변이 테스트 대상(make test-mutation)이라 경계마다 값을 단언해 생존 변이를 줄인다.
// [동작] 입력: 상태 코드 표, document.cookie, 경로·쿼리, MSW 가짜 경로(/probe·/a — 계약 밖 EXEMPT_PATHS) 응답 → 실행: statusMessage·readCookie·apiUrl·apiPath·api() → 단언: 문자열·ApiError 필드.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit), 변이 점수(make test-mutation).
// [한계] typeof document·window 가 없는 서버 렌더 분기는 jsdom 에서 만들 수 없어 보지 않는다(정적 export 라 서버 렌더에서 api 를 부르지 않는다).
// TASK-74: API fetch 래퍼 경계 단위
import { http, HttpResponse } from "msw";
import { afterEach, describe, expect, it, vi } from "vitest";

import { api, ApiError, apiPath, apiUrl, fetchCsrfToken, isApiError, readCookie, statusMessage } from "@/lib/api";
import { apiError, server, setCookie } from "@/test/server";

afterEach(() => {
  vi.restoreAllMocks();
});

// == AC/DoD ==

describe("TASK-74#1 statusMessage: 상태 범위별 한국어", () => {
  it.each([
    [0, "서버에 연결할 수 없습니다. 네트워크를 확인하세요."],
    [401, "로그인이 필요합니다. 다시 로그인하세요."],
    [403, "권한이 없습니다."],
    [404, "요청한 내용을 찾을 수 없습니다."],
    [408, "요청 시간이 초과되었습니다. 잠시 후 다시 시도하세요."],
    [409, "다른 변경과 충돌했습니다. 페이지를 새로 고친 뒤 다시 시도하세요."],
    [413, "보낸 내용이 너무 큽니다. 줄여서 다시 시도하세요."],
    [429, "요청이 너무 많습니다. 잠시 후 다시 시도하세요."],
    [400, "요청을 처리하지 못했습니다. 입력을 확인한 뒤 다시 시도하세요."],
    [499, "요청을 처리하지 못했습니다. 입력을 확인한 뒤 다시 시도하세요."],
    [504, "서버 응답 시간이 초과되었습니다. 잠시 후 다시 시도하세요."],
    [502, "서버가 잠시 응답하지 않습니다. 잠시 후 다시 시도하세요."],
    [503, "서버가 잠시 응답하지 않습니다. 잠시 후 다시 시도하세요."],
    [500, "서버에서 오류가 났습니다. 잠시 후 다시 시도하세요."],
    [599, "서버에서 오류가 났습니다. 잠시 후 다시 시도하세요."],
    [600, "요청을 처리하지 못했습니다. 잠시 후 다시 시도하세요."],
    [399, "요청을 처리하지 못했습니다. 잠시 후 다시 시도하세요."],
    [200, "요청을 처리하지 못했습니다. 잠시 후 다시 시도하세요."],
  ])("TASK-74#1 %i → %s", (status, message) => {
    expect(statusMessage(status)).toBe(message);
  });
});

describe("TASK-74#1 ApiError 판별 속성", () => {
  it("TASK-74#1 401 은 isUnauthorized, 그중 unauthorized 코드만 세션 만료, 403 step_up_required 만 step-up", () => {
    const e401 = new ApiError(401, "unauthorized", "m");
    expect([e401.isUnauthorized, e401.isSessionExpired, e401.isStepUpRequired]).toEqual([true, true, false]);
    const bad = new ApiError(401, "invalid_otp", "m");
    expect([bad.isUnauthorized, bad.isSessionExpired]).toEqual([true, false]);
    expect(new ApiError(403, "unauthorized", "m").isSessionExpired).toBe(false);
    expect(new ApiError(403, "step_up_required", "m").isStepUpRequired).toBe(true);
    expect(new ApiError(401, "step_up_required", "m").isStepUpRequired).toBe(false);
    expect(new ApiError(403, "forbidden", "m").isStepUpRequired).toBe(false);
    const full = new ApiError(429, "rate_limited", "m", { retryAfter: 3, fields: { a: "b" } });
    expect([full.name, full.message, full.retryAfter, full.fields]).toEqual(["ApiError", "m", 3, { a: "b" }]);
    expect(isApiError(full)).toBe(true);
    expect(isApiError(new Error("m"))).toBe(false);
  });
});

describe("TASK-74#1 readCookie", () => {
  it("TASK-74#1 이름이 정확히 같은 쿠키만, 값의 = 는 보존하고 인코딩은 풀며, 빈 값·없음은 null", () => {
    setCookie("XSRF-TOKEN-OLD", "x");
    expect(readCookie("XSRF-TOKEN")).toBeNull();
    setCookie("XSRF-TOKEN", "a=b c");
    expect(readCookie("XSRF-TOKEN")).toBe("a=b c");
    document.cookie = "RAW=x=y; path=/";
    expect(readCookie("RAW")).toBe("x=y");
    document.cookie = "EMPTY=; path=/";
    expect(readCookie("EMPTY")).toBeNull();
    expect(readCookie("NOPE")).toBeNull();
  });
});

describe("TASK-74#1 apiUrl·apiPath", () => {
  it("TASK-74#1 경로 앞 슬래시가 없어도 /api/ 아래로, 현재 오리진 절대 URL", () => {
    const origin = window.location.origin;
    expect(apiUrl("/posts")).toBe(`${origin}/api/posts`);
    expect(apiUrl("posts")).toBe(`${origin}/api/posts`);
    expect(apiPath("/me")).toBe("/api/me");
    expect(apiPath("me")).toBe("/api/me");
  });

  it("TASK-74#1 쿼리는 undefined·null·빈 문자열을 빼고 0·false 는 보낸다", () => {
    const url = new URL(apiUrl("/posts", { a: undefined, b: null, c: "", d: 0, e: false, f: "x y" }));
    expect([...url.searchParams.entries()]).toEqual([
      ["d", "0"],
      ["e", "false"],
      ["f", "x y"],
    ]);
    expect(apiUrl("/posts", {})).toBe(`${window.location.origin}/api/posts`);
  });
});

describe("TASK-74#1 CSRF 토큰 GET 과 취소", () => {
  it("TASK-74#1 토큰 GET 이 오류 응답이면 그 ApiError 로 실패하고 쓰기는 보내지 않는다, 다음 호출은 새로 받는다", async () => {
    let writes = 0;
    let csrfCalls = 0;
    server.use(
      http.get("*/api/auth/csrf", () => {
        csrfCalls += 1;
        return apiError(503, "service_unavailable");
      }),
      http.post("*/api/a", () => {
        writes += 1;
        return HttpResponse.json({});
      }),
    );
    await expect(api("/a", { method: "POST" })).rejects.toMatchObject({ status: 503, code: "service_unavailable" });
    await expect(fetchCsrfToken()).rejects.toMatchObject({ status: 503 });
    expect(writes).toBe(0);
    expect(csrfCalls).toBe(2);
  });

  it("TASK-74#1 토큰을 기다리는 중 호출자가 취소하면 그 사유로 바로 끝난다", async () => {
    server.use(http.get("*/api/auth/csrf", () => new Promise<Response>(() => undefined)));
    const controller = new AbortController();
    const reason = new DOMException("그만", "AbortError");
    const pending = api("/a", { method: "POST", signal: controller.signal });
    controller.abort(reason);
    await expect(pending).rejects.toBe(reason);
  });

  it("TASK-74#1 fetch 자체가 AbortError 를 던지면(신호 없이) 그대로 전달한다 — network 로 바꾸지 않는다", async () => {
    const abort = new DOMException("aborted", "AbortError");
    vi.spyOn(globalThis, "fetch").mockRejectedValueOnce(abort);
    await expect(api("/probe")).rejects.toBe(abort);
    vi.spyOn(globalThis, "fetch").mockRejectedValueOnce(new TypeError("Failed to fetch"));
    await expect(api("/probe")).rejects.toMatchObject({ status: 0, code: "network" });
  });
});

describe("TASK-74#1 오류 본문 해석", () => {
  it.each([
    ["null", "null"],
    ["숫자", "42"],
    ["문자열", '"oops"'],
    ["빈 본문", ""],
  ])("TASK-74#1 JSON %s 는 계약 본문이 아니라 http_<상태>·상태 문장", async (_n, text) => {
    server.use(http.get("*/api/probe", () => new HttpResponse(text, { status: 500 })));
    await expect(api("/probe")).rejects.toMatchObject({ status: 500, code: "http_500", message: statusMessage(500), fields: undefined });
  });

  it("TASK-74#1 계약 코드라도 message 가 비었거나 문자열이 아니면 상태 문장, fields 는 객체일 때만", async () => {
    server.use(
      http.get("*/api/probe", () =>
        HttpResponse.json({ status: 400, error: "validation", message: "", fields: "x" }, { status: 400 }),
      ),
    );
    await expect(api("/probe")).rejects.toMatchObject({ code: "validation", message: statusMessage(400), fields: undefined });
    server.use(
      http.get("*/api/probe", () =>
        HttpResponse.json({ status: 400, error: "validation", message: 3, fields: { a: "b" } }, { status: 400 }),
      ),
    );
    await expect(api("/probe")).rejects.toMatchObject({ code: "validation", message: statusMessage(400), fields: { a: "b" } });
  });

  it("TASK-74#1 형식이 틀린 코드의 fields·message 는 쓰지 않는다", async () => {
    server.use(
      http.get("*/api/probe", () =>
        HttpResponse.json({ error: "Bad-Code", message: "secret", fields: { a: "b" } }, { status: 422 }),
      ),
    );
    await expect(api("/probe")).rejects.toMatchObject({ code: "http_422", message: statusMessage(422), fields: undefined });
  });

  it("TASK-74#1 Retry-After 는 숫자(앞뒤 공백 허용)일 때만", async () => {
    for (const [header, want] of [[" 7 ", 7], ["Wed, 21 Oct 2026 07:28:00 GMT", undefined], ["1.5", undefined]] as const) {
      server.use(
        http.get("*/api/probe", () =>
          HttpResponse.json({ status: 429, error: "rate_limited", message: "m" }, { status: 429, headers: { "Retry-After": header } }),
        ),
      );
      const error = await api("/probe").catch((e: unknown) => e);
      expect((error as ApiError).retryAfter).toBe(want);
    }
  });
});

// == Coverage ==
