// ---
// title: AdminControllersSliceTest
// description: 관리자 컨트롤러(사용자·글·카테고리·감사 로그)의 HTTP 계약 — /admin/** 은 ADMIN 만(익명 401·USER 403 JSON), 쓰기는 CSRF, 페이지·enum·경로 파라미터 검증 400 fields, 사유·카테고리 본문 검증, 상태 코드(201·204·405), 서비스 오류의 ErrorContract 본문 — 을 @WebMvcTest 슬라이스로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 관리자 API 의 요청 검증·오류 계약은 전체 기동 통합(AdminUserApiTest·AdminCategoryApiTest·AdminSecurityMatrixTest)으로만 덮였다.
//   카드 AC 2: 컨트롤러가 요청 검증·ErrorContract·상태 코드를 지키는지를 서비스 없이 빠르게 본다.
// [동작] 준비: @WebMvcTest(관리자 컨트롤러 4개) + 운영 ApiExceptionHandler·InputIntegrityConfiguration·ParameterConfiguration(슬라이스가 올린다)
//   + 아래 AdminSliceSecurity(운영 SecurityConfig 의 /admin/** hasRole(ADMIN)·CSRF spa·JsonSecurityErrorHandler 만 옮김), 서비스·저장소는 @MockitoBean
//   → 실행: MockMvc(인증은 AuthUserAuthentication, CSRF 는 csrf()) → 단언: 상태 코드, 오류 본문(status·error·message·fields), 서비스에 넘긴 값.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.admin.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 운영 보안 체인 전체(CurrentUserFilter 의 DB 최신 역할 재확인, 정지 세션 쓰기 필터, Bearer JWT, 세션)는 올리지 않는다 — 그 조합은
//   AdminSecurityMatrixTest(통합)가 계속 맡는다. 여기서 401/403 은 슬라이스용 최소 체인의 결과다.
// TASK-72: 관리자 컨트롤러 @WebMvcTest 슬라이스(서비스·저장소 목, 최소 보안 설정)
package com.example.board.admin;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.authentication;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Instant;
import java.util.List;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Bean;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.csrf.CookieCsrfTokenRepository;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import com.example.board.auth.AuthUser;
import com.example.board.auth.AuthUserAuthentication;
import com.example.board.category.CategoryController.CategoryResponse;
import com.example.board.common.ApiException;
import com.example.board.common.PageResponse;
import com.example.board.security.JsonSecurityErrorHandler;
import com.example.board.user.AuthProvider;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#2 관리자 컨트롤러 슬라이스. */
@Tag("slice")
@WebMvcTest(controllers = { AdminUserController.class, AdminPostController.class, AdminCategoryController.class,
		AdminActionController.class })
class AdminControllersSliceTest {

	/** 운영 SecurityConfig 에서 관리자 경로에 닿는 규칙만 옮긴 최소 체인. */
	@TestConfiguration(proxyBeanMethods = false)
	@EnableWebSecurity
	static class AdminSliceSecurity {

		@Bean
		SecurityFilterChain adminSliceSecurityFilterChain(HttpSecurity http) throws Exception {
			JsonSecurityErrorHandler errors = new JsonSecurityErrorHandler();
			http.csrf(csrf -> csrf.spa().csrfTokenRepository(CookieCsrfTokenRepository.withHttpOnlyFalse()))
				.requestCache(cache -> cache.disable())
				.formLogin(AbstractHttpConfigurer::disable)
				.httpBasic(AbstractHttpConfigurer::disable)
				.logout(AbstractHttpConfigurer::disable)
				.exceptionHandling(exceptions -> exceptions.authenticationEntryPoint(errors).accessDeniedHandler(errors))
				.authorizeHttpRequests(authorize -> authorize.requestMatchers("/error")
					.permitAll()
					.requestMatchers("/admin/**")
					.hasRole("ADMIN")
					.anyRequest()
					.authenticated());
			return http.build();
		}

	}

	@Autowired
	private MockMvc mvc;

	@MockitoBean
	private AdminUserService users;

	@MockitoBean
	private AdminPostService posts;

	@MockitoBean
	private AdminCategoryService categories;

	@MockitoBean
	private AdminActionRepository actions;

	@MockitoBean
	private UserRepository userRepository;

	private static final AuthUser ADMIN = new AuthUser(1L, Role.ADMIN, UserStatus.ACTIVE);

	private static RequestPostProcessor admin() {
		return authentication(AuthUserAuthentication.of(ADMIN));
	}

	private static RequestPostProcessor user() {
		return authentication(AuthUserAuthentication.of(new AuthUser(2L, Role.USER, UserStatus.ACTIVE)));
	}

	private static AdminUserService.AdminUserResponse row(long id, String status) {
		return new AdminUserService.AdminUserResponse(id, "nick" + id, "u" + id + "@board.test", null, "USER", status,
				List.of(AuthProvider.LOCAL), Instant.parse("2026-12-01T00:00:00Z"));
	}

	// ---- 보안 ----

	@Test
	@DisplayName("TASK-72#2 /admin/** 익명은 401 unauthorized JSON, USER 는 403 forbidden JSON, 서비스는 부르지 않는다")
	void adminOnly() throws Exception {
		mvc.perform(get("/admin/users"))
			.andExpect(status().isUnauthorized())
			.andExpect(jsonPath("$.status").value(401))
			.andExpect(jsonPath("$.error").value("unauthorized"));
		mvc.perform(get("/admin/users").with(user()))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.error").value("forbidden"));
		verify(users, never()).list(any(), any(), org.mockito.ArgumentMatchers.anyInt(),
				org.mockito.ArgumentMatchers.anyInt());
	}

	@Test
	@DisplayName("TASK-72#2 관리자 쓰기에 CSRF 토큰이 없으면 403 csrf 이고 서비스는 부르지 않는다")
	void csrfRequired() throws Exception {
		mvc.perform(post("/admin/users/5/suspend").with(admin()))
			.andExpect(status().isForbidden())
			.andExpect(jsonPath("$.error").value("csrf"));
		verify(users, never()).suspend(any(), any(), any());
	}

	// ---- 사용자 ----

	@Test
	@DisplayName("TASK-72#2 사용자 목록: 기본 page=0·size=20, status 는 대소문자 무시 enum, 응답은 PageResponse 모양")
	void listUsers() throws Exception {
		when(users.list("kim", UserStatus.SUSPENDED, 0, 20))
			.thenReturn(new PageResponse<>(List.of(row(5L, "SUSPENDED")), 0, 20, 1, 1));
		mvc.perform(get("/admin/users").param("q", "kim").param("status", "suspended").with(admin()))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.items[0].id").value(5))
			.andExpect(jsonPath("$.items[0].providers[0]").value("LOCAL"))
			.andExpect(jsonPath("$.totalElements").value(1));
	}

	@Test
	@DisplayName("TASK-72#2 사용자 목록 파라미터 경계: page=-1·size=0·size=101·page×size>10000·없는 status·숫자 아닌 page 는 400 validation + fields, size=100 은 통과")
	void listUsersValidation() throws Exception {
		mvc.perform(get("/admin/users").param("page", "-1").with(admin()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.error").value("validation"))
			.andExpect(jsonPath("$.fields.page").exists());
		mvc.perform(get("/admin/users").param("size", "0").with(admin())).andExpect(jsonPath("$.fields.size").exists());
		mvc.perform(get("/admin/users").param("size", "101").with(admin()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.size").exists());
		mvc.perform(get("/admin/users").param("page", "101").param("size", "100").with(admin()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.page").exists());
		mvc.perform(get("/admin/users").param("status", "deleted").with(admin()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.status").exists());
		mvc.perform(get("/admin/users").param("page", "abc").with(admin()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.page").exists());
		when(users.list(null, null, 0, 100)).thenReturn(new PageResponse<>(List.of(), 0, 100, 0, 0));
		mvc.perform(get("/admin/users").param("size", "100").with(admin())).andExpect(status().isOk());
	}

	@Test
	@DisplayName("TASK-72#2 정지: 본문 생략 가능(사유 null), 응답은 사용자 필드를 펼친 모양 + warnings")
	void suspendWithoutBody() throws Exception {
		when(users.suspend(any(), eq(5L), isNull()))
			.thenReturn(new AdminUserService.SuspendResponse(row(5L, "SUSPENDED"),
					List.of(AdminUserService.SESSION_REVOKE_FAILED)));
		mvc.perform(post("/admin/users/5/suspend").with(admin()).with(csrf()))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.id").value(5))
			.andExpect(jsonPath("$.status").value("SUSPENDED"))
			.andExpect(jsonPath("$.warnings[0]").value("session_revoke_failed"));
	}

	@Test
	@DisplayName("TASK-72#2 사유 경계: 500자는 서비스로 넘기고 501자는 400 validation fields.reason, 알 수 없는 필드도 400 fields")
	void reasonValidation() throws Exception {
		when(users.unsuspend(any(), eq(5L), any())).thenReturn(row(5L, "ACTIVE"));
		mvc.perform(post("/admin/users/5/unsuspend").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"reason\":\"" + "가".repeat(500) + "\"}")).andExpect(status().isOk());
		mvc.perform(post("/admin/users/5/unsuspend").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"reason\":\"" + "가".repeat(501) + "\"}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.error").value("validation"))
			.andExpect(jsonPath("$.fields.reason").value("사유는 500자 이하여야 합니다"));
		mvc.perform(post("/admin/users/5/sessions/revoke").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"reason\":\"x\",\"extra\":1}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.extra").exists());
	}

	@Test
	@DisplayName("TASK-72#2 서비스 오류는 ErrorContract 본문(status·error·message, fields 없음)으로, 경로 id 형식 오류는 400 fields.id")
	void serviceErrorContract() throws Exception {
		when(users.revokeSessions(any(), eq(1L), any())).thenThrow(new ApiException(HttpStatus.CONFLICT,
				AdminUserService.CANNOT_REVOKE_SELF, "자기 자신의 세션은 여기서 끊을 수 없습니다"));
		mvc.perform(post("/admin/users/1/sessions/revoke").with(admin()).with(csrf()))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.status").value(409))
			.andExpect(jsonPath("$.error").value("cannot_revoke_self"))
			.andExpect(jsonPath("$.message").value("자기 자신의 세션은 여기서 끊을 수 없습니다"))
			.andExpect(jsonPath("$.fields").doesNotExist());
		mvc.perform(post("/admin/users/abc/suspend").with(admin()).with(csrf()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.id").exists());
	}

	@Test
	@DisplayName("TASK-72#2 지원하지 않는 메서드는 405 method_not_allowed + Allow 헤더, 깨진 JSON 은 400 bad_request")
	void methodAndBodyErrors() throws Exception {
		mvc.perform(get("/admin/users/5/suspend").with(admin()))
			.andExpect(status().isMethodNotAllowed())
			.andExpect(jsonPath("$.error").value("method_not_allowed"))
			.andExpect(header().exists("Allow"));
		mvc.perform(post("/admin/users/5/suspend").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.error").value("bad_request"));
	}

	// ---- 글 ----

	@Test
	@DisplayName("TASK-72#2 글 숨김·해제·복구: 200 + 글 상태, 서비스 404 는 post_not_found 본문")
	void posts() throws Exception {
		Instant at = Instant.parse("2026-12-08T00:00:00Z");
		when(posts.hide(any(), eq(5L), eq("광고")))
			.thenReturn(new AdminPostService.AdminPostResponse(5L, true, false, at, null));
		mvc.perform(post("/admin/posts/5/hide").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"reason\":\"광고\"}"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.hidden").value(true))
			.andExpect(jsonPath("$.deleted").value(false));
		when(posts.unhide(any(), eq(5L), isNull()))
			.thenReturn(new AdminPostService.AdminPostResponse(5L, false, false, null, null));
		mvc.perform(post("/admin/posts/5/unhide").with(admin()).with(csrf()))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.hidden").value(false));
		when(posts.restore(any(), eq(9L), any()))
			.thenThrow(new ApiException(HttpStatus.NOT_FOUND, "post_not_found", "글을 찾을 수 없습니다"));
		mvc.perform(post("/admin/posts/9/restore").with(admin()).with(csrf()))
			.andExpect(status().isNotFound())
			.andExpect(jsonPath("$.error").value("post_not_found"));
	}

	// ---- 카테고리 ----

	@Test
	@DisplayName("TASK-72#2 카테고리 만들기 201, 고치기 200, 지우기 204(본문 없음)")
	void categoryStatusCodes() throws Exception {
		when(categories.create(any(), any())).thenReturn(new CategoryResponse(3L, "news", "뉴스", 1, false));
		mvc.perform(post("/admin/categories").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"slug\":\"news\",\"name\":\"뉴스\"}"))
			.andExpect(status().isCreated())
			.andExpect(jsonPath("$.id").value(3));
		when(categories.update(any(), eq(3L), any())).thenReturn(new CategoryResponse(3L, "news", "새 이름", 1, true));
		mvc.perform(patch("/admin/categories/3").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"adminOnly\":true}"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.adminOnly").value(true));
		mvc.perform(delete("/admin/categories/3").with(admin()).with(csrf()))
			.andExpect(status().isNoContent())
			.andExpect(org.springframework.test.web.servlet.result.MockMvcResultMatchers.content().string(""));
		verify(categories).delete(any(), eq(3L));
	}

	@Test
	@DisplayName("TASK-72#2 카테고리 본문 검증: slug 형식·이름 공백·sortOrder 범위(0~10000) 위반은 400 validation + 필드별 메시지, 서비스는 부르지 않는다")
	void categoryValidation() throws Exception {
		mvc.perform(post("/admin/categories").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"slug\":\"Bad Slug\",\"name\":\"   \",\"sortOrder\":10001}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.error").value("validation"))
			.andExpect(jsonPath("$.fields.slug").value(AdminCategoryRequests.SLUG_MESSAGE))
			.andExpect(jsonPath("$.fields.name").value("이름을 입력하세요"))
			.andExpect(jsonPath("$.fields.sortOrder").value(AdminCategoryRequests.SORT_ORDER_MESSAGE));
		mvc.perform(post("/admin/categories").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"slug\":\"ok\",\"sortOrder\":-1}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.name").exists())
			.andExpect(jsonPath("$.fields.sortOrder").exists());
		mvc.perform(patch("/admin/categories/3").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"slug\":\"a\"}"))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.slug").exists());
		verify(categories, never()).create(any(), any());
		verify(categories, never()).update(any(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#2 카테고리 slug 경쟁(서비스 409 slug_taken)은 ErrorContract 본문")
	void categoryConflict() throws Exception {
		when(categories.create(any(), any()))
			.thenThrow(new ApiException(HttpStatus.CONFLICT, AdminCategoryService.SLUG_TAKEN, "이미 쓰는 slug 입니다"));
		mvc.perform(post("/admin/categories").with(admin()).with(csrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"slug\":\"news\",\"name\":\"뉴스\"}"))
			.andExpect(status().isConflict())
			.andExpect(jsonPath("$.error").value("slug_taken"));
	}

	// ---- 감사 로그 ----

	@Test
	@DisplayName("TASK-72#2 감사 로그: 최신순 페이지를 관리자 닉네임과 함께, 없는 관리자는 닉네임 null, 페이지 파라미터 검증은 사용자 목록과 같다")
	void actions() throws Exception {
		AdminAction first = AdminAction.of(1L, AdminAction.Type.POST_HIDE, 5L, "광고", Instant.parse("2026-12-08T00:00:00Z"));
		ReflectionTestUtils.setField(first, "id", 11L);
		AdminAction second = AdminAction.of(99L, AdminAction.Type.CATEGORY_DELETE, 3L, null,
				Instant.parse("2026-12-07T00:00:00Z"));
		ReflectionTestUtils.setField(second, "id", 10L);
		Page<AdminAction> page = new PageImpl<>(List.of(first, second), PageRequest.of(0, 20), 2);
		when(actions.findAllByOrderByCreatedAtDescIdDesc(PageRequest.of(0, 20))).thenReturn(page);
		User admin = User.create("관리자");
		ReflectionTestUtils.setField(admin, "id", 1L);
		when(userRepository.findAllById(any())).thenReturn(List.of(admin));

		mvc.perform(get("/admin/actions").with(admin()))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.items[0].adminNickname").value("관리자"))
			.andExpect(jsonPath("$.items[0].action").value("POST_HIDE"))
			.andExpect(jsonPath("$.items[0].targetType").value("POST"))
			.andExpect(jsonPath("$.items[1].adminNickname").value(org.hamcrest.Matchers.nullValue()))
			.andExpect(jsonPath("$.items[1].targetType").value("CATEGORY"));
		mvc.perform(get("/admin/actions").param("size", "101").with(admin()))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.fields.size").exists());
	}

	// == Coverage ==

}
