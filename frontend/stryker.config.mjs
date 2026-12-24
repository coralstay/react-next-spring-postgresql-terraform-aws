// ---
// title: stryker.config
// description: StrykerJS 변이 테스트 설정 — 프론트 핵심 lib 7개(api·auth·errors·board-query·uploads·drafts·tags)를 vitest 러너로, concurrency 2, 변이 점수 하한(break) 미만이면 실패
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 커버리지는 단언 없는 실행도 세므로 테스트의 질을 모른다. 핵심 lib 의 코드를 조금씩 바꿔(변이) 테스트가 실패하는지로 단언의 세기를 잰다(TASK-74 AC 3).
// [동작] npm run test:mutation(make test-mutation) → 대상 7개 파일에 변이를 만들고, 변이마다 vitest.mutation.config.mts(lib 단위 테스트만)를 돌려
//   죽은·산 변이를 센다 → 콘솔 표(clear-text)·HTML·JSON 보고서(reports/mutation/) → 점수가 thresholds.break 미만이면 종료 코드 1.
// [확인] make test-mutation(VM), test_layers_test(TASK-74#3: 러너·concurrency·대상·하한이 문서와 같은지). 실측 점수는 TASK-74 노트·docs/test-boundaries.md.
// [한계] 무겁다(변이 수백 개 × 단위 테스트) — make test 에는 없다. 정적 변이(모듈 상수·표)는 뺀다(노트 1). 생성 타입·화면 코드는 대상이 아니다. 동치 변이(겉으로 같은 동작)는 생존으로 남는다.
/** @type {import('@stryker-mutator/api/core').PartialStrykerOptions} */
export default {
  testRunner: "vitest",
  vitest: { configFile: "vitest.mutation.config.mts" },
  mutate: [
    "src/lib/api.ts",
    "src/lib/auth.ts",
    "src/lib/errors.ts",
    "src/lib/board-query.ts",
    "src/lib/uploads.ts",
    "src/lib/drafts.ts",
    "src/lib/tags.ts",
  ],
  coverageAnalysis: "perTest",
  ignoreStatic: true,  // ---- 1
  concurrency: 2,
  timeoutMS: 10000,
  reporters: ["clear-text", "progress-append-only", "html", "json"],
  htmlReporter: { fileName: "reports/mutation/mutation.html" },
  jsonReporter: { fileName: "reports/mutation/mutation.json" },
  thresholds: { high: 90, low: 75, break: 85 },  // ---- 2
  tempDirName: ".stryker-tmp",
  cleanTempDir: "always",
};

// ======== 노트 ========
// 1 정적 변이 제외
//   설명: 모듈을 불러올 때 한 번 실행되는 값(오류 문장 표·상수)의 변이는 변이마다 모든 테스트를 다시 불러와야 해서, 첫 실측(2026-12-11)에서 전체의 13%(139개)가
//   시간의 56% 를 먹고 남은 시간이 2시간 반으로 나왔다. 표 내용은 errors.test.ts·error-codes.test.ts(계약 코드 목록)가 따로 고정하므로 뺀다.
//   관련: TASK-74#3
// 2 변이 점수 하한
//   설명: break 는 실측 점수를 내린 뒤 2점 뺀 값이다(타임아웃 변이로 한두 점 흔들려도 빨개지지 않게). 2026-12-24 VM 실측 87.32% → 85.
//   high·low 는 보고서 색만 정한다.
//   값과 실측은 docs/test-boundaries.md '변이 테스트' 절, test_layers_test 가 같은지 본다.
//   관련: TASK-74#3
