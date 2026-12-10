// ---
// title: OpenApiContractTest
// description: 실제 앱 컨텍스트에서 springdoc 으로 OpenAPI 스펙을 만들어 커밋된 contract/openapi.json 과 같은지(다르면 make contract-update 안내), 오류 계약(ErrorCode·ErrorResponse)과 스키마 이름 충돌을 검증하는 계약 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 프론트 MSW 모의와 백엔드가 서로 모른 채 바뀌어도 양쪽 테스트가 통과했다(TASK-73). 계약을 백엔드 코드 한 곳에서 만들어 파일로 고정해야
//   백엔드 변경이 커밋 전에 드러나고, 프론트가 같은 파일로 타입·모의를 검증할 수 있다.
// [동작] 준비: @IntegrationTest 공유 컨텍스트(전체 기동 + Testcontainers — 다른 통합 테스트와 같은 컨텍스트라 추가 기동 없음), CsrfToken 인자는
//   스펙에서 뺀다(TestFixturesConfiguration 정적 초기화 — 컨텍스트보다 먼저) → 실행: OpenApiWebMvcResource.openapiJson → OpenApiContract.shape·canonical → 단언: 커밋 파일과 바이트가 같다, 두 번 만들어도 같다,
//   ErrorCode enum = 소스 스캔 결과, 모든 연산의 default 응답 = ErrorResponse, 스펙에 나온 이름의 main 레코드가 둘 이상이 아니다,
//   2xx 응답 스키마에 모양이 있다, operationId 는 메서드+경로, OAuthCallbackErrorCode 가 있다.
//   -Pcontract.update(make contract-update)면 비교 대신 커밋 파일을 다시 쓴다. 생성본은 늘 backend/build/contract/openapi.json 에도 쓴다.
// [확인] 이 파일(make test·make test-contract·make test-integration). 필드 변이로 실패하는 출력은 TASK-73 카드 노트.
// [한계] 스펙은 springdoc 이 보는 것(컨트롤러 시그니처·Bean Validation·문서용 @ApiResponse)만 담는다 — 실제 응답과의 일치는 ContractResponseFilter 가 통합 테스트마다 본다.
//   응답 상태별 오류 코드(어느 엔드포인트가 어떤 코드를 내는지)는 담지 않는다 — default 응답 하나에 전체 코드 목록이다.
// TASK-73: 백엔드 OpenAPI 스펙 생성·커밋 파일 고정, 오류 계약(ErrorCode·ErrorResponse) 포함
package com.example.board.contract;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.fail;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springdoc.webmvc.api.OpenApiWebMvcResource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.config.BeanDefinition;
import org.springframework.context.annotation.ClassPathScanningCandidateComponentProvider;
import org.springframework.beans.factory.annotation.AnnotatedBeanDefinition;
import org.springframework.mock.web.MockHttpServletRequest;

import com.example.board.support.IntegrationTest;

import io.swagger.v3.oas.annotations.media.Schema;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

@IntegrationTest
@Tag("contract")
class OpenApiContractTest {

	/** 커밋된 계약 파일. gradle 이 저장소 루트의 contract/ 를 넘긴다(없으면 backend/ 기준 ../contract). */
	static final Path CONTRACT = Path.of(System.getProperty("contract.dir", "../contract"), "openapi.json");

	static final Path GENERATED = Path.of("build", "contract", "openapi.json");

	static final Path MAIN_JAVA = Path.of("src", "main", "java");

	@Autowired
	OpenApiWebMvcResource resource;

	String generate() {
		MockHttpServletRequest request = new MockHttpServletRequest("GET", "/api/v3/api-docs");
		request.setContextPath("/api");
		byte[] raw;
		try {
			raw = resource.openapiJson(request, "/v3/api-docs", Locale.ROOT);
		}
		catch (Exception ex) {  // swagger-core 의 Jackson 2 JsonProcessingException(검사 예외)
			throw new IllegalStateException("springdoc 스펙 생성 실패", ex);
		}
		OpenApiContract.ScanResult scan = OpenApiContract.scanErrorCodes(MAIN_JAVA);
		assertThat(scan.unresolved()).as("오류 코드 자리의 상수를 풀지 못했다 — OpenApiContract.CODE_SITES 를 고친다").isEmpty();
		return OpenApiContract.canonical(
				OpenApiContract.shape(raw, scan.codes(), OpenApiContract.oauthCallbackCodes(MAIN_JAVA)));
	}

	static JsonNode parse(String spec) {
		return JsonMapper.builder().build().readTree(spec);
	}

	/** main 의 레코드를 스펙 스키마 이름(@Schema(name) 또는 단순 이름)으로 모은다. 테스트 클래스(build/classes/java/test)는 뺀다. */
	static Map<String, List<Class<?>>> mainRecordsBySchemaName() throws ClassNotFoundException {
		ClassPathScanningCandidateComponentProvider scanner = new ClassPathScanningCandidateComponentProvider(false) {
			@Override
			protected boolean isCandidateComponent(AnnotatedBeanDefinition definition) {
				return definition.getMetadata().isIndependent();
			}
		};
		scanner.addIncludeFilter(
				(reader, factory) -> "java.lang.Record".equals(reader.getClassMetadata().getSuperClassName()));
		Map<String, List<Class<?>>> byName = new TreeMap<>();
		for (BeanDefinition definition : scanner.findCandidateComponents("com.example.board")) {
			Class<?> type = Class.forName(definition.getBeanClassName());
			if (!type.getProtectionDomain().getCodeSource().getLocation().getPath().contains("/main/")) {
				continue;
			}
			Schema schema = type.getAnnotation(Schema.class);
			String name = schema != null && !schema.name().isEmpty() ? schema.name() : type.getSimpleName();
			byName.computeIfAbsent(name, k -> new ArrayList<>()).add(type);
		}
		return byName;
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-73#1 생성한 스펙이 커밋된 contract/openapi.json 과 같다 — 다르면 make contract-update 로 다시 만들라고 알린다")
	void specMatchesCommittedFile() throws IOException {
		String actual = generate();
		Files.createDirectories(GENERATED.getParent());
		Files.writeString(GENERATED, actual);
		if (Boolean.getBoolean("contract.update")) {  // ---- 1
			Files.createDirectories(CONTRACT.getParent());
			Files.writeString(CONTRACT, actual);
			return;
		}
		if (!Files.exists(CONTRACT)) {
			fail(CONTRACT.toAbsolutePath().normalize() + " 가 없다 — " + OpenApiContract.REGENERATE_HINT + " 로 만들고 커밋한다");
		}
		String committed = Files.readString(CONTRACT);
		if (!committed.equals(actual)) {
			fail("contract/openapi.json 이 백엔드 코드와 다르다(API 계약이 바뀌었다) — " + OpenApiContract.REGENERATE_HINT
					+ " 로 다시 만들고(프론트 타입도 같이) 프론트 계약 테스트를 돌린 뒤 커밋한다. 생성본: backend/" + GENERATED + "\n"
					+ OpenApiContract.firstDifferences(committed, actual, 10));
		}
	}

	@Test
	@DisplayName("TASK-73#1 스펙은 결정적이다 — 두 번 만들어도 같고, 서버 주소(servers·localhost)가 없다")
	void specIsDeterministic() {
		String first = generate();
		assertThat(generate()).isEqualTo(first);
		JsonNode spec = parse(first);
		assertThat(spec.has("servers")).isFalse();
		assertThat(first).doesNotContain("localhost").doesNotContain("http://");
		assertThat(spec.at("/paths").propertyNames()).contains("/posts", "/posts/{id}", "/auth/me")
			.doesNotContain("/error")
			.noneMatch(p -> p.startsWith("/test"));
	}

	@Test
	@DisplayName("TASK-73#4 오류 계약 — ErrorCode enum 은 소스에서 찾은 오류 코드 전부이고, 모든 연산의 default 응답이 ErrorResponse 다")
	void errorContractIsInSpec() {
		JsonNode spec = parse(generate());
		Set<String> codes = new TreeSet<>();
		spec.at("/components/schemas/ErrorCode/enum").forEach(c -> codes.add(c.asString()));
		assertThat(codes).isEqualTo(OpenApiContract.scanErrorCodes(MAIN_JAVA).codes())
			.contains("validation", "unauthorized", "csrf", "post_not_found", "rate_limited", "db_timeout");
		assertThat(spec.at("/components/schemas/ErrorResponse/required").toString())
			.isEqualTo("[\"error\",\"message\",\"status\"]");
		List<String> missing = new ArrayList<>();
		spec.at("/paths").properties().forEach(path -> path.getValue().properties().forEach(op -> {
			String ref = op.getValue().at("/responses/default/content/application~1json/schema/$ref").asString("");
			if (!ref.equals("#/components/schemas/ErrorResponse")) {
				missing.add(op.getKey().toUpperCase(Locale.ROOT) + " " + path.getKey());
			}
		}));
		assertThat(missing).as("default 오류 응답이 없는 연산").isEmpty();
	}

	@Test
	@DisplayName("TASK-73#1 스펙의 스키마 이름마다 main 레코드는 하나다 — 겹치면 springdoc 이 한쪽 모양을 버린다(@Schema(name) 으로 나눈다)")
	void noSchemaNameCollisions() throws ClassNotFoundException {
		JsonNode spec = parse(generate());
		Set<String> schemaNames = new TreeSet<>(spec.at("/components/schemas").propertyNames());
		assertThat(OpenApiContract.collisions(mainRecordsBySchemaName(), schemaNames)).isEmpty();
		assertThat(schemaNames).contains("PostCreateRequest", "PostUpdateRequest", "CategoryCreateRequest",
				"CategoryUpdateRequest");
	}

	@Test
	@DisplayName("TASK-73#1 모든 2xx JSON 응답 스키마에 모양이 있다(properties·$ref·그런 것의 oneOf·배열) — 빈 object 응답은 검사가 아무것도 못 본다")
	void everySuccessResponseIsTyped() {
		assertThat(OpenApiContract.untypedResponses(parse(generate()))).isEmpty();
	}

	@Test
	@DisplayName("TASK-73#2 operationId 는 메서드+경로로 지어 겹치지 않고 springdoc 의 번호(_1)가 없다")
	void operationIdsAreStable() {
		JsonNode spec = parse(generate());
		List<String> ids = new ArrayList<>();
		spec.at("/paths").properties().forEach(path -> path.getValue().properties().forEach(op -> {
			String id = op.getValue().path("operationId").asString("");
			assertThat(id).isEqualTo(OpenApiContract.operationId(op.getKey(), path.getKey()));
			ids.add(id);
		}));
		assertThat(ids).doesNotHaveDuplicates().noneMatch(id -> id.matches(".*_\\d+"));
		assertThat(ids).contains("getPostsById", "postAuthLogin", "getPostsByPostIdComments");
	}

	@Test
	@DisplayName("TASK-73#4 OAuth 콜백 코드(OAuthCallbackErrorCode)가 스펙에 있다 — 백엔드 리다이렉트 코드·Spring OAuth2ErrorCodes·Spring 내부 코드")
	void oauthCallbackCodesInSpec() {
		Set<String> codes = new TreeSet<>();
		parse(generate()).at("/components/schemas/OAuthCallbackErrorCode/enum").forEach(c -> codes.add(c.asString()));
		assertThat(codes).contains("oauth2_failed", "link_expired", "invalid_user_info", "unknown_provider", "server_error",
				"access_denied", "invalid_grant", "authorization_request_not_found", "invalid_state_parameter",
				"missing_signature_verifier");
	}

	// == Coverage ==

}

// ======== 노트 ========
// 1 갱신 모드
//   설명: make contract-update 가 gradle -PcontractUpdate 로 system property contract.update=true 를 넘긴다. 그때는 비교하지 않고 커밋 파일을 쓴다.
//   맥에서는 VM 안에서 쓴 파일을 scripts/contract.sh 가 맥 작업 트리로 가져온다.
