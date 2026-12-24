// ---
// title: errors-edges.test
// description: '오류 문장 경계 단위 테스트 — 표에 있는 코드 문자열, OAuth 콜백 모르는 코드의 로그인·연결 fallback, Object 원형 이름(toString 등)은 코드로 보지 않음, ApiError 가 아닌 값, rate_limited 의 Retry-After 유무'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] errors.test.ts 는 표와 HTML·영어 차단을 보지만, 문자열 코드 입력·연결 모드의 모르는 코드·원형 이름 같은 분기가 비어 있었다(TASK-74 AC 1). 이 모듈은 변이 테스트 대상이다.
// [동작] 입력: 코드 문자열·ApiError·그 밖의 값 → errorMessage·oauthErrorMessage → 단언: 표 문장 또는 fallback.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit), 변이 점수(make test-mutation).
// [한계] 표의 모든 문장 내용은 errors.test.ts·error-codes.test.ts(계약 코드 목록과 맞춤)가 본다.
// TASK-74: 오류 문장 경계 단위
import { describe, expect, it } from "vitest";

import { ApiError, statusMessage } from "@/lib/api";
import { ERROR_MESSAGES, errorMessage, OAUTH_LINK_FALLBACK, OAUTH_LINK_MESSAGES, OAUTH_LOGIN_FALLBACK, oauthErrorMessage } from "@/lib/errors";

const FALLBACK = "요청을 처리하지 못했습니다. 잠시 후 다시 시도하세요.";

// == AC/DoD ==

describe("TASK-74#1 errorMessage 입력 종류", () => {
  it("TASK-74#1 문자열 코드는 표 문장, 모르는 코드·원형 이름·형식이 틀린 코드는 일반 문장", () => {
    expect(errorMessage("email_taken")).toBe(ERROR_MESSAGES.email_taken);
    expect(errorMessage("no_such_code")).toBe(FALLBACK);
    expect(errorMessage("toString")).toBe(FALLBACK);
    expect(errorMessage("constructor")).toBe(FALLBACK);
    expect(errorMessage("Email_Taken")).toBe(FALLBACK);
  });

  it("TASK-74#1 ApiError 도 Error 도 문자열도 아니면 일반 문장", () => {
    expect(errorMessage(new Error("영어 아님 한글"))).toBe(FALLBACK);
    expect(errorMessage(undefined)).toBe(FALLBACK);
    expect(errorMessage({ code: "email_taken" })).toBe(FALLBACK);
  });

  it("TASK-74#1 rate_limited 는 Retry-After 가 있을 때만 초를 말하고, 없거나 0 이면 표 문장", () => {
    expect(errorMessage(new ApiError(429, "rate_limited", "m", { retryAfter: 5 }))).toBe("요청이 너무 많습니다. 5초 후 다시 시도하세요.");
    expect(errorMessage(new ApiError(429, "rate_limited", "m"))).toBe(ERROR_MESSAGES.rate_limited);
    expect(errorMessage(new ApiError(429, "rate_limited", "m", { retryAfter: 0 }))).toBe(ERROR_MESSAGES.rate_limited);
    expect(errorMessage(new ApiError(429, "other_code", "m", { retryAfter: 5 }))).toBe(statusMessage(429));
  });

  it("TASK-74#1 표에 없는 코드는 한국어이고 <> 가 없는 서버 문장, 아니면 상태 문장", () => {
    expect(errorMessage(new ApiError(409, "brand_new", "새 충돌입니다"))).toBe("새 충돌입니다");
    expect(errorMessage(new ApiError(409, "brand_new", "<b>새 충돌</b>"))).toBe(statusMessage(409));
    expect(errorMessage(new ApiError(409, "brand_new", "conflict"))).toBe(statusMessage(409));
  });
});

describe("TASK-74#1 oauthErrorMessage", () => {
  it("TASK-74#1 모르는·형식이 틀린 코드는 모드별 fallback(코드를 드러내지 않는다)", () => {
    expect(oauthErrorMessage("nope_code")).toBe(OAUTH_LOGIN_FALLBACK);
    expect(oauthErrorMessage("nope_code", "link")).toBe(OAUTH_LINK_FALLBACK);
    expect(oauthErrorMessage("<x>", "link")).toBe(OAUTH_LINK_FALLBACK);
    expect(oauthErrorMessage("hasOwnProperty", "link")).toBe(OAUTH_LINK_FALLBACK);
  });

  it("TASK-74#1 연결 모드는 연결 전용 문장이 있으면 그것, 없으면 표 문장", () => {
    expect(oauthErrorMessage("access_denied", "link")).toBe(OAUTH_LINK_MESSAGES.access_denied);
    expect(oauthErrorMessage("access_denied")).toBe(ERROR_MESSAGES.access_denied);
    expect(oauthErrorMessage("suspended", "link")).toBe(ERROR_MESSAGES.suspended);
  });
});

// == Coverage ==
