// ---
// title: auth.test
// description: 'safeNext 테스트 — 로그인 뒤 이동 ?next= 를 같은 오리진 경로만 허용하고 역슬래시·제어 문자·인코딩 우회를 막는다(TASK-28#1)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import { describe, expect, it } from "vitest";

import { safeNext } from "@/lib/auth";

// TASK-28#1 FE-1: `?next=` 는 new URL 기준 같은 오리진만, pathname+search+hash 만 쓴다.
// TASK-28#B1 로그인 후 이동은 언제나 같은 오리진이다.
describe("TASK-28#1 safeNext: 오픈 리다이렉트 차단", () => {
  const origin = window.location.origin;

  it.each([
    ["/", "/"],
    ["/posts/", "/posts/"],
    ["/posts/edit/?id=3", "/posts/edit/?id=3"],
    ["/admin/?tab=users#top", "/admin/?tab=users#top"],
    ["/account/#step-up", "/account/#step-up"],
    ["/a/../posts/", "/posts/"],
    ["/검색/?q=한글", "/%EA%B2%80%EC%83%89/?q=%ED%95%9C%EA%B8%80"],
    [`${origin}/posts/?id=1#c`, "/posts/?id=1#c"],
  ])("TASK-28#1 TASK-28#B1 같은 오리진 경로 %j 는 %j 로 쓴다", (next, expected) => {
    expect(safeNext(next)).toBe(expected);
  });

  it.each([
    "https://evil.com/",  // ---- 1
    "http://evil.com",
    "//evil.com",
    "//evil.com/path",
    "///evil.com",
    "javascript:alert(1)",
    "data:text/html,<script>alert(1)</script>",
    `${origin}@evil.com/`,
    `${origin.replace("http", "https")}/posts/`,
    "/\\evil.com",  // ---- 2
    "\\\\evil.com",
    "/\\/evil.com",
    "\\/evil.com",
    "\t/evil.com",  // ---- 3
    "/\t/evil.com",
    "/\n/evil.com",
    "/\r/evil.com",
    "/%09/evil.com\t",
    "\u0000/evil.com",
    "/\u007F/evil.com",
    "/%2F/evil.com",  // ---- 4
    "/%2f%2fevil.com",
    "/%5Cevil.com",
    "/%5cevil.com",
    "/%09/evil.com",
    "/%0A/evil.com",
    `${origin}//evil.com`,
    "evil.com",  // ---- 5
    "posts/",
    "",
    " ",
  ])("TASK-28#1 TASK-28#B1 %j 는 거부하고 fallback", (next) => {
    expect(safeNext(next)).toBe("/");
    expect(safeNext(next, "/account/")).toBe("/account/");
  });

  it("TASK-28#1 null·undefined 는 fallback", () => {
    expect(safeNext(null)).toBe("/");
    expect(safeNext(undefined, "/x/")).toBe("/x/");
  });

  it("TASK-28#B1 허용된 결과는 언제나 '/' 로 시작하고 '//'·'/\\' 로 시작하지 않는다", () => {
    const samples = ["/", "/posts/?q=a", "/a//b", `${origin}/x#y`];
    for (const next of samples) {
      const result = safeNext(next);
      expect(result.startsWith("/")).toBe(true);
      expect(result.startsWith("//")).toBe(false);
      expect(result.startsWith("/\\")).toBe(false);
      expect(new URL(result, origin).origin).toBe(origin);
    }
  });
});

// ======== 노트 ========
// 1 다른 오리진·스킴
//   설명: 절대 URL·프로토콜 상대(//)·슬래시를 더 붙인 꼴은 new URL 로 풀면 오리진이 달라지므로 fallback 이다(오픈 리다이렉트 방지).
// 2 역슬래시
//   설명: 브라우저는 http(s) URL 의 역슬래시를 / 로 바꿔 /\evil.com 이 //evil.com(다른 호스트)이 된다. 역슬래시가 있으면 파싱 전에 fallback 이다.
// 3 탭·개행·제어 문자
//   설명: URL 파서는 탭·개행을 조용히 지워 /\t/evil.com 을 //evil.com 으로 만든다. 그래서 파싱 전에 제어 문자가 있으면 바로 fallback 이다.
// 4 인코딩 우회
//   설명: %2F·%5C·%09 처럼 인코딩한 / \ 제어 문자는 디코드한 경로를 다시 검사해 막는다. 디코드되면 // 나 \ 가 되어 다른 호스트로 읽힐 수 있기 때문이다.
// 5 상대 경로·빈 값
//   설명: / 로 시작하지 않는 값(호스트처럼 보이는 evil.com 포함)과 빈 값·공백은 해석이 모호하므로 같은 오리진 경로로 보지 않고 fallback 이다.
