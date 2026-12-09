// ---
// title: AuthWebSliceSupport
// description: 인증 컨트롤러 @WebMvcTest 슬라이스들이 같이 쓰는 바탕 — 공용 SecuritySliceSupport(운영 SecurityConfig 체인·저장소 목·요청 도우미) 위에 인증 서비스·한도·IP 목과 기본 스텁을 더한다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 카드 AC 2. 컨트롤러 슬라이스가 CSRF·Bearer·정지·step-up 을 보여 주려면 실제 SecurityConfig 체인이 있어야 한다. 그 체인은 OAuth 로그인 설정·JWT
//   서비스·저장소를 요구하므로, 슬라이스마다 따로 꾸리면 컨텍스트가 여럿 뜨고(캐시 불가) 설정이 어긋난다. 목 집합을 한곳에 두어 한 컨텍스트를 같이 쓴다.
// [동작] support.SecuritySliceSupport 를 상속한다(운영 SecurityConfig 는 support.SecuritySliceConfiguration 이 들인다 — 하위 클래스가 @Import).
//   여기서는 인증 컨트롤러가 부르는 서비스·저장소(LocalAccountService·TokenService·AuthRateLimits·ClientIpResolver·Phone*·Identity*)를 @MockitoBean 으로 두고,
//   기본 스텁: IP 고정, 로그인·step-up 한도는 통과(감싼 동작을 그대로 실행). 하위 클래스는 같은 @WebMvcTest(controllers 목록)·@Import 를 달아 컨텍스트 캐시 키가 같다.
// [확인] 같은 패키지의 *WebMvcTest 슬라이스가 쓴다 — 그것들이 통과하면 바탕도 맞다(gradle test -PtestLayer=slice).
// [한계] Spring Session JDBC·실제 OAuth 제공자·DB 는 없다(MockHttpSession, 목 저장소). 필터 등록 순서 중 Spring Session 필터와의 관계는 통합 테스트가 본다.
// TASK-72: 인증 컨트롤러 슬라이스 공용 바탕(보안 체인 구성·목·요청 도우미, 테스트 메서드 없음)
package com.example.board.auth;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.util.function.Supplier;

import org.junit.jupiter.api.BeforeEach;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

import com.example.board.auth.identity.IdentityService;
import com.example.board.auth.local.LocalAccountService;
import com.example.board.auth.phone.PhoneIdentityService;
import com.example.board.auth.phone.PhoneOtpService;
import com.example.board.auth.token.TokenService;
import com.example.board.security.ClientIpResolver;
import com.example.board.support.SecuritySliceConfiguration;
import com.example.board.support.SecuritySliceSupport;
import com.example.board.user.UserIdentityRepository;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 인증 컨트롤러 슬라이스의 공용 목. 하위 클래스가 @WebMvcTest 와 @Import(SecuritySliceConfiguration) 를 단다. */
abstract class AuthWebSliceSupport extends SecuritySliceSupport {

	static final Instant NOW = SecuritySliceConfiguration.NOW;

	static final String IP = "203.0.113.50";

	@MockitoBean
	UserIdentityRepository identities;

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

	@BeforeEach
	void defaultAuthStubs() {
		when(clientIps.resolve(any())).thenReturn(IP);
		when(rateLimits.login(any(), any(), any())).thenAnswer(inv -> ((Supplier<?>) inv.getArgument(2)).get());
		when(rateLimits.stepUp(any(), any())).thenAnswer(inv -> ((Supplier<?>) inv.getArgument(1)).get());
	}

}
