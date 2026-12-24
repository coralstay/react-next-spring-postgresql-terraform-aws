// ---
// title: providers.test
// description: '로그인 제공자 단위 테스트 — 소셜 로그인·계정 연결 시작 URL, 제공자 → registrationId 역매핑, 표시 이름 표'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 소셜 로그인 시작 URL·제공자 매핑이 틀리면 백엔드 /oauth2/authorization/<id> 로 못 가는데, 로그인·계정 화면 테스트로만 간접 확인됐다(TASK-74 AC 1).
// [동작] 입력: 제공자 id·Provider → socialLoginHref·socialLinkHref·socialIdOf → 단언: /api 아래 경로, 역매핑, LOCAL·PHONE 은 소셜이 아님.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit).
// [한계] 백엔드에 실제로 그 registrationId 가 등록됐는지는 통합 테스트(OAuth2LoginTest)가 본다.
// TASK-74: 로그인 제공자 목록·URL 단위
import { describe, expect, it } from "vitest";

import { PROVIDER_LABELS, SOCIAL_PROVIDERS, socialIdOf, socialLinkHref, socialLoginHref } from "@/lib/providers";

// == AC/DoD ==

describe("TASK-74#1 소셜 제공자", () => {
  it("TASK-74#1 로그인·연결 시작 URL 은 같은 오리진 /api 아래 백엔드 경로다", () => {
    expect(socialLoginHref("google")).toBe("/api/oauth2/authorization/google");
    expect(socialLinkHref("kakao")).toBe("/api/me/identities/link/kakao");
  });

  it("TASK-74#1 Provider → registrationId 역매핑, 소셜이 아닌 수단은 null", () => {
    for (const p of SOCIAL_PROVIDERS) expect(socialIdOf(p.provider)).toBe(p.id);
    expect(socialIdOf("LOCAL")).toBeNull();
    expect(socialIdOf("PHONE")).toBeNull();
  });

  it("TASK-74#1 제공자 목록 순서·표시 이름은 표 그대로다", () => {
    expect(SOCIAL_PROVIDERS.map((p) => p.id)).toEqual(["google", "github", "naver", "kakao", "cognito"]);
    expect(SOCIAL_PROVIDERS.map((p) => p.label)).toEqual(["Google", "GitHub", "네이버", "카카오", "Cognito"]);
    expect(PROVIDER_LABELS.LOCAL).toBe("이메일·비밀번호");
    expect(PROVIDER_LABELS.PHONE).toBe("휴대폰");
  });
});

// == Coverage ==
