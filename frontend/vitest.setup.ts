// ---
// title: vitest.setup
// description: vitest 공통 셋업 — MSW 서버 수명 주기와 API 계약 검사(모의 응답·요청을 스펙으로), 테스트마다 쿠키·sessionStorage 정리, Testing Library 대기 시간
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 모든 테스트 파일이 같은 MSW 서버·정리 순서·대기 시간을 써야 테스트끼리 상태가 새지 않는다. 모의가 API 계약에서 벗어나면 테스트가 실패해야 한다(TASK-73).
// [동작] MSW 서버 listen/close, 계약 검사 설치(모든 모의 응답·요청을 contract/openapi.json 으로) → 테스트마다: 계약 위반이 있으면 실패, 렌더 정리·핸들러·쿠키·sessionStorage 초기화
//   → 파일 끝: 모의된 스펙 연산을 기록(contract-ops-reporter 가 모은다).
// [확인] 모든 vitest 테스트, src/contract/msw-contract.test.ts(검사기 자체).
// [한계] 테스트가 끝난 뒤에 도착한 응답의 위반은 다음 테스트에서 보고될 수 있다.
import "@testing-library/jest-dom/vitest";
import { cleanup, configure } from "@testing-library/react";
import { randomUUID } from "node:crypto";
import { writeFileSync } from "node:fs";
import { join } from "node:path";

import { afterAll, afterEach, beforeAll } from "vitest";

import { installContractChecks, mockedOperations, takeViolations } from "@/test/contract";
import { clearCookies, server } from "@/test/server";

configure({ asyncUtilTimeout: 5000 });  // ---- 1

beforeAll(() => {
  server.listen({ onUnhandledRequest: "error" });  // ---- 2
});

installContractChecks(server);  // ---- 3

afterEach(async () => {
  const violations = await takeViolations();
  if (violations.length) {
    throw new Error(`MSW 모의·요청이 API 계약(contract/openapi.json)과 다르다 — 모의를 스펙에 맞추거나, 백엔드가 바뀌었으면 make contract-update:\n  ${violations.join("\n  ")}`);
  }
});

afterEach(() => {
  cleanup();
  server.resetHandlers();
  clearCookies();
  window.sessionStorage.clear();  // ---- 4
});

afterAll(({}, suite) => {
  const dir = process.env.CONTRACT_OPS_DIR;  // ---- 5
  if (dir) {
    const file = (suite as { filepath?: string }).filepath ?? "";
    writeFileSync(join(dir, `${randomUUID()}.json`), JSON.stringify({ file, ops: [...mockedOperations] }));
  }
  server.close();
});

// ======== 노트 ========
// 1 비동기 대기 5초
//   설명: findBy*/waitFor 기본 대기(1초)는 전체 스위트를 병렬로 돌릴 때(make test 중 백엔드 빌드와 겹칠 때 등)
//   모자라서 간헐 실패가 났다(TASK-13#5 계정 목록). 실제 실패는 그대로 잡히고 느린 머신에서만 여유를 준다.
//   관련: TASK-13#5
// 2 모르는 요청은 실패
//   설명: 핸들러가 없는 요청은 테스트 실패로 본다(모르는 API 호출을 숨기지 않는다).
//   관련: src/test/server.ts
// 3 MSW 계약 검사
//   설명: 모든 MSW 응답(성공·오류 본문)과 api.ts 가 보낸 요청(경로·메서드·쿼리 이름·본문)을 contract/openapi.json 으로 검사하고(src/test/contract.ts),
//   위반이 있으면 그 테스트를 실패시킨다. 정리(afterEach) 전에 본문 읽기를 기다린다. 일부러 계약을 어기는 응답은 x-contract-exempt 헤더로 뺀다.
//   관련: TASK-73#3, src/contract/msw-contract.test.ts
// 4 sessionStorage 비우기
//   설명: 초안(TASK-29#3)·auth.next 가 다음 테스트로 새지 않게 한다.
//   관련: TASK-29#3
//   개념: 테스트 격리
// 5 모의된 연산 기록
//   설명: 파일이 끝날 때 이 파일에서 모의된 스펙 연산을 contract-ops-reporter 가 준 디렉터리에 쓴다. reporter 가 전체 실행 끝에 모아
//   어떤 테스트도 모의하지 않은 스펙 연산을 실패로 알린다(TASK-73). 환경변수가 없으면(reporter 없이 돈 실행) 쓰지 않는다.
