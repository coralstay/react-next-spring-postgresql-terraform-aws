// ---
// title: OtpRateLimiterTest
// description: OtpRateLimiter 의 발송 한도 창(번호 쿨다운·24시간, IP 1시간)과 Retry-After 계산, advisory lock 순서를 고정 시각과 가짜 JdbcTemplate 으로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 발송 한도(TASK-7 규칙 B3)는 PhoneOtpRateLimitTest(통합)가 MutableClock 으로만 확인했다. 창의 경계(쿨다운이 정확히 끝난 순간,
//   한도-1·한도 개수)와 Retry-After 올림 계산을 DB 없이 고정한다.
// [동작] 준비: JdbcTemplate 목 — max(created_at)·count/min(created_at) 쿼리에 정해 둔 값을 돌려준다(RowMapper 는 목 ResultSet 으로 실행),
//   고정 시각 NOW → 실행: check(번호, IP, NOW) → 단언: 통과 또는 RateLimitedException 의 retryAfterSeconds, 잠금 키 순서, 창 시작 시각 인자.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] SQL 문 자체(슬라이딩 창의 > 비교, advisory lock 의 실제 직렬화)는 목이라 보지 않는다 — 통합 PhoneOtpRateLimitTest 가 맡는다.
// TASK-72: OtpRateLimiter 창 경계 단위 테스트(쿨다운·일일·IP 시간당, Retry-After)
package com.example.board.auth.phone;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.sql.ResultSet;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.InOrder;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

import com.example.board.common.RateLimitedException;

// == AC/DoD ==
/** TASK-72#1 OtpRateLimiter 창 경계 단위 테스트. */
class OtpRateLimiterTest {

	static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	static final String PHONE = "+821012345678";

	static final String IP = "203.0.113.7";

	static final String KEY = "unit-test-otp-hash-key-0123456789abcdef";

	/** 쿨다운 60초, 번호 하루 3회, IP 시간당 2회. */
	final OtpProperties properties = new OtpProperties(null, null, KEY, Duration.ofSeconds(60), 3, 2);

	JdbcTemplate jdbc;

	OtpRateLimiter limiter;

	@BeforeEach
	void setUp() {
		jdbc = mock(JdbcTemplate.class);
		limiter = new OtpRateLimiter(jdbc, properties);
		latest(null);
		window("phone", 0, null);
		window("requester_ip", 0, null);
	}

	void latest(Instant at) {
		when(jdbc.queryForObject(argThat((String sql) -> sql != null && sql.startsWith("select max(created_at)")),
				eq(OffsetDateTime.class), eq(PHONE)))
			.thenReturn(at == null ? null : at.atOffset(ZoneOffset.UTC));
	}

	@SuppressWarnings("unchecked")
	void window(String column, long count, Instant oldest) {
		when(jdbc.queryForObject(argThat((String sql) -> sql != null && sql.contains("where " + column + " = ?")),
				any(RowMapper.class), any(), any()))
			.thenAnswer(inv -> {
				ResultSet rs = mock(ResultSet.class);
				when(rs.getLong(1)).thenReturn(count);
				when(rs.getObject(2, OffsetDateTime.class)).thenReturn(oldest == null ? null : oldest.atOffset(ZoneOffset.UTC));
				return ((RowMapper<Object>) inv.getArgument(1)).mapRow(rs, 0);
			});
	}

	static long retryAfter(Throwable ex) {
		return ((RateLimitedException) ex).getRetryAfterSeconds();
	}

	@Test
	@DisplayName("TASK-72#1 기록이 없으면 통과하고, 번호 → IP 순서로 advisory lock 을 잡는다")
	void emptyHistoryPassesAndLocksInOrder() {
		assertThatCode(() -> limiter.check(PHONE, IP, NOW)).doesNotThrowAnyException();

		InOrder order = inOrder(jdbc);
		order.verify(jdbc).queryForList(anyString(), eq(Integer.class), eq("otp:phone:" + PHONE));
		order.verify(jdbc).queryForList(anyString(), eq(Integer.class), eq("otp:ip:" + IP));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B3 쿨다운: 직전 발송 59.5초 뒤면 429, Retry-After 는 남은 0.5초를 올려 1초")
	void cooldownBlocksWithCeilRetryAfter() {
		latest(NOW.minusMillis(59_500));

		assertThatThrownBy(() -> limiter.check(PHONE, IP, NOW)).satisfies(ex -> assertThat(retryAfter(ex)).isEqualTo(1));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B3 쿨다운: 직전 발송 1초 뒤면 Retry-After 59초")
	void cooldownRetryAfterIsRemainingSeconds() {
		latest(NOW.minusSeconds(1));

		assertThatThrownBy(() -> limiter.check(PHONE, IP, NOW)).satisfies(ex -> assertThat(retryAfter(ex)).isEqualTo(59));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B3 쿨다운 경계: 직전 발송 + 60초 = 지금이면 통과")
	void cooldownEndsExactly() {
		latest(NOW.minusSeconds(60));

		assertThatCode(() -> limiter.check(PHONE, IP, NOW)).doesNotThrowAnyException();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B3 번호 일일 한도: 24시간 창에 2건(한도-1)이면 통과, 창 시작은 지금 - 24시간")
	void dailyBelowLimitPasses() {
		window("phone", 2, NOW.minus(Duration.ofHours(5)));

		assertThatCode(() -> limiter.check(PHONE, IP, NOW)).doesNotThrowAnyException();
		verify(jdbc).queryForObject(argThat((String sql) -> sql.contains("where phone = ?")), any(RowMapper.class),
				eq(PHONE), eq(NOW.minus(Duration.ofHours(24)).atOffset(ZoneOffset.UTC)));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B3 번호 일일 한도: 3건(한도)이면 429, 가장 오래된 발송이 창을 벗어날 때까지 기다린다")
	void dailyAtLimitBlocksUntilOldestLeaves() {
		window("phone", 3, NOW.minus(Duration.ofHours(23)));

		assertThatThrownBy(() -> limiter.check(PHONE, IP, NOW))
			.satisfies(ex -> assertThat(retryAfter(ex)).isEqualTo(Duration.ofHours(1).toSeconds()));
	}

	@Test
	@DisplayName("TASK-72#1 IP 시간당 한도: 2건(한도)이면 429, 1건이면 통과")
	void ipHourlyLimit() {
		window("requester_ip", 1, NOW.minusSeconds(600));
		assertThatCode(() -> limiter.check(PHONE, IP, NOW)).doesNotThrowAnyException();

		window("requester_ip", 2, NOW.minusSeconds(600));
		assertThatThrownBy(() -> limiter.check(PHONE, IP, NOW))
			.satisfies(ex -> assertThat(retryAfter(ex)).isEqualTo(3000));
	}

	@Test
	@DisplayName("TASK-72#1 IP 를 모르면(null) IP 잠금·IP 한도를 건너뛴다")
	void nullIpSkipsIpRules() {
		window("requester_ip", 99, NOW.minusSeconds(1));

		assertThatCode(() -> limiter.check(PHONE, null, NOW)).doesNotThrowAnyException();
		verify(jdbc, never()).queryForList(anyString(), eq(Integer.class), eq("otp:ip:null"));
		verify(jdbc, never()).queryForObject(argThat((String sql) -> sql.contains("requester_ip")),
				any(RowMapper.class), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-27#B1 가장 긴 창은 24시간, 쿨다운이 더 길면 쿨다운")
	void longestWindow() {
		assertThat(OtpRateLimiter.longestWindow(properties)).isEqualTo(Duration.ofHours(24));
		assertThat(OtpRateLimiter.longestWindow(new OtpProperties(null, null, KEY, Duration.ofHours(30), null, null)))
			.isEqualTo(Duration.ofHours(30));
	}

	// == Coverage ==

}
