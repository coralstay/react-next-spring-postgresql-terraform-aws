// ---
// title: AttachmentControllerSliceTest
// description: AttachmentController 의 HTTP 계약 — 로그인·CSRF 필요(401·403 JSON), presign 본문 검증(contentType·size·filename 경계) 400 fields, 서비스 오류(403·410·429 Retry-After·503)의 ErrorContract 본문, 경로 id 형식 오류 — 를 @WebMvcTest 슬라이스로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 첨부 API 의 요청 검증·오류 계약은 MinIO 까지 띄우는 통합 테스트(AttachmentPresignTest 등)로만 덮였다. 카드 AC 2.
// [동작] 준비: @WebMvcTest(AttachmentController) + 운영 ApiExceptionHandler 등(슬라이스가 올린다) + 아래 AttachmentSliceSecurity(인증 필요·CSRF spa·
//   JsonSecurityErrorHandler 만 옮김), AttachmentService 는 @MockitoBean → 실행: MockMvc → 단언: 상태 코드·오류 본문·Retry-After·서비스에 넘긴 값.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.attachment.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 운영 보안 체인 전체(정지·step-up 쓰기 필터, Bearer, 세션)와 실제 저장소는 없다 — 통합 테스트가 계속 맡는다.
// TASK-72: 첨부 컨트롤러 @WebMvcTest 슬라이스(서비스 목, 최소 보안 설정)
package com.example.board.attachment;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.authentication;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Instant;
import java.util.Map;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Bean;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.csrf.CookieCsrfTokenRepository;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import com.example.board.attachment.AttachmentResponses.AttachmentView;
import com.example.board.attachment.AttachmentResponses.Presigned;
import com.example.board.auth.AuthUser;
import com.example.board.auth.AuthUserAuthentication;
import com.example.board.common.RateLimitedException;
import com.example.board.security.JsonSecurityErrorHandler;
import com.example.board.user.Role;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#2 첨부 컨트롤러 슬라이스. */
@Tag("slice")
@WebMvcTest(controllers = AttachmentController.class)
class AttachmentControllerSliceTest {

	/** 운영 SecurityConfig 중 첨부 경로에 닿는 규칙(인증 필요·CSRF)만 옮긴 최소 체인. */
	@TestConfiguration(proxyBeanMethods = false)
	@EnableWebSecurity
	static class AttachmentSliceSecurity {

		@Bean
		SecurityFilterChain attachmentSliceSecurityFilterChain(HttpSecurity http) throws Exception {
			JsonSecurityErrorHandler errors = new JsonSecurityErrorHandler();
			http.csrf(csrf -> csrf.spa().csrfTokenRepository(CookieCsrfTokenRepository.withHttpOnlyFalse()))
				.requestCache(cache -> cache.disable())
				.formLogin(AbstractHttpConfigurer::disable)
				.httpBasic(AbstractHttpConfigurer::disable)
				.logout(AbstractHttpConfigurer::disable)
				.exceptionHandling(exceptions -> exceptions.authenticationEntryPoint(errors).accessDeniedHandler(errors))
				.authorizeHttpRequests(authorize -> authorize.requestMatchers("/error").permitAll().anyRequest().authenticated());
			return http.build();
		}

	}

	@Autowired
	private MockMvc mvc;

	@MockitoBean
	private AttachmentService attachments;

	private static final AuthUser USER = new AuthUser(7L, Role.USER, UserStatus.ACTIVE);

	private static RequestPostProcessor user() {
		return authentication(AuthUserAuthentication.of(USER));
	}

	private static MockHttpServletRequestBuilder presign(String json) {
		return post("/attachments/presign").with(user()).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(json);
	}

	@Test
	@DisplayName("TASK-72#2 익명은 401 unauthorized, 로그인했어도 CSRF 가 없으면 403 csrf — 서비스는 부르지 않는다")
	void authAndCsrf() throws Exception {
		mvc.perform(post("/attachments/presign").with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"contentType\":\"image/png\",\"size\":1}"))
			.andExpect(status().isUnauthorized())
			.andExpect(jsonPath("$.error").value("unauthorized"));
		mvc.perform(post("/attachments/1/confirm").with(user()))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.error").value("csrf"));
		verify(attachments, never()).presign(any(), any());
		verify(attachments, never()).confirm(any(), any());
	}

	@Test
	@DisplayName("TASK-72#2 presign 성공: 로그인 사용자와 본문을 서비스로 넘기고 PUT URL·헤더·만료를 돌려준다")
	void presignOk() throws Exception {
		when(attachments.presign(eq(USER), eq(new AttachmentRequests.Presign("image/png", 10L, "a.png"))))
			.thenReturn(new Presigned(3L, "uploads/7/x.png", "https://s3.test/x", "PUT", Map.of("Content-Type", "image/png"),
					Instant.parse("2026-12-08T00:05:00Z")));
		mvc.perform(presign("{\"contentType\":\"image/png\",\"size\":10,\"filename\":\"a.png\"}"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.attachmentId").value(3))
			.andExpect(jsonPath("$.method").value("PUT"))
			.andExpect(jsonPath("$.headers['Content-Type']").value("image/png"));
	}

	@Test
	@DisplayName("TASK-72#2 presign 본문 검증 경계: contentType·size 누락, size 0, filename 256자는 400 validation + 필드별 메시지(255자는 통과)")
	void presignValidation() throws Exception {
		mvc.perform(presign("{}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.error").value("validation"))
			.andExpect(jsonPath("$.fields.contentType").value("contentType 을 입력하세요"))
			.andExpect(jsonPath("$.fields.size").value("size 를 입력하세요"));
		mvc.perform(presign("{\"contentType\":\"image/png\",\"size\":0}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.size").value("size 는 1 이상이어야 합니다"));
		mvc.perform(presign("{\"contentType\":\"image/png\",\"size\":1,\"filename\":\"" + "a".repeat(256) + "\"}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.filename").exists());
		mvc.perform(presign("{\"contentType\":\"image/png\",\"size\":\"big\"}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.size").value("형식이 올바르지 않습니다"));
		verify(attachments, never()).presign(any(), any());
		mvc.perform(presign("{\"contentType\":\"image/png\",\"size\":1,\"filename\":\"" + "a".repeat(255) + "\"}"))
			.andExpect(status().isOk());
	}

	@Test
	@DisplayName("TASK-72#2 presign 한도 초과(서비스 429)는 rate_limited 본문 + Retry-After 헤더")
	void presignRateLimited() throws Exception {
		when(attachments.presign(any(), any())).thenThrow(new RateLimitedException(42, "요청이 너무 많습니다"));
		mvc.perform(presign("{\"contentType\":\"image/png\",\"size\":1}"))
			.andExpect(status().isTooManyRequests())
			.andExpect(header().string("Retry-After", "42"))
			.andExpect(jsonPath("$.error").value("rate_limited"));
	}

	@Test
	@DisplayName("TASK-72#2 confirm: 성공 200, 서비스 403·410·503 은 각 코드의 ErrorContract 본문, 숫자 아닌 id 는 400 fields.id")
	void confirm() throws Exception {
		when(attachments.confirm(1L, USER)).thenReturn(new AttachmentView(1L, "/uploads/7/x.png", "image/png", 10, "CONFIRMED"));
		mvc.perform(post("/attachments/1/confirm").with(user()).with(csrf()))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.status").value("CONFIRMED"))
			.andExpect(jsonPath("$.url").value("/uploads/7/x.png"));

		when(attachments.confirm(2L, USER)).thenThrow(AttachmentService.forbidden());
		mvc.perform(post("/attachments/2/confirm").with(user()).with(csrf()))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.error").value(AttachmentService.FORBIDDEN));
		when(attachments.confirm(3L, USER)).thenThrow(AttachmentService.expired());
		mvc.perform(post("/attachments/3/confirm").with(user()).with(csrf()))
			.andExpect(status().isGone())
			.andExpect(jsonPath("$.status").value(410))
			.andExpect(jsonPath("$.error").value(AttachmentService.EXPIRED));
		when(attachments.confirm(4L, USER)).thenThrow(new StorageUnavailableException(new RuntimeException("io")));
		mvc.perform(post("/attachments/4/confirm").with(user()).with(csrf()))
			.andExpect(status().is(HttpStatus.SERVICE_UNAVAILABLE.value()))
			.andExpect(jsonPath("$.error").value(StorageUnavailableException.CODE));
		mvc.perform(post("/attachments/abc/confirm").with(user()).with(csrf()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.id").exists());
	}

	// == Coverage ==

}
