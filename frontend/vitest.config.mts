import react from "@vitejs/plugin-react";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

// TASK-71#3 커버리지 하한 — Sonar CI 게이트(scripts/_sonar.sh: board-ci-frontend coverage LT 92)와 같은 값.
// npm run test:coverage(make test-coverage·make sonar-scan)일 때만 검사하고, 미만이면 실패한다. npm test(make test)는 커버리지를 재지 않는다.
// 실측 floor(COVERAGE_FLOOR) 규칙: 실측(%)에서 0.5%p 여유를 빼고 정수 %로 내린다(분기 흔들림으로 CI 가 빨개지지 않게, test_layers_test 가 검사).
// branches: TASK-71 때 91.87%(1379/1501) → 91(빈틈). TASK-74 lib·hooks 단위 확대 뒤 93.79%(2026-12-10, 1497/1596), 2026-12-24 재측정 93.63%(1500/1602) → 93(래칫 — 게이트 위, 다시 떨어지지 않게 묶는다).
// floor 는 적힌 그대로 건다(게이트로 깎지 않는다 — 게이트 위의 floor 는 래칫, TASK-72 리뷰, test_layers_test 가 검사).
// make sonar-scan 은 하한을 끄고 돈다(scripts/sonar.sh) — 거기서는 Sonar 게이트가 판정한다.
// Sonar 게이트는 그대로다. 표는 docs/test-boundaries.md 커버리지 하한 절.
const COVERAGE_GATE = 92;
const COVERAGE_FLOOR = { branches: 93 };

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) },
  },
  test: {
    environment: "jsdom",
    globals: false,
    setupFiles: ["./vitest.setup.ts"],
    // TASK-71#2 피라미드 층: npm test(= make test)는 모든 프로젝트를 돈다. make test-unit·test-slice 가 --project 로 하나만 고른다.
    //   unit  = 순수 로직(lib·hooks·설정) — 화면 렌더 없음.  slice = 페이지·컴포넌트 렌더 + MSW 로 API 를 흉내 낸 화면 단위(docs/test-boundaries.md)
    // 루트에 include 를 두지 않는다 — extends: true 가 루트 include 를 프로젝트 include 에 더해(배열 병합) 모든 파일이 두 프로젝트에 다 든다(TASK-71 실측).
    // 프로젝트 include 는 name 다음 줄 한 줄로 둔다 — test_layers_test 가 모든 테스트 파일이 한 프로젝트에만 드는지 이 줄을 읽어 검사한다.
    projects: [
      { extends: true, test: { name: "unit",
        include: ["src/lib/**/*.test.{ts,tsx}", "src/hooks/**/*.test.{ts,tsx}", "src/*.test.{ts,tsx}"] } },
      { extends: true, test: { name: "slice",
        include: ["src/app/**/*.test.{ts,tsx}", "src/components/**/*.test.{ts,tsx}"] } },
      // TASK-73 계약 층: 생성 타입 신선도·오류 코드 매핑·MSW 계약 검사기 자체. 모든 MSW 응답·요청의 스펙 검사는 vitest.setup.ts 가 unit·slice 에도 건다.
      { extends: true, test: { name: "contract",
        include: ["src/contract/**/*.test.{ts,tsx}"] } },
    ],
    // 파일의 첫 테스트는 jsdom·모듈 로딩(콜드 스타트)까지 떠안아, make test 가 백엔드 빌드와 겹치면 기본 5초를 넘겼다(TASK-29 리뷰).
    // 실제로 멈춘 테스트는 그대로 잡히고 느린 머신에서만 여유를 준다. 워커 수도 코어 절반으로 묶어 부하를 줄인다.
    testTimeout: 15_000,
    hookTimeout: 15_000,
    maxWorkers: "50%",
    // TASK-73 전체 실행 끝에 어떤 테스트도 모의하지 않은 스펙 연산을 실패로 알린다(src/test/contract-ops-reporter.ts, 예외는 UNMOCKED_OPERATIONS)
    reporters: ["default", "./src/test/contract-ops-reporter.ts"],
    // next.config.ts 의 trailingSlash:true 를 next/link 에 알린다(빌드에서는 Next 가 이 값을 주입한다).
    env: { __NEXT_TRAILING_SLASH: "true" },
    // TASK-67#4 커버리지는 npm run test:coverage(make sonar-scan)일 때만 — SonarQube 가 coverage/lcov.info 를 읽는다
    coverage: {
      provider: "v8",
      reporter: ["lcov", "text-summary"],
      reportsDirectory: "coverage",
      include: ["src/**/*.{ts,tsx}"],
      exclude: ["src/**/*.test.{ts,tsx}"],
      thresholds: {
        lines: COVERAGE_GATE,
        branches: COVERAGE_FLOOR.branches,
      },
    },
  },
});
