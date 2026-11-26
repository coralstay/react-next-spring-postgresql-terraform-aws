// ---
// title: vitest.setup
// description: vitest 공통 셋업 — MSW 서버 수명 주기, 테스트마다 쿠키·sessionStorage 정리, Testing Library 대기 시간
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import "@testing-library/jest-dom/vitest";
import { cleanup, configure } from "@testing-library/react";
import { afterAll, afterEach, beforeAll } from "vitest";

import { clearCookies, server } from "@/test/server";

configure({ asyncUtilTimeout: 5000 });  // ---- 1

beforeAll(() => {
  server.listen({ onUnhandledRequest: "error" });  // ---- 2
});

afterEach(() => {
  cleanup();
  server.resetHandlers();
  clearCookies();
  window.sessionStorage.clear();  // ---- 3
});

afterAll(() => {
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
// 3 sessionStorage 비우기
//   설명: 초안(TASK-29#3)·auth.next 가 다음 테스트로 새지 않게 한다.
//   관련: TASK-29#3
//   개념: 테스트 격리
