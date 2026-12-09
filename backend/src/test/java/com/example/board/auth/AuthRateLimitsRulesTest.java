// ---
// title: AuthRateLimitsRulesTest
// description: AuthRateLimits 가 로그인·가입·step-up 에 어떤 한도 규칙(버킷·키·정책)을 거는지, 실패만 세는 쪽이 어떤 결과에서 예약을 남기고 지우는지 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 로그인 한도의 키(정규화 이메일 + IP, 잠금 DoS 방지)와 "invalid_credentials 만 실패로 센다"(TASK-22 AC 1)는 AuthRateLimitTest(통합)가
//   시도를 반복해서만 확인했다. 기존 AuthRateLimitsTest(단위)는 예약 해제 실패만 본다.
// [동작] 준비: RateLimiter 목(reserve 는 예약 id 를 돌려준다), 기본 RateLimitProperties → 실행: login·signup·stepUp(성공·401·다른 오류·런타임 예외) →
//   단언: reserve·hit 에 넘긴 Rule(버킷·키·정책), release 호출 여부, 결과·예외 전달.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 창 계산(슬라이딩 창·Retry-After)은 RateLimiter(common) 몫이라 여기서 보지 않는다.
// TASK-72: AuthRateLimits 규칙·예약 처리 단위 테스트
package com.example.board.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.List;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

import com.example.board.auth.local.LocalAccountService;
import com.example.board.common.ApiException;
import com.example.board.common.RateLimitProperties;
import com.example.board.common.RateLimiter;
import com.example.board.common.RateLimiter.Reservation;
import com.example.board.common.RateLimiter.Rule;

// == AC/DoD ==
/** TASK-72#1 AuthRateLimits 규칙·예약 처리. */
class AuthRateLimitsRulesTest {

	static final String IP = "198.51.100.4";

	final RateLimitProperties properties = new RateLimitProperties(null, null, null, null, null, null, null, null,
			null);

	final Reservation reservation = new Reservation(List.of(7L, 8L));

	RateLimiter limiter;

	AuthRateLimits rateLimits;

	@BeforeEach
	void setUp() {
		limiter = mock(RateLimiter.class);
		when(limiter.reserve(any(Rule[].class))).thenReturn(reservation);
		rateLimits = new AuthRateLimits(limiter, properties);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#1 로그인 규칙: (정규화 이메일 + 줄바꿈 + IP) 계정 한도와 IP 한도, 성공하면 예약을 지운다")
	void loginRulesAndSuccessReleases() {
		String result = rateLimits.login("  Victim@Example.COM ", IP, () -> "ok");

		assertThat(result).isEqualTo("ok");
		verify(limiter).reserve(new Rule(AuthRateLimits.LOGIN_ACCOUNT, "victim@example.com\n" + IP,
				properties.loginAccount()), new Rule(AuthRateLimits.LOGIN_IP, IP, properties.loginIp()));
		verify(limiter).release(reservation);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#1 401 invalid_credentials 는 실패로 남긴다(예약을 지우지 않는다), 예외는 그대로 나간다")
	void invalidCredentialsKeepsReservation() {
		ApiException invalid = LocalAccountService.invalidCredentials();

		assertThatThrownBy(() -> rateLimits.login("a@b.co", IP, () -> {
			throw invalid;
		})).isSameAs(invalid);
		verify(limiter, never()).release(any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#1 다른 ApiException(예: 403 suspended)·런타임 예외는 실패로 세지 않는다(예약을 지운다)")
	void otherErrorsReleaseReservation() {
		ApiException suspended = new ApiException(HttpStatus.FORBIDDEN, AuthErrors.SUSPENDED, "x");
		assertThatThrownBy(() -> rateLimits.login("a@b.co", IP, () -> {
			throw suspended;
		})).isSameAs(suspended);

		IllegalStateException boom = new IllegalStateException("db");
		assertThatThrownBy(() -> rateLimits.stepUp(3L, () -> {
			throw boom;
		})).isSameAs(boom);

		verify(limiter, org.mockito.Mockito.times(2)).release(reservation);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#B1 step-up 규칙은 사용자 id 하나(세션·토큰을 바꿔도 같은 키)")
	void stepUpRuleIsPerUser() {
		assertThat(rateLimits.stepUp(42L, () -> Boolean.TRUE)).isTrue();

		verify(limiter).reserve(new Rule(AuthRateLimits.STEP_UP, "42", properties.stepUp()));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#1 가입은 IP 별로 시도 자체를 센다(hit)")
	void signupHitsPerIp() {
		rateLimits.signup(IP);

		verify(limiter).hit(new Rule(AuthRateLimits.SIGNUP_IP, IP, properties.signupIp()));
		verify(limiter, never()).reserve(any(Rule[].class));
	}

	// == Coverage ==

}
