// ---
// title: frontend/src/contract/api-types
// description: 계약 스펙(contract/openapi.json)에서 openapi-typescript 로 API 타입 파일(src/lib/api-schema.gen.ts) 내용을 만드는 생성기 — 신선도 테스트와 make contract-update 가 같은 함수를 쓴다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 프론트 API 타입을 손으로 쓰면 백엔드 응답 모양과 어긋나도 아무도 모른다(TASK-73). 스펙에서 생성하고, 생성 경로를 하나로 둬야
//   "생성 명령의 결과"와 "테스트가 기대하는 결과"가 갈라지지 않는다(CLI 와 프로그램 API 의 머리말 차이 같은 것).
// [동작] 입력: 스펙 객체 → openapi-typescript(기본 옵션) → astToString → 머리말 주석 + 본문 문자열. 파일 경로 상수도 여기 둔다.
// [확인] src/contract/api-types.test.ts(커밋 파일과 같은지, CONTRACT_UPDATE=1 이면 다시 쓴다).
// [한계] openapi-typescript 버전을 올리면 출력이 바뀔 수 있다 — 그래서 package.json 에 정확한 버전으로 고정했고, 올릴 때 make contract-update 로 다시 만든다.
import { resolve } from "node:path";

import openapiTS, { astToString, type OpenAPI3 } from "openapi-typescript";

/** vitest·npm 은 frontend/ 에서 돈다(jsdom 환경의 import.meta.url 은 file: 이 아니라 쓰지 않는다). */
export const SPEC_PATH = resolve(process.cwd(), "../contract/openapi.json");
export const TYPES_PATH = resolve(process.cwd(), "src/lib/api-schema.gen.ts");

export const BANNER = [
  "// 생성 파일 — 손으로 고치지 않는다. contract/openapi.json(백엔드 OpenApiContractTest)에서 openapi-typescript 로 만든다.",
  "// 다시 만들기: make contract-update (TASK-73). 낡으면 src/contract/api-types.test.ts 가 실패한다.",
  "",
].join("\n");

/** 스펙 → 타입 파일 내용. 같은 스펙이면 같은 문자열이다. */
export async function renderApiTypes(spec: unknown): Promise<string> {
  const ast = await openapiTS(spec as OpenAPI3);
  return BANNER + astToString(ast);
}
