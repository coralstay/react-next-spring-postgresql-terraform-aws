// ---
// title: SecurityFiltersUnitTest
// description: 보안 필터(CurrentUserFilter 최신 역할·상태, SuspendedUserWriteFilter 정지 쓰기 차단, StepUpRequiredWriteFilter 제한 쓰기 차단, CorruptSessionFilter)와 OwnershipChecker·BearerRequests·LenientBearerTokenResolver·JsonSecurityErrorHandler·ProductionMode 분기를 스프링 없이 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 정지 규칙(TASK-2 규칙 B3, TASK-24 AC 2·4)과 재활용 번호 보호(TASK-7 규칙 B4), 소유권(TASK-2 규칙 B4)은 SecurityMatrixTest·RoleFreshnessTest
//   (통합, 전체 기동)로만 덮였다. 필터 하나의 분기를 바꿀 때 전체 기동 없이 원인 위치를 알 수 있게 한다.
// [동작] 준비: SecurityContextHolder 에 AuthUserAuthentication 을 넣고, MockHttpServletRequest·MockFilterChain, UserRepository·JwtTokenService 목 →
//   실행: 필터 doFilter·checker 메서드 → 단언: 던진 예외 종류, 체인 진행 여부, 바뀐 principal, JSON 본문·상태·헤더.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.security.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 필터 순서와 SecurityConfig 의 예외 경로 매처(로그인 계열·로그아웃)는 AuthControllerWebMvcTest(실제 체인 슬라이스)와 통합 매트릭스가 본다.
// TASK-72: 보안 필터·인가 도우미 분기 단위 테스트(정지·step-up·소유권·Bearer 판정·JSON 오류)
package com.example.board.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.core.convert.ConversionFailedException;
import org.springframework.core.convert.TypeDescriptor;
import org.springframework.mock.env.MockEnvironment;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.TestingAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.web.csrf.InvalidCsrfTokenException;
import org.springframework.security.web.csrf.DefaultCsrfToken;
import org.springframework.security.authentication.InsufficientAuthenticationException;

import com.example.board.auth.AuthUser;
import com.example.board.auth.AuthUserAuthentication;
import com.example.board.auth.jwt.JwtTokenService;
import com.example.board.user.Role;
import com.example.board.user.UserRepository;
import com.example.board.user.UserRepository.RoleAndStatus;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#1 보안 필터·도우미 단위 테스트. */
class SecurityFiltersUnitTest {

	static final AuthUser ACTIVE = new AuthUser(1L, Role.USER, UserStatus.ACTIVE);

	static final AuthUser SUSPENDED = new AuthUser(1L, Role.USER, UserStatus.SUSPENDED);

	static final AuthUser STEP_UP = new AuthUser(1L, Role.USER, UserStatus.ACTIVE, true);

	static final AuthUser ADMIN = new AuthUser(9L, Role.ADMIN, UserStatus.ACTIVE);

	@AfterEach
	void clear() {
		SecurityContextHolder.clearContext();
	}

	static void signIn(AuthUser user) {
		SecurityContextHolder.getContext().setAuthentication(AuthUserAuthentication.of(user));
	}

	static MockHttpServletRequest request(String method, String uri) {
		return new MockHttpServletRequest(method, uri);
	}

	static boolean passes(jakarta.servlet.Filter filter, MockHttpServletRequest request) throws Exception {
		MockFilterChain chain = new MockFilterChain();
		filter.doFilter(request, new MockHttpServletResponse(), chain);
		return chain.getRequest() != null;
	}

	@Test
	@DisplayName("TASK-72#1 TASK-24#2 CurrentUserFilter: principal 을 DB 최신 역할·상태로 바꾸고 stepUpRequired 는 유지한다")
	void currentUserFilterRefreshesPrincipal() throws Exception {
		UserRepository users = mock(UserRepository.class);
		when(users.findRoleAndStatusById(1L)).thenReturn(Optional.of(new RoleAndStatus(Role.ADMIN, UserStatus.SUSPENDED)));
		signIn(STEP_UP);

		assertThat(passes(new CurrentUserFilter(users), request("GET", "/posts"))).isTrue();

		assertThat(SecurityContextHolder.getContext().getAuthentication().getPrincipal())
			.isEqualTo(new AuthUser(1L, Role.ADMIN, UserStatus.SUSPENDED, true));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-24#2 CurrentUserFilter: 계정이 지워졌으면 컨텍스트를 비운다(익명), 익명·다른 principal 은 그대로")
	void currentUserFilterClearsDeletedAccount() throws Exception {
		UserRepository users = mock(UserRepository.class);
		when(users.findRoleAndStatusById(1L)).thenReturn(Optional.empty());
		signIn(ACTIVE);
		passes(new CurrentUserFilter(users), request("GET", "/posts"));
		assertThat(SecurityContextHolder.getContext().getAuthentication()).isNull();

		Authentication other = new TestingAuthenticationToken("someone", null, "ROLE_USER");
		SecurityContextHolder.getContext().setAuthentication(other);
		passes(new CurrentUserFilter(users), request("GET", "/posts"));
		assertThat(SecurityContextHolder.getContext().getAuthentication()).isSameAs(other);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-2#B3 정지 필터: 정지 계정의 쓰기(POST·PUT·PATCH·DELETE)는 403 suspended 예외, 읽기·예외 경로·ACTIVE 는 통과")
	void suspendedWriteFilter() throws Exception {
		SuspendedUserWriteFilter filter = new SuspendedUserWriteFilter(List.of(SecurityConfig.LOGOUT));
		signIn(SUSPENDED);
		for (String method : List.of("POST", "PUT", "PATCH", "DELETE")) {
			assertThatThrownBy(() -> passes(filter, request(method, "/posts/1")))
				.isInstanceOf(SuspendedUserException.class);
		}
		assertThat(passes(filter, request("GET", "/posts/1"))).isTrue();
		assertThat(passes(filter, request("POST", "/auth/logout"))).isTrue();

		signIn(ACTIVE);
		assertThat(passes(filter, request("POST", "/posts"))).isTrue();
		SecurityContextHolder.clearContext();
		assertThat(passes(filter, request("POST", "/posts"))).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B4 step-up 필터: 제한 세션의 쓰기는 403 step_up_required 예외, 읽기·예외 경로·제한 없는 세션은 통과")
	void stepUpWriteFilter() throws Exception {
		StepUpRequiredWriteFilter filter = new StepUpRequiredWriteFilter(SecurityConfig.STEP_UP_EXEMPT);
		signIn(STEP_UP);
		assertThatThrownBy(() -> passes(filter, request("DELETE", "/posts/1")))
			.isInstanceOf(StepUpRequiredException.class);
		assertThat(passes(filter, request("GET", "/posts/1"))).isTrue();
		assertThat(passes(filter, request("POST", "/auth/step-up/local"))).isTrue();
		assertThat(passes(filter, request("POST", "/auth/logout"))).isTrue();
		assertThat(passes(filter, request("POST", "/auth/login"))).isTrue();

		signIn(ACTIVE);
		assertThat(passes(filter, request("DELETE", "/posts/1"))).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-24#4 정지 예외 경로: 휴대폰 검증의 연결 모드(link=true·1·빈 값)는 예외가 아니고 link=false·없음만 예외다")
	void suspendedExemptPhoneVerifyLinkMode() {
		RequestMatcherCheck check = request -> SecurityConfig.SUSPENDED_EXEMPT.stream().anyMatch(m -> m.matches(request));
		assertThat(check.matches(verify(null))).isTrue();
		assertThat(check.matches(verify(" FALSE "))).isTrue();
		assertThat(check.matches(verify("true"))).isFalse();
		assertThat(check.matches(verify("1"))).isFalse();
		assertThat(check.matches(verify(""))).isFalse();
	}

	interface RequestMatcherCheck {

		boolean matches(MockHttpServletRequest request);

	}

	static MockHttpServletRequest verify(String link) {
		MockHttpServletRequest request = request("POST", "/auth/phone/verify");
		if (link != null) {
			request.addParameter("link", link);
		}
		return request;
	}

	@Test
	@DisplayName("TASK-72#1 TASK-3#3 CSRF 면제: refresh, login?token=jwt, verify?token=jwt(연결 모드 아님)만 — 쿼리 없는 세션 로그인은 검사")
	void csrfExemptRules() {
		var exempt = SecurityConfig.csrfExempt();
		MockHttpServletRequest jwtLogin = request("POST", "/auth/login");
		jwtLogin.setQueryString("token=jwt");
		MockHttpServletRequest sessionLogin = request("POST", "/auth/login");
		MockHttpServletRequest bodyParam = request("POST", "/auth/login");
		bodyParam.addParameter("token", "jwt");
		MockHttpServletRequest verifyJwt = request("POST", "/auth/phone/verify");
		verifyJwt.setQueryString("token=jwt");
		MockHttpServletRequest verifyJwtLink = request("POST", "/auth/phone/verify");
		verifyJwtLink.setQueryString("token=jwt&link=true");
		verifyJwtLink.addParameter("link", "true");

		assertThat(exempt.matches(request("POST", "/auth/token/refresh"))).isTrue();
		assertThat(exempt.matches(jwtLogin)).isTrue();
		assertThat(exempt.matches(sessionLogin)).isFalse();
		assertThat(exempt.matches(bodyParam)).isFalse();
		assertThat(exempt.matches(verifyJwt)).isTrue();
		assertThat(exempt.matches(verifyJwtLink)).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-2#B4 소유권: 본인·ADMIN 은 수정 가능, 남·익명·소유자 없음(ADMIN 제외)은 불가, isOwner 는 ADMIN 도 남의 것은 거짓")
	void ownershipChecker() {
		OwnershipChecker checker = new OwnershipChecker();
		Authentication me = AuthUserAuthentication.of(ACTIVE);
		Authentication admin = AuthUserAuthentication.of(ADMIN);
		Authentication unauthenticated = new TestingAuthenticationToken(ACTIVE, null);
		unauthenticated.setAuthenticated(false);

		assertThat(checker.canModify(me, 1L)).isTrue();
		assertThat(checker.canModify(me, 2L)).isFalse();
		assertThat(checker.canModify(me, (Long) null)).isFalse();
		assertThat(checker.canModify(admin, 2L)).isTrue();
		assertThat(checker.canModify(admin, (Long) null)).isTrue();
		assertThat(checker.canModify(null, 1L)).isFalse();
		assertThat(checker.canModify(unauthenticated, 1L)).isFalse();
		assertThat(checker.canModify(new TestingAuthenticationToken("str", null, "ROLE_USER"), 1L)).isFalse();
		assertThat(checker.canModify(me, (OwnedResource) () -> 1L)).isTrue();
		assertThat(checker.canModify(me, (OwnedResource) null)).isFalse();
		assertThat(checker.isOwner(me, 1L)).isTrue();
		assertThat(checker.isOwner(admin, 1L)).isFalse();
		assertThat(checker.isOwner(me, null)).isFalse();
		assertThat(checker.isOwner(null, 1L)).isFalse();
	}

	@ParameterizedTest(name = "TASK-72#1 Bearer 판정 [{0}] → {1}")
	@CsvSource(delimiter = '|', nullValues = "NULL", value = { "Bearer abc|true", "bearer abc|true", "BEARER\tx|true",
			"Bearer|true", "Bearerx abc|false", "Basic abc|false", "NULL|false", "Bear|false" })
	@DisplayName("TASK-72#1 Bearer 경로 판정: 스킴 이름(대소문자 무시) 뒤가 끝이거나 공백일 때만")
	void bearerRequests(String header, boolean expected) {
		MockHttpServletRequest request = request("GET", "/x");
		if (header != null) {
			request.addHeader("Authorization", header);
		}
		assertThat(BearerRequests.isBearer(request)).isEqualTo(expected);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-24#1 만료만 된 Bearer 는 허용 경로에서만 없는 것으로 본다, 다른 경로·위조 토큰은 그대로")
	void lenientBearerResolver() {
		JwtTokenService tokens = mock(JwtTokenService.class);
		Jwt expired = Jwt.withTokenValue("expired").header("alg", "HS256").claim("sub", "1").build();
		when(tokens.expiredOnly(anyString())).thenReturn(Optional.empty());
		when(tokens.expiredOnly("expired")).thenReturn(Optional.of(expired));
		LenientBearerTokenResolver resolver = new LenientBearerTokenResolver(SecurityConfig.IGNORE_EXPIRED_BEARER,
				tokens);

		MockHttpServletRequest refresh = request("POST", "/auth/token/refresh");
		refresh.addHeader("Authorization", "Bearer expired");
		MockHttpServletRequest protectedWrite = request("POST", "/posts");
		protectedWrite.addHeader("Authorization", "Bearer expired");
		MockHttpServletRequest forged = request("POST", "/auth/token/refresh");
		forged.addHeader("Authorization", "Bearer forged");

		assertThat(resolver.resolve(refresh)).isNull();
		assertThat(resolver.resolve(protectedWrite)).isEqualTo("expired");
		assertThat(resolver.resolve(forged)).isEqualTo("forged");
		assertThat(resolver.resolve(request("GET", "/posts"))).isNull();
	}

	@Test
	@DisplayName("TASK-72#1 JSON 오류: CSRF·step-up·정지·그 밖의 거부는 403 과 각 코드, 401 은 unauthorized + WWW-Authenticate")
	void jsonSecurityErrors() throws Exception {
		JsonSecurityErrorHandler handler = new JsonSecurityErrorHandler();
		record Case(AccessDeniedException ex, String code) {
		}
		for (Case c : List.of(
				new Case(new InvalidCsrfTokenException(new DefaultCsrfToken("h", "p", "a"), "b"), "csrf"),
				new Case(new StepUpRequiredException(), StepUpRequiredException.CODE),
				new Case(new SuspendedUserException(), "suspended"), new Case(new AccessDeniedException("x"), "forbidden"))) {
			MockHttpServletResponse response = new MockHttpServletResponse();
			handler.handle(request("POST", "/x"), response, c.ex());
			assertThat(response.getStatus()).isEqualTo(403);
			assertThat(response.getContentType()).startsWith("application/json");
			assertThat(response.getContentAsString()).contains("\"status\":403", "\"error\":\"" + c.code() + "\"");
		}

		MockHttpServletResponse unauthorized = new MockHttpServletResponse();
		handler.commence(request("GET", "/me"), unauthorized, new InsufficientAuthenticationException("x"));
		assertThat(unauthorized.getStatus()).isEqualTo(401);
		assertThat(unauthorized.getHeader("WWW-Authenticate")).startsWith("Bearer");
		assertThat(unauthorized.getContentAsString()).contains("\"error\":\"unauthorized\"");
	}

	@Test
	@DisplayName("TASK-72#1 JSON 오류: 이미 커밋된 응답에는 쓰지 않는다")
	void jsonSecurityErrorCommittedResponse() throws Exception {
		MockHttpServletResponse response = new MockHttpServletResponse();
		response.setStatus(200);
		response.getWriter().write("partial");
		response.flushBuffer();

		new JsonSecurityErrorHandler().handle(request("POST", "/x"), response, new AccessDeniedException("x"));

		assertThat(response.getStatus()).isEqualTo(200);
		assertThat(response.getContentAsString()).isEqualTo("partial");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-24#5 깨진 세션 필터: 역직렬화에 실패하는 속성이 있으면 세션을 무효화하고 요청은 계속, Bearer 는 세션을 보지 않는다")
	void corruptSessionFilter() throws Exception {
		MockHttpSession broken = new MockHttpSession() {
			@Override
			public Object getAttribute(String name) {
				if ("bad".equals(name)) {
					throw new ConversionFailedException(TypeDescriptor.valueOf(byte[].class),
							TypeDescriptor.valueOf(Object.class), null, new IllegalStateException("class changed"));
				}
				return super.getAttribute(name);
			}
		};
		broken.setAttribute("ok", "v");
		broken.setAttribute("bad", "v");
		MockHttpServletRequest sessionRequest = request("GET", "/posts");
		sessionRequest.setSession(broken);
		assertThat(passes(new CorruptSessionFilter(), sessionRequest)).isTrue();
		assertThat(broken.isInvalid()).isTrue();

		MockHttpSession untouched = new MockHttpSession() {
			@Override
			public Object getAttribute(String name) {
				throw new ConversionFailedException(TypeDescriptor.valueOf(byte[].class),
						TypeDescriptor.valueOf(Object.class), null, new IllegalStateException("x"));
			}
		};
		untouched.setAttribute("bad", "v");
		MockHttpServletRequest bearer = request("GET", "/posts");
		bearer.addHeader("Authorization", "Bearer t");
		bearer.setSession(untouched);
		assertThat(passes(new CorruptSessionFilter(), bearer)).isTrue();
		assertThat(untouched.isInvalid()).isFalse();

		MockHttpSession healthy = new MockHttpSession();
		healthy.setAttribute("ok", "v");
		MockHttpServletRequest healthyRequest = request("GET", "/posts");
		healthyRequest.setSession(healthy);
		passes(new CorruptSessionFilter(), healthyRequest);
		assertThat(healthy.isInvalid()).isFalse();
	}

	@ParameterizedTest(name = "TASK-72#1 운영 모드 [{0}] [{1}] → {2}")
	@CsvSource(delimiter = '|', nullValues = "NULL", value = { "NULL|https://board.example|true",
			"auto|http://localhost:3000|false", "' AUTO '|HTTPS://x|true", "''|https://x|true", "true|http://x|true",
			"false|https://x|false" })
	@DisplayName("TASK-72#1 운영 모드 판정: auto 는 공개 주소가 https 인지, true·false 는 강제")
	void productionMode(String mode, String baseUrl, boolean expected) {
		MockEnvironment env = new MockEnvironment().withProperty("app.public-base-url", baseUrl);
		if (mode != null) {
			env.setProperty(ProductionMode.PROPERTY, mode);
		}
		assertThat(ProductionMode.isProduction(env)).isEqualTo(expected);
		assertThat(ProductionMode.describe(env)).contains(baseUrl);
	}

	@Test
	@DisplayName("TASK-72#1 운영 모드 판정: 알 수 없는 값은 기동 실패(IllegalArgumentException)")
	void productionModeRejectsUnknown() {
		MockEnvironment env = new MockEnvironment().withProperty(ProductionMode.PROPERTY, "maybe");
		assertThatThrownBy(() -> ProductionMode.isProduction(env)).isInstanceOf(IllegalArgumentException.class);
	}

	// == Coverage ==

}
