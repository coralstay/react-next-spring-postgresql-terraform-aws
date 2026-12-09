// ---
// title: ApiExceptionHandlerUnitTest
// description: 공통 오류 처리(ApiExceptionHandler·ApiErrors·ApiErrorController·DbFailureFilter·SqlErrors·Paging)의 분기 — 무결성 위반 SQLState 별 400·409·500, 낙관적 잠금 409, 429 Retry-After, 원인 사슬 풀기(인증 예외 다시 던짐·감싼 ApiException·본문 상한·DB 분류), 커밋된 응답, 표준 MVC 예외의 코드·헤더, 오류 컨트롤러 상태, 필터 단계 DB 오류 본문, 제약 이름 추출, 페이지 경계 — 를 스프링 컨텍스트 없이 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 오류 계약(status·error·message·fields)은 ErrorContractTest·DbFailureTest·PagingLimitTest 같은 전체 기동 통합으로만 지났고, 원인 사슬·
//   커밋된 응답·SQLState 분류 같은 분기 다수는 HTTP 로 만들기 어렵다. 카드 AC 1(분기·오류 단위)·AC 4(분기 커버리지).
// [동작] 준비: 핸들러·컨트롤러·필터를 new 로 만들고 MockHttpServletRequest/Response(스프링 테스트 목 객체, 컨텍스트 없음)로 요청을 흉내 낸다,
//   DB 예외는 SQLException(SQLState)·Hibernate ConstraintViolationException 으로 만든다 → 실행: 핸들러 메서드 직접 호출
//   → 단언: ResponseEntity 상태·본문 맵·헤더, 다시 던진 예외, 필터가 쓴 JSON.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.common.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] MVC 가 핸들러를 고르는 과정(어느 예외가 어느 메서드로 가는지)과 보안 체인의 401/403 은 보지 않는다 — 컨트롤러 슬라이스·ErrorContractTest 몫.
//   handleMethodArgumentNotValid·handleHandlerMethodValidationException 은 슬라이스(요청 검증)로 덮는다.
// TASK-72: 공통 오류 처리(ErrorContract) 분기 단위 테스트
package com.example.board.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.sql.SQLException;
import java.util.Map;

import org.hibernate.exception.ConstraintViolationException;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.TypeMismatchException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.OptimisticLockingFailureException;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.mock.http.MockHttpInputMessage;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.context.request.ServletWebRequest;

import jakarta.servlet.RequestDispatcher;
import tools.jackson.databind.json.JsonMapper;

// == AC/DoD ==
/** TASK-72#1 공통 오류 처리 단위. */
class ApiExceptionHandlerUnitTest {

	private final ApiExceptionHandler handler = new ApiExceptionHandler();

	private final MockHttpServletResponse servletResponse = new MockHttpServletResponse();

	private final ServletWebRequest request = new ServletWebRequest(new MockHttpServletRequest("POST", "/posts"),
			servletResponse);

	@AfterEach
	void clearThreadLocal() {
		DbErrors.clearSessionTimedOut();
	}

	@SuppressWarnings("unchecked")
	private static Map<String, Object> body(ResponseEntity<Object> response) {
		return (Map<String, Object>) response.getBody();
	}

	private static void assertError(ResponseEntity<Object> response, int status, String error) {
		assertThat(response.getStatusCode().value()).isEqualTo(status);
		assertThat(body(response)).containsEntry("status", status).containsEntry("error", error).containsKey("message");
	}

	private static DataIntegrityViolationException integrity(String sqlState) {
		return new DataIntegrityViolationException("x", new SQLException("ERROR: secret Key (email)=(a@b)", sqlState));
	}

	// ---- 무결성·잠금·레이트리밋 ----

	@ParameterizedTest(name = "TASK-72#1 무결성 위반 SQLState {0} → {1} {2}")
	@CsvSource({ "23502, 500, internal_error", "23514, 500, internal_error", "22001, 400, validation",
			"22P02, 400, validation", "23505, 409, conflict", "23503, 409, conflict" })
	void integrityBySqlState(String sqlState, int status, String error) {
		ResponseEntity<Object> response = handler.handle(integrity(sqlState), request);
		assertError(response, status, error);
		assertThat(body(response).get("message").toString()).doesNotContain("a@b");
	}

	@Test
	@DisplayName("TASK-72#1 SQLState 가 없는 무결성 위반은 409 conflict, 낙관적 잠금 충돌도 409 conflict")
	void integrityWithoutStateAndOptimisticLock() {
		assertError(handler.handle(new DataIntegrityViolationException("x"), request), 409, "conflict");
		assertError(handler.handle(new OptimisticLockingFailureException("stale"), request), 409, "conflict");
	}

	@Test
	@DisplayName("TASK-72#1 429 는 rate_limited 본문 + Retry-After(초), 0 이하 값은 1 초로 올린다")
	void rateLimited() {
		ResponseEntity<Object> response = handler.handle(new RateLimitedException(17, "많다"));
		assertError(response, 429, RateLimitedException.CODE);
		assertThat(response.getHeaders().getFirst(HttpHeaders.RETRY_AFTER)).isEqualTo("17");
		assertThat(new RateLimitedException(0, "x").getRetryAfterSeconds()).isEqualTo(1);
	}

	@Test
	@DisplayName("TASK-72#1 ApiException 은 그대로: fields 가 있으면 본문에 fields, 없으면 키 자체가 없다")
	void apiException() {
		ResponseEntity<Object> withFields = handler
			.handle(new ApiException(HttpStatus.BAD_REQUEST, "validation", "틀림", Map.of("title", "필수")));
		assertThat(body(withFields)).containsEntry("fields", Map.of("title", "필수"));
		assertThat(body(handler.handle(new ApiException(HttpStatus.NOT_FOUND, "x_not_found", "없음")))).doesNotContainKey("fields");
	}

	// ---- 그 밖의 예외: 원인 사슬 ----

	@Test
	@DisplayName("TASK-72#1 원인 사슬에 인증·인가 예외가 있으면 보안 체인이 401/403 으로 바꾸도록 원래 예외를 다시 던진다")
	void rethrowsSecurityExceptions() {
		RuntimeException denied = new RuntimeException("wrap", new AccessDeniedException("no"));
		assertThatThrownBy(() -> handler.handleUnexpected(denied, request)).isSameAs(denied);
		RuntimeException auth = new RuntimeException("wrap", new BadCredentialsException("bad"));
		assertThatThrownBy(() -> handler.handleUnexpected(auth, request)).isSameAs(auth);
	}

	@Test
	@DisplayName("TASK-72#1 원인 사슬에 감싼 RateLimited·ApiException·본문 상한 예외는 각자의 계약(429·원래 상태·413)으로")
	void unwrapsKnownCauses() throws Exception {
		ResponseEntity<Object> limited = handler
			.handleUnexpected(new IllegalStateException("w", new RateLimitedException(5, "x")), request);
		assertError(limited, 429, "rate_limited");
		assertThat(limited.getHeaders().getFirst(HttpHeaders.RETRY_AFTER)).isEqualTo("5");
		assertError(handler.handleUnexpected(
				new IllegalStateException("w", new ApiException(HttpStatus.GONE, "attachment_expired", "만료")), request), 410,
				"attachment_expired");
		assertError(handler.handleUnexpected(
				new IllegalStateException("w", new RequestBodyLimitFilter.TooLargeException(10)), request), 413,
				"payload_too_large");
	}

	@Test
	@DisplayName("TASK-72#1 DB 장애 SQLState 는 분류 코드(57014 → 503 db_timeout, 55P03 → 409 lock_timeout), 나머지는 500 internal_error(내부 메시지 숨김)")
	void dbAndUnknown() throws Exception {
		assertError(handler.handleUnexpected(new RuntimeException("w", new SQLException("x", "57014")), request), 503,
				"db_timeout");
		assertError(handler.handleUnexpected(new RuntimeException("w", new SQLException("x", "55P03")), request), 409,
				"lock_timeout");
		ResponseEntity<Object> unknown = handler.handleUnexpected(new IllegalStateException("secret detail"), request);
		assertError(unknown, 500, ApiErrors.INTERNAL_ERROR);
		assertThat(body(unknown).get("message")).isEqualTo("서버 오류가 발생했습니다");
	}

	@Test
	@DisplayName("TASK-72#1 응답이 이미 커밋됐으면 DB 오류·알 수 없는 오류·표준 MVC 예외 모두 본문을 쓰지 않는다(null)")
	void committedResponse() throws Exception {
		servletResponse.setCommitted(true);
		assertThat(handler.handleUnexpected(new RuntimeException("w", new SQLException("x", "08006")), request)).isNull();
		assertThat(handler.handleUnexpected(new IllegalStateException("x"), request)).isNull();
		assertThat(handler.handleExceptionInternal(new IllegalStateException("x"), null, new HttpHeaders(),
				HttpStatus.INTERNAL_SERVER_ERROR, request)).isNull();
	}

	// ---- 표준 MVC 예외 ----

	@Test
	@DisplayName("TASK-72#1 표준 MVC 예외의 출구: 405 는 method_not_allowed + 프레임워크의 Allow 헤더 유지, 5xx 는 기본 문장")
	void exceptionInternal() {
		HttpHeaders headers = new HttpHeaders();
		headers.setAllow(java.util.Set.of(org.springframework.http.HttpMethod.POST));
		ResponseEntity<Object> response = handler.handleExceptionInternal(
				new HttpRequestMethodNotSupportedException("GET"), null, headers, HttpStatus.METHOD_NOT_ALLOWED, request);
		assertError(response, 405, "method_not_allowed");
		assertThat(response.getHeaders().getAllow()).containsExactly(org.springframework.http.HttpMethod.POST);
		ResponseEntity<Object> bad = handler.handleExceptionInternal(new IllegalStateException(), null, new HttpHeaders(),
				HttpStatusCode.valueOf(502), request);
		assertError(bad, 502, "http_502");
		assertThat(body(bad).get("message")).isEqualTo("서버 오류가 발생했습니다");
	}

	@Test
	@DisplayName("TASK-72#1 필수 파라미터 누락·형식 오류는 400 validation + fields(이름을 모르면 parameter)")
	void parameterErrors() {
		ResponseEntity<Object> missing = handler.handleMissingServletRequestParameter(
				new MissingServletRequestParameterException("q", "String"), new HttpHeaders(), HttpStatus.BAD_REQUEST,
				request);
		assertError(missing, 400, "validation");
		assertThat(body(missing)).containsEntry("fields", Map.of("q", "필수 파라미터입니다"));
		ResponseEntity<Object> mismatch = handler.handleTypeMismatch(new TypeMismatchException("x", Integer.class),
				new HttpHeaders(), HttpStatus.BAD_REQUEST, request);
		assertThat(body(mismatch)).containsEntry("fields", Map.of("parameter", "형식이 올바르지 않습니다"));
	}

	@Test
	@DisplayName("TASK-72#1 본문을 읽지 못함: 원인이 본문 상한이면 413, 문법 오류처럼 필드가 없으면 400 bad_request")
	void notReadable() {
		MockHttpInputMessage input = new MockHttpInputMessage(new byte[0]);
		ResponseEntity<Object> tooLarge = handler.handleHttpMessageNotReadable(
				new HttpMessageNotReadableException("x", new RequestBodyLimitFilter.TooLargeException(64), input),
				new HttpHeaders(), HttpStatus.BAD_REQUEST, request);
		assertError(tooLarge, 413, "payload_too_large");
		assertError(handler.handleHttpMessageNotReadable(new HttpMessageNotReadableException("x", input), new HttpHeaders(),
				HttpStatus.BAD_REQUEST, request), 400, "bad_request");
	}

	// ---- ApiErrors·ApiErrorController ----

	@Test
	@DisplayName("TASK-72#1 ApiErrors: 표에 없는 상태는 http_<상태>, 이름은 100자로 자르고, 기본 문장은 상태별(4xx 기타·5xx 기타 포함)")
	void apiErrors() {
		assertThat(ApiErrors.code(HttpStatusCode.valueOf(418))).isEqualTo("http_418");
		assertThat(ApiErrors.code(HttpStatus.CONTENT_TOO_LARGE)).isEqualTo("payload_too_large");
		assertThat(ApiErrors.name("a".repeat(100))).hasSize(100);
		assertThat(ApiErrors.name("a".repeat(101))).hasSize(100);
		for (int status : new int[] { 400, 401, 403, 404, 405, 406, 413, 415, 503 }) {
			assertThat(ApiErrors.message(HttpStatusCode.valueOf(status))).isNotBlank();
		}
		assertThat(ApiErrors.message(HttpStatusCode.valueOf(418))).isEqualTo("요청을 처리하지 못했습니다");
		assertThat(ApiErrors.message(HttpStatusCode.valueOf(504))).isEqualTo("서버 오류가 발생했습니다");
		assertThat(ApiErrors.body(HttpStatus.BAD_REQUEST, "e", "m", Map.of())).doesNotContainKey("fields");
		ApiException param = ApiErrors.invalidParam("p".repeat(150), "틀림");
		assertThat(param.getFields()).containsOnlyKeys("p".repeat(100));
	}

	@Test
	@DisplayName("TASK-72#1 오류 컨트롤러: 전달된 상태(400~599)는 그 코드로, 상태가 없거나 범위 밖이면 404(직접 호출)")
	void errorController() {
		ApiErrorController controller = new ApiErrorController();
		MockHttpServletRequest direct = new MockHttpServletRequest("GET", "/error");
		assertError(controller.error(direct), 404, "not_found");
		MockHttpServletRequest odd = new MockHttpServletRequest("GET", "/error");
		odd.setAttribute(RequestDispatcher.ERROR_STATUS_CODE, 200);
		assertError(controller.error(odd), 404, "not_found");
		MockHttpServletRequest server = new MockHttpServletRequest("GET", "/error");
		server.setAttribute(RequestDispatcher.ERROR_STATUS_CODE, 500);
		assertError(controller.error(server), 500, "internal_error");
		server.setAttribute(RequestDispatcher.ERROR_EXCEPTION, new IllegalStateException());
		assertError(controller.error(server), 500, "internal_error");
		MockHttpServletRequest tooBig = new MockHttpServletRequest("POST", "/error");
		tooBig.setAttribute(RequestDispatcher.ERROR_STATUS_CODE, 413);
		assertError(controller.error(tooBig), 413, "payload_too_large");
	}

	// ---- DbFailureFilter ----

	@Test
	@DisplayName("TASK-72#1 필터 단계 DB 오류는 같은 오류 본문(503 db_unavailable JSON), DB 가 아닌 오류·커밋된 응답은 다시 던진다")
	void dbFailureFilter() throws Exception {
		DbFailureFilter filter = new DbFailureFilter(JsonMapper.builder().build());
		MockHttpServletResponse response = new MockHttpServletResponse();
		filter.doFilter(new MockHttpServletRequest("GET", "/posts"), response, failing(new SQLException("x", "08006")));
		assertThat(response.getStatus()).isEqualTo(503);
		assertThat(response.getContentType()).startsWith("application/json");
		assertThat(response.getContentAsString()).contains("\"error\":\"db_unavailable\"").contains("\"status\":503");

		RuntimeException other = new IllegalStateException("boom");
		assertThatThrownBy(() -> filter.doFilter(new MockHttpServletRequest("GET", "/posts"), new MockHttpServletResponse(),
				failing(other)))
			.isSameAs(other);

		MockHttpServletResponse committed = new MockHttpServletResponse();
		committed.setCommitted(true);
		assertThatThrownBy(() -> filter.doFilter(new MockHttpServletRequest("GET", "/posts"), committed,
				failing(new SQLException("x", "08006"))))
			.isInstanceOf(RuntimeException.class);
	}

	private static MockFilterChain failing(Throwable cause) {
		return new MockFilterChain() {

			@Override
			public void doFilter(jakarta.servlet.ServletRequest request, jakarta.servlet.ServletResponse response)
					throws IOException {
				if (cause instanceof RuntimeException runtime) {
					throw runtime;
				}
				throw new IllegalStateException("db", cause);
			}

		};
	}

	// ---- SqlErrors·Paging ----

	@Test
	@DisplayName("TASK-72#1 SqlErrors: Hibernate 가 뽑은 제약 이름(대소문자 무시)을 먼저, 없으면 DB 메시지의 \"이름\"·constraint \"이름\" 부분만")
	void sqlErrors() {
		SQLException sql = new SQLException("duplicate key violates unique constraint \"categories_slug_uk\"", "23505");
		Exception named = new RuntimeException(new ConstraintViolationException("x", sql, "CATEGORIES_SLUG_UK"));
		assertThat(SqlErrors.violates(named, "categories_slug_uk")).isTrue();
		assertThat(SqlErrors.constraintName(named)).isEqualTo("CATEGORIES_SLUG_UK");

		Exception unnamed = new RuntimeException(new ConstraintViolationException("x", sql, null));
		assertThat(SqlErrors.violates(unnamed, "categories_slug_uk")).isTrue();
		assertThat(SqlErrors.violates(unnamed, "other_uk")).isFalse();
		assertThat(SqlErrors.constraintName(unnamed)).isEqualTo("categories_slug_uk");
		assertThat(SqlErrors.sqlState(unnamed)).isEqualTo("23505");

		Exception plain = new IllegalStateException("x");
		assertThat(SqlErrors.violates(plain, "a")).isFalse();
		assertThat(SqlErrors.constraintName(plain)).isNull();
		assertThat(SqlErrors.sqlState(plain)).isNull();
		assertThat(SqlErrors.constraintName(new SQLException("no constraint here"))).isNull();
	}

	@Test
	@DisplayName("TASK-72#1 Paging 경계: page<0·size 0·size>max 는 400, page×size 는 10000 까지 허용하고 넘으면 400 fields.page")
	void paging() {
		Paging.check(0, 1, 100);
		Paging.check(100, 100, 100);
		assertThat(pagingError(-1, 10).getFields()).containsKey("page");
		assertThat(pagingError(0, 0).getFields()).containsKey("size");
		assertThat(pagingError(0, 101).getFields()).containsKey("size");
		assertThat(pagingError(101, 100).getFields()).containsKey("page");
		assertThat(pagingError(Integer.MAX_VALUE, 100).getFields()).containsKey("page");
	}

	private static ApiException pagingError(int page, int size) {
		try {
			Paging.check(page, size, 100);
		}
		catch (ApiException ex) {
			assertThat(ex.getStatus()).isEqualTo(HttpStatus.BAD_REQUEST);
			assertThat(ex.getError()).isEqualTo(ApiErrors.VALIDATION);
			return ex;
		}
		throw new AssertionError("400 이 나지 않았다");
	}

	// == Coverage ==

}
