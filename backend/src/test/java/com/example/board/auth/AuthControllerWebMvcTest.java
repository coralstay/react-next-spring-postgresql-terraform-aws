// ---
// title: AuthControllerWebMvcTest
// description: AuthController·CsrfController 를 실제 보안 체인(CSRF·Bearer·정지·step-up 필터)과 함께 @WebMvcTest 로 띄워 요청 검증·오류 계약(status·error·message·fields)·상태 코드·CSRF 면제 규칙을 확인하는 슬라이스 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 카드 AC 2. 인증 API 의 HTTP 계약은 전체 기동 통합 테스트(LoginTest·SignupTest·RefreshTest·CsrfTest)로만 확인됐다. 필터 하나·검증 하나를 바꿔도
//   컨테이너를 띄워야 했다. 서비스는 목으로 두고 HTTP 계약(상태·오류 본문·CSRF·Bearer 경로)만 빠르게 본다.
// [동작] 준비: @WebMvcTest(인증 컨트롤러들) + 실제 SecurityConfig(support.SecuritySliceConfiguration), 서비스·저장소 목 →
//   실행: MockMvc 요청(CSRF 헤더 유무, Bearer 실제 토큰, 세션) → 단언: 상태 코드, JSON {status, error, message, fields}, 세션·쿠키, 서비스 호출 인자.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] DB·Spring Session JDBC·실제 비밀번호 검사는 없다(목). Spring Session 필터와 SessionLoginRecheckFilter 의 실제 순서, 필터 밖(/error) 오류는 통합 테스트가 본다.
// TASK-72: AuthController 슬라이스 테스트(가입·로그인·로그아웃·refresh·me, CSRF·Bearer·정지 필터)
package com.example.board.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.startsWith;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.cookie;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;

import com.example.board.auth.identity.IdentityController;
import com.example.board.auth.local.LocalAccountService;
import com.example.board.auth.local.SignupRequest;
import com.example.board.auth.phone.PhoneAuthController;
import com.example.board.auth.token.TokenResponse;
import com.example.board.auth.token.TokenService;
import com.example.board.common.RateLimitedException;
import com.example.board.support.SecuritySliceConfiguration;
import com.example.board.user.AuthProvider;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserRepository.RoleAndStatus;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#2 AuthController 슬라이스. */
@Tag("slice")
@WebMvcTest(controllers = { AuthController.class, CsrfController.class, StepUpController.class,
		PhoneAuthController.class, IdentityController.class })
@Import(SecuritySliceConfiguration.class)
class AuthControllerWebMvcTest extends AuthWebSliceSupport {

	static final AuthUser ALICE = new AuthUser(1L, Role.USER, UserStatus.ACTIVE);

	static final String SIGNUP = """
			{"email":" Alice@Example.com ","password":"passw0rd!","nickname":"alice"}""";

	static final String LOGIN = """
			{"email":"alice@example.com","password":"passw0rd!"}""";

	static User alice() {
		User user = User.create("alice");
		ReflectionTestUtils.setField(user, "id", 1L);
		user.changeEmail("alice@example.com");
		return user;
	}

	static ResultActions error(ResultActions actions, int status, String code) throws Exception {
		return actions.andExpect(status().is(status))
			.andExpect(jsonPath("$.status").value(status))
			.andExpect(jsonPath("$.error").value(code))
			.andExpect(jsonPath("$.message").isString());
	}

	@Test
	@DisplayName("TASK-72#2 CSRF 발급: 익명 GET /auth/csrf 는 헤더 이름을 주고 XSRF-TOKEN 쿠키(path=/)를 심는다")
	void csrfEndpointSetsCookie() throws Exception {
		mvc.perform(get("/auth/csrf"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.headerName").value("X-XSRF-TOKEN"))
			.andExpect(jsonPath("$.cookieName").value("XSRF-TOKEN"))
			.andExpect(cookie().exists("XSRF-TOKEN"))
			.andExpect(cookie().path("XSRF-TOKEN", "/"))
			.andExpect(cookie().httpOnly("XSRF-TOKEN", false));
	}

	@Test
	@DisplayName("TASK-72#2 가입 성공: 201 사용자 요약, IP 별 가입 한도를 먼저 센다, 자동 로그인하지 않는다")
	void signupCreated() throws Exception {
		when(localAccounts.signup(any())).thenReturn(alice());
		when(identities.findProvidersByUserId(1L)).thenReturn(List.of(AuthProvider.LOCAL));

		MvcResult result = mvc
			.perform(post("/auth/signup").with(xsrf()).contentType(MediaType.APPLICATION_JSON).content(SIGNUP))
			.andExpect(status().isCreated())
			.andExpect(jsonPath("$.id").value(1))
			.andExpect(jsonPath("$.email").value("alice@example.com"))
			.andExpect(jsonPath("$.providers[0]").value("LOCAL"))
			.andExpect(jsonPath("$.stepUpRequired").value(false))
			.andReturn();

		verify(rateLimits).signup(IP);
		verify(localAccounts).signup(new SignupRequest("Alice@Example.com", "passw0rd!", "alice"));
		assertThat(result.getRequest().getSession(false)).isNull();
	}

	@Test
	@DisplayName("TASK-72#2 가입 검증: 형식 오류는 400 validation + 필드별 메시지(email·password·nickname), 서비스는 부르지 않는다")
	void signupValidation() throws Exception {
		error(mvc.perform(post("/auth/signup").with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"email\":\"not-an-email\",\"password\":\"short\",\"nickname\":\"a\"}")), 400, "validation")
			.andExpect(jsonPath("$.fields.email").isString())
			.andExpect(jsonPath("$.fields.password").isString())
			.andExpect(jsonPath("$.fields.nickname").isString());
		verify(localAccounts, never()).signup(any());
	}

	@Test
	@DisplayName("TASK-72#2 가입: 알 수 없는 필드는 400 validation(fields 에 그 필드), 깨진 JSON 은 400 bad_request")
	void signupBodyStrictness() throws Exception {
		error(mvc.perform(post("/auth/signup").with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"email\":\"a@b.co\",\"password\":\"passw0rd!\",\"nickname\":\"al\",\"role\":\"ADMIN\"}")), 400,
				"validation")
			.andExpect(jsonPath("$.fields.role").isString());
		error(mvc.perform(post("/auth/signup").with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"email\":")), 400, "bad_request");
	}

	@Test
	@DisplayName("TASK-72#2 가입 CSRF: 세션 경로라 X-XSRF-TOKEN 이 없으면 403 csrf, 서비스·한도는 건드리지 않는다")
	void signupWithoutCsrf() throws Exception {
		error(mvc.perform(post("/auth/signup").contentType(MediaType.APPLICATION_JSON).content(SIGNUP)), 403, "csrf");
		verify(rateLimits, never()).signup(any());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-3#B1 가입: identity UNIQUE 위반(동시 가입)은 409 email_taken, 다른 무결성 위반은 409 conflict, 중복 확인은 409 email_taken")
	void signupConflicts() throws Exception {
		when(localAccounts.signup(any()))
			.thenThrow(new DataIntegrityViolationException("x",
					new RuntimeException("duplicate key violates user_identities_provider_subject_uk")))
			.thenThrow(new DataIntegrityViolationException("x", new RuntimeException("other_constraint")))
			.thenThrow(LocalAccountService.emailTaken());

		error(mvc.perform(post("/auth/signup").with(xsrf()).contentType(MediaType.APPLICATION_JSON)
			.content(SIGNUP)), 409, LocalAccountService.EMAIL_TAKEN);
		error(mvc.perform(post("/auth/signup").with(xsrf()).contentType(MediaType.APPLICATION_JSON)
			.content(SIGNUP)), 409, "conflict");
		error(mvc.perform(post("/auth/signup").with(xsrf()).contentType(MediaType.APPLICATION_JSON)
			.content(SIGNUP)), 409, LocalAccountService.EMAIL_TAKEN);
	}

	@Test
	@DisplayName("TASK-72#2 TASK-22#1 가입 한도 초과는 429 rate_limited + Retry-After")
	void signupRateLimited() throws Exception {
		doThrow(new RateLimitedException(30, "많다")).when(rateLimits).signup(any());

		error(mvc.perform(post("/auth/signup").with(xsrf()).contentType(MediaType.APPLICATION_JSON)
			.content(SIGNUP)), 429, RateLimitedException.CODE).andExpect(header().string("Retry-After", "30"));
	}

	@Test
	@DisplayName("TASK-72#2 세션 로그인: CSRF 가 있으면 200 요약, 세션에 AuthUser 컨텍스트를 저장하고 XSRF-TOKEN 을 바꾼다")
	void sessionLogin() throws Exception {
		when(localAccounts.authenticate("alice@example.com", "passw0rd!")).thenReturn(alice());

		MvcResult result = mvc
			.perform(post("/auth/login").with(xsrf()).contentType(MediaType.APPLICATION_JSON).content(LOGIN))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.nickname").value("alice"))
			.andExpect(cookie().exists("XSRF-TOKEN"))
			.andReturn();

		MockHttpSession session = (MockHttpSession) result.getRequest().getSession(false);
		assertThat(session).isNotNull();
		assertThat(session.getAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY)).isNotNull();
		verify(rateLimits).login(eq("alice@example.com"), eq(IP), any());
		verify(userSessions, never()).deleteAll(any());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-3#3 로그인 CSRF: 쿼리 없는 세션 로그인은 CSRF 가 없으면 403 csrf(로그인 CSRF 방어)")
	void sessionLoginWithoutCsrf() throws Exception {
		error(mvc.perform(post("/auth/login").contentType(MediaType.APPLICATION_JSON).content(LOGIN)), 403, "csrf");
		verify(localAccounts, never()).authenticate(any(), any());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-3#3 토큰 로그인(?token=jwt)은 CSRF 면제, 200 access+refresh 본문, 세션을 만들지 않는다")
	void tokenLoginCsrfExempt() throws Exception {
		User user = alice();
		when(localAccounts.authenticate(any(), any())).thenReturn(user);
		when(tokens.issueForLogin(user)).thenReturn(TokenResponse.bearer("a.b.c", "r", 900));

		MvcResult result = mvc
			.perform(post("/auth/login?token=jwt").contentType(MediaType.APPLICATION_JSON).content(LOGIN))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.accessToken").value("a.b.c"))
			.andExpect(jsonPath("$.refreshToken").value("r"))
			.andExpect(jsonPath("$.tokenType").value("Bearer"))
			.andExpect(jsonPath("$.expiresIn").value(900))
			.andReturn();
		assertThat(result.getRequest().getSession(false)).isNull();
	}

	@Test
	@DisplayName("TASK-72#2 TASK-20#4 로그인: ?token=jwt 가 아닌 값은 400 validation + fields.token")
	void loginUnsupportedTokenMode() throws Exception {
		error(mvc.perform(post("/auth/login?token=opaque").with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(LOGIN)), 400, "validation").andExpect(jsonPath("$.fields.token").isString());
	}

	@Test
	@DisplayName("TASK-72#2 로그인 검증: 빈 이메일·비밀번호는 400 validation + fields")
	void loginBlankFields() throws Exception {
		error(mvc.perform(post("/auth/login?token=jwt").contentType(MediaType.APPLICATION_JSON)
			.content("{\"email\":\"\",\"password\":\" \"}")), 400, "validation")
			.andExpect(jsonPath("$.fields.email").isString())
			.andExpect(jsonPath("$.fields.password").isString());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-3#B2 로그인 실패는 401 invalid_credentials, 한도 초과는 429 + Retry-After")
	void loginFailures() throws Exception {
		when(localAccounts.authenticate(any(), any())).thenThrow(LocalAccountService.invalidCredentials());
		error(mvc.perform(post("/auth/login?token=jwt").contentType(MediaType.APPLICATION_JSON).content(LOGIN)), 401,
				LocalAccountService.INVALID_CREDENTIALS);

		doThrow(new RateLimitedException(61, "많다")).when(rateLimits).login(any(), any(), any());
		error(mvc.perform(post("/auth/login?token=jwt").contentType(MediaType.APPLICATION_JSON).content(LOGIN)), 429,
				RateLimitedException.CODE).andExpect(header().string("Retry-After", "61"));
	}

	@Test
	@DisplayName("TASK-72#2 로그인: 비밀번호가 맞은 정지 계정은 403 suspended, 토큰·세션을 만들지 않는다")
	void loginSuspended() throws Exception {
		User user = alice();
		user.suspend();
		when(localAccounts.authenticate(any(), any())).thenReturn(user);

		error(mvc.perform(post("/auth/login?token=jwt").contentType(MediaType.APPLICATION_JSON).content(LOGIN)), 403,
				AuthErrors.SUSPENDED);
		verify(tokens, never()).issueForLogin(any());
	}

	@Test
	@DisplayName("TASK-72#2 로그인: Bearer 요청이 ?token=jwt 없이 오면 400 bad_request(세션을 만들지 않는다)")
	void bearerSessionLoginRejected() throws Exception {
		when(localAccounts.authenticate(any(), any())).thenReturn(alice());

		error(mvc.perform(post("/auth/login").with(bearer(ALICE)).contentType(MediaType.APPLICATION_JSON).content(LOGIN)),
				400, "bad_request");
	}

	@Test
	@DisplayName("TASK-72#2 Bearer: 위조(서명이 다른) 토큰은 공개 경로라도 401 unauthorized + WWW-Authenticate")
	void forgedBearerIs401() throws Exception {
		error(mvc.perform(post("/auth/login?token=jwt").header("Authorization", "Bearer not.a.jwt")
			.contentType(MediaType.APPLICATION_JSON)
			.content(LOGIN)), 401, "unauthorized").andExpect(header().string("WWW-Authenticate", startsWith("Bearer")));
	}

	@Test
	@DisplayName("TASK-72#2 refresh: CSRF 면제, ROTATED 는 200 새 토큰, INVALID 는 401 invalid_refresh_token, SUSPENDED 는 403 suspended")
	void refreshOutcomes() throws Exception {
		TokenResponse fresh = TokenResponse.bearer("a2", "r2", 900);
		when(tokens.rotate("r1")).thenReturn(new TokenService.Rotation(TokenService.Rotation.Outcome.ROTATED, fresh))
			.thenReturn(new TokenService.Rotation(TokenService.Rotation.Outcome.INVALID, null))
			.thenReturn(new TokenService.Rotation(TokenService.Rotation.Outcome.SUSPENDED, null));
		String body = "{\"refreshToken\":\"r1\"}";

		mvc.perform(post("/auth/token/refresh").contentType(MediaType.APPLICATION_JSON).content(body))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.refreshToken").value("r2"));
		error(mvc.perform(post("/auth/token/refresh").contentType(MediaType.APPLICATION_JSON).content(body)), 401,
				"invalid_refresh_token");
		error(mvc.perform(post("/auth/token/refresh").contentType(MediaType.APPLICATION_JSON).content(body)), 403,
				AuthErrors.SUSPENDED);
	}

	@Test
	@DisplayName("TASK-72#2 refresh 검증: refreshToken 이 비면 400 validation + fields.refreshToken")
	void refreshValidation() throws Exception {
		error(mvc.perform(post("/auth/token/refresh").contentType(MediaType.APPLICATION_JSON).content("{}")), 400,
				"validation").andExpect(jsonPath("$.fields.refreshToken").isString());
	}

	@Test
	@DisplayName("TASK-72#2 me: 익명은 401, Bearer 는 DB 최신 값의 요약, 계정이 지워졌으면 401")
	void me() throws Exception {
		error(mvc.perform(get("/auth/me")), 401, "unauthorized");

		when(users.findById(1L)).thenReturn(Optional.of(alice()));
		when(identities.findProvidersByUserId(1L)).thenReturn(List.of(AuthProvider.PHONE, AuthProvider.LOCAL));
		mvc.perform(get("/auth/me").with(bearer(new AuthUser(1L, Role.USER, UserStatus.ACTIVE, true))))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.providers[0]").value("LOCAL"))
			.andExpect(jsonPath("$.stepUpRequired").value(true))
			.andExpect(jsonPath("$.stepUpProviders[0]").value("LOCAL"));

		when(users.findById(1L)).thenReturn(Optional.empty());
		error(mvc.perform(get("/auth/me").with(bearer(ALICE))), 401, "unauthorized");
	}

	@Test
	@DisplayName("TASK-72#2 TASK-24#2 me: 계정이 지워졌으면(최신 역할·상태 없음) 유효한 토큰이라도 익명 → 401")
	void deletedAccountTokenIsAnonymous() throws Exception {
		when(users.findRoleAndStatusById(1L)).thenReturn(Optional.empty());

		error(mvc.perform(get("/auth/me").with(bearer(ALICE))), 401, "unauthorized");
	}

	@Test
	@DisplayName("TASK-72#2 로그아웃(Bearer): 본문 refresh 의 family 를 그 사용자 것으로 폐기, 204, CSRF 면제")
	void bearerLogoutRevokesFamily() throws Exception {
		mvc.perform(post("/auth/logout").with(bearer(ALICE)).contentType(MediaType.APPLICATION_JSON)
			.content("{\"refreshToken\":\"r1\"}")).andExpect(status().isNoContent());
		verify(tokens).revokeFamilyOf(1L, "r1");

		mvc.perform(post("/auth/logout").with(bearer(ALICE))).andExpect(status().isNoContent());
		mvc.perform(post("/auth/logout").with(bearer(ALICE)).contentType(MediaType.APPLICATION_JSON)
			.content("{\"refreshToken\":\" \"}")).andExpect(status().isNoContent());
		verify(tokens).revokeFamilyOf(any(), any());
	}

	@Test
	@DisplayName("TASK-72#2 로그아웃(세션): CSRF 없으면 403 csrf, 있으면 204 + 세션 무효화, 익명도 204(멱등)")
	void sessionLogout() throws Exception {
		MockHttpSession session = session(ALICE);
		error(mvc.perform(post("/auth/logout").session(session)), 403, "csrf");
		assertThat(session.isInvalid()).isFalse();

		mvc.perform(post("/auth/logout").session(session).with(xsrf())).andExpect(status().isNoContent());
		assertThat(session.isInvalid()).isTrue();

		mvc.perform(post("/auth/logout").with(xsrf())).andExpect(status().isNoContent());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-24#4 정지 계정(DB 최신 상태)도 로그아웃은 된다(정지 쓰기 필터의 예외 경로)")
	void suspendedCanLogout() throws Exception {
		when(users.findRoleAndStatusById(1L)).thenReturn(Optional.of(new RoleAndStatus(Role.USER, UserStatus.SUSPENDED)));

		mvc.perform(post("/auth/logout").with(bearer(ALICE))).andExpect(status().isNoContent());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-2#B3 정지 계정의 쓰기(로그인 수단 해제)는 컨트롤러 전에 403 suspended, 읽기는 된다")
	void suspendedWriteBlockedByFilter() throws Exception {
		when(users.findRoleAndStatusById(1L)).thenReturn(Optional.of(new RoleAndStatus(Role.USER, UserStatus.SUSPENDED)));

		error(mvc.perform(delete("/me/identities/5").with(bearer(ALICE))), 403, "suspended");
		verify(identityService, never()).unlink(any(), any());
		mvc.perform(get("/me/identities").with(bearer(ALICE))).andExpect(status().isOk());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-7#B4 제한 토큰의 쓰기는 403 step_up_required, 제한 토큰도 로그아웃은 된다")
	void stepUpTokenWriteBlocked() throws Exception {
		AuthUser restricted = new AuthUser(1L, Role.USER, UserStatus.ACTIVE, true);

		error(mvc.perform(delete("/me/identities/5").with(bearer(restricted))), 403, "step_up_required");
		mvc.perform(post("/auth/logout").with(bearer(restricted))).andExpect(status().isNoContent());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-24#2 관리자 경로: DB 에서 강등된 토큰(토큰은 ADMIN)은 403 forbidden, 익명은 401")
	void adminPathUsesFreshRole() throws Exception {
		when(users.findRoleAndStatusById(1L)).thenReturn(Optional.of(new RoleAndStatus(Role.USER, UserStatus.ACTIVE)));

		error(mvc.perform(get("/admin/users").with(bearer(new AuthUser(1L, Role.ADMIN, UserStatus.ACTIVE)))), 403,
				"forbidden");
		error(mvc.perform(get("/admin/users")), 401, "unauthorized");
	}

	// == Coverage ==

}
