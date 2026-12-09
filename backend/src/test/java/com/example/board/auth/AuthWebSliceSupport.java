// ---
// title: AuthWebSliceSupport
// description: 인증 컨트롤러 @WebMvcTest 슬라이스들이 같이 쓰는 바탕 — 실제 SecurityConfig 체인(CSRF·Bearer·정지·step-up 필터)과 SessionLogin, 고정 시계의 실제 JwtTokenService, 저장소·서비스 목, 세션·Bearer 요청 도우미
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 2. 컨트롤러 슬라이스가 CSRF·Bearer·정지·step-up 을 보여 주려면 실제 SecurityConfig 체인이 있어야 한다. 그 체인은 OAuth 로그인 설정·JWT
//   서비스·저장소를 요구하므로, 슬라이스마다 따로 꾸리면 컨텍스트가 여럿 뜨고(캐시 불가) 설정이 어긋난다. 목 집합을 한곳에 두어 한 컨텍스트를 같이 쓴다.
// [동작] SliceConfig: SecurityConfig·SessionLogin 을 그대로 들이고, Clock(고정 NOW)·JwtTokenService(실제)·OAuth2LoginCustomizer(등록 0개의 실제 구성)를
//   빈으로 둔다. 하위 클래스는 같은 @WebMvcTest(controllers 목록)·@Import 를 달아 컨텍스트 캐시 키가 같다. 기본 스텁: 모든 사용자 ACTIVE·USER, IP 고정.
//   도우미: xsrf() — XSRF-TOKEN 쿠키와 같은 값의 X-XSRF-TOKEN 헤더(실제 쿠키 저장소의 더블 서브밋), bearer(AuthUser) — 실제 서명 access 토큰, session(AuthUser) — SecurityContext 를 담은 MockHttpSession.
// [확인] 같은 패키지의 *WebMvcTest 슬라이스가 쓴다 — 그것들이 통과하면 바탕도 맞다(gradle test -PtestLayer=slice).
// [한계] Spring Session JDBC·실제 OAuth 제공자·DB 는 없다(MockHttpSession, 목 저장소). 필터 등록 순서 중 Spring Session 필터와의 관계는 통합 테스트가 본다.
// TASK-72: 인증 컨트롤러 슬라이스 공용 바탕(보안 체인 구성·목·요청 도우미, 테스트 메서드 없음)
package com.example.board.auth;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Arrays;
import java.util.List;
import java.util.Optional;
import java.util.function.Supplier;

import jakarta.servlet.http.Cookie;

import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.core.context.SecurityContextImpl;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import com.example.board.auth.identity.IdentityService;
import com.example.board.auth.jwt.JwtProperties;
import com.example.board.auth.jwt.JwtTokenService;
import com.example.board.auth.local.LocalAccountService;
import com.example.board.auth.oauth.OAuth2ClientRegistrations;
import com.example.board.auth.oauth.OAuth2HttpClients;
import com.example.board.auth.oauth.OAuth2HttpProperties;
import com.example.board.auth.oauth.OAuth2LoginCustomizer;
import com.example.board.auth.oauth.OAuth2LoginFailureHandler;
import com.example.board.auth.oauth.OAuth2LoginSuccessHandler;
import com.example.board.auth.oauth.OAuth2Properties;
import com.example.board.auth.oauth.OAuth2Redirects;
import com.example.board.auth.oauth.PublicUrls;
import com.example.board.auth.identity.IdentityResolver;
import com.example.board.auth.phone.PhoneIdentityService;
import com.example.board.auth.phone.PhoneOtpService;
import com.example.board.auth.token.TokenService;
import com.example.board.security.ClientIpResolver;
import com.example.board.security.SecurityConfig;
import com.example.board.user.Role;
import com.example.board.user.UserIdentityRepository;
import com.example.board.user.UserRepository;
import com.example.board.user.UserRepository.RoleAndStatus;
import com.example.board.user.UserStatus;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 인증 컨트롤러 슬라이스의 공용 목·도우미. 하위 클래스가 @WebMvcTest 와 @Import(SliceConfig) 를 단다. */
abstract class AuthWebSliceSupport {

	static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	static final String IP = "203.0.113.50";

	static final String XSRF = "slice-xsrf-token";

	/** 실제 SecurityConfig 체인을 세우는 데 필요한 것만. 등록된 OAuth 제공자는 없다. */
	@TestConfiguration(proxyBeanMethods = false)
	@Import({ SecurityConfig.class, SessionLogin.class })
	static class SliceConfig {

		@Bean
		Clock clock() {
			return Clock.fixed(NOW, ZoneOffset.UTC);
		}

		@Bean
		JwtTokenService jwtTokenService(JwtProperties properties, Clock clock) {
			return new JwtTokenService(properties, clock);
		}

		@Bean
		OAuth2ClientRegistrations clientRegistrationRepository() {
			return OAuth2ClientRegistrations.from(new OAuth2Properties(null, null, null, null), List.of(),
					new PublicUrls("http://board.test"));
		}

		@Bean
		OAuth2Properties oauth2Properties() {
			return new OAuth2Properties(null, null, null, null);
		}

		@Bean
		PublicUrls publicUrls() {
			return new PublicUrls("http://board.test");
		}

		@Bean
		OAuth2LoginCustomizer oauth2LoginCustomizer(OAuth2ClientRegistrations registrations, PublicUrls urls,
				OAuth2Properties properties, IdentityResolver resolver, SessionLogin sessionLogin, UserRepository users,
				Clock clock) {
			OAuth2Redirects redirects = new OAuth2Redirects(urls, properties);
			return new OAuth2LoginCustomizer(registrations,
					new OAuth2LoginSuccessHandler(List.of(), resolver, sessionLogin, redirects, users, clock),
					new OAuth2LoginFailureHandler(redirects), new OAuth2HttpClients(new OAuth2HttpProperties(null, null)));
		}

	}

	@Autowired
	MockMvc mvc;

	@Autowired
	JwtTokenService jwt;

	@MockitoBean
	UserRepository users;

	@MockitoBean
	UserIdentityRepository identities;

	@MockitoBean
	UserSessions userSessions;

	@MockitoBean
	LocalAccountService localAccounts;

	@MockitoBean
	TokenService tokens;

	@MockitoBean
	AuthRateLimits rateLimits;

	@MockitoBean
	ClientIpResolver clientIps;

	@MockitoBean
	PhoneOtpService otp;

	@MockitoBean
	PhoneIdentityService phoneIdentities;

	@MockitoBean
	IdentityService identityService;

	@MockitoBean
	IdentityResolver identityResolver;

	@BeforeEach
	void defaultStubs() {
		when(users.findRoleAndStatusById(anyLong()))
			.thenReturn(Optional.of(new RoleAndStatus(Role.USER, UserStatus.ACTIVE)));
		when(users.findStatusById(anyLong())).thenReturn(Optional.of(UserStatus.ACTIVE));
		when(clientIps.resolve(any())).thenReturn(IP);
		when(rateLimits.login(any(), any(), any())).thenAnswer(inv -> ((Supplier<?>) inv.getArgument(2)).get());
		when(rateLimits.stepUp(any(), any())).thenAnswer(inv -> ((Supplier<?>) inv.getArgument(1)).get());
	}

	/**
	 * 실제 CookieCsrfTokenRepository 를 지나는 더블 서브밋(XSRF-TOKEN 쿠키 = X-XSRF-TOKEN 헤더). spring-security-test 의 csrf() 는
	 * 체인의 저장소를 세션 저장소(X-CSRF-TOKEN)로 바꿔 끼워 캐시된 컨텍스트에 남으므로 쓰지 않는다.
	 */
	static RequestPostProcessor xsrf() {
		return request -> {
			Cookie[] old = request.getCookies();
			Cookie[] cookies = old == null ? new Cookie[1] : Arrays.copyOf(old, old.length + 1);
			cookies[cookies.length - 1] = new Cookie("XSRF-TOKEN", XSRF);
			request.setCookies(cookies);
			request.addHeader("X-XSRF-TOKEN", XSRF);
			return request;
		};
	}

	/** 실제 서명한 access 토큰을 Authorization 헤더로. */
	RequestPostProcessor bearer(AuthUser user) {
		String token = jwt.issueAccessToken(user);
		return request -> {
			request.addHeader("Authorization", "Bearer " + token);
			return request;
		};
	}

	/** SecurityContext 를 담은 세션(세션 로그인한 브라우저). */
	static MockHttpSession session(AuthUser user) {
		MockHttpSession session = new MockHttpSession();
		session.setAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY,
				new SecurityContextImpl(AuthUserAuthentication.of(user)));
		return session;
	}

}
