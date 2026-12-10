// ---
// title: OpenApiContractRulesTest
// description: 계약 스펙 도우미(OpenApiContract)의 규칙을 스프링 없이 보는 단위 테스트 — 오류 코드 소스 스캔(실제 main 소스·합성 소스), 응답 필수/널·요청 null 규칙, 키 정렬 직렬화, 필드 변이 시 차이 보고
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 스펙 비교 테스트(OpenApiContractTest)는 전체 컨텍스트가 있어야 돌고, 실패해도 "다르다"만 말한다. 스펙을 다듬는 규칙(어떤 코드를 오류 코드로 보나,
//   어떤 필드를 필수·null 로 두나, 어떻게 정렬하나)이 틀리면 계약 자체가 틀리므로 규칙을 따로 고정한다.
// [동작] 준비: 합성 소스 문자열·합성 springdoc JSON, 실제 backend/src/main/java → 실행: scanSources·scanErrorCodes·shape·canonical·firstDifferences
//   → 단언: 규칙별 코드가 잡히고 주석·경고 문자열은 안 잡힌다, 이름만 같은 상수는 unresolved, 응답 필드는 모두 필수(널 목록만 null), 요청 선택 필드는 null 허용,
//   키·required 가 정렬된다, 필드 이름 하나를 바꾸면 차이가 보고된다.
// [확인] 이 파일(make test·make test-unit·make test-contract). 스프링·컨테이너 없음.
// [한계] 실제 springdoc 출력 모양은 OpenApiContractTest 가 본다 — 여기 합성 JSON 은 그 일부 모양만 흉내 낸다.
// TASK-73: 계약 스펙 도우미 규칙(오류 코드 스캔·필수/널·정렬·변이 감지) 단위 테스트
package com.example.board.contract;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.Map;
import java.util.TreeSet;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

@Tag("contract")
class OpenApiContractRulesTest {

	static final JsonMapper JSON = JsonMapper.builder().build();

	/** springdoc 출력 모양을 흉내 낸 작은 스펙: 응답 PostSummary(→ CategoryRef), 요청 PostUpdateRequest. */
	static final String RAW = """
			{"openapi":"3.1.0","info":{"title":"OpenAPI definition","version":"v0"},
			 "servers":[{"url":"http://localhost/api","description":"Generated server url"}],
			 "paths":{"/posts":{
			   "get":{"responses":{"200":{"description":"OK","content":{"application/json":{"schema":{"$ref":"#/components/schemas/PostSummary"}}}}}},
			   "patch":{"requestBody":{"content":{"application/json":{"schema":{"$ref":"#/components/schemas/PostUpdateRequest"}}}},
			            "responses":{"200":{"description":"OK"}}}}},
			 "components":{"schemas":{
			   "PostSummary":{"type":"object","properties":{"title":{"type":"string"},"id":{"type":"integer","format":"int64"},
			                 "category":{"$ref":"#/components/schemas/CategoryRef"}}},
			   "CategoryRef":{"type":"object","properties":{"slug":{"type":"string"},"id":{"type":"integer"}}},
			   "PostUpdateRequest":{"type":"object","required":["title"],"properties":{"title":{"type":"string"},"tags":{"type":"array","items":{"type":"string"}}}}}}}
			""";

	static JsonNode shaped(String raw) {
		return OpenApiContract.shape(raw.getBytes(StandardCharsets.UTF_8), new TreeSet<>(java.util.List.of("b_code", "a_code")));
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-73#4 실제 main 소스 스캔: 규칙마다(ApiException 상수·문자열, ApiErrors, super·도우미, 보안 핸들러, 상태표) 코드가 잡히고 풀지 못한 자리가 없다")
	void scansRealSources() {
		OpenApiContract.ScanResult scan = OpenApiContract.scanErrorCodes(OpenApiContractTest.MAIN_JAVA);
		assertThat(scan.unresolved()).isEmpty();
		assertThat(scan.codes()).contains("cannot_revoke_self", "user_not_found", "validation", "internal_error",
				"identity_in_use", "storage_unavailable", "unknown_attachment", "attachment_in_use", "unauthorized", "csrf",
				"forbidden", "suspended", "payload_too_large", "method_not_allowed", "rate_limited", "db_unavailable",
				"lock_timeout", "post_not_found", "comment_not_found", "invalid_refresh_token", "conflict", "bad_request");
		assertThat(scan.codes()).as("경고·리다이렉트 코드·컬럼 이름은 오류 본문 코드가 아니다")
			.doesNotContain("session_revoke_failed", "post_id", "user_identities_provider_subject_uk", "token_type")
			.allMatch(c -> c.matches("[a-z][a-z0-9_]*"));
	}

	@Test
	@DisplayName("TASK-73#4 합성 소스 스캔: 여러 줄 호출·클래스 이름 상수·같은 파일 상수를 풀고, 주석 속 호출은 건너뛰며, 이름만 같은 상수는 unresolved")
	void scanRulesOnSyntheticSources() {
		Map<String, String> sources = Map.of("A", """
				class A {
					static final String NOT_FOUND = "a_not_found";
					// new ApiException(HttpStatus.GONE, "commented_out", "x");
					/* ApiErrors.response(HttpStatus.GONE, "block_comment", "x", null); */
					void f() { throw new ApiException(HttpStatus.NOT_FOUND,
							NOT_FOUND, "없다"); }
					void g() { ApiErrors.response(status, B.CODE, "m", null); }
				}
				""", "B", """
				class B { public static final String CODE = "b_code"; static final String NOT_FOUND = "b_not_found"; }
				""", "C", """
				class C { void h() { throw new ApiException(HttpStatus.NOT_FOUND, NOT_FOUND, "m"); }
					void i() { write(response, HttpStatus.FORBIDDEN, "c_forbidden", "m"); } }
				""");
		OpenApiContract.ScanResult scan = OpenApiContract.scanSources(sources);
		assertThat(scan.codes()).containsExactly("a_not_found", "b_code", "c_forbidden");
		assertThat(scan.unresolved()).singleElement().asString().startsWith("C: new ApiException(HttpStatus.NOT_FOUND, NOT_FOUND");
	}

	@Test
	@DisplayName("TASK-73#1 TASK-73#4 다듬기: servers 를 빼고, ErrorCode(정렬)·ErrorResponse 를 더하고, 모든 연산에 default 오류 응답을 단다")
	void shapeAddsErrorContract() {
		JsonNode spec = shaped(RAW);
		assertThat(spec.has("servers")).isFalse();
		assertThat(spec.at("/info/title").asString()).isEqualTo("board API");
		assertThat(spec.at("/components/schemas/ErrorCode/enum").toString()).isEqualTo("[\"a_code\",\"b_code\"]");
		assertThat(spec.at("/components/schemas/ErrorResponse/additionalProperties").asBoolean(true)).isFalse();
		assertThat(spec.at("/components/schemas/ErrorResponse/properties/error/anyOf/1/pattern").asString())
			.isEqualTo("^http_[0-9]{3}$");
		for (String method : new String[] { "get", "patch" }) {
			assertThat(spec.at("/paths/~1posts/" + method + "/responses/default/content/application~1json/schema/$ref")
				.asString()).isEqualTo("#/components/schemas/ErrorResponse");
		}
	}

	@Test
	@DisplayName("TASK-73#3 응답 스키마는 필드가 모두 필수·모르는 필드 금지이고 널 목록의 필드만 null 허용, 요청 스키마의 선택 필드는 null 허용")
	void responseAndRequestRules() {
		JsonNode schemas = shaped(RAW).at("/components/schemas");
		assertThat(schemas.at("/PostSummary/required").toString()).isEqualTo("[\"category\",\"id\",\"title\"]");
		assertThat(schemas.at("/PostSummary/additionalProperties").asBoolean(true)).isFalse();
		assertThat(schemas.at("/PostSummary/properties/category/oneOf/1/type").asString()).isEqualTo("null");
		assertThat(schemas.at("/PostSummary/properties/title/type").asString()).isEqualTo("string");
		assertThat(schemas.at("/CategoryRef/required").toString()).as("응답에서 참조된 스키마도 응답 규칙").isEqualTo("[\"id\",\"slug\"]");
		assertThat(schemas.at("/PostUpdateRequest/required").toString()).isEqualTo("[\"title\"]");
		assertThat(schemas.at("/PostUpdateRequest/properties/tags/type").toString()).isEqualTo("[\"array\",\"null\"]");
		assertThat(schemas.at("/PostUpdateRequest/properties/title/type").asString()).isEqualTo("string");
		assertThat(schemas.at("/PostUpdateRequest/additionalProperties").asBoolean(true)).isFalse();
	}

	@Test
	@DisplayName("TASK-73#1 직렬화: 키와 required 를 정렬하고 같은 입력이면 같은 바이트다(입력 키 순서와 무관)")
	void canonicalIsSorted() {
		JsonNode a = JSON.readTree("{\"b\":1,\"a\":{\"required\":[\"z\",\"y\"],\"enum\":[\"z\",\"y\"]}}");
		JsonNode b = JSON.readTree("{\"a\":{\"enum\":[\"z\",\"y\"],\"required\":[\"y\",\"z\"]},\"b\":1}");
		String text = OpenApiContract.canonical(a);
		assertThat(text).isEqualTo(OpenApiContract.canonical(b)).endsWith("}\n");
		assertThat(text).isEqualTo("""
				{
				  "a": {
				    "enum": [
				      "z",
				      "y"
				    ],
				    "required": [
				      "y",
				      "z"
				    ]
				  },
				  "b": 1
				}
				""");
	}

	@Test
	@DisplayName("TASK-73#D1 필드 변이: 응답 필드 이름 하나를 바꾸면 커밋본과 생성본의 차이가 그 줄로 보고된다")
	void fieldMutationIsReported() {
		String committed = OpenApiContract.canonical(shaped(RAW));
		String mutated = OpenApiContract.canonical(shaped(RAW.replace("\"title\":{\"type\":\"string\"},\"id\"", "\"headline\":{\"type\":\"string\"},\"id\"")));
		assertThat(mutated).isNotEqualTo(committed);
		assertThat(OpenApiContract.firstDifferences(committed, mutated, 10)).contains("행 커밋:").contains("\"headline\"");
		assertThat(OpenApiContract.firstDifferences(committed, mutated, 100)).contains("\"title\"");
		assertThat(OpenApiContract.firstDifferences(committed, committed, 10)).isEmpty();
	}

	@Test
	@DisplayName("TASK-73#3 널 목록에 스펙에 없는 필드를 적으면 실패한다(목록이 낡지 않게)")
	void staleNullableEntryFails() {
		String raw = RAW.replace("\"category\":{\"$ref\":\"#/components/schemas/CategoryRef\"}", "\"cat\":{\"type\":\"string\"}");
		assertThatThrownBy(() -> shaped(raw)).hasMessageContaining("PostSummary.category");
	}

	@Test
	@DisplayName("TASK-73#2 operationId 는 메서드+경로로 다시 짓는다(경로 변수는 By<이름>, 하이픈은 낙타 표기)")
	void operationIdsFromMethodAndPath() {
		JsonNode spec = shaped(RAW.replace("\"get\":{\"responses\"", "\"get\":{\"operationId\":\"list_1\",\"responses\""));
		assertThat(spec.at("/paths/~1posts/get/operationId").asString()).isEqualTo("getPosts");
		assertThat(spec.at("/paths/~1posts/patch/operationId").asString()).isEqualTo("patchPosts");
		assertThat(OpenApiContract.operationId("post", "/auth/step-up/local")).isEqualTo("postAuthStepUpLocal");
		assertThat(OpenApiContract.operationId("get", "/posts/{postId}/comments")).isEqualTo("getPostsByPostIdComments");
	}

	@Test
	@DisplayName("TASK-73#1 2xx 응답 스키마에 모양이 없으면(빈 object·map) 보고하고, $ref·oneOf·배열·인라인 properties 는 통과한다")
	void untypedResponsesAreReported() {
		JsonNode spec = JSON.readTree("""
				{"paths":{"/a":{"get":{"responses":{"200":{"content":{"application/json":{"schema":{"type":"object"}}}}}},
				                "post":{"responses":{"200":{"content":{"application/json":{"schema":{"oneOf":[{"$ref":"#/x"},{"$ref":"#/y"}]}}}}}}},
				          "/b":{"get":{"responses":{"200":{"content":{"application/json":{"schema":{"type":"object","additionalProperties":{"type":"string"}}}}},
				                                     "204":{"description":"x"}}}},
				          "/c":{"get":{"responses":{"200":{"content":{"application/json":{"schema":{"type":"array","items":{"$ref":"#/x"}}}}}}}},
				          "/d":{"get":{"responses":{"200":{"content":{"application/json":{"schema":{"type":"object","properties":{"k":{"type":"string"}}}}}},
				                                     "400":{"content":{"application/json":{"schema":{"type":"object"}}}}}}}}}
				""");
		assertThat(OpenApiContract.untypedResponses(spec)).containsExactlyInAnyOrder("GET /a 200", "GET /b 200");
	}

	@Test
	@DisplayName("TASK-73#3 인라인 2xx 응답 객체도 응답 규칙(모든 필드 필수·모르는 필드 금지)을 받는다")
	void inlineResponseObjectsAreTightened() {
		String raw = RAW.replace("{\"200\":{\"description\":\"OK\"}}",
				"{\"200\":{\"description\":\"OK\",\"content\":{\"application/json\":{\"schema\":{\"type\":\"object\",\"properties\":{\"b\":{\"type\":\"string\"},\"a\":{\"type\":\"string\"}}}}}}}");
		JsonNode inline = shaped(raw).at("/paths/~1posts/patch/responses/200/content/application~1json/schema");
		assertThat(inline.path("required").toString()).isEqualTo("[\"a\",\"b\"]");
		assertThat(inline.path("additionalProperties").asBoolean(true)).isFalse();
	}

	@Test
	@DisplayName("TASK-73#4 OAuth 콜백 코드: 리다이렉트 도우미·OAuth2Error 인자를 소스에서 찾고, 실제 main 소스·Spring 클래스에서 모두 풀린다")
	void oauthCallbackCodes() {
		OpenApiContract.ScanResult scan = OpenApiContract.scanSources(Map.of("H", """
				class H { static final String GONE = "link_gone";
					void f() { redirects.linkFailed(GONE); redirects.loginFailed("bad_user"); redirects.loginFailed(code);
						throw new OAuth2AuthenticationException(new OAuth2Error("no_provider"), cause); } }
				"""), OpenApiContract.OAUTH_SITES);
		assertThat(scan.codes()).containsExactly("bad_user", "link_gone", "no_provider");
		assertThat(OpenApiContract.oauthCallbackCodes(OpenApiContractTest.MAIN_JAVA)).contains("oauth2_failed", "suspended",
				"step_up_required", "identity_in_use", "unknown_provider", "missing_signature_verifier", "invalid_request",
				"access_denied", "invalid_nonce", "invalid_user_info_response")
			.doesNotContain("login_required", "post_not_found");
	}

	// == Coverage ==

	@Test
	@DisplayName("스키마 이름 충돌: 이름이 같은 레코드가 둘 이상이고 그 이름이 스펙에 있을 때만 보고한다")
	void collisionsOnlyForSchemaNames() {
		Map<String, java.util.List<Class<?>>> records = Map.of("Create", java.util.List.of(String.class, Integer.class),
				"Solo", java.util.List.of(Long.class), "Unused", java.util.List.of(String.class, Long.class));
		assertThat(OpenApiContract.collisions(records, java.util.Set.of("Create", "Solo")))
			.containsOnlyKeys("Create");
	}

	@Test
	@DisplayName("flatten: 주석은 떼고 문자열·문자·텍스트 블록 속 // 와 /* 는 남긴다(줄 주석 속 /* 가 코드를 지우지 않는다)")
	void flattenKeepsStrings() {
		assertThat(OpenApiContract.flatten("String u = \"http://x\";  // ---- 1\n\tint a;"))
			.isEqualTo("String u = \"http://x\"; int a;");
		assertThat(OpenApiContract.flatten("// GET /api/*\nint b; /* x */ String m = \"*/*\"; char q = '\\''; String t = \"\"\"\n a \" /* \"\"\"; int c;"))
			.isEqualTo(" int b; String m = \"*/*\"; char q = '\\''; String t = \"\"\" a \" /* \"\"\"; int c;");
	}

	@Test
	@DisplayName("MAIN_JAVA 는 backend 작업 디렉터리 기준 상대 경로다")
	void mainJavaPath() {
		assertThat(OpenApiContractTest.MAIN_JAVA).isEqualTo(Path.of("src", "main", "java"));
	}

}
