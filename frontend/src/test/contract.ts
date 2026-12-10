// ---
// title: frontend/src/test/contract
// description: 백엔드 계약 스펙(contract/openapi.json)으로 MSW 가 받은 요청(경로·메서드·쿼리 이름·본문)과 돌려준 응답(상태·성공·오류 본문)을 ajv 로 검증하는 테스트 도우미, 모든 테스트의 MSW 서버에 건다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] MSW 핸들러는 손으로 써서 백엔드가 필드·오류 코드를 바꿔도 프론트 테스트가 그대로 통과했다(TASK-73). 모의 응답과 api.ts 가 보낸 요청을
//   백엔드가 만든 스펙으로 검사해야 모의가 실제 계약에서 벗어나는 순간 테스트가 실패한다.
// [동작] 입력: 스펙 JSON, MSW 의 request:start(요청 본문 복제)·response:mocked(응답 복제) 이벤트 → 처리: /api 아래 요청만 경로 템플릿·메서드로
//   연산을 찾고, 쿼리 이름(선언된 것만)·필수 쿼리·요청 본문(requestBody 스키마)을 보고, 응답 상태(선언된 상태, 4xx·5xx 는 default = ErrorResponse)와
//   JSON 본문을 ajv(JSON Schema 2020-12, OpenAPI 3.1)로 검증 → 출력: 위반 문장 목록. vitest.setup.ts 가 테스트마다 모아 있으면 실패시킨다.
// [확인] src/contract/msw-contract.test.ts(필드 변이·오류 코드·모르는 경로·요청 본문), 그리고 MSW 를 쓰는 모든 테스트(make test·make test-contract).
// [한계] 스펙에 없는 의미(정렬 순서·페이지 수 계산·같은 id 의 일관성)는 보지 않는다. 쿼리 값의 형식, 헤더·쿠키는 보지 않는다.
//   일부러 계약을 어기는 테스트(TASK-28#2 형식이 틀린 오류 본문 등)는 스펙에 없는 가짜 경로(EXEMPT_PATHS)나 x-contract-exempt 응답 헤더로 뺀다.
import Ajv2020, { type ErrorObject, type ValidateFunction } from "ajv/dist/2020";
import addFormats from "ajv-formats";
import type { SetupServer } from "msw/node";

import contractSpec from "../../../contract/openapi.json";

type JsonSchema = Record<string, unknown>;

interface MediaType {
  schema?: JsonSchema;
}

interface Operation {
  parameters?: { name: string; in: string; required?: boolean }[];
  requestBody?: { required?: boolean; content?: Record<string, MediaType> };
  responses: Record<string, { content?: Record<string, MediaType> }>;
}

export interface OpenApiDoc {
  paths: Record<string, Record<string, Operation>>;
  components: { schemas: Record<string, JsonSchema> };
}

/** 응답 헤더 — 일부러 계약을 어기는 응답(형식이 틀린 본문을 다루는 테스트)에 이유(ASCII, 예: 카드 표식)와 함께 단다. */
export const EXEMPT_HEADER = "x-contract-exempt";

/**
 * 스펙에 없는 가짜 경로(백엔드 API 가 아니다). api.ts 의 일반 동작(비JSON 본문·형식이 틀린 오류·타임아웃·재시도)을 실제 엔드포인트와 무관하게
 * 보는 테스트가 쓴다. 이유 없이 늘리지 않는다 — 실제 엔드포인트를 흉내 내는 핸들러는 여기 넣지 않는다.
 */
export const EXEMPT_PATHS: { pattern: RegExp; reason: string }[] = [  // ---- 1
  { pattern: /^\/(a|b|c|d|broken|probe|offline)$/, reason: "api.test.ts·쿼리 훅 테스트의 가짜 경로(재시도·취소·CSRF·오프라인 동작)" },
  { pattern: /^\/(gw|odd|spring)$/, reason: "errors.test.ts 의 가짜 경로(HTML 502·Spring 기본 오류·형식이 틀린 코드, TASK-28#2)" },
];

const API_PREFIX = "/api";

/**
 * 스펙의 pattern 은 Java 정규식(Bean Validation @Pattern)이다. 앞머리 인라인 플래그 (?s) 는 JS 에 없어 dotAll(s) 플래그로 바꾼다.
 */
const javaRegExp = Object.assign(  // ---- 2
  (pattern: string, flags: string) =>
    pattern.startsWith("(?s)") ? new RegExp(pattern.slice(4), `${flags}s`) : new RegExp(pattern, flags),
  { code: "javaRegExp" },
);

interface Matched {
  template: string;
  op: Operation;
}

/** 스펙 하나에 대한 검증기. 스키마는 처음 쓸 때 컴파일해 둔다. */
export class ContractValidator {
  private readonly ajv: Ajv2020;
  private readonly cache = new Map<string, ValidateFunction>();
  private readonly templates: { template: string; regex: RegExp; params: number }[];

  constructor(private readonly doc: OpenApiDoc) {
    this.ajv = new Ajv2020({ strict: false, allErrors: true, validateSchema: false, code: { regExp: javaRegExp } });
    addFormats(this.ajv);
    this.ajv.addFormat("int32", { type: "number", validate: (n: number) => Number.isInteger(n) && Math.abs(n) <= 2 ** 31 });
    this.ajv.addFormat("int64", { type: "number", validate: (n: number) => Number.isInteger(n) });
    this.ajv.addSchema({ $id: "openapi.json", components: doc.components });
    this.templates = Object.keys(doc.paths)
      .map((template) => ({
        template,
        regex: new RegExp(`^${template.replace(/[.*+?^$()|[\]\\]/g, "\\$&").replace(/\\?\{[^/]+?\\?\}/g, "[^/]+")}$`),
        params: (template.match(/\{/g) ?? []).length,
      }))
      .sort((a, b) => a.params - b.params || a.template.localeCompare(b.template));  // ---- 3
  }

  /** /api 를 뗀 경로의 연산. 스펙 밖이면 위반 문장. 검사 대상이 아니면 null. */
  private match(method: string, url: URL): Matched | string | null {
    if (!url.pathname.startsWith(`${API_PREFIX}/`)) return null;
    const path = url.pathname.slice(API_PREFIX.length);
    if (EXEMPT_PATHS.some((e) => e.pattern.test(path))) return null;
    const found = this.templates.find((t) => t.regex.test(path));
    if (!found) return `스펙에 없는 경로 ${path}`;
    const op = this.doc.paths[found.template][method.toLowerCase()];
    if (!op) return `스펙에 없는 메서드 ${method} ${found.template}`;
    return { template: found.template, op };
  }

  private validator(key: string, schema: JsonSchema): ValidateFunction {
    let fn = this.cache.get(key);
    if (!fn) {
      const rebased = JSON.parse(JSON.stringify(schema).replaceAll('"#/components/', '"openapi.json#/components/'));  // ---- 4
      fn = this.ajv.compile(rebased);
      this.cache.set(key, fn);
    }
    return fn;
  }

  private check(key: string, schema: JsonSchema, text: string, where: string): string[] {
    let value: unknown;
    try {
      value = JSON.parse(text);
    } catch {
      return [`${where}: JSON 이 아니다(${text.slice(0, 60)})`];
    }
    const fn = this.validator(key, schema);
    return fn(value) ? [] : [`${where}: ${formatErrors(fn.errors)}`];
  }

  /** 요청이 맞는 스펙 연산 키("GET /posts/{id}"). /api 밖·가짜 경로·스펙 밖이면 null. */
  operationKey(method: string, rawUrl: string): string | null {
    const matched = this.match(method, new URL(rawUrl));
    return matched && typeof matched !== "string" ? `${method.toUpperCase()} ${matched.template}` : null;
  }

  /**
   * 요청(경로·메서드·쿼리 이름·본문) 위반. 모의가 4xx·5xx 로 거절한 요청은 본문을 보지 않는다 — 서버 검증 오류(400 validation)를 흉내 내는
   * 테스트는 일부러 틀린 본문을 보낸다. 성공(2xx)으로 받은 요청은 서버가 받아들일 본문이어야 한다.
   */
  request(method: string, rawUrl: string, body: string, responseStatus = 200): string[] {
    const url = new URL(rawUrl);
    const matched = this.match(method, url);
    if (matched === null) return [];
    const label = `${method} ${url.pathname}`;
    if (typeof matched === "string") return [`${label}: ${matched}`];
    const { op, template } = matched;
    const out: string[] = [];
    const query = (op.parameters ?? []).filter((p) => p.in === "query");
    for (const name of new Set(url.searchParams.keys())) {
      if (!query.some((p) => p.name === name)) out.push(`${label}: 스펙에 없는 쿼리 파라미터 ${name}`);
    }
    for (const p of query) {
      if (p.required && !url.searchParams.has(p.name)) out.push(`${label}: 필수 쿼리 파라미터 ${p.name} 가 없다`);
    }
    const schema = op.requestBody?.content?.["application/json"]?.schema;
    if (responseStatus >= 400) return out;  // ---- 5
    if (body) {
      if (!schema) out.push(`${label}: 요청 본문이 없는 연산인데 본문을 보냈다`);
      else out.push(...this.check(`${method} ${template} request`, schema, body, `${label} 요청 본문`));
    } else if (op.requestBody?.required) {
      out.push(`${label}: 필수 요청 본문이 없다`);
    }
    return out;
  }

  /** 응답(상태·본문) 위반. exempt 면(이유가 있는 헤더) 보지 않는다. */
  response(method: string, rawUrl: string, status: number, body: string, exempt: string | null): string[] {
    const url = new URL(rawUrl);
    const matched = this.match(method, url);
    if (matched === null || typeof matched === "string" || exempt) return [];
    const { op, template } = matched;
    const label = `${method} ${url.pathname} → ${status}`;
    const declared = op.responses[String(status)] ?? (status >= 400 ? op.responses.default : undefined);
    if (!declared) return [`${label}: 스펙에 없는 응답 상태(선언: ${Object.keys(op.responses).join(", ")})`];
    const schema = declared.content?.["application/json"]?.schema;
    if (!schema) return body ? [`${label}: 본문이 없는 응답인데 본문이 있다(${body.slice(0, 60)})`] : [];
    const key = `${method} ${template} ${op.responses[String(status)] ? status : "default"}`;
    return this.check(key, schema, body, `${label} 응답 본문`);
  }
}

function formatErrors(errors: ErrorObject[] | null | undefined): string {
  return (errors ?? [])
    .slice(0, 5)
    .map((e) => {
      const extra = e.keyword === "additionalProperties" ? ` (${String(e.params.additionalProperty)})`
        : e.keyword === "enum" ? ` (${JSON.stringify(e.params.allowedValues).slice(0, 80)}…)` : "";
      return `${e.instancePath || "/"} ${e.message ?? e.keyword}${extra}`;
    })
    .join("; ");
}

/** 저장소의 contract/openapi.json(백엔드 OpenApiContractTest 가 만든 파일). */
export const CONTRACT_SPEC = contractSpec as unknown as OpenApiDoc;

/**
 * MSW 서버에 계약 검사를 건다. 위반은 모아 두고 {@link takeViolations} 가 돌려준다(본문 읽기가 비동기라 테스트 끝에 기다린다).
 * 반환값은 검사를 떼는 함수.
 */
export function installContractChecks(server: SetupServer, validator = new ContractValidator(CONTRACT_SPEC)) {
  const requestBodies = new Map<string, Promise<string>>();
  const onStart = ({ request, requestId }: { request: Request; requestId: string }) => {
    requestBodies.set(requestId, request.clone().text().catch(() => ""));
  };
  const onMocked = ({ request, requestId, response }: { request: Request; requestId: string; response: Response }) => {
    const body = requestBodies.get(requestId) ?? Promise.resolve("");
    requestBodies.delete(requestId);
    if (response.type === "error") return;
    const key = validator.operationKey(request.method, request.url);
    if (key) mockedOperations.add(key);  // ---- 6
    const copy = response.clone();
    pending.push(
      (async () => {
        try {
          violations.push(...validator.request(request.method, request.url, await body, copy.status));
          const text = await copy.text().catch(() => "");
          violations.push(...validator.response(request.method, request.url, copy.status, text, copy.headers.get(EXEMPT_HEADER)));
        } catch (error) {
          violations.push(`${request.method} ${request.url}: 계약 검사 자체가 실패했다 — ${String(error)}`);
        }
      })(),
    );
  };
  server.events.on("request:start", onStart);
  server.events.on("response:mocked", onMocked);
  return () => {
    server.events.removeListener("request:start", onStart);
    server.events.removeListener("response:mocked", onMocked);
  };
}

const pending: Promise<void>[] = [];
const violations: string[] = [];

/** 이 테스트 파일에서 모의가 응답한 스펙 연산 키. vitest.setup.ts 가 파일 끝에 기록하고 contract-ops-reporter 가 모은다. */
export const mockedOperations = new Set<string>();

/** 스펙의 모든 연산 키("METHOD /경로 템플릿"). */
export function specOperations(doc: OpenApiDoc = CONTRACT_SPEC): string[] {
  return Object.entries(doc.paths)
    .flatMap(([path, ops]) => Object.keys(ops).map((method) => `${method.toUpperCase()} ${path}`))
    .sort();
}

/**
 * 어떤 테스트도 모의하지 않아도 되는 스펙 연산과 이유. 프론트(api.ts·화면)가 부르지 않는 연산만 둔다 — 부르는 연산이면 모의를 더한다.
 * contract-ops-reporter 가 전체 실행 끝에 "모의 없는 연산 = 스펙 연산 − 모의된 연산 − 이 목록"이 비었는지, 이 목록이 낡지 않았는지(스펙에 없거나 모의됨) 본다.
 */
export const UNMOCKED_OPERATIONS: Record<string, string> = {  // ---- 7
  "POST /auth/token/refresh": "Bearer(JWT) 클라이언트 전용 — 브라우저는 SESSION 쿠키라 refresh 토큰을 쓰지 않는다(decision-5)",
  "GET /me/identities/link/{provider}": "fetch 가 아니라 location 이동(apiPath)으로 가는 302 리다이렉트 — MSW 로 흉내 낼 응답이 없다",
};

/** 전체 실행에서 모의된 연산으로 모의 없는 연산·낡은 예외를 센다. */
export function unmockedOperations(mocked: Iterable<string>, doc: OpenApiDoc = CONTRACT_SPEC) {
  const seen = new Set(mocked);
  const all = specOperations(doc);
  return {
    missing: all.filter((op) => !seen.has(op) && !Object.hasOwn(UNMOCKED_OPERATIONS, op)),
    stale: Object.keys(UNMOCKED_OPERATIONS).filter((op) => seen.has(op) || !all.includes(op)),
  };
}

/** 지금까지 모인 계약 위반(검사 중인 것까지 기다린다)을 꺼내고 비운다. */
export async function takeViolations(): Promise<string[]> {
  while (pending.length) await Promise.all(pending.splice(0));
  return violations.splice(0);
}

// ======== 노트 ========
// 1 가짜 경로 목록
//   설명: 스펙에 없는 경로라도 이 목록에 들면 위반으로 보지 않는다. api.test.ts·errors.test.ts 처럼 클라이언트 일반 동작(HTML 502, Spring 기본 오류 본문,
//   형식이 틀린 코드, 타임아웃)을 보는 테스트는 실제 엔드포인트를 쓰지 않는다. 실제 경로를 흉내 내는 핸들러가 여기 걸리면 계약 검사를 피하게 되므로 넣지 않는다.
// 2 Java 정규식
//   설명: 백엔드 @Pattern(regexp = "(?s).*\\S.*") 이 스펙 pattern 으로 그대로 나온다. ajv 는 JS RegExp(u 플래그)로 컴파일해 (?s) 에서 SyntaxError 가 났다(TASK-73 실측).
//   앞머리 (?s) 만 s 플래그로 옮긴다 — 다른 Java 전용 문법이 스펙에 나오면 여기서 컴파일이 실패해 드러난다.
// 3 경로 템플릿 순서
//   설명: 파라미터가 적은(더 구체적인) 템플릿을 먼저 본다 — /me/identities/link/{provider} 와 /me/identities/{id} 처럼 겹칠 수 있는 경로에서 고정 경로가 이긴다.
// 4 $ref 기준 바꾸기
//   설명: 스펙의 "#/components/schemas/X" 는 문서 루트 기준이다. 연산의 인라인 스키마를 따로 컴파일하므로 ajv 에 등록한 openapi.json 기준으로 바꾼다.
// 5 거절된 요청의 본문
//   설명: 4xx·5xx 모의는 서버가 요청을 받아들이지 않은 경우라 본문이 스펙을 어겨도 계약 위반이 아니다(빈 본문으로 400 validation 을 흉내 내는 테스트 등).
//   경로·메서드·쿼리 이름은 그래도 본다 — 없는 엔드포인트를 부르는 것은 상태와 상관없이 틀렸다.
// 6 모의된 연산 기록
//   설명: 응답 검사와 같은 경로 매칭으로 (메서드, 경로 템플릿)을 모은다. 스펙에 있지만 어떤 테스트도 모의하지 않은 연산은 계약 검사를 한 번도 받지 않으므로
//   (TASK-73 리뷰), 전체 실행 끝에 reporter 가 빠진 연산을 실패로 알린다.
// 7 모의하지 않아도 되는 연산
//   설명: 이유가 있는 것만 둔다. 목록이 낡으면(그 연산이 모의되기 시작했거나 스펙에서 사라지면) reporter 가 실패시킨다.
