// ---
// title: frontend/src/contract/error-codes.test
// description: 프론트 오류 문장 표(errors.ts ERROR_MESSAGES)가 계약 스펙의 오류 코드 목록(ErrorCode)과 맞는지 — 표에 모르는 코드가 없고, 백엔드 코드가 빠짐없이 매핑됐는지(이유가 적힌 예외 목록만 허용)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 백엔드가 새 오류 코드를 내도 프론트 표는 손으로 고쳐야 해서 빠지면 서버 문장·상태 범위 문장으로 대신 보였다(TASK-73 AC 4).
//   표의 코드 목록(DOCUMENTED_CODES, errors.test.ts)도 docs/api.md 를 손으로 옮긴 것이라 백엔드와 직접 묶이지 않았다.
// [동작] 준비: 스펙 components.schemas.ErrorCode.enum(백엔드 소스 스캔 결과), ERROR_MESSAGES 키 → 단언: 표의 키 ⊆ 스펙 코드 ∪ 클라이언트 코드 ∪
//   OAuth 콜백 코드(이유 있음), 스펙 코드 ⊆ 표의 키 ∪ 매핑하지 않는 코드(이유 있음), 예외 목록끼리·스펙과 겹치지 않는다.
// [확인] 이 파일(make test·make test-contract, vitest contract 프로젝트).
// [한계] 코드가 어느 엔드포인트에서 나는지는 보지 않는다(스펙은 default 응답 하나에 전체 목록). 문장 내용(한국어·코드 비노출)은 errors.test.ts 가 본다.
// TASK-73: 프론트 오류 매핑 ↔ 계약 스펙 오류 코드 목록
import { describe, expect, it } from "vitest";

import { ERROR_MESSAGES } from "@/lib/errors";
import { CONTRACT_SPEC } from "@/test/contract";

// == AC/DoD ==

/** 클라이언트가 스스로 정하는 코드 — 서버 응답이 아니다(api.ts·uploads.ts). */
const CLIENT_CODES: Record<string, string> = {
  network: "fetch 실패(api.ts send)",
  cookies_blocked: "CSRF 쿠키가 저장되지 않음(api.ts, TASK-30#2)",
  timeout: "쓰기 요청 35초 초과(api.ts, TASK-30#3)",
  bad_response: "2xx 인데 본문이 JSON 이 아님(api.ts, TASK-28#3)",
  upload_failed: "S3 presigned PUT 실패(uploads.ts)",
  upload_stalled: "업로드 30초 진행 없음(uploads.ts, TASK-31#5)",
  upload_timeout: "업로드 5분 초과(uploads.ts, TASK-31#5)",
};

/**
 * OAuth 콜백 `?error=` 코드 — JSON 오류 본문이 아니라 리다이렉트 쿼리다. 백엔드(OAuth2LoginFailureHandler·SuccessHandler)가 Spring Security·제공자
 * 코드(RFC 6749·OIDC)를 그대로 넘기거나 자기 코드(oauth2_failed·link_expired 등)를 붙인다 — 스펙의 ErrorCode(오류 본문)에는 없다.
 */
const OAUTH_CALLBACK_CODES = [
  "access_denied", "authorization_request_not_found", "invalid_id_token", "invalid_nonce", "invalid_grant", "invalid_token_response",
  "invalid_user_info_response", "invalid_user_info", "oauth2_failed", "server_error", "temporarily_unavailable", "invalid_request",
  "unauthorized_client", "unsupported_response_type", "invalid_client", "unsupported_grant_type", "invalid_scope",
  "invalid_state_parameter", "client_registration_not_found", "login_required", "consent_required", "interaction_required",
  "missing_signature_verifier", "link_expired",
];

/** 백엔드가 내지만 프론트 표에 일부러 두지 않는 코드(이유). 비어 있으면 모든 백엔드 코드가 매핑돼 있다. */
const UNMAPPED_BACKEND_CODES: Record<string, string> = {};

const specCodes = (CONTRACT_SPEC.components.schemas.ErrorCode as { enum: string[] }).enum;
const tableCodes = Object.keys(ERROR_MESSAGES);

describe("TASK-73#4 오류 매핑 ↔ 스펙 오류 코드", () => {
  it("TASK-73#4 스펙에 오류 코드 목록(ErrorCode)이 있다", () => {
    expect(specCodes.length).toBeGreaterThan(20);
    expect(specCodes).toEqual([...specCodes].sort());
    expect(specCodes).toEqual(expect.arrayContaining(["validation", "unauthorized", "csrf", "post_not_found", "rate_limited"]));
  });

  it("TASK-73#4 프론트 표에 모르는 코드가 없다 — 표의 코드는 스펙 코드·클라이언트 코드·OAuth 콜백 코드 중 하나", () => {
    const known = new Set([...specCodes, ...Object.keys(CLIENT_CODES), ...OAUTH_CALLBACK_CODES]);
    expect(tableCodes.filter((c) => !known.has(c))).toEqual([]);
  });

  it("TASK-73#4 백엔드 오류 코드가 모두 프론트 표에 있다(일부러 뺀 코드는 이유와 함께 UNMAPPED_BACKEND_CODES)", () => {
    const unmapped = specCodes.filter((c) => !Object.hasOwn(ERROR_MESSAGES, c) && !Object.hasOwn(UNMAPPED_BACKEND_CODES, c));
    expect(unmapped, "errors.ts ERROR_MESSAGES 에 한국어 문장을 더한다").toEqual([]);
  });

  it("TASK-73#4 예외 목록은 낡지 않는다 — 클라이언트·OAuth 콜백 코드는 스펙 코드가 아니고, 매핑 제외 코드는 스펙에 있고 표에 없다", () => {
    expect(Object.keys(CLIENT_CODES).filter((c) => specCodes.includes(c))).toEqual([]);
    expect(OAUTH_CALLBACK_CODES.filter((c) => specCodes.includes(c))).toEqual([]);
    expect(Object.keys(CLIENT_CODES).filter((c) => !Object.hasOwn(ERROR_MESSAGES, c))).toEqual([]);
    for (const code of Object.keys(UNMAPPED_BACKEND_CODES)) {
      expect(specCodes).toContain(code);
      expect(Object.hasOwn(ERROR_MESSAGES, code)).toBe(false);
    }
  });
});

// == Coverage ==
