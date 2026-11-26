// ---
// title: tags.test
// description: '태그 입력 테스트 — 서버 TagNames.normalize 와 같은 NFC·공백·소문자 정규화, 30자 한도, 최대 5개와 중복 합치기(TASK-14#3)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import { describe, expect, it } from "vitest";

import { addTag, MAX_TAGS, normalizeTag } from "@/lib/tags";

// TASK-14#3 태그 입력: 서버 TagNames.normalize 와 같은 정규화 미리보기, 최대 5개.
describe("TASK-14#3 태그 정규화(서버 TagNames 미러)", () => {
  it("TASK-14#3 NFC → 앞뒤 공백 제거 → 안쪽 공백 한 칸 → 소문자", () => {
    expect(normalizeTag("  Spring \t  Boot  ")).toEqual({ name: "spring boot" });
    expect(normalizeTag("JaVa")).toEqual({ name: "java" });
    expect(normalizeTag("Café")).toEqual({ name: "café" });  // ---- 1
    expect(normalizeTag("한")).toEqual({ name: "한" });  // ---- 2
  });

  it("TASK-14#3 Java \\s 와 같이 ASCII 공백만 접고, 앞뒤는 Java strip 규칙으로 자른다", () => {
    expect(normalizeTag("a　　b")).toEqual({ name: "a　　b" });
    expect(normalizeTag("　a b　")).toEqual({ name: "a b" });
  });

  it("TASK-14#3 비었거나 30자(코드 포인트) 초과면 오류", () => {
    expect(normalizeTag("   ").error).toBe("태그가 비어 있습니다");
    expect(normalizeTag("a".repeat(30))).toEqual({ name: "a".repeat(30) });
    expect(normalizeTag("a".repeat(31)).error).toBe("태그는 30자 이하여야 합니다");
    expect(normalizeTag("😀".repeat(30))).toEqual({ name: "😀".repeat(30) });
  });
});

describe("TASK-14#3 태그 추가", () => {
  it("TASK-14#3 정규화한 이름으로 추가하고 중복은 하나로 합친다", () => {
    expect(addTag([], " Java ")).toEqual({ tags: ["java"] });
    expect(addTag(["java"], "JAVA")).toEqual({ tags: ["java"] });
  });

  it("TASK-14#3 5개를 넘으면 오류이고 목록은 그대로다", () => {
    const five = ["a", "b", "c", "d", "e"];
    expect(MAX_TAGS).toBe(5);
    expect(addTag(five, "f")).toEqual({ tags: five, error: "태그는 5개까지 붙일 수 있습니다" });
    expect(addTag(five, "A")).toEqual({ tags: five });  // ---- 3
  });

  it("TASK-14#3 잘못된 태그는 오류", () => {
    expect(addTag(["a"], "x".repeat(31))).toEqual({ tags: ["a"], error: "태그는 30자 이하여야 합니다" });
  });
});

// ======== 노트 ========
// 1 결합 악센트
//   설명: 입력은 e + 결합 악센트(NFD)이고 기대값은 é 한 글자(NFC)다. 정규화가 없으면 눈에는 같은 태그가 서버에서 다른 이름으로 저장된다.
//   개념: 유니코드 정규화(NFC)
// 2 한글 자모
//   설명: 자모로 풀어 쓴 한(NFD)도 완성형 한 글자로 합친다 — 백엔드 정규화와 같은 이름이 나와야 한다.
// 3 이미 있는 태그
//   설명: 개수 검사보다 중복 확인이 먼저다. A 는 정규화하면 이미 있는 a 와 합쳐져 개수가 늘지 않으므로 5개가 차 있어도 오류 없이 그대로다.
