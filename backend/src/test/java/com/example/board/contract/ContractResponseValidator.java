// ---
// title: ContractResponseValidator
// description: 커밋된 계약 스펙(contract/openapi.json)으로 백엔드의 실제 HTTP 응답(상태·JSON 본문)을 검증하는 도우미 — 경로 템플릿 매칭, 선언된 상태·default 오류 본문, 스키마별 컴파일 캐시(networknt JSON Schema 2020-12)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 스펙 비교 테스트는 "스펙이 코드 시그니처와 같다"만 본다 — 실제 응답이 스펙과 맞는지(손으로 적은 null 필드 목록, 문서용 @ApiResponse,
//   오류 본문)는 아무도 보지 않았다(TASK-73 리뷰). 통합 테스트가 이미 모든 엔드포인트를 실제로 부르므로 그 응답을 스펙으로 검사하면 된다.
// [동작] 입력: 메서드, /api 를 뗀 경로, 상태, Content-Type, 본문 → 스펙 경로 템플릿·메서드로 연산을 찾는다 → 3xx 는 건너뛴다, 선언된 상태의 JSON 스키마
//   (4xx·5xx 는 default = ErrorResponse) → JSON 본문을 검증 → 출력: 위반 문장 목록(없으면 빈 목록). 스펙 밖 경로의 4xx·5xx 는 ErrorResponse 로 본다.
//   테스트 전용 컨트롤러(/test/**)와 스펙 밖 경로의 성공 응답(actuator 등)은 보지 않는다.
// [확인] ContractResponseValidatorTest(단위), 모든 @IntegrationTest(support.ContractResponseFilter 가 응답마다 부른다).
// [한계] 컨테이너 오류 디스패치(sendError → /error)가 쓴 본문은 필터 밖이라 보지 않는다(ErrorContractTest 가 따로 본다). 헤더·쿠키는 보지 않는다.
// TASK-73: 실제 백엔드 응답 ↔ 커밋된 계약 스펙 검증기(테스트 도우미, 테스트 메서드 없음)
package com.example.board.contract;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Pattern;

import com.networknt.schema.Error;
import com.networknt.schema.Schema;
import com.networknt.schema.SchemaRegistry;
import com.networknt.schema.SpecificationVersion;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 스펙 하나에 대한 응답 검증기. 스레드 안전(서버 스레드에서 동시에 부른다). */
public final class ContractResponseValidator {

	private static final String BASE = "https://contract.local/openapi.json";

	private static final JsonMapper JSON = JsonMapper.builder().build();

	private static volatile ContractResponseValidator shared;

	private final JsonNode spec;

	private final SchemaRegistry registry;

	private final List<Template> templates;

	private final Map<String, Schema> cache = new ConcurrentHashMap<>();

	private record Template(String path, Pattern regex, int params) {
	}

	ContractResponseValidator(String specText) {
		this.spec = JSON.readTree(specText);
		this.registry = SchemaRegistry.withDefaultDialect(SpecificationVersion.DRAFT_2020_12,
				builder -> builder.schemas(Map.of(BASE, specText)));  // ---- 1
		List<Template> list = new ArrayList<>();
		spec.path("paths").propertyNames().forEach(path -> list.add(new Template(path,
				Pattern.compile("^" + Pattern.quote(path).replaceAll("\\{[^/]+?}", "\\\\E[^/]+\\\\Q") + "$"),
				path.length() - path.replace("{", "").length())));
		list.sort(Comparator.comparingInt(Template::params).thenComparing(Template::path));
		this.templates = List.copyOf(list);
	}

	/** 저장소의 contract/openapi.json(gradle 이 contract.dir 로 넘긴다). 처음 부를 때 한 번 읽는다. */
	public static ContractResponseValidator shared() {
		ContractResponseValidator current = shared;
		if (current == null) {
			synchronized (ContractResponseValidator.class) {
				if (shared == null) {
					Path file = Path.of(System.getProperty("contract.dir", "../contract"), "openapi.json");
					try {
						shared = new ContractResponseValidator(Files.readString(file));
					}
					catch (IOException ex) {
						throw new UncheckedIOException(ex);
					}
				}
				current = shared;
			}
		}
		return current;
	}

	/** 응답 하나의 위반. path 는 /api 를 뗀 경로(예: /posts/1). */
	public List<String> validate(String method, String path, int status, String contentType, String body) {
		if (path.startsWith("/test/") || status / 100 == 3) {  // ---- 2
			return List.of();
		}
		String label = method + " /api" + path + " → " + status;
		Template found = templates.stream().filter(t -> t.regex().matcher(path).matches()).findFirst().orElse(null);
		JsonNode op = found == null ? null : spec.path("paths").path(found.path()).get(method.toLowerCase(Locale.ROOT));
		if (op == null) {
			return status >= 400 ? check("error", errorSchema(), contentType, body, label) : List.of();
		}
		JsonNode declared = op.path("responses").get(String.valueOf(status));
		String key = method + " " + found.path() + " " + status;
		if (declared == null && status >= 400) {
			declared = op.path("responses").get("default");
			key = "error";
		}
		if (declared == null) {
			return List.of(label + ": 스펙에 없는 응답 상태(선언: " + String.join(", ", op.path("responses").propertyNames()) + ")");
		}
		JsonNode schema = declared.at("/content/application~1json/schema");
		if (schema.isMissingNode()) {
			return body.isEmpty() || !isJson(contentType) ? List.of()
					: List.of(label + ": 본문이 없는 응답인데 JSON 본문이 있다");
		}
		return check(key, schema, contentType, body, label);
	}

	private JsonNode errorSchema() {
		return JSON.readTree("{\"$ref\":\"#/components/schemas/ErrorResponse\"}");
	}

	private List<String> check(String key, JsonNode schema, String contentType, String body, String label) {
		if (!isJson(contentType)) {
			return List.of(label + ": JSON 응답이어야 하는데 Content-Type 이 " + contentType);
		}
		JsonNode value;
		try {
			value = JSON.readTree(body);
		}
		catch (RuntimeException ex) {
			return List.of(label + ": JSON 이 아니다");
		}
		Schema compiled = cache.computeIfAbsent(key, k -> registry
			.getSchema(JSON.readTree(schema.toString().replace("\"#/components/", "\"" + BASE + "#/components/"))));
		List<Error> errors = compiled.validate(value);
		return errors.isEmpty() ? List.of()
				: List.of(label + " 응답 본문: " + errors.stream().limit(5).map(Error::toString).toList());
	}

	private static boolean isJson(String contentType) {
		return contentType != null && contentType.toLowerCase(Locale.ROOT).startsWith("application/json");
	}

}

// ======== 노트 ========
// 1 스펙을 스키마 문서로 등록
//   설명: 연산의 응답 스키마는 "#/components/schemas/X" 처럼 문서 루트 기준이다. 스펙 전체를 고정 IRI 로 등록하고 참조를 그 IRI 로 바꿔 따로 컴파일한다
//   (프론트 src/test/contract.ts 와 같은 방식). 컴파일한 스키마는 (메서드, 경로, 상태) 키로 캐시한다 — 통합 테스트 전체에서 수십 개뿐이다.
// 2 보지 않는 응답
//   설명: /test/** 는 테스트 전용 컨트롤러(support)라 앱 계약이 아니다. 3xx 는 OAuth·계정 연결 리다이렉트로 본문이 없다.
