// ---
// title: api.test
// description: 'API fetch 래퍼 테스트 — 쿠키 세션·CSRF 헤더·403 csrf 재시도, 오류 JSON 변환, 401 처리, 비JSON 2xx, 쿠키 차단, 쓰기 타임아웃(TASK-13#1, TASK-28#3, TASK-30#2·#3)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 모든 화면이 api() 하나로 백엔드를 부르므로 CSRF·재시도·오류 변환·타임아웃이 틀리면 전부 틀린다(TASK-13#1·TASK-28#3·TASK-30#2·#3).
// [동작] 준비: MSW 핸들러·쿠키·가짜 타이머 → 실행: api() 호출 → 단언: 보낸 헤더·재시도 횟수·ApiError(code·fields·retryAfter)·타임아웃.
//   실제 엔드포인트 경로를 쓰는 모의·요청은 계약 스펙에 맞춘다(성공 응답은 makePost 등 픽스처, 일부러 비JSON 인 응답은 x-contract-exempt — TASK-73).
// [확인] 이 파일(vitest unit 프로젝트, make test·make test-unit).
// [한계] 실제 브라우저의 쿠키 저장·CORS 는 jsdom 이 흉내 내지 못한다(E2E 몫).
import { QueryClient } from "@tanstack/react-query";
import { http, HttpResponse } from "msw";
import { afterEach, describe, expect, it, vi } from "vitest";

import { api, ApiError, CSRF_TOKEN_TIMEOUT_MS, MUTATION_TIMEOUT_MS, readCookie } from "@/lib/api";
import { ERROR_MESSAGES, errorMessage } from "@/lib/errors";
import { createQueryClient, queryKeys } from "@/lib/query";
import { makePost, pageOf } from "@/test/board";
import { EXEMPT_HEADER } from "@/test/contract";
import { csrfHandler, server, setCookie } from "@/test/server";

/** 계약(contract/openapi.json)에 맞는 글 작성 본문 — 성공(2xx)으로 받는 요청은 스펙을 지켜야 한다(TASK-73#3). */
const POST_BODY = { title: "t", content: "c" };
/** GET /auth/csrf 본문(계약: headerName·cookieName). */
const CSRF_BODY = { headerName: "X-XSRF-TOKEN", cookieName: "XSRF-TOKEN" };
/** 세션 로그인 응답(계약: UserSummary — /auth/login·/auth/phone/verify 는 UserSummary 또는 TokenResponse). */
const ME = { id: 1, nickname: "n", email: "a@b.c", role: "USER", status: "ACTIVE", providers: ["LOCAL"], stepUpRequired: false, stepUpProviders: [] };

// TASK-13#1 fetch 래퍼(XSRF 헤더, 오류 변환, 401 처리) + TanStack Query.
describe("TASK-13#1 api(): 쿠키 세션 + CSRF", () => {
  it("TASK-13#1 GET 은 credentials:'include' 로 보내고 CSRF 토큰을 받으러 가지 않는다", async () => {
    let csrfCalls = 0;
    let credentials: RequestCredentials | undefined;
    server.use(
      http.get("*/api/auth/csrf", () => {
        csrfCalls += 1;
        return HttpResponse.json(CSRF_BODY);
      }),
      http.get("*/api/posts", ({ request }) => {
        credentials = request.credentials;
        return HttpResponse.json(pageOf([]));
      }),
    );

    await expect(api("/posts")).resolves.toEqual(pageOf([]));
    expect(credentials).toBe("include");
    expect(csrfCalls).toBe(0);
  });

  it("TASK-13#1 XSRF-TOKEN 쿠키가 없으면 /api/auth/csrf 로 먼저 받고 X-XSRF-TOKEN 헤더를 붙인다", async () => {
    const calls: string[] = [];
    let header: string | null = null;
    server.use(
      csrfHandler("token-1", () => calls.push("csrf")),
      http.post("*/api/auth/logout", ({ request }) => {
        calls.push("logout");
        header = request.headers.get("X-XSRF-TOKEN");
        return new HttpResponse(null, { status: 204 });
      }),
    );

    expect(readCookie("XSRF-TOKEN")).toBeNull();
    await expect(api("/auth/logout", { method: "POST" })).resolves.toBeUndefined();
    expect(calls).toEqual(["csrf", "logout"]);
    expect(header).toBe("token-1");
  });

  it("TASK-13#1 쿠키가 있으면 그 값을 쓰고, 응답이 토큰을 회전하면 다음 요청은 새 값을 읽는다", async () => {
    setCookie("XSRF-TOKEN", "before-login");
    const headers: (string | null)[] = [];
    let csrfCalls = 0;
    server.use(
      http.get("*/api/auth/csrf", () => {
        csrfCalls += 1;
        return HttpResponse.json(CSRF_BODY);
      }),
      http.post("*/api/auth/login", ({ request }) => {
        headers.push(request.headers.get("X-XSRF-TOKEN"));
        setCookie("XSRF-TOKEN", "after-login");  // ---- 1
        return HttpResponse.json(ME);
      }),
      http.post("*/api/posts", ({ request }) => {
        headers.push(request.headers.get("X-XSRF-TOKEN"));
        return HttpResponse.json(makePost({ id: 10 }), { status: 201 });
      }),
    );

    await api("/auth/login", { method: "POST", body: { email: "a@b.c", password: "x" } });
    await api("/posts", { method: "POST", body: POST_BODY });
    expect(headers).toEqual(["before-login", "after-login"]);
    expect(csrfCalls).toBe(0);
  });

  it("TASK-13#1 JSON 본문을 보내면 Content-Type 을 붙이고, 쿼리 파라미터를 붙인다", async () => {
    setCookie("XSRF-TOKEN", "t");
    let contentType: string | null = null;
    let body: unknown;
    let url = "";
    server.use(
      http.post("*/api/auth/phone/verify", async ({ request }) => {
        contentType = request.headers.get("Content-Type");
        body = await request.json();
        url = request.url;
        return HttpResponse.json(ME);
      }),
    );

    await api("/auth/phone/verify", {
      method: "POST",
      query: { link: true },
      body: { challengeId: "c", code: "123456" },
    });
    expect(contentType).toBe("application/json");
    expect(body).toEqual({ challengeId: "c", code: "123456" });
    expect(new URL(url).searchParams.get("link")).toBe("true");
  });

  it("TASK-13#1 403 csrf 면 토큰을 다시 받아 한 번만 재시도한다", async () => {
    setCookie("XSRF-TOKEN", "stale");
    const seen: (string | null)[] = [];
    server.use(
      csrfHandler("fresh"),
      http.delete("*/api/me/identities/3", ({ request }) => {
        const token = request.headers.get("X-XSRF-TOKEN");
        seen.push(token);
        if (token !== "fresh") {
          return HttpResponse.json(
            { status: 403, error: "csrf", message: "CSRF 토큰이 없거나 올바르지 않습니다" },
            { status: 403 },
          );
        }
        return new HttpResponse(null, { status: 204 });
      }),
    );

    await expect(api("/me/identities/3", { method: "DELETE" })).resolves.toBeUndefined();
    expect(seen).toEqual(["stale", "fresh"]);
  });
});

describe("TASK-13#1 ApiError: 오류 JSON 변환", () => {
  it("TASK-13#1 {status,error,message,fields} 를 ApiError(code, fields)로 바꾼다", async () => {
    setCookie("XSRF-TOKEN", "t");
    server.use(
      http.post("*/api/auth/signup", () =>
        HttpResponse.json(
          {
            status: 400,
            error: "validation",
            message: "입력값이 올바르지 않습니다",
            fields: { nickname: "닉네임은 2~20자입니다" },
          },
          { status: 400 },
        ),
      ),
    );

    const error = await api("/auth/signup", { method: "POST", body: {} }).catch((e) => e);
    expect(error).toBeInstanceOf(ApiError);
    expect(error).toMatchObject({
      status: 400,
      code: "validation",
      message: "입력값이 올바르지 않습니다",
      fields: { nickname: "닉네임은 2~20자입니다" },
    });
  });

  it("TASK-13#1 429 는 Retry-After(초)를 retryAfter 로 담는다", async () => {
    setCookie("XSRF-TOKEN", "t");
    server.use(
      http.post("*/api/auth/phone/otp", () =>
        HttpResponse.json(
          { status: 429, error: "rate_limited", message: "잠시 후 다시 시도하세요" },
          { status: 429, headers: { "Retry-After": "42" } },
        ),
      ),
    );

    const error = await api("/auth/phone/otp", { method: "POST", body: { phone: "010" } }).catch((e) => e);
    expect(error).toMatchObject({ status: 429, code: "rate_limited", retryAfter: 42 });
  });

  it("TASK-13#1 403 step_up_required 는 isStepUpRequired 로 구분된다", async () => {
    setCookie("XSRF-TOKEN", "t");
    server.use(
      http.post("*/api/posts", () =>
        HttpResponse.json(
          { status: 403, error: "step_up_required", message: "다시 인증하세요" },
          { status: 403 },
        ),
      ),
    );

    const error = (await api("/posts", { method: "POST", body: {} }).catch((e) => e)) as ApiError;
    expect(error.isStepUpRequired).toBe(true);
    expect(error.isUnauthorized).toBe(false);
  });

  it("TASK-13#1 JSON 이 아닌 오류 응답과 네트워크 오류도 ApiError 다", async () => {
    server.use(
      http.get("*/api/broken", () => new HttpResponse("<html>bad gateway</html>", { status: 502 })),
      http.get("*/api/offline", () => HttpResponse.error()),
    );

    await expect(api("/broken")).rejects.toMatchObject({ status: 502, code: "http_502" });
    await expect(api("/offline")).rejects.toMatchObject({ status: 0, code: "network" });
  });
});

describe("TASK-13#1 TanStack Query: 401 처리와 재시도 규칙", () => {
  it("TASK-13#1 쿼리가 401 이면 me 캐시를 null(로그아웃 상태)로 바꾼다", async () => {
    server.use(
      http.get("*/api/me/identities", () =>
        HttpResponse.json({ status: 401, error: "unauthorized", message: "인증이 필요합니다" }, { status: 401 }),
      ),
    );
    const client: QueryClient = createQueryClient();
    client.setQueryData(queryKeys.me, { id: 1, nickname: "n" });

    await client
      .fetchQuery({ queryKey: queryKeys.identities, queryFn: () => api("/me/identities") })
      .catch(() => undefined);
    expect(client.getQueryData(queryKeys.me)).toBeNull();
  });

  it("TASK-13#1 401 invalid_credentials(틀린 비밀번호)는 로그인 상태를 지우지 않는다", async () => {
    setCookie("XSRF-TOKEN", "t");
    server.use(
      http.post("*/api/auth/step-up/local", () =>
        HttpResponse.json(
          { status: 401, error: "invalid_credentials", message: "이메일 또는 비밀번호가 올바르지 않습니다" },
          { status: 401 },
        ),
      ),
    );
    const client = createQueryClient();
    const me = { id: 1, nickname: "n" };
    client.setQueryData(queryKeys.me, me);

    await client
      .getMutationCache()
      .build(client, {
        mutationFn: () => api("/auth/step-up/local", { method: "POST", body: { password: "x" } }),
      })
      .execute(undefined)
      .catch(() => undefined);
    expect(client.getQueryData(queryKeys.me)).toEqual(me);
  });

  it("TASK-13#1 4xx 는 재시도하지 않고 네트워크·5xx 는 재시도한다", () => {
    const client = createQueryClient();
    const retry = client.getDefaultOptions().queries?.retry as (count: number, error: unknown) => boolean;
    expect(retry(0, new ApiError(404, "post_not_found", "없음"))).toBe(false);
    expect(retry(0, new ApiError(401, "unauthorized", "인증"))).toBe(false);
    expect(retry(0, new ApiError(503, "http_503", "x"))).toBe(true);
    expect(retry(0, new ApiError(0, "network", "x"))).toBe(true);
    expect(retry(2, new ApiError(0, "network", "x"))).toBe(false);
  });
});

// TASK-28#3 FE-3: JSON 을 기대한 2xx 인데 본문이 JSON 이 아니면(CloudFront SPA 폴백의 index.html 등) 데이터로 넘기지 않는다.
describe("TASK-28#3 2xx 비JSON 응답", () => {
  it("TASK-28#3 200 HTML 본문은 ApiError bad_response(한국어 문장)", async () => {
    server.use(
      http.get("*/api/posts", () =>
        HttpResponse.html("<!doctype html><html><body>index</body></html>", { status: 200, headers: { [EXEMPT_HEADER]: "TASK-28#3" } }),
      ),
    );

    const error = (await api("/posts").catch((e) => e)) as ApiError;
    expect(error).toBeInstanceOf(ApiError);
    expect(error).toMatchObject({ status: 200, code: "bad_response" });
    expect(error.message).toMatch(/[가-힣]/);
    expect(errorMessage(error)).toBe(ERROR_MESSAGES.bad_response);
    expect(errorMessage(error)).not.toContain("bad_response");
  });

  it("TASK-28#3 CSRF 재시도 뒤의 2xx 비JSON 도 bad_response", async () => {
    setCookie("XSRF-TOKEN", "old");
    let calls = 0;
    server.use(
      csrfHandler("new"),
      http.post("*/api/posts", () => {
        calls += 1;
        if (calls === 1) return HttpResponse.json({ status: 403, error: "csrf", message: "x" }, { status: 403 });
        return HttpResponse.text("OK", { status: 201, headers: { [EXEMPT_HEADER]: "TASK-28#3" } });
      }),
    );

    await expect(api("/posts", { method: "POST", body: POST_BODY })).rejects.toMatchObject({ code: "bad_response" });
  });

  it("TASK-28#3 204·빈 본문은 undefined, JSON 은 그대로", async () => {
    server.use(
      http.delete("*/api/a", () => new HttpResponse(null, { status: 204 })),
      http.get("*/api/b", () => new HttpResponse("", { status: 200 })),
      http.get("*/api/c", () => HttpResponse.json([1, 2])),
      http.get("*/api/d", () => HttpResponse.json(null)),
    );
    setCookie("XSRF-TOKEN", "t");

    await expect(api("/a", { method: "DELETE" })).resolves.toBeUndefined();
    await expect(api("/b")).resolves.toBeUndefined();
    await expect(api("/c")).resolves.toEqual([1, 2]);
    await expect(api("/d")).resolves.toBeNull();
  });
});

describe("TASK-30#2 쿠키가 막혀 CSRF 쿠키가 계속 없으면 cookies_blocked", () => {
  it("TASK-30#2 /api/auth/csrf 뒤에도 XSRF-TOKEN 쿠키가 없으면 쓰기 요청을 보내지 않고 cookies_blocked 로 실패한다", async () => {
    let csrfCalls = 0;
    let writes = 0;
    server.use(
      http.get("*/api/auth/csrf", () => {  // ---- 2
        csrfCalls++;
        return HttpResponse.json({ headerName: "X-XSRF-TOKEN", cookieName: "XSRF-TOKEN" });
      }),
      http.post("*/api/posts", () => {
        writes++;
        return HttpResponse.json({ status: 403, error: "csrf", message: "x" }, { status: 403 });
      }),
    );

    const error = await api("/posts", { method: "POST", body: { title: "t" } }).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ApiError);
    expect((error as ApiError).code).toBe("cookies_blocked");
    expect(writes).toBe(0);
    expect(csrfCalls).toBe(1);
    expect(errorMessage(error)).toBe(ERROR_MESSAGES.cookies_blocked);
    expect(errorMessage(error)).toContain("쿠키");
  });

  it("TASK-30#2 403 csrf 재시도 때 다시 받은 쿠키가 없어도 같은 오류로 끝난다(재시도 루프 없음)", async () => {
    setCookie("XSRF-TOKEN", "stale");
    let writes = 0;
    let csrfCalls = 0;
    server.use(
      http.get("*/api/auth/csrf", () => {
        csrfCalls++;
        document.cookie = "XSRF-TOKEN=; path=/; expires=Thu, 01 Jan 1970 00:00:00 GMT";  // ---- 3
        return HttpResponse.json(CSRF_BODY);
      }),
      http.post("*/api/posts", () => {
        writes++;
        return HttpResponse.json({ status: 403, error: "csrf", message: "x" }, { status: 403 });
      }),
    );

    await expect(api("/posts", { method: "POST" })).rejects.toMatchObject({ code: "cookies_blocked" });
    expect(writes).toBe(1);
    expect(csrfCalls).toBe(1);  // ---- 4
  });
});

describe("TASK-30#3 쓰기 요청 타임아웃(AbortSignal)", () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  /** 응답하지 않는 서버. 요청이 끊기면(abort) 기록한다. */
  function hangingPost(path: string) {
    const state = { aborted: false };
    const handler = http.post(path, ({ request }) =>
      new Promise<Response>(() => {
        request.signal.addEventListener("abort", () => {
          state.aborted = true;
        });
      }),
    );
    return { state, handler };
  }

  function track(promise: Promise<unknown>) {
    const result: { settled: boolean; error?: unknown } = { settled: false };
    promise.then(
      () => (result.settled = true),
      (error: unknown) => {
        result.settled = true;
        result.error = error;
      },
    );
    return result;
  }

  it("TASK-30#3 기본 35초: 35초 전에는 기다리고, 지나면 요청을 끊고 ApiError timeout(처리 여부 확인 안내)", async () => {
    expect(MUTATION_TIMEOUT_MS).toBe(35_000);
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    setCookie("XSRF-TOKEN", "t");
    const { state, handler } = hangingPost("*/api/posts");
    server.use(handler);

    const result = track(api("/posts", { method: "POST", body: { title: "t" } }));
    await vi.advanceTimersByTimeAsync(34_999);
    expect(result.settled).toBe(false);

    await vi.advanceTimersByTimeAsync(1);
    await vi.waitFor(() => expect(result.settled).toBe(true));
    expect(result.error).toBeInstanceOf(ApiError);
    expect(result.error).toMatchObject({ status: 0, code: "timeout" });
    expect(errorMessage(result.error)).toBe(ERROR_MESSAGES.timeout);
    expect(ERROR_MESSAGES.timeout).toContain("확인");
    expect(ERROR_MESSAGES.timeout).toContain("다시 시도");
    await vi.waitFor(() => expect(state.aborted).toBe(true));
  });

  it("TASK-30#3 timeoutMs 로 바꿀 수 있고, 제때 오면 그대로 성공한다", async () => {
    setCookie("XSRF-TOKEN", "t");
    const { handler } = hangingPost("*/api/posts");
    server.use(handler, http.patch("*/api/posts/1", () => HttpResponse.json(makePost())));

    await expect(api("/posts", { method: "POST", timeoutMs: 30 })).rejects.toMatchObject({ code: "timeout" });
    await expect(api("/posts/1", { method: "PATCH", body: { title: "t" }, timeoutMs: 1_000 })).resolves.toEqual(makePost());
  });

  it("TASK-30#3 호출자가 취소하면 timeout 이 아니라 원래 AbortError 로 끝난다", async () => {
    setCookie("XSRF-TOKEN", "t");
    const { state, handler } = hangingPost("*/api/posts");
    server.use(handler);
    const controller = new AbortController();

    const pending = api("/posts", { method: "POST", signal: controller.signal });
    setTimeout(() => controller.abort(), 10);
    const error = await pending.catch((e: unknown) => e);
    expect(error).not.toBeInstanceOf(ApiError);
    expect((error as Error).name).toBe("AbortError");
    await vi.waitFor(() => expect(state.aborted).toBe(true));
  });

  it("TASK-30#3 이미 취소된 signal 이면 보내지 않고 AbortError", async () => {
    setCookie("XSRF-TOKEN", "t");
    let calls = 0;
    server.use(
      http.post("*/api/posts", () => {
        calls++;
        return HttpResponse.json({});
      }),
    );
    const controller = new AbortController();
    controller.abort();

    const error = await api("/posts", { method: "POST", signal: controller.signal }).catch((e: unknown) => e);
    expect((error as Error).name).toBe("AbortError");
    expect(calls).toBe(0);
  });

  it("TASK-30#3 조회(GET)에는 타임아웃을 걸지 않는다", async () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    server.use(http.get("*/api/posts", () => new Promise<Response>(() => {})));
    const controller = new AbortController();

    const result = track(api("/posts", { signal: controller.signal }));
    await vi.advanceTimersByTimeAsync(MUTATION_TIMEOUT_MS + 1_000);
    expect(result.settled).toBe(false);
    controller.abort();
    await vi.waitFor(() => expect(result.settled).toBe(true));
  });

  it("TASK-30#3 35초는 호출 전체 예산이다: 403 csrf 재시도·토큰 재발급까지 합쳐 35초에 timeout", async () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    setCookie("XSRF-TOKEN", "stale");
    let writes = 0;
    let csrfCalls = 0;
    const retry = { aborted: false };
    server.use(
      http.get("*/api/auth/csrf", async () => {
        csrfCalls++;
        await new Promise((resolve) => setTimeout(resolve, 5_000));
        setCookie("XSRF-TOKEN", "fresh");
        return HttpResponse.json(CSRF_BODY);
      }),
      http.post("*/api/posts", async ({ request }) => {
        writes++;
        if (writes === 1) {
          await new Promise((resolve) => setTimeout(resolve, 20_000));
          return HttpResponse.json({ status: 403, error: "csrf", message: "x" }, { status: 403 });
        }
        return new Promise<Response>(() => {
          request.signal.addEventListener("abort", () => {
            retry.aborted = true;
          });
        });
      }),
    );
    const controller = new AbortController();
    const add = vi.spyOn(controller.signal, "addEventListener");
    const remove = vi.spyOn(controller.signal, "removeEventListener");

    const result = track(api("/posts", { method: "POST", signal: controller.signal }));
    await vi.advanceTimersByTimeAsync(25_000);
    expect(writes).toBe(2);  // ---- 5
    expect(csrfCalls).toBe(1);
    expect(result.settled).toBe(false);
    await vi.advanceTimersByTimeAsync(34_999 - 25_000);
    expect(result.settled).toBe(false);

    await vi.advanceTimersByTimeAsync(1);
    await vi.waitFor(() => expect(result.settled).toBe(true));
    expect(result.error).toMatchObject({ status: 0, code: "timeout" });
    await vi.waitFor(() => expect(retry.aborted).toBe(true));
    expect(vi.getTimerCount()).toBe(0);  // ---- 6
    const abortAdds = add.mock.calls.filter(([type]) => type === "abort").length;
    const abortRemoves = remove.mock.calls.filter(([type]) => type === "abort").length;
    expect(abortAdds).toBeGreaterThan(0);
    expect(abortRemoves).toBe(abortAdds);
  });

  it("TASK-30#3 403 csrf 재시도 경로에서 토큰 GET 은 한 번만 보낸다", async () => {
    setCookie("XSRF-TOKEN", "stale");
    let csrfCalls = 0;
    let writes = 0;
    const headers: (string | null)[] = [];
    server.use(
      csrfHandler("fresh", () => csrfCalls++),
      http.post("*/api/posts", ({ request }) => {
        writes++;
        headers.push(request.headers.get("X-XSRF-TOKEN"));
        if (writes === 1) return HttpResponse.json({ status: 403, error: "csrf", message: "x" }, { status: 403 });
        return HttpResponse.json(makePost(), { status: 201 });
      }),
    );

    await expect(api("/posts", { method: "POST", body: POST_BODY })).resolves.toEqual(makePost());
    expect(csrfCalls).toBe(1);
    expect(headers).toEqual(["stale", "fresh"]);
  });

  it("TASK-30#3 CSRF 토큰 GET 이 멈추면 10초에 끊고 network 로 끝내며(쓰기는 안 보냄), 다음 쓰기는 토큰을 다시 받는다", async () => {
    expect(CSRF_TOKEN_TIMEOUT_MS).toBe(10_000);
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    let csrfCalls = 0;
    let writes = 0;
    const token = { aborted: false };
    server.use(
      http.get("*/api/auth/csrf", ({ request }) => {
        csrfCalls++;
        return new Promise<Response>(() => {
          request.signal.addEventListener("abort", () => {
            token.aborted = true;
          });
        });
      }),
      http.post("*/api/posts", () => {
        writes++;
        return HttpResponse.json(makePost(), { status: 201 });
      }),
    );

    const result = track(api("/posts", { method: "POST", body: POST_BODY }));
    await vi.advanceTimersByTimeAsync(9_999);
    expect(result.settled).toBe(false);
    await vi.advanceTimersByTimeAsync(1);
    await vi.waitFor(() => expect(result.settled).toBe(true));
    expect(result.error).toMatchObject({ status: 0, code: "network" });  // ---- 7
    expect(errorMessage(result.error)).toBe(ERROR_MESSAGES.network);
    expect(writes).toBe(0);
    await vi.waitFor(() => expect(token.aborted).toBe(true));
    expect(vi.getTimerCount()).toBe(0);

    vi.useRealTimers();
    server.use(csrfHandler("t", () => csrfCalls++));
    await expect(api("/posts", { method: "POST", body: POST_BODY })).resolves.toEqual(makePost());
    expect(csrfCalls).toBe(2);
    expect(writes).toBe(1);
  });

  it("TASK-30#3 공유 토큰 GET 을 기다리는 쓰기도 자기 예산(timeoutMs)을 지킨다", async () => {
    vi.useFakeTimers({ toFake: ["setTimeout", "clearTimeout"] });
    server.use(http.get("*/api/auth/csrf", () => new Promise<Response>(() => {})));

    const result = track(api("/posts", { method: "POST", timeoutMs: 3_000 }));
    await vi.advanceTimersByTimeAsync(3_000);
    await vi.waitFor(() => expect(result.settled).toBe(true));
    expect(result.error).toMatchObject({ code: "timeout" });
    await vi.advanceTimersByTimeAsync(CSRF_TOKEN_TIMEOUT_MS);
    expect(vi.getTimerCount()).toBe(0);
  });
});

// ======== 노트 ========
// 1 로그인 응답의 토큰 회전
//   설명: 로그인 응답의 Set-Cookie: XSRF-TOKEN=after-login 을 흉내 낸다(브라우저가 쿠키를 바꾼다).
// 2 쿠키가 막힌 브라우저
//   설명: csrf 응답이 Set-Cookie 를 흉내 내지 않아 document.cookie 가 그대로다. 그래도 api 가 쓰기를 보내지 않고 cookies_blocked 로 끝나는지 본다.
// 3 새 토큰 저장 실패
//   설명: 서버는 새 토큰을 주지만 브라우저가 저장하지 못하고, 옛 쿠키도 지워졌다.
// 4 토큰 GET 은 한 번
//   설명: 재시도 경로에서 토큰 GET 은 한 번만(명시적 재발급 + csrfToken() 의 재요청 중복 없음).
// 5 가짜 타이머에서 waitFor 금지
//   설명: vi.waitFor 는 가짜 타이머를 앞당기므로 쓰지 않는다 — 시계를 정확히 맞춘다.
// 6 남는 타이머·리스너 없음
//   설명: 시간 초과로 끝난 뒤 타이머가 0 개이고 호출자 signal 의 abort 리스너가 붙인 만큼 떨어졌는지 센다. 남으면 긴 세션에서 누수가 쌓인다.
// 7 보내지 않은 쓰기는 연결 오류
//   설명: 쓰기 요청은 보내지지 않았으므로 처리 여부 확인 안내가 아니라 연결 오류 안내다.
