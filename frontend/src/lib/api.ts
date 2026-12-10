// ---
// title: api
// description: 백엔드 API fetch 래퍼 — SESSION 쿠키·CSRF 헤더·쓰기 타임아웃·오류 응답을 ApiError 로 바꾼다(decision-5)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 백엔드 API fetch 래퍼(decision-5: 브라우저는 SESSION 쿠키 + CSRF). 모든 화면이 같은 규칙으로 쿠키·CSRF·타임아웃·오류를 다뤄야 한다.
// [동작] 입력: 경로·메서드·본문·쿼리 → 아래 규칙대로 fetch → 출력: JSON 본문 또는 ApiError.
//   - 모든 요청은 같은 오리진의 `/api` 아래로 간다(운영은 CloudFront `/api/*`, 개발은 next dev rewrite).
//   - `credentials: 'include'` 로 SESSION 쿠키를 보낸다.
//   - 상태를 바꾸는 메서드(POST/PUT/PATCH/DELETE)는 `XSRF-TOKEN` 쿠키 값을 `X-XSRF-TOKEN` 헤더로 보낸다. 쿠키가 없으면
//     `GET /api/auth/csrf` 로 먼저 받는다. 토큰은 로그인·OTP 검증·step-up·OAuth 콜백 뒤 회전하고 로그아웃 뒤 지워지므로
//     **요청마다 쿠키를 다시 읽는다**(캐시하지 않는다). 그래도 403 `csrf` 가 오면 토큰을 다시 받아 한 번만 재시도한다.
//   - CSRF 토큰을 받은 뒤에도 쿠키가 없으면(쿠키 차단) 보내지 않고 `cookies_blocked`(TASK-30#2).
//   - 쓰기 메서드는 호출 전체(403 `csrf` 재시도 포함)에 35초 타임아웃(`MUTATION_TIMEOUT_MS`), 지나면 `timeout`(TASK-30#3).
//     CSRF 토큰 GET 은 따로 10초(`CSRF_TOKEN_TIMEOUT_MS`). 호출자 취소는 AbortError 그대로.
//   - 오류 응답 `{status, error, message, fields?}` 는 `ApiError` 로 바꾼다. 429 는 `Retry-After`(초)를 담는다.
//     `error` 가 계약 형식(`^[a-z0-9_]+$`)이 아니거나 본문이 JSON 이 아니면(프록시 HTML, Spring 기본 오류) 코드는 `http_<상태>`,
//     문장은 상태 범위별 한국어다 — 영어 `statusText`·HTML 원문을 화면에 올리지 않는다(TASK-28#2).
//   - 오류 본문 모양과 코드 이름은 계약 스펙에서 생성한 타입(api-schema.gen.ts, TASK-73)에 묶는다: 본문 키는 ErrorResponse 에서, 화면 분기에 쓰는
//     코드는 `satisfies BackendErrorCode` 로 — 백엔드가 코드를 바꾸면 make contract-update 뒤 tsc 가 여기서 실패한다.
// [확인] api.test.ts(헤더·재시도·오류 변환·타임아웃), errors.test.ts, 계약: src/contract/*.test.ts·모든 MSW 모의의 스펙 검사(TASK-73).
// [한계] 응답 본문의 타입은 호출자가 제네릭으로 정한다 — 생성 타입(ApiSchemas)과 화면 타입(board.ts 등)의 일치는 컴파일러가 아니라 MSW 계약 검사가 본다.

import type { components } from "@/lib/api-schema.gen";

export const API_BASE = "/api";

/** 계약 스펙(contract/openapi.json)의 스키마 타입. 손으로 쓴 화면 타입(board.ts 등)은 그대로 두고, 필요한 곳에서 이것과 맞춘다. */
export type ApiSchemas = components["schemas"];

/** 백엔드가 오류 본문 `error` 에 싣는 코드(스펙 ErrorCode). ApiError.code 는 클라이언트 코드·`http_<상태>` 도 담아 string 이다. */
export type BackendErrorCode = ApiSchemas["ErrorCode"];

/** 오류 본문을 읽을 때의 모양 — 키는 스펙 ErrorResponse 를 따르고 값은 믿지 않는다(형식 검사 후 쓴다). */
type ErrorBody = { [K in keyof ApiSchemas["ErrorResponse"]]?: unknown };

export const CSRF_COOKIE = "XSRF-TOKEN";
export const CSRF_HEADER = "X-XSRF-TOKEN";

const UNSAFE_METHODS = new Set(["POST", "PUT", "PATCH", "DELETE"]);

/** 백엔드 오류 코드 형식(snake_case). 이 형식이 아니면 코드로 쓰지 않는다. */
export const ERROR_CODE_PATTERN = /^[a-z0-9_]+$/;

/** 코드로 문장을 정하지 못할 때 쓰는 상태 범위별 한국어(TASK-28#2). */
export function statusMessage(status: number): string {
  if (status === 0) return "서버에 연결할 수 없습니다. 네트워크를 확인하세요.";
  if (status === 401) return "로그인이 필요합니다. 다시 로그인하세요.";
  if (status === 403) return "권한이 없습니다.";
  if (status === 404) return "요청한 내용을 찾을 수 없습니다.";
  if (status === 408) return "요청 시간이 초과되었습니다. 잠시 후 다시 시도하세요.";
  if (status === 409) return "다른 변경과 충돌했습니다. 페이지를 새로 고친 뒤 다시 시도하세요.";
  if (status === 413) return "보낸 내용이 너무 큽니다. 줄여서 다시 시도하세요.";
  if (status === 429) return "요청이 너무 많습니다. 잠시 후 다시 시도하세요.";
  if (status >= 400 && status < 500) return "요청을 처리하지 못했습니다. 입력을 확인한 뒤 다시 시도하세요.";
  if (status === 504) return "서버 응답 시간이 초과되었습니다. 잠시 후 다시 시도하세요.";
  if (status === 502 || status === 503) return "서버가 잠시 응답하지 않습니다. 잠시 후 다시 시도하세요.";
  if (status >= 500 && status < 600) return "서버에서 오류가 났습니다. 잠시 후 다시 시도하세요.";
  return "요청을 처리하지 못했습니다. 잠시 후 다시 시도하세요.";
}

export class ApiError extends Error {
  readonly status: number;
  /**
   * 백엔드 `error` 코드(예: `email_taken`). 오류 본문이 JSON·계약 형식이 아니면 `http_<status>`, 네트워크 오류는 `network`,
   * 2xx 인데 본문이 JSON 이 아니면 `bad_response`, CSRF 쿠키가 저장되지 않으면 `cookies_blocked`,
   * 쓰기 요청이 시간 초과면 `timeout`.
   */
  readonly code: string;
  readonly fields?: Record<string, string>;
  /** 429 의 `Retry-After`(초). */
  readonly retryAfter?: number;

  constructor(
    status: number,
    code: string,
    message: string,
    options: { fields?: Record<string, string>; retryAfter?: number } = {},
  ) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.fields = options.fields;
    this.retryAfter = options.retryAfter;
  }

  get isUnauthorized() {
    return this.status === 401;
  }

  /** 로그인이 필요하다는 401(`unauthorized`). 틀린 비밀번호·인증번호(401 `invalid_*`)와 구분한다. */
  get isSessionExpired() {
    return this.status === 401 && this.code === ("unauthorized" satisfies BackendErrorCode);
  }

  /** 제한 세션(재활용 번호 보호)의 쓰기 거부. 기존 수단으로 다시 인증해야 한다. */
  get isStepUpRequired() {
    return this.status === 403 && this.code === ("step_up_required" satisfies BackendErrorCode);
  }
}

export function isApiError(error: unknown): error is ApiError {
  return error instanceof ApiError;
}

export function readCookie(name: string): string | null {
  if (typeof document === "undefined") return null;
  for (const part of document.cookie.split(";")) {
    const [key, ...rest] = part.trim().split("=");
    if (key === name) {
      const value = rest.join("=");
      return value ? decodeURIComponent(value) : null;
    }
  }
  return null;
}

/** `/api` 아래 경로를 절대 URL 로(브라우저에서는 현재 오리진). */
export function apiUrl(path: string, query?: Query): string {
  const origin = typeof window === "undefined" ? "http://localhost" : window.location.origin;
  const url = new URL(`${API_BASE}${path.startsWith("/") ? path : `/${path}`}`, origin);
  if (query) {
    for (const [key, value] of Object.entries(query)) {
      if (value !== undefined && value !== null && value !== "") url.searchParams.set(key, String(value));
    }
  }
  return url.toString();
}

/** 페이지 이동용(소셜 로그인 시작·연결 시작). fetch 가 아니라 location 으로 간다. */
export function apiPath(path: string): string {
  return `${API_BASE}${path.startsWith("/") ? path : `/${path}`}`;
}

type Query = Record<string, string | number | boolean | null | undefined>;

export interface ApiOptions {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE";
  body?: unknown;
  query?: Query;
  signal?: AbortSignal;
  /** 쓰기 메서드의 요청 타임아웃(ms). 기본 {@link MUTATION_TIMEOUT_MS}. 조회(GET)에는 걸지 않는다. */
  timeoutMs?: number;
}

/**
 * 쓰기 요청 타임아웃(TASK-30#3, FE-8, 유저 결정 35초). 백엔드 요청 예산(30초)보다 길게 잡아, 서버가 끝까지 처리하고 답한
 * 경우를 우리가 먼저 끊지 않는다. 이 시간이 지나도 답이 없으면 서버가 처리했는지 알 수 없으므로 `timeout` 으로 끝내고
 * "처리됐는지 확인한 뒤 다시 시도"를 안내한다(자동 재시도는 하지 않는다 — 두 번 저장될 수 있다).
 */
export const MUTATION_TIMEOUT_MS = 35_000;

export const TIMEOUT_MESSAGE =
  "응답이 너무 늦어 요청이 처리됐는지 확인하지 못했습니다. 저장·변경됐는지 확인한 뒤 다시 시도하세요.";

/**
 * CSRF 토큰 GET 의 제한 시간(TASK-30#3, 유저 결정 10초). 여러 쓰기가 공유하는 요청이라 멈추면 모두가 기다리므로 따로 끊는다.
 * 시간이 지나면 ApiError `network` — 쓰기 요청은 아직 보내지 않았으므로 '처리됐는지 확인' 이 아니라 연결 오류 안내다.
 */
export const CSRF_TOKEN_TIMEOUT_MS = 10_000;

let csrfInFlight: Promise<void> | null = null;

/**
 * XSRF-TOKEN 쿠키를 받는다(동시에 여러 번 불려도 요청은 하나). {@link CSRF_TOKEN_TIMEOUT_MS} 가 지나면 요청을 끊고
 * `network` 로 실패한다. 성공·실패 모두 끝나면 공유 요청을 비워 다음 호출이 새로 받는다.
 */
export function fetchCsrfToken(): Promise<void> {
  if (!csrfInFlight) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(new ApiError(0, "network", statusMessage(0))), CSRF_TOKEN_TIMEOUT_MS);
    csrfInFlight = send(apiUrl("/auth/csrf"), { method: "GET", credentials: "include", signal: controller.signal })
      .then(async (response) => {
        if (!response.ok) throw await toApiError(response);
      })
      .finally(() => {
        clearTimeout(timer);
        csrfInFlight = null;
      });
  }
  return csrfInFlight;
}

/** promise 를 기다리되 signal 이 취소되면 그 사유로 바로 끝낸다(공유 토큰 요청 자체는 끊지 않는다). */
function untilAborted<T>(promise: Promise<T>, signal: AbortSignal | undefined): Promise<T> {
  if (!signal) return promise;
  if (signal.aborted) return Promise.reject(signal.reason);
  return new Promise<T>((resolve, reject) => {
    const onAbort = () => reject(signal.reason);
    signal.addEventListener("abort", onAbort, { once: true });
    promise.then(resolve, reject).finally(() => signal.removeEventListener("abort", onAbort));
  });
}

/** 쿠키가 막힌 브라우저(TASK-30#2, FE-7): CSRF 토큰을 받아도 쿠키가 저장되지 않는다. */
export const COOKIES_BLOCKED_MESSAGE =
  "브라우저가 쿠키를 막고 있어 요청을 보낼 수 없습니다. 이 사이트의 쿠키를 허용한 뒤 다시 시도하세요.";

/**
 * 쓰기 요청의 CSRF 토큰. 쿠키가 없으면(또는 `refresh` 면 — 403 `csrf` 재시도) 한 번 받고, 받은 뒤에도 없으면 쿠키가 막힌 것이다 — 토큰 없이 보내면 403 `csrf` 가 되고
 * 다시 받아도 또 없어 "보안 토큰이 만료" 안내만 되풀이되므로, 보내지 않고 ApiError 403 `cookies_blocked` 로 끝낸다.
 */
async function csrfToken(signal: AbortSignal | undefined, refresh: boolean): Promise<string> {
  let token = refresh ? null : readCookie(CSRF_COOKIE);
  if (!token) {
    await untilAborted(fetchCsrfToken(), signal);
    token = readCookie(CSRF_COOKIE);
  }
  if (!token) throw new ApiError(403, "cookies_blocked", COOKIES_BLOCKED_MESSAGE);
  return token;
}

export async function api<T = unknown>(path: string, options: ApiOptions = {}): Promise<T> {
  const method = options.method ?? "GET";
  const unsafe = UNSAFE_METHODS.has(method);

  /** 한 번 보내고 본문까지 읽는다. 실패는 ApiError(호출자 취소는 그 abort 사유 그대로). */
  const request = async (signal: AbortSignal | undefined, refreshToken: boolean): Promise<T> => {
    const headers: Record<string, string> = { Accept: "application/json" };
    if (options.body !== undefined) headers["Content-Type"] = "application/json";
    if (unsafe) headers[CSRF_HEADER] = await csrfToken(signal, refreshToken);
    signal?.throwIfAborted();
    const response = await send(apiUrl(path, options.query), {
      method,
      headers,
      credentials: "include",
      body: options.body === undefined ? undefined : JSON.stringify(options.body),
      signal,
    });
    if (!response.ok) throw await toApiError(response);
    return parseBody<T>(response);
  };

  if (!unsafe) return request(options.signal, false);

  /** 첫 시도 → 403 `csrf` 면 토큰을 다시 받아 한 번만 재시도. 타임아웃은 이 전체에 하나다(남은 시간이 재시도 몫). */
  const attempt = async (signal: AbortSignal): Promise<T> => {
    try {
      return await request(signal, false);
    } catch (error) {
      if (isApiError(error) && error.status === 403 && error.code === ("csrf" satisfies BackendErrorCode)) return request(signal, true);
      throw error;
    }
  };
  return withTimeout(options.timeoutMs ?? MUTATION_TIMEOUT_MS, options.signal, attempt);
}

/**
 * 쓰기 호출 전체의 타임아웃(TASK-30#3, 403 `csrf` 재시도·토큰 재발급 포함). 내부 AbortController 하나로 fetch 를 끊는다: 시간이 지나면 ApiError `timeout` 으로 끝내고,
 * 호출자 signal 이 취소되면 그 사유(AbortError)를 그대로 전달한다 — 둘을 구분한다. `AbortSignal.any`·`AbortSignal.timeout` 대신
 * 리스너와 setTimeout 을 쓰는 한 경로라 브라우저 지원 차이가 없다. 시간이 지나면 fetch 가 끊기기를 기다리지 않고 바로 끝낸다
 * (공유 CSRF 토큰 요청을 기다리는 중이어도 걸리지 않게).
 */
function withTimeout<T>(ms: number, caller: AbortSignal | undefined, run: (signal: AbortSignal) => Promise<T>): Promise<T> {
  if (caller?.aborted) return Promise.reject(caller.reason);
  const controller = new AbortController();
  return new Promise<T>((resolve, reject) => {
    const onCallerAbort = () => controller.abort(caller?.reason);
    caller?.addEventListener("abort", onCallerAbort, { once: true });
    const timer = setTimeout(() => {
      const error = new ApiError(0, "timeout", TIMEOUT_MESSAGE);
      controller.abort(error);
      reject(error);
    }, ms);
    run(controller.signal)
      .then(resolve, reject)
      .finally(() => {
        clearTimeout(timer);
        caller?.removeEventListener("abort", onCallerAbort);
      });
  });
}

/** fetch. 네트워크 실패는 ApiError `network`, 취소(signal)는 그 abort 사유를 그대로 던진다. */
async function send(url: string, init: RequestInit): Promise<Response> {
  try {
    return await fetch(url, init);
  } catch (cause) {
    if (init.signal?.aborted) throw init.signal.reason;
    if (cause instanceof DOMException && cause.name === "AbortError") throw cause;
    throw new ApiError(0, "network", statusMessage(0));
  }
}

/**
 * 2xx 본문. 204·빈 본문은 undefined. JSON 이 아니면(CloudFront SPA 폴백의 index.html, 프록시 문구 등) 텍스트를 데이터로
 * 넘기지 않고 ApiError `bad_response` 로 실패시킨다(TASK-28#3) — 화면이 문자열을 객체로 쓰다 TypeError 가 나지 않게.
 */
async function parseBody<T>(response: Response): Promise<T> {
  if (response.status === 204) return undefined as T;
  const text = await response.text();
  if (!text) return undefined as T;
  try {
    return JSON.parse(text) as T;
  } catch {
    throw new ApiError(response.status, "bad_response", BAD_RESPONSE_MESSAGE);
  }
}

const BAD_RESPONSE_MESSAGE = "서버 응답을 해석하지 못했습니다. 잠시 후 다시 시도하세요.";

async function toApiError(response: Response): Promise<ApiError> {
  const retryHeader = response.headers.get("Retry-After");
  const retryAfter = retryHeader && /^\d+$/.test(retryHeader.trim()) ? Number(retryHeader.trim()) : undefined;
  let body: ErrorBody | null = null;
  try {
    const parsed: unknown = JSON.parse(await response.text());
    body = parsed && typeof parsed === "object" ? parsed : null;
  } catch {
    body = null;
  }
  const serverCode = typeof body?.error === "string" && ERROR_CODE_PATTERN.test(body.error) ? body.error : null;
  const contract = serverCode !== null;
  const code = serverCode ?? `http_${response.status}`;
  const message =
    contract && typeof body?.message === "string" && body.message ? body.message : statusMessage(response.status);
  const fields =
    contract && body?.fields && typeof body.fields === "object" ? (body.fields as Record<string, string>) : undefined;
  return new ApiError(response.status, code, message, { fields, retryAfter });
}
