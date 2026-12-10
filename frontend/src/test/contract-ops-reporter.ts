// ---
// title: frontend/src/test/contract-ops-reporter
// description: vitest 전체 실행 끝에 테스트 파일마다 기록한 "모의된 스펙 연산"을 모아, 어떤 테스트도 모의하지 않은 스펙 연산(이유 있는 예외 밖)과 낡은 예외가 있으면 실패시키는 reporter
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] MSW 계약 검사는 모의된 응답만 본다 — 스펙에 있지만 아무 테스트도 모의하지 않은 연산은 프론트가 부르더라도 계약 검사를 한 번도 받지 않는다(TASK-73 리뷰).
// [동작] onInit: 임시 디렉터리를 만들어 CONTRACT_OPS_DIR 로 워커에 넘긴다 → 워커: vitest.setup.ts 가 파일마다 {file, ops} JSON 을 쓴다
//   → onTestRunEnd: 기록한 파일 수가 저장소의 모든 테스트 파일 수와 같을 때만(전체 실행) unmockedOperations 로 모의 없는 연산·낡은 예외를 세어
//   있으면 목록을 출력하고 종료 코드 1. 일부 파일만 돈 실행(--project·파일 지정)은 건너뛴다고 알린다.
// [확인] src/contract/msw-contract.test.ts(unmockedOperations 규칙), npm test 전체 실행(make test·make test-contract).
// [한계] "프론트가 부르는 연산"을 소스에서 찾지 않고, 스펙의 모든 연산에서 이유 있는 예외(UNMOCKED_OPERATIONS)를 뺀다 — 새 엔드포인트가 생기면 모의를 더하거나 이유를 적어야 한다.
import { mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

import type { Reporter } from "vitest/node";

import { unmockedOperations } from "./contract";

const TEST_FILE = /\.test\.tsx?$/;

function testFiles(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) return testFiles(full);
    return TEST_FILE.test(entry.name) ? [full] : [];
  });
}

export default class ContractOpsReporter implements Reporter {
  private dir = "";

  onInit() {
    this.dir = mkdtempSync(join(tmpdir(), "contract-ops-"));
    process.env.CONTRACT_OPS_DIR = this.dir;  // ---- 1
  }

  onTestRunEnd() {
    const records = readdirSync(this.dir).map(
      (name) => JSON.parse(readFileSync(join(this.dir, name), "utf8")) as { file: string; ops: string[] },
    );
    rmSync(this.dir, { recursive: true, force: true });
    const ran = new Set(records.map((r) => r.file));
    const all = testFiles(join(process.cwd(), "src"));
    if (all.some((f) => !ran.has(f))) {
      console.log(`[contract] 모의 연산 확인 건너뜀 — 일부 테스트 파일만 돌았다(${ran.size}/${all.length})`);
      return;
    }
    const { missing, stale } = unmockedOperations(records.flatMap((r) => r.ops));
    if (missing.length || stale.length) {
      console.error(
        "[contract] 스펙 연산 중 어떤 테스트도 모의하지 않은 것이 있다 — 모의를 더하거나 src/test/contract.ts UNMOCKED_OPERATIONS 에 이유를 적는다:\n  " +
          [...missing.map((op) => `모의 없음: ${op}`), ...stale.map((op) => `낡은 예외(이미 모의됨·스펙에 없음): ${op}`)].join("\n  "),
      );
      process.exitCode = 1;  // ---- 2
    } else {
      console.log("[contract] 스펙 연산이 모두 모의됐다(예외는 src/test/contract.ts UNMOCKED_OPERATIONS 만)");
    }
  }
}

// ======== 노트 ========
// 1 워커로 디렉터리 넘기기
//   설명: reporter 는 메인 프로세스에서 워커보다 먼저 초기화된다. 환경변수는 워커(fork·thread)가 물려받으므로 기록할 곳을 이렇게 알린다.
// 2 종료 코드로 실패
//   설명: 모든 테스트가 통과해도 이 확인이 실패하면 npm test 가 0 이 아닌 코드로 끝나야 make test 가 멈춘다.
