// ---
// title: frontend/src/contract/api-types.test
// description: 생성된 API 타입 파일(src/lib/api-schema.gen.ts)이 계약 스펙과 같은지 — 낡으면 make contract-update 안내와 함께 실패, CONTRACT_UPDATE=1 이면 다시 쓴다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 스펙이 바뀌었는데 생성 타입을 다시 만들지 않으면 프론트는 옛 계약의 타입으로 컴파일된다(TASK-73 AC 2).
// [동작] 준비: contract/openapi.json 읽기 → 실행: renderApiTypes → 단언: 커밋된 api-schema.gen.ts 와 같다(다르면 실패 문장에 make contract-update).
//   CONTRACT_UPDATE=1(scripts/contract.sh update)이면 비교 대신 파일을 쓴다. 변이: 스펙의 필드 이름 하나를 바꾸면 결과가 달라진다.
// [확인] 이 파일(make test·make test-contract, vitest contract 프로젝트).
// [한계] 타입이 api.ts·화면 코드에 실제로 맞는지는 tsc(next build·CI)가 본다 — vitest 는 타입 검사를 하지 않는다.
// TASK-73: 생성 API 타입 파일 신선도
import { readFileSync, writeFileSync } from "node:fs";

import { describe, expect, it } from "vitest";

import { renderApiTypes, SPEC_PATH, TYPES_PATH } from "@/contract/api-types";

function spec(): Record<string, unknown> {
  return JSON.parse(readFileSync(SPEC_PATH, "utf8")) as Record<string, unknown>;
}

// == AC/DoD ==

describe("TASK-73#2 스펙에서 생성한 API 타입", () => {
  it("TASK-73#2 커밋된 src/lib/api-schema.gen.ts 가 contract/openapi.json 에서 새로 만든 것과 같다(낡으면 make contract-update)", async () => {
    const fresh = await renderApiTypes(spec());
    if (process.env.CONTRACT_UPDATE === "1") {
      writeFileSync(TYPES_PATH, fresh);
      return;
    }
    const committed = readFileSync(TYPES_PATH, "utf8");
    expect(committed === fresh, "src/lib/api-schema.gen.ts 가 contract/openapi.json 과 다르다(낡았다) — make contract-update 로 다시 만든다").toBe(true);
  });

  it("TASK-73#2 TASK-73#D1 스펙의 응답 필드 이름 하나를 바꾸면 생성 결과가 달라진다(신선도 검사가 변이를 잡는다)", async () => {
    const original = spec();
    const mutated = JSON.parse(JSON.stringify(original).replace('"likedByMe"', '"likedByUser"')) as Record<string, unknown>;
    const [a, b] = await Promise.all([renderApiTypes(original), renderApiTypes(mutated)]);
    expect(a).toContain("likedByMe");
    expect(b).not.toEqual(a);
    expect(b).toContain("likedByUser");
  });

  it("TASK-73#2 생성 파일은 오류 계약 타입(ErrorCode·ErrorResponse)과 경로 타입을 담는다", () => {
    const text = readFileSync(TYPES_PATH, "utf8");
    expect(text).toMatch(/ErrorCode: "attachment_expired" \|/);
    expect(text).toContain("ErrorResponse: {");
    expect(text).toContain('"/posts/{id}": {');
  });
});

// == Coverage ==
