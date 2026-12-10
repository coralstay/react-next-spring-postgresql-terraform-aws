// ---
// title: frontend/src/contract/msw-contract.test
// description: MSW 계약 검사기(src/test/contract.ts)가 스펙에 맞는 모의는 통과시키고, 필드 변이·모르는 필드·빠진 필드·모르는 오류 코드·스펙에 없는 경로·메서드·상태·쿼리·잘못된 요청 본문은 잡는지, 실제 MSW 서버 경로로도 잡는지 검증
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 모든 테스트의 MSW 응답·요청을 스펙으로 검사하는 장치(vitest.setup.ts)가 실제로 어긋남을 잡는지 따로 고정해야 한다 — 검사기가 아무것도
//   잡지 못해도 다른 테스트는 모두 녹색이다(TASK-73 AC 3).
// [동작] 준비: 커밋된 스펙(CONTRACT_SPEC)과 필드 하나를 바꾼 변이 스펙 → 실행: ContractValidator.request·response, 그리고 전용 setupServer 에
//   installContractChecks 를 걸어 api() 로 실제 요청 → 단언: 맞는 모의는 위반 0, 어긋난 모의는 그 필드·코드·경로를 말하는 위반.
// [확인] 이 파일(make test·make test-contract, vitest contract 프로젝트).
// [한계] 검사기의 경로 매칭은 스펙 템플릿 정규식이다 — /api 밖(S3 presigned PUT 등)은 보지 않는다.
// TASK-73: MSW 응답·요청 계약 검사기
import { http, HttpResponse } from "msw";
import { setupServer } from "msw/node";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

import { api } from "@/lib/api";
import { makePost, makeSummary, pageOf } from "@/test/board";
import {
  CONTRACT_SPEC,
  ContractValidator,
  EXEMPT_HEADER,
  installContractChecks,
  mockedOperations,
  type OpenApiDoc,
  specOperations,
  takeViolations,
  UNMOCKED_OPERATIONS,
  unmockedOperations,
} from "@/test/contract";
import { server } from "@/test/server";

const URL_BASE = "http://localhost:3000/api";
const validator = new ContractValidator(CONTRACT_SPEC);
const json = (v: unknown) => JSON.stringify(v);

function mutatedSpec(from: string, to: string): OpenApiDoc {
  return JSON.parse(JSON.stringify(CONTRACT_SPEC).replaceAll(`"${from}"`, `"${to}"`)) as OpenApiDoc;
}

// == AC/DoD ==

describe("TASK-73#3 응답 본문 검증(성공·오류)", () => {
  it("TASK-73#3 픽스처로 만든 글 상세·목록 응답은 스펙에 맞는다", () => {
    expect(validator.response("GET", `${URL_BASE}/posts/1`, 200, json(makePost()), null)).toEqual([]);
    expect(validator.response("GET", `${URL_BASE}/posts?page=0`, 200, json(pageOf([makeSummary()])), null)).toEqual([]);
    expect(validator.response("GET", `${URL_BASE}/posts/1`, 200, json(makePost({ category: null })), null)).toEqual([]);
  });

  it("TASK-73#3 TASK-73#D1 스펙의 필드 이름이 바뀌면(백엔드 변이) 같은 모의가 실패하고 그 필드를 말한다", () => {
    const mutated = new ContractValidator(mutatedSpec("likedByMe", "likedByUser"));
    const violations = mutated.response("GET", `${URL_BASE}/posts/1`, 200, json(makePost()), null);
    expect(violations.join("\n")).toMatch(/likedByMe/);
    expect(violations.join("\n")).toMatch(/likedByUser/);
  });

  it("TASK-73#3 모의에 모르는 필드·빠진 필드·틀린 타입이 있으면 실패한다", () => {
    const missing: Record<string, unknown> = { ...makePost() };
    delete missing.likeCount;
    expect(validator.response("GET", `${URL_BASE}/posts/1`, 200, json(missing), null).join()).toMatch(/likeCount/);
    expect(validator.response("GET", `${URL_BASE}/posts/1`, 200, json({ ...makePost(), extra: 1 }), null).join()).toMatch(/extra/);
    expect(validator.response("GET", `${URL_BASE}/posts/1`, 200, json({ ...makePost(), id: "1" }), null).join()).toMatch(/\/id/);
  });

  it("TASK-73#3 TASK-73#4 오류 본문은 ErrorResponse — 스펙에 없는 오류 코드·모르는 필드·빠진 message 는 실패, http_<상태> 는 통과", () => {
    const ok = { status: 404, error: "post_not_found", message: "글을 찾을 수 없습니다" };
    expect(validator.response("GET", `${URL_BASE}/posts/9`, 404, json(ok), null)).toEqual([]);
    expect(validator.response("GET", `${URL_BASE}/posts/9`, 502, json({ status: 502, error: "http_502", message: "x" }), null)).toEqual([]);
    expect(validator.response("GET", `${URL_BASE}/posts/9`, 404, json({ ...ok, error: "post_gone" }), null).join()).toMatch(/error/);
    expect(validator.response("GET", `${URL_BASE}/posts/9`, 404, json({ ...ok, detail: "x" }), null).join()).toMatch(/detail/);
    expect(validator.response("GET", `${URL_BASE}/posts/9`, 404, json({ status: 404, error: "not_found" }), null).join()).toMatch(/message/);
    expect(validator.response("GET", `${URL_BASE}/posts/9`, 400, "<html>", null).join()).toMatch(/JSON 이 아니다/);
  });

  it("TASK-73#3 스펙에 없는 경로·메서드·성공 상태는 실패하고, 가짜 경로 목록과 exempt 헤더는 건너뛴다", () => {
    expect(validator.response("GET", `${URL_BASE}/postz`, 200, "{}", null).join()).toBe("");
    expect(validator.request("GET", `${URL_BASE}/postz`, "").join()).toMatch(/스펙에 없는 경로/);
    expect(validator.request("PUT", `${URL_BASE}/posts/1`, "").join()).toMatch(/스펙에 없는 메서드/);
    expect(validator.response("POST", `${URL_BASE}/auth/signup`, 200, "{}", null).join()).toMatch(/스펙에 없는 응답 상태/);
    expect(validator.request("GET", `${URL_BASE}/gw`, "")).toEqual([]);
    expect(validator.response("GET", `${URL_BASE}/posts/1`, 200, "{}", "TASK-28#2")).toEqual([]);
    expect(validator.request("PUT", "http://storage.test/bucket/x", "binary")).toEqual([]);
  });
});

describe("TASK-73#3 요청 검증(api.ts 가 보내는 경로·메서드·쿼리·본문)", () => {
  it("TASK-73#3 요청 본문의 모르는 필드·빠진 필수 필드·스펙에 없는 쿼리 이름은 실패한다", () => {
    expect(validator.request("POST", `${URL_BASE}/posts`, json({ title: "t", content: "c", tags: [] }))).toEqual([]);
    expect(validator.request("POST", `${URL_BASE}/posts`, json({ title: "t", body: "c" })).join()).toMatch(/body|content/);
    expect(validator.request("PATCH", `${URL_BASE}/posts/1`, json({ categorySlug: null }))).toEqual([]);
    expect(validator.request("GET", `${URL_BASE}/posts?page=0&sort=latest`, "")).toEqual([]);
    expect(validator.request("GET", `${URL_BASE}/posts?pageNo=0`, "").join()).toMatch(/pageNo/);
    expect(validator.request("POST", `${URL_BASE}/posts/1/like`, json({ x: 1 })).join()).toMatch(/본문이 없는 연산/);
    expect(validator.request("POST", `${URL_BASE}/posts`, json({}), 400), "서버가 거절한(400) 요청은 본문을 보지 않는다").toEqual([]);
    expect(validator.request("GET", `${URL_BASE}/posts?pageNo=0`, "", 400).join(), "경로·쿼리 이름은 거절돼도 본다").toMatch(/pageNo/);
  });
});

describe("TASK-73#3 모의되지 않은 스펙 연산(contract-ops-reporter 규칙)", () => {
  it("TASK-73#3 요청을 스펙 연산 키(메서드 + 경로 템플릿)로 묶고, 가짜 경로·/api 밖은 묶지 않는다", () => {
    expect(validator.operationKey("get", `${URL_BASE}/posts/7`)).toBe("GET /posts/{id}");
    expect(validator.operationKey("POST", `${URL_BASE}/posts/7/comments`)).toBe("POST /posts/{postId}/comments");
    expect(validator.operationKey("GET", `${URL_BASE}/gw`)).toBeNull();
    expect(validator.operationKey("PUT", "http://storage.test/bucket/x")).toBeNull();
  });

  it("TASK-73#3 모의 없는 연산 = 스펙 연산 − 모의된 연산 − 이유 있는 예외, 모의됐거나 스펙에 없는 예외는 낡았다", () => {
    const all = specOperations();
    expect(all).toContain("GET /posts/{id}");
    const everything = unmockedOperations(all.filter((op) => !Object.hasOwn(UNMOCKED_OPERATIONS, op)));
    expect(everything).toEqual({ missing: [], stale: [] });
    expect(unmockedOperations(all.filter((op) => op !== "GET /tags" && !Object.hasOwn(UNMOCKED_OPERATIONS, op))).missing).toEqual(["GET /tags"]);
    expect(unmockedOperations(all).stale.sort()).toEqual(Object.keys(UNMOCKED_OPERATIONS).sort());
    for (const reason of Object.values(UNMOCKED_OPERATIONS)) expect(reason.length).toBeGreaterThan(10);
  });
});

describe("TASK-73#3 MSW 서버에 건 검사(vitest.setup.ts 와 같은 장치)", () => {
  const local = setupServer();
  let detach: () => void = () => {};

  beforeAll(() => {
    server.close();  // 공용 서버 대신 이 파일만의 서버로 본다(같은 fetch 를 둘이 가로채지 않게)
    local.listen({ onUnhandledRequest: "error" });
    detach = installContractChecks(local);
  });
  afterAll(() => {
    detach();
    local.close();
    server.listen({ onUnhandledRequest: "error" });
  });

  it("TASK-73#3 api() 로 받은 모의 응답의 어긋남이 위반으로 모인다(테스트 끝에 vitest.setup.ts 가 실패시키는 목록)", async () => {
    await takeViolations();
    local.use(http.get("*/api/posts/:id", () => HttpResponse.json({ ...makePost(), likedByMe: "yes" })));
    await api("/posts/1");
    const violations = await takeViolations();
    expect(violations.join("\n")).toMatch(/GET \/api\/posts\/1 → 200 응답 본문: \/likedByMe/);
    expect(mockedOperations.has("GET /posts/{id}")).toBe(true);
    local.use(http.get("*/api/posts/:id", () => HttpResponse.json(makePost(), { headers: { [EXEMPT_HEADER]: "TASK-73#3" } })));
    await api("/posts/1");
    expect(await takeViolations()).toEqual([]);
  });
});

// == Coverage ==
