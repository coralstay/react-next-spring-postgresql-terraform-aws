// ---
// title: SecuritySliceConfiguration
// description: 모든 컨트롤러 @WebMvcTest 슬라이스가 들이는 공용 보안 설정 — 운영 SecurityConfig(필터 체인·PUBLIC_GETS·/admin/**·CSRF 쿠키·Bearer·정지/step-up 필터·메서드 보안)를 그대로 올리고, 그 체인이 요구하는 JWT·OAuth 로그인 구성만 고정 시계·등록 0개로 채운다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
// [왜] 게시판·첨부·관리자 슬라이스가 운영 체인을 베낀 최소 체인을 써서 CurrentUserFilter·정지/step-up 쓰기 필터·Bearer·쿠키 설정·실제 PUBLIC_GETS·/admin/** 규칙이
//   빠졌다(독립 리뷰 MEDIUM). 운영 규칙이 바뀌어도 슬라이스가 모르고, 정지 사용자의 글쓰기가 슬라이스에선 201·운영에선 403 이었다. 운영 설정을 그대로 들여 어긋남을 없앤다.
// [동작] @Import(SecurityConfig·SessionLogin·OwnershipChecker) + 빈: 고정 Clock, 실제 JwtTokenService, 등록 0개 OAuth2ClientRegistrations·OAuth2LoginCustomizer.
//   체인이 요구하는 저장소·세션·IdentityResolver 목은 SecuritySliceSupport(슬라이스의 상위 클래스)가 @MockitoBean 으로 둔다.
// [확인] auth·post·comment·tag·category·attachment·admin 의 *SliceTest·*WebMvcTest 가 이 설정으로 뜬다(gradle test -PtestLayer=slice). 결과는 TASK-72 카드 노트.
// [한계] Spring Session JDBC·SessionLoginRecheckFilter 의 실제 세션 저장소·OAuth 제공자는 없다(목·MockHttpSession) — 그 관계는 통합 테스트가 본다.
// TASK-72: 컨트롤러 슬라이스 공용 보안 설정(운영 SecurityConfig 그대로, 테스트 메서드 없음)
package com.example.board.support;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;

import com.example.board.auth.SessionLogin;
import com.example.board.auth.identity.IdentityResolver;
import com.example.board.auth.jwt.JwtProperties;
import com.example.board.auth.jwt.JwtTokenService;
import com.example.board.auth.oauth.OAuth2ClientRegistrations;
import com.example.board.auth.oauth.OAuth2HttpClients;
import com.example.board.auth.oauth.OAuth2HttpProperties;
import com.example.board.auth.oauth.OAuth2LoginCustomizer;
import com.example.board.auth.oauth.OAuth2LoginFailureHandler;
import com.example.board.auth.oauth.OAuth2LoginSuccessHandler;
import com.example.board.auth.oauth.OAuth2Properties;
import com.example.board.auth.oauth.OAuth2Redirects;
import com.example.board.auth.oauth.PublicUrls;
import com.example.board.security.OwnershipChecker;
import com.example.board.security.SecurityConfig;
import com.example.board.user.UserRepository;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 컨트롤러 슬라이스 공용: 운영 SecurityConfig 체인을 그대로. 등록된 OAuth 제공자는 없다. */
@TestConfiguration(proxyBeanMethods = false)
@Import({ SecurityConfig.class, SessionLogin.class, OwnershipChecker.class })
public class SecuritySliceConfiguration {

	public static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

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
