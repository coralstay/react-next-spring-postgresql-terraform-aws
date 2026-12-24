// ---
// title: validation.test
// description: '가입 입력 검증 단위 테스트 — 이메일 공백·길이·형식, 비밀번호 코드 포인트 8자·UTF-8 72바이트·문자와 숫자, 닉네임 2~20자 경계값'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 가입 검증은 백엔드 SignupRequest·PasswordPolicy 와 같은 규칙이어야 하는데 가입 화면 렌더 테스트로만 덮여 경계값(8자·72바이트·320자·2/20자)이 고정돼 있지 않았다(TASK-74 AC 1).
// [동작] 입력: 경계 바로 안·밖의 이메일·비밀번호·닉네임 → validateSignup·isValidPassword·normalizeSignup → 단언: 필드별 오류 문장 또는 오류 없음.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 단언의 세기는 변이 테스트(make test-mutation)가 잰다.
// [한계] 서버가 최종 판단한다 — 서버 규칙이 바뀌면 이 표도 같이 고쳐야 한다(계약 스펙은 길이 상한만 담는다).
// TASK-74: 가입 입력 검증 단위
import { describe, expect, it } from "vitest";

import { isValidPassword, normalizeSignup, PASSWORD_MESSAGE, validateSignup } from "@/lib/validation";

const OK = { email: "a@b.co", password: "abcdefg1", nickname: "닉네임" };

// == AC/DoD ==

describe("TASK-74#1 isValidPassword: 백엔드 PasswordPolicy 경계값", () => {
  it.each([
    ["abcdefg1", true],
    ["abcdef1", false],
    ["12345678", false],
    ["abcdefgh", false],
    ["가나다라마바사1", true],
    ["😀😀😀😀😀😀a1", true],
    ["😀😀😀😀😀a1", false],
    ["a1" + "x".repeat(70), true],
    ["a1" + "x".repeat(71), false],
    ["a1" + "가".repeat(23), true],
    ["a1" + "가".repeat(24), false],
    ["abc def 1", true],
    ["abcdefg١", true],
  ])("TASK-74#1 %j → %s", (password, ok) => {
    expect(isValidPassword(password)).toBe(ok);
  });
});

describe("TASK-74#1 validateSignup: 필드별 오류", () => {
  it("TASK-74#1 모두 맞으면 오류가 없다", () => {
    expect(validateSignup(OK)).toEqual({});
  });

  it("TASK-74#1 이메일: 비었으면 입력 안내, 320자 초과면 길이, 모양이 틀리면 형식", () => {
    expect(validateSignup({ ...OK, email: "   " }).email).toBe("이메일을 입력하세요");
    const at320 = `${"a".repeat(314)}@b.com`;
    expect(at320.length).toBe(320);
    expect(validateSignup({ ...OK, email: at320 }).email).toBeUndefined();
    expect(validateSignup({ ...OK, email: `a${at320}` }).email).toBe("이메일이 너무 깁니다");
    for (const bad of ["ab.co", "a@b", "a@@b.co", "a b@c.co", "@b.co", "a@bco"]) {
      expect(validateSignup({ ...OK, email: bad }).email).toBe("이메일 형식이 아닙니다");
    }
    expect(validateSignup({ ...OK, email: "  a@b.co  " }).email).toBeUndefined();
  });

  it("TASK-74#1 비밀번호는 자르지 않고 그대로 검사하며 틀리면 정책 문장", () => {
    expect(validateSignup({ ...OK, password: "short1" }).password).toBe(PASSWORD_MESSAGE);
    expect(validateSignup({ ...OK, password: " abcdef1" }).password).toBeUndefined();
    expect(validateSignup({ ...OK, password: "      a1" }).password).toBeUndefined();
  });

  it("TASK-74#1 닉네임: 자른 뒤 비면 입력 안내, 2~20자(UTF-16 길이) 밖이면 길이", () => {
    expect(validateSignup({ ...OK, nickname: "  " }).nickname).toBe("닉네임을 입력하세요");
    expect(validateSignup({ ...OK, nickname: "a" }).nickname).toBe("닉네임은 2~20자입니다");
    expect(validateSignup({ ...OK, nickname: " ab " }).nickname).toBeUndefined();
    expect(validateSignup({ ...OK, nickname: "a".repeat(20) }).nickname).toBeUndefined();
    expect(validateSignup({ ...OK, nickname: "a".repeat(21) }).nickname).toBe("닉네임은 2~20자입니다");
    expect(validateSignup({ ...OK, nickname: "😀".repeat(10) }).nickname).toBeUndefined();
    expect(validateSignup({ ...OK, nickname: "😀".repeat(10) + "a" }).nickname).toBe("닉네임은 2~20자입니다");
  });

  it("TASK-74#1 여러 필드가 틀리면 각각 오류를 담는다", () => {
    expect(validateSignup({ email: "", password: "", nickname: "" })).toEqual({
      email: "이메일을 입력하세요",
      password: PASSWORD_MESSAGE,
      nickname: "닉네임을 입력하세요",
    });
  });

  it("TASK-74#1 normalizeSignup 은 이메일·닉네임만 자르고 비밀번호는 그대로다", () => {
    expect(normalizeSignup({ email: " a@b.co ", password: " p w ", nickname: " n " })).toEqual({
      email: "a@b.co",
      password: " p w ",
      nickname: "n",
    });
  });
});

// == Coverage ==
