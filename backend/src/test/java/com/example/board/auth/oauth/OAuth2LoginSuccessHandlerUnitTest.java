// ---
// title: OAuth2LoginSuccessHandlerUnitTest
// description: OAuth 콜백 성공 핸들러의 로그인 모드(사용자 정보 없음·정지·UNIQUE 경쟁 재조회·성공)와 연결 모드(플래그 무효·제한 세션·계정 없음·정지·이미 쓰는 identity·성공), 처리 중 예외의 server_error 리다이렉트를 목으로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 연결 규칙(decision-8, TASK-4 규칙 B2, TASK-7 규칙 B4 제한 세션의 연결 금지)과 콜백 실패의 프론트 리다이렉트(TASK-25 AC 1)는 가짜 OAuth 제공자 서버를 쓰는
//   통합 테스트(OAuth2LoginTest·IdentityLinkTest)로만 덮였다. 제공자 없이 각 분기의 리다이렉트 URL 을 고정한다.
// [동작] 준비: 가짜 매퍼(google), IdentityResolver·SessionLogin·UserRepository 목, 실제 OAuth2Redirects(http://board.test), 고정 Clock,
//   MockHttpSession 에 LinkIntent·세션 사용자 → 실행: onAuthenticationSuccess → 단언: 리다이렉트 URL, 세션 로그인·연결 호출, LinkIntent 소비.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 실제 토큰 교환·id_token 검증·state 확인은 스프링 필터 몫이라 보지 않는다(통합 OAuth2LoginTest·OAuth2CallbackFailureTest).
// TASK-72: OAuth2LoginSuccessHandler 분기 단위 테스트(로그인·연결 모드, 실패 리다이렉트)
package com.example.board.auth.oauth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.core.authority.AuthorityUtils;
import org.springframework.security.core.context.SecurityContextImpl;
import org.springframework.security.oauth2.client.authentication.OAuth2AuthenticationToken;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.core.user.DefaultOAuth2User;
import org.springframework.security.oauth2.core.user.OAuth2User;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.AuthUser;
import com.example.board.auth.AuthUserAuthentication;
import com.example.board.auth.SessionLogin;
import com.example.board.auth.identity.IdentityInUseException;
import com.example.board.auth.identity.IdentityResolver;
import com.example.board.user.AuthProvider;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#1 OAuth2LoginSuccessHandler 분기 단위 테스트. */
class OAuth2LoginSuccessHandlerUnitTest {

	static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	static final String BASE = "http://board.test";

	/** google 등록 매퍼: sub 속성이 "boom" 이면 매핑 실패. */
	static final class FakeGoogleMapper implements OAuth2UserInfoMapper {

		@Override
		public AuthProvider provider() {
			return AuthProvider.GOOGLE;
		}

		@Override
		public ClientRegistration.Builder registration() {
			throw new UnsupportedOperationException();
		}

		@Override
		public OAuth2UserInfo map(OAuth2User user) {
			String sub = user.getAttribute("sub");
			if ("boom".equals(sub)) {
				throw new IllegalArgumentException("bad attributes");
			}
			return new OAuth2UserInfo(AuthProvider.GOOGLE, sub, "kim@ex.com", true, "Kim");
		}

	}

	IdentityResolver resolver;

	SessionLogin sessionLogin;

	UserRepository users;

	OAuth2LoginSuccessHandler handler;

	MockHttpServletRequest request;

	MockHttpServletResponse response;

	MockHttpSession session;

	User alice;

	@BeforeEach
	void setUp() {
		resolver = mock(IdentityResolver.class);
		sessionLogin = mock(SessionLogin.class);
		users = mock(UserRepository.class);
		handler = new OAuth2LoginSuccessHandler(List.of(new FakeGoogleMapper()), resolver, sessionLogin,
				new OAuth2Redirects(new PublicUrls(BASE), new OAuth2Properties(null, null, null, null)), users,
				Clock.fixed(NOW, ZoneOffset.UTC));
		request = new MockHttpServletRequest("GET", "/login/oauth2/code/google");
		response = new MockHttpServletResponse();
		session = new MockHttpSession();
		request.setSession(session);
		alice = User.create("alice");
		ReflectionTestUtils.setField(alice, "id", 1L);
	}

	static OAuth2AuthenticationToken token(String registrationId, String sub) {
		DefaultOAuth2User user = new DefaultOAuth2User(AuthorityUtils.createAuthorityList("OAUTH2_USER"),
				Map.of("sub", sub), "sub");
		return new OAuth2AuthenticationToken(user, user.getAuthorities(), registrationId);
	}

	void sessionUser(AuthUser user) {
		session.setAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY,
				new SecurityContextImpl(AuthUserAuthentication.of(user)));
	}

	void intent(long userId, String registrationId, Instant expiresAt) {
		LinkIntent.start(request, new LinkIntent(userId, registrationId, expiresAt));
	}

	String succeed(OAuth2AuthenticationToken token) throws Exception {
		handler.onAuthenticationSuccess(request, response, token);
		return response.getRedirectedUrl();
	}

	@Test
	@DisplayName("TASK-72#1 로그인 성공: 찾은 계정으로 세션 로그인, 로그인 콜백 ?status=ok")
	void loginSuccess() throws Exception {
		when(resolver.resolveForLogin(any())).thenReturn(alice);

		assertThat(succeed(token("google", "g-1"))).isEqualTo(BASE + "/auth/callback/?status=ok");
		verify(sessionLogin).login(alice, request, response);
	}

	@Test
	@DisplayName("TASK-72#1 로그인: 정지 계정은 세션을 만들지 않고 ?error=suspended")
	void loginSuspended() throws Exception {
		alice.suspend();
		when(resolver.resolveForLogin(any())).thenReturn(alice);

		assertThat(succeed(token("google", "g-1"))).isEqualTo(BASE + "/auth/callback/?error=suspended");
		verify(sessionLogin, never()).login(any(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 로그인: 매퍼가 없는 등록·매핑 실패는 ?error=invalid_user_info")
	void loginInvalidUserInfo() throws Exception {
		assertThat(succeed(token("unknown", "x"))).isEqualTo(BASE + "/auth/callback/?error=invalid_user_info");
		response = new MockHttpServletResponse();
		assertThat(succeed(token("google", "boom"))).isEqualTo(BASE + "/auth/callback/?error=invalid_user_info");
		verify(resolver, never()).resolveForLogin(any());
	}

	@Test
	@DisplayName("TASK-72#1 로그인: UNIQUE 경쟁에서 지면 한 번 더 찾아 로그인한다")
	void loginRetriesUniqueRace() throws Exception {
		when(resolver.resolveForLogin(any())).thenThrow(new DataIntegrityViolationException("uk")).thenReturn(alice);

		assertThat(succeed(token("google", "g-1"))).endsWith("?status=ok");
		verify(resolver, times(2)).resolveForLogin(any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#1 로그인 처리 중 예외는 500 이 아니라 ?error=server_error, 이번 요청의 세션 로그인을 걷어 낸다")
	void loginExceptionRedirectsServerError() throws Exception {
		when(resolver.resolveForLogin(any())).thenReturn(alice);
		doThrow(new IllegalStateException("db")).when(sessionLogin).login(any(), any(), any());

		assertThat(succeed(token("google", "g-1"))).isEqualTo(BASE + "/auth/callback/?error=server_error");
		verify(sessionLogin).discardLogin(request);
	}

	@Test
	@DisplayName("TASK-72#1 연결 성공: 플래그를 소비하고 현재 사용자에게 붙여 계정 화면 ?linked=google")
	void linkSuccess() throws Exception {
		sessionUser(new AuthUser(1L, Role.USER, UserStatus.ACTIVE));
		intent(1L, "google", NOW.plusSeconds(60));
		when(users.findStatusById(1L)).thenReturn(Optional.of(UserStatus.ACTIVE));

		assertThat(succeed(token("google", "g-9"))).isEqualTo(BASE + "/account/?linked=google");
		verify(resolver).link(eq(1L), eq(new OAuth2UserInfo(AuthProvider.GOOGLE, "g-9", "kim@ex.com", true, "Kim")));
		assertThat(session.getAttribute(LinkIntent.SESSION_ATTRIBUTE)).isNull();
		verify(sessionLogin, never()).login(any(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 연결: 만료(지금과 같은 시각)·다른 사용자·다른 제공자·세션 사용자 없음이면 ?error=link_expired")
	void linkIntentInvalid() throws Exception {
		sessionUser(new AuthUser(1L, Role.USER, UserStatus.ACTIVE));
		intent(1L, "google", NOW);
		assertThat(succeed(token("google", "g-9"))).isEqualTo(BASE + "/account/?error=link_expired");

		response = new MockHttpServletResponse();
		intent(2L, "google", NOW.plusSeconds(60));
		assertThat(succeed(token("google", "g-9"))).endsWith("?error=link_expired");

		response = new MockHttpServletResponse();
		intent(1L, "github", NOW.plusSeconds(60));
		assertThat(succeed(token("google", "g-9"))).endsWith("?error=link_expired");

		response = new MockHttpServletResponse();
		session.removeAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY);
		intent(1L, "google", NOW.plusSeconds(60));
		assertThat(succeed(token("google", "g-9"))).endsWith("?error=link_expired");
		verify(resolver, never()).link(any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B4 연결: 제한 세션은 ?error=step_up_required")
	void linkFromStepUpSession() throws Exception {
		sessionUser(new AuthUser(1L, Role.USER, UserStatus.ACTIVE, true));
		intent(1L, "google", NOW.plusSeconds(60));

		assertThat(succeed(token("google", "g-9"))).isEqualTo(BASE + "/account/?error=step_up_required");
		verify(resolver, never()).link(any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 연결: DB 최신 상태가 없으면 link_expired, 정지면 suspended, 사용자 정보가 없으면 invalid_user_info")
	void linkStatusAndUserInfoChecks() throws Exception {
		sessionUser(new AuthUser(1L, Role.USER, UserStatus.ACTIVE));

		intent(1L, "google", NOW.plusSeconds(60));
		when(users.findStatusById(1L)).thenReturn(Optional.empty());
		assertThat(succeed(token("google", "g-9"))).endsWith("?error=link_expired");

		response = new MockHttpServletResponse();
		intent(1L, "google", NOW.plusSeconds(60));
		when(users.findStatusById(1L)).thenReturn(Optional.of(UserStatus.SUSPENDED));
		assertThat(succeed(token("google", "g-9"))).endsWith("/account/?error=suspended");

		response = new MockHttpServletResponse();
		intent(1L, "google", NOW.plusSeconds(60));
		when(users.findStatusById(1L)).thenReturn(Optional.of(UserStatus.ACTIVE));
		assertThat(succeed(token("google", "boom"))).endsWith("/account/?error=invalid_user_info");
		verify(resolver, never()).link(any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4#B2 연결: 다른 계정의 identity(예외·UNIQUE 위반 모두)는 ?error=identity_in_use")
	void linkIdentityInUse() throws Exception {
		sessionUser(new AuthUser(1L, Role.USER, UserStatus.ACTIVE));
		when(users.findStatusById(1L)).thenReturn(Optional.of(UserStatus.ACTIVE));
		when(resolver.link(eq(1L), any())).thenThrow(new IdentityInUseException())
			.thenThrow(new DataIntegrityViolationException("uk"));

		intent(1L, "google", NOW.plusSeconds(60));
		assertThat(succeed(token("google", "g-9"))).isEqualTo(BASE + "/account/?error=identity_in_use");
		response = new MockHttpServletResponse();
		intent(1L, "google", NOW.plusSeconds(60));
		assertThat(succeed(token("google", "g-9"))).endsWith("?error=identity_in_use");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#1 연결 처리 중 예외는 계정 화면 ?error=server_error")
	void linkExceptionRedirectsToAccount() throws Exception {
		sessionUser(new AuthUser(1L, Role.USER, UserStatus.ACTIVE));
		intent(1L, "google", NOW.plusSeconds(60));
		when(users.findStatusById(1L)).thenThrow(new IllegalStateException("db"));

		assertThat(succeed(token("google", "g-9"))).isEqualTo(BASE + "/account/?error=server_error");
	}

	// == Coverage ==

}
