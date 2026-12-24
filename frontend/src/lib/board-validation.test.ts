// ---
// title: board-validation.test
// description: '글·댓글 입력 검증 단위 테스트 — ASCII 공백만은 빈 값, 유니코드 공백은 내용, 제목 100자·본문 20000자·댓글 2000자 경계값'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 글·댓글 검증은 백엔드 Bean Validation((?s).*\S.* 와 길이)과 같아야 하는데 편집기 렌더 테스트로만 덮여 경계값·공백 규칙이 고정돼 있지 않았다(TASK-74 AC 1).
// [동작] 입력: 공백 종류별 문자열, 상한 ±1 길이 → validateComment·validatePost → 단언: 필드별 오류 문장 또는 null·빈 객체.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 단언의 세기는 변이 테스트(make test-mutation)가 잰다.
// [한계] Java \S 와 JS 정규식의 공백 정의 차이는 ASCII 공백 6종과 대표 유니코드 공백만 본다.
// TASK-74: 글·댓글 입력 검증 단위
import { describe, expect, it } from "vitest";

import { COMMENT_MAX, CONTENT_MAX, TITLE_MAX, validateComment, validatePost } from "@/lib/board-validation";

// == AC/DoD ==

describe("TASK-74#1 validateComment", () => {
  it("TASK-74#1 ASCII 공백(스페이스·탭·개행·VT·FF·CR)만이면 입력 안내", () => {
    for (const blank of ["", " ", "\t", "\n", "\v", "\f", "\r", " \t\n\v\f\r "]) {
      expect(validateComment(blank)).toBe("댓글을 입력하세요");
    }
  });

  it("TASK-74#1 유니코드 공백(전각·NBSP)은 Java \\S 처럼 내용으로 본다", () => {
    expect(validateComment("　")).toBeNull();
    expect(validateComment(" ")).toBeNull();
  });

  it("TASK-74#1 2000자까지 통과, 2001자는 길이 오류", () => {
    expect(COMMENT_MAX).toBe(2000);
    expect(validateComment("a".repeat(2000))).toBeNull();
    expect(validateComment("a".repeat(2001))).toBe("댓글은 1~2000자입니다");
    expect(validateComment(" ".repeat(2001))).toBe("댓글을 입력하세요");
  });
});

describe("TASK-74#1 validatePost", () => {
  it("TASK-74#1 제목·본문 모두 맞으면 빈 객체", () => {
    expect(validatePost({ title: "t", content: "c" })).toEqual({});
  });

  it("TASK-74#1 공백만이면 각각 입력 안내", () => {
    expect(validatePost({ title: " \n", content: "\t" })).toEqual({ title: "제목을 입력하세요", content: "본문을 입력하세요" });
  });

  it("TASK-74#1 제목 100자·본문 20000자 경계", () => {
    expect([TITLE_MAX, CONTENT_MAX]).toEqual([100, 20000]);
    expect(validatePost({ title: "a".repeat(100), content: "b".repeat(20000) })).toEqual({});
    expect(validatePost({ title: "a".repeat(101), content: "b".repeat(20001) })).toEqual({
      title: "제목은 1~100자입니다",
      content: "본문은 1~20000자입니다",
    });
  });

  it("TASK-74#1 한 필드만 틀리면 그 필드만 담는다", () => {
    expect(validatePost({ title: "a".repeat(101), content: "ok" })).toEqual({ title: "제목은 1~100자입니다" });
    expect(validatePost({ title: "ok", content: "" })).toEqual({ content: "본문을 입력하세요" });
  });
});

// == Coverage ==
