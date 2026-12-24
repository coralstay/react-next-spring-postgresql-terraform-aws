// ---
// title: drafts-edges.test
// description: '초안 저장소 경계 단위 테스트 — sessionStorage 를 못 쓸 때(사생활 모드) 모든 함수가 조용히 건너뜀, 깨진·옛 버전·객체가 아닌 값, 사용자 지정 삭제, 개수 상한 정리에서 깨진 항목이 먼저 지워짐, 초안이 아닌 키는 남김'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] drafts.test.ts 는 저장·상한·용량 초과 흐름을 보지만, 저장소 자체를 못 쓰는 경우와 깨진 값 분기가 비어 있었다(분기 84%, TASK-74 AC 1).
//   초안은 세션이 끝나도 입력을 지키는 장치(TASK-29 규칙 B1)라 저장소 오류가 화면 오류로 번지면 안 된다.
// [동작] 준비: window.sessionStorage 접근이 throw 하게 바꾸거나 깨진 JSON·다른 버전 값을 넣는다 → 실행: saveDraft·loadDraft·clearDraft·clearAllDrafts·clearDraftsOf
//   → 단언: 예외 없이 false·null, 지운 키·남은 키.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit), 변이 점수(make test-mutation).
// [한계] 실제 브라우저의 사생활 모드 동작(쓰기만 실패 등)은 접근 자체 실패와 setItem 실패 두 가지로만 흉내 낸다.
// TASK-74: 초안 저장소 경계 단위
import { afterEach, describe, expect, it, vi } from "vitest";

import {
  clearAllDrafts,
  clearDraft,
  clearDraftsOf,
  DRAFT_MAX_ENTRIES,
  draftKeys,
  loadDraft,
  saveDraft,
} from "@/lib/drafts";

function blockStorage() {
  vi.spyOn(window, "sessionStorage", "get").mockImplementation(() => {
    throw new DOMException("denied", "SecurityError");
  });
}

const envelope = (userId: number, savedAt: number, data: unknown = {}) => JSON.stringify({ v: 1, userId, savedAt, data });

afterEach(() => {
  vi.restoreAllMocks();
});

// == AC/DoD ==

describe("TASK-74#1 저장소를 못 쓸 때", () => {
  it("TASK-74#1 접근이 막히면 저장 false·읽기 null·지우기는 아무 일 없이 끝난다", () => {
    blockStorage();
    expect(saveDraft(draftKeys.newPost, 1, { title: "a" })).toBe(false);
    expect(loadDraft(draftKeys.newPost, 1)).toBeNull();
    expect(() => clearDraft(draftKeys.newPost)).not.toThrow();
    expect(() => clearAllDrafts()).not.toThrow();
    expect(() => clearDraftsOf(1)).not.toThrow();
  });

  it("TASK-74#1 쓰기·지우기가 모두 실패하면 false(예외를 밖으로 내지 않는다)", () => {
    vi.spyOn(Storage.prototype, "setItem").mockImplementation(() => {
      throw new DOMException("full", "QuotaExceededError");
    });
    vi.spyOn(Storage.prototype, "removeItem").mockImplementation(() => {
      throw new DOMException("denied", "SecurityError");
    });
    expect(saveDraft(draftKeys.newPost, 1, { title: "a" })).toBe(false);
    expect(() => clearDraft(draftKeys.newPost)).not.toThrow();
    expect(() => clearDraft(draftKeys.newPost, 1)).not.toThrow();
  });

  it("TASK-74#1 목록 순회가 실패해도 전체·사용자별 삭제는 조용히 끝난다", () => {
    window.sessionStorage.setItem(draftKeys.newPost, envelope(1, 1));
    vi.spyOn(Storage.prototype, "key").mockImplementation(() => {
      throw new Error("broken");
    });
    expect(() => clearAllDrafts()).not.toThrow();
    expect(() => clearDraftsOf(1)).not.toThrow();
  });
});

describe("TASK-74#1 깨진 값", () => {
  it.each([
    ["JSON 아님", "{"],
    ["null", "null"],
    ["숫자", "3"],
    ["옛 버전", JSON.stringify({ v: 0, userId: 1, savedAt: 1, data: {} })],
    ["userId 가 문자열", JSON.stringify({ v: 1, userId: "1", savedAt: 1, data: {} })],
    ["data 없음", JSON.stringify({ v: 1, userId: 1, savedAt: 1 })],
  ])("TASK-74#1 %s 이면 없는 초안(null)", (_n, raw) => {
    window.sessionStorage.setItem(draftKeys.newPost, raw);
    expect(loadDraft(draftKeys.newPost, 1)).toBeNull();
  });

  it("TASK-74#1 data 가 거짓 값이어도 키가 있으면 그 사용자의 초안이다", () => {
    window.sessionStorage.setItem(draftKeys.newPost, envelope(1, 1, 0));
    expect(loadDraft(draftKeys.newPost, 1)).toBe(0);
    expect(loadDraft(draftKeys.newPost, 2)).toBeNull();
  });
});

describe("TASK-74#1 사용자 지정 삭제", () => {
  it("TASK-74#1 userId 를 주면 그 사용자 초안일 때만 지우고, 깨진 값은 지운다", () => {
    window.sessionStorage.setItem(draftKeys.newPost, envelope(2, 1));
    clearDraft(draftKeys.newPost, 1);
    expect(window.sessionStorage.getItem(draftKeys.newPost)).not.toBeNull();
    clearDraft(draftKeys.newPost, 2);
    expect(window.sessionStorage.getItem(draftKeys.newPost)).toBeNull();
    window.sessionStorage.setItem(draftKeys.newPost, "{");
    clearDraft(draftKeys.newPost, 1);
    expect(window.sessionStorage.getItem(draftKeys.newPost)).toBeNull();
  });

  it("TASK-74#1 clearDraftsOf·clearAllDrafts 는 초안이 아닌 키(auth.next)를 남긴다", () => {
    window.sessionStorage.setItem("auth.next", "/posts/");
    window.sessionStorage.setItem(draftKeys.comment(1), envelope(1, 1));
    window.sessionStorage.setItem(draftKeys.comment(2), envelope(2, 1));
    clearDraftsOf(1);
    expect(window.sessionStorage.getItem(draftKeys.comment(1))).toBeNull();
    expect(window.sessionStorage.getItem(draftKeys.comment(2))).not.toBeNull();
    clearAllDrafts();
    expect(window.sessionStorage.getItem(draftKeys.comment(2))).toBeNull();
    expect(window.sessionStorage.getItem("auth.next")).toBe("/posts/");
  });
});

describe("TASK-74#1 개수 상한 정리", () => {
  it("TASK-74#1 꽉 차면 깨진 항목(savedAt 모름 = 0)부터 지우고 새 초안과 최신 것은 남긴다", () => {
    window.sessionStorage.setItem(draftKeys.editPost(0), "{");
    for (let i = 1; i < DRAFT_MAX_ENTRIES; i++) window.sessionStorage.setItem(draftKeys.editPost(i), envelope(1, 1000 + i));
    expect(saveDraft(draftKeys.newPost, 1, { title: "n" })).toBe(true);
    expect(window.sessionStorage.getItem(draftKeys.editPost(0))).toBeNull();
    expect(window.sessionStorage.getItem(draftKeys.editPost(1))).not.toBeNull();
    expect(loadDraft(draftKeys.newPost, 1)).toEqual({ title: "n" });
  });

  it("TASK-74#1 같은 키를 다시 저장하면 자기 자신은 정리 대상에서 빠져 아무것도 지우지 않는다", () => {
    for (let i = 0; i < DRAFT_MAX_ENTRIES; i++) window.sessionStorage.setItem(draftKeys.editPost(i), envelope(1, 1000 + i));
    expect(saveDraft(draftKeys.editPost(0), 1, { title: "again" })).toBe(true);
    for (let i = 0; i < DRAFT_MAX_ENTRIES; i++) expect(window.sessionStorage.getItem(draftKeys.editPost(i))).not.toBeNull();
  });
});

// == Coverage ==
