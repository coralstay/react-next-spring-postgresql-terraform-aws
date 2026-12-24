// ---
// title: vitest.mutation.config
// description: 변이 테스트(Stryker) 전용 vitest 설정 — lib 단위 테스트만, 공통 셋업(MSW·계약 검사)은 같게, 전체 실행 끝 연산 reporter 는 빼고 워커 하나
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] Stryker 는 변이마다 테스트를 다시 돈다. 기본 설정(vitest.config.mts)은 페이지 렌더 테스트(slice)까지 돌고, 끝에 '모의되지 않은 스펙 연산' reporter 가
//   일부만 돈 실행을 실패로 본다. 변이 대상(src/lib 핵심 모듈)을 죽이는 것은 lib 단위 테스트의 몫이라 그것만 돈다(TASK-74 AC 3, 5GB VM).
// [동작] vitest.config.mts 와 같은 플러그인·별칭·jsdom·셋업(MSW·계약 검사)·환경변수로, include 는 src/lib 단위 테스트만, reporter 는 기본, 워커는 하나.
// [확인] make test-mutation(stryker.config.mjs 가 이 파일을 쓴다), test_layers_test(TASK-74#3: lib 단위 테스트만인지).
// [한계] Stryker 샌드박스(.stryker-tmp/sandbox-*)에서는 저장소 루트의 contract/openapi.json 상대 경로가 어긋나 별칭으로 루트 파일을 가리킨다.
//   페이지 렌더 테스트가 죽이는 변이는 여기서 생존으로 센다 — 점수는 'lib 단위 테스트의 세기'다. 셋업·별칭을 vitest.config.mts 와 손으로 맞춘다.
import react from "@vitejs/plugin-react";
import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

/** 저장소 루트의 contract/openapi.json. Stryker 는 frontend 를 .stryker-tmp/sandbox-XXXX 로 복사해 돌리므로 상대 경로가 어긋난다 — 위로 올라가며 찾는다. */
function contractSpec(): string {
  for (let dir = dirname(fileURLToPath(import.meta.url)); dir !== dirname(dir); dir = dirname(dir)) {
    const spec = join(dir, "contract", "openapi.json");
    if (existsSync(spec)) return spec;
  }
  throw new Error("contract/openapi.json 을 찾지 못했다");
}

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: [
      { find: "@", replacement: fileURLToPath(new URL("./src", import.meta.url)) },
      { find: /^(\.\.\/)+contract\/openapi\.json$/, replacement: contractSpec() },
    ],
  },
  test: {
    environment: "jsdom",
    globals: false,
    setupFiles: ["./vitest.setup.ts"],
    include: ["src/lib/**/*.test.{ts,tsx}"],
    testTimeout: 15_000,
    hookTimeout: 15_000,
    maxWorkers: 1,
    env: { __NEXT_TRAILING_SLASH: "true" },
  },
});
