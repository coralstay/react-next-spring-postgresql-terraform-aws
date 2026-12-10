// ---
// title: ContractResponseValidatorTest
// description: 실제 응답 검증기(ContractResponseValidator)가 커밋된 계약 스펙으로 맞는 응답은 통과시키고 빠진 필드·null 이면 안 되는 필드·모르는 필드·스펙에 없는 상태·모르는 오류 코드는 잡는지 보는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 통합 테스트의 실제 응답 검사(ContractResponseFilter)가 아무것도 잡지 못해도 통합 테스트는 모두 녹색이다 — 검증기가 어긋남을 실제로 잡는지 고정한다(TASK-73 리뷰).
// [동작] 준비: 저장소 contract/openapi.json 으로 만든 검증기 → 실행: validate(메서드, 경로, 상태, Content-Type, 본문) → 단언: 위반 문장(필드 이름·상태를 말한다) 또는 빈 목록.
// [확인] 이 파일(make test·make test-unit·make test-contract). 스프링·컨테이너 없음.
// [한계] 실제 컨트롤러 응답은 여기서 만들지 않는다 — 그것은 모든 통합 테스트가 ContractResponseFilter 를 통해 본다.
// TASK-73: 실제 응답 ↔ 계약 스펙 검증기 단위 테스트
package com.example.board.contract;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;

@Tag("contract")
class ContractResponseValidatorTest {

	static ContractResponseValidator validator;

	static final String JSON = "application/json";

	static final String CATEGORY = "{\"id\":2,\"slug\":\"free\",\"name\":\"자유\",\"sortOrder\":1,\"adminOnly\":false}";

	static final String COMMENT = "{\"id\":1,\"postId\":1,\"content\":null,\"author\":null,\"createdAt\":\"2026-10-01T00:00:00Z\","
			+ "\"updatedAt\":\"2026-10-01T00:00:00Z\",\"deleted\":true,\"editable\":false}";

	@BeforeAll
	static void load() throws IOException {
		validator = new ContractResponseValidator(
				Files.readString(Path.of(System.getProperty("contract.dir", "../contract"), "openapi.json")));
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-73#1 스펙에 맞는 실제 응답(목록·삭제된 댓글의 null 필드·오류 본문)은 위반이 없다")
	void validResponsesPass() {
		assertThat(validator.validate("GET", "/categories", 200, JSON, "[" + CATEGORY + "]")).isEmpty();
		assertThat(validator.validate("GET", "/posts/1/comments", 200, JSON,
				"{\"items\":[" + COMMENT + "],\"page\":0,\"size\":20,\"totalElements\":1,\"totalPages\":1}")).isEmpty();
		assertThat(validator.validate("GET", "/posts/9", 404, JSON,
				"{\"status\":404,\"error\":\"post_not_found\",\"message\":\"글을 찾을 수 없습니다\"}")).isEmpty();
		assertThat(validator.validate("DELETE", "/posts/1", 204, null, "")).isEmpty();
	}

	@Test
	@DisplayName("TASK-73#1 빠진 필드·모르는 필드·null 목록에 없는 필드의 null 은 위반이다(NULLABLE_RESPONSE_FIELDS 를 실제 응답으로 확인한다)")
	void shapeMismatchFails() {
		assertThat(validator.validate("GET", "/categories", 200, JSON, "[{\"id\":2,\"slug\":\"free\"}]").toString())
			.contains("GET /api/categories → 200").contains("name");
		assertThat(validator.validate("GET", "/categories", 200, JSON, "[" + CATEGORY.replace("}", ",\"extra\":1}") + "]")
			.toString()).contains("extra");
		assertThat(validator.validate("GET", "/categories", 200, JSON, "[" + CATEGORY.replace("\"자유\"", "null") + "]"))
			.isNotEmpty();
	}

	@Test
	@DisplayName("TASK-73#4 오류 본문: 스펙에 없는 코드·모르는 필드는 위반, 스펙 밖 경로의 4xx 도 ErrorResponse 로 본다")
	void errorBodies() {
		assertThat(validator.validate("GET", "/posts/9", 404, JSON,
				"{\"status\":404,\"error\":\"post_gone\",\"message\":\"x\"}")).isNotEmpty();
		assertThat(validator.validate("GET", "/no-such-path", 404, JSON,
				"{\"status\":404,\"error\":\"not_found\",\"message\":\"x\",\"path\":\"/x\"}").toString()).contains("path");
		assertThat(validator.validate("GET", "/no-such-path", 401, "text/html", "<html>").toString()).contains("JSON");
	}

	@Test
	@DisplayName("TASK-73#1 스펙에 없는 성공 상태는 위반, 3xx·테스트 전용 경로·스펙 밖 성공 응답(actuator)은 보지 않는다")
	void statusRules() {
		assertThat(validator.validate("POST", "/posts", 200, JSON, "{}").toString()).contains("스펙에 없는 응답 상태");
		assertThat(validator.validate("GET", "/me/identities/link/google", 302, null, "")).isEmpty();
		assertThat(validator.validate("GET", "/test/whoami", 500, JSON, "{\"weird\":1}")).isEmpty();
		assertThat(validator.validate("GET", "/actuator/health", 200, JSON, "{\"status\":\"UP\"}")).isEmpty();
	}

	// == Coverage ==

	@Test
	@DisplayName("JSON 이 아닌 본문은 위반이다")
	void nonJsonBody() {
		assertThat(validator.validate("GET", "/categories", 200, JSON, "<html>").toString()).contains("JSON 이 아니다");
	}

}
