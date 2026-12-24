// ---
// title: board-query-edges.test
// description: '목록 쿼리 경계 단위 테스트 — Java Character.isWhitespace 표(U+2007·U+00A0·U+FEFF 는 공백 아님, U+001C~U+001F·U+2028 은 공백), 공백뿐인 필터는 없음, 페이지 쪽수 계산, API 쿼리 변환'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 검색어·필터 자르기는 서버 String.strip() 과 같아야 같은 검색이 된다. board-query.test.ts 는 대표 값만 보아 Java 공백 표의 경계(U+2007 제외 등)가 비어 있었다(TASK-74 AC 1).
// [동작] 입력: 경계 코드 포인트, URL 쿼리 → isJavaWhitespace·javaStrip·parseListFilters·maxPageCount·listApiQuery → 단언: 참/거짓·자른 문자열·필터·API 쿼리.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit), 변이 점수(make test-mutation).
// [한계] Java 쪽 표는 Character.isWhitespace 문서 기준이다 — 서버 실제 동작은 통합 테스트(PostSearchTest)가 본다.
// TASK-74: 목록 쿼리 경계 단위
import { describe, expect, it } from "vitest";

import { isJavaWhitespace, javaStrip, listApiQuery, MAX_OFFSET, maxPageCount, parseListFilters } from "@/lib/board-query";

// == AC/DoD ==

describe("TASK-74#1 isJavaWhitespace 경계", () => {
  it.each([
    [0x08, false],
    [0x09, true],
    [0x0d, true],
    [0x0e, false],
    [0x1b, false],
    [0x1c, true],
    [0x1f, true],
    [0x20, true],
    [0x21, false],
    [0x00a0, false],
    [0x1680, true],
    [0x1fff, false],
    [0x2000, true],
    [0x2006, true],
    [0x2007, false],
    [0x2008, true],
    [0x200a, true],
    [0x200b, false],
    [0x2028, true],
    [0x2029, true],
    [0x202f, false],
    [0x205f, true],
    [0x3000, true],
    [0xfeff, false],
  ])("TASK-74#1 U+%s → %s", (cp, ws) => {
    expect(isJavaWhitespace(String.fromCodePoint(cp))).toBe(ws);
  });

  it("TASK-74#1 javaStrip 은 앞뒤만 자르고 가운데·서로게이트 쌍은 그대로", () => {
    expect(javaStrip("　 a b \u001f")).toBe("a b");
    expect(javaStrip(" x ")).toBe(" x ");
    expect(javaStrip(" 😀 ")).toBe("😀");
    expect(javaStrip("   ")).toBe("");
  });
});

describe("TASK-74#1 parseListFilters 의 빈 필터", () => {
  it("TASK-74#1 자른 뒤 빈 category·tag·q 는 필터 없음, sort 는 대소문자 무시", () => {
    const params = new URLSearchParams({ category: "　", tag: " ", q: "\t", sort: "POPULAR", includeHidden: "TRUE" });
    expect(parseListFilters(params)).toEqual({ sort: "popular", page: 1 });
    expect(parseListFilters(new URLSearchParams({ tag: " java " }))).toEqual({ tag: "java", sort: "latest", page: 1 });
  });
});

describe("TASK-74#1 쪽수·API 쿼리", () => {
  it("TASK-74#1 maxPageCount 는 OFFSET 상한 안의 마지막 0-기반 쪽 + 1", () => {
    expect(MAX_OFFSET).toBe(10_000);
    expect(maxPageCount(20)).toBe(501);
    expect(maxPageCount(3)).toBe(3334);
    expect(maxPageCount(10_000)).toBe(2);
  });

  it("TASK-74#1 listApiQuery 는 1-기반 쪽을 0-기반으로, 잘못된 검색어는 빼고 보낸다", () => {
    expect(listApiQuery({ sort: "latest", page: 3, q: "a" })).toMatchObject({ page: 2, q: undefined, sort: "latest" });
    expect(listApiQuery({ sort: "popular", page: 1, q: " ab ", includeHidden: true, category: "free", tag: "t" })).toMatchObject({
      page: 0,
      q: "ab",
      includeHidden: true,
      category: "free",
      tag: "t",
    });
  });
});

// == Coverage ==
