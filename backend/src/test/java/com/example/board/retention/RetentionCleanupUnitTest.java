// ---
// title: RetentionCleanupUnitTest
// description: 보존 기간 정리(RetentionCleanup) 스케줄러의 분기 — 표마다 기준 시각, 배치 반복과 실행당 건수 상한, refresh 토큰 family 세기, 미사용 태그 잠금·삭제, 한 표의 실패가 다음 표를 막지 않음, 시간 예산 — 를 JDBC 기록용 가짜와 고정 시계로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 보존 기간 정리는 RetentionCleanupTest(전체 기동 + PostgreSQL)로만 덮였다. 배치 상한·시간 예산·표별 실패 격리는 실제 DB 로 만들기
//   번거롭고 느리다. 카드 AC 1(분기·경계값·오류 단위)을 스케줄러에도 적용한다.
// [동작] 준비: JdbcTemplate 을 상속한 기록용 가짜(SQL 마다 돌려줄 값·예외를 정하고 인자를 남긴다), 목 PlatformTransactionManager, 고정 Clock
//   → 실행: cleanUp() → 단언: 표별 지운 수, SQL 에 넘긴 기준 시각(UTC OffsetDateTime)·limit, 실패한 표 다음 표가 돌았는지.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.retention.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] SQL 문 자체(family 조건, SKIP LOCKED, 재확인 삭제)의 의미는 보지 않는다 — RetentionCleanupTest·TagCleanupRaceTest(통합)가 본다.
// TASK-72: RetentionCleanup 분기 단위 테스트(경계값·오류)
package com.example.board.retention;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

import java.sql.SQLException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Deque;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;

import com.example.board.auth.phone.OtpProperties;
import com.example.board.common.RateLimitProperties;

// == AC/DoD ==
/** TASK-72#1 RetentionCleanup 단위. */
class RetentionCleanupUnitTest {

	private static final Instant NOW = Instant.parse("2026-12-08T00:00:00Z");

	private static final OffsetDateTime AT_NOW = NOW.atOffset(ZoneOffset.UTC);

	private static final OtpProperties OTP = new OtpProperties(null, null, "k".repeat(OtpProperties.MIN_KEY_BYTES), null,
			null, null);

	private static final RateLimitProperties RATE_LIMITS = new RateLimitProperties(null, null, null, null, null, null,
			null, null, null);

	/** SQL 마다 응답을 정하고 호출 인자를 남기는 JdbcTemplate. DataSource 없이 쓴다. */
	static final class RecordingJdbc extends JdbcTemplate {

		final Map<String, List<Object[]>> calls = new HashMap<>();

		final Map<String, Function<Object[], Object>> answers = new HashMap<>();

		private Object answer(String sql, Object[] args) {
			calls.computeIfAbsent(sql, k -> new ArrayList<>()).add(args);
			Function<Object[], Object> answer = answers.get(sql);
			return answer == null ? null : answer.apply(args);
		}

		@Override
		public int update(String sql, Object... args) {
			Object result = answer(sql, args);
			return result == null ? 0 : (Integer) result;
		}

		@Override
		@SuppressWarnings("unchecked")
		public <T> List<T> queryForList(String sql, Class<T> elementType, Object... args) {
			Object result = answer(sql, args);
			return result == null ? List.of() : (List<T>) result;
		}

		List<Object[]> of(String sql) {
			return calls.getOrDefault(sql, List.of());
		}

	}

	private final RecordingJdbc jdbc = new RecordingJdbc();

	private RetentionCleanup cleanup(RetentionProperties properties, Clock clock) {
		return new RetentionCleanup(jdbc, mock(PlatformTransactionManager.class), properties, RATE_LIMITS, OTP, clock);
	}

	private static RetentionProperties props(int batchSize, int maxItems) {
		return new RetentionProperties(Duration.ofHours(1), Duration.ofDays(7), Duration.ofDays(1), batchSize, maxItems,
				Duration.ofMinutes(10));
	}

	private static Clock fixed() {
		return Clock.fixed(NOW, ZoneOffset.UTC);
	}

	/** 읽을 때마다 다음 값을 내고, 마지막 값에서 멈추는 시계. */
	private static Clock sequence(Instant... instants) {
		Deque<Instant> queue = new ArrayDeque<>(Arrays.asList(instants));
		return new Clock() {

			@Override
			public Instant instant() {
				return queue.size() > 1 ? queue.poll() : queue.peek();
			}

			@Override
			public ZoneId getZone() {
				return ZoneOffset.UTC;
			}

			@Override
			public Clock withZone(ZoneId zone) {
				return this;
			}

		};
	}

	/** 부를 때마다 다음 값을 내고, 다 쓰면 0. */
	private static Function<Object[], Object> counts(int... values) {
		Deque<Integer> queue = new ArrayDeque<>();
		Arrays.stream(values).forEach(queue::add);
		return args -> queue.isEmpty() ? 0 : queue.poll();
	}

	@Test
	@DisplayName("TASK-72#1 빈 표: 표마다 배치 하나만 보내고, 기준 시각은 refresh 7일·OTP 1일과 OTP 창 24시간·조회 30분·레이트리밋 최장 창 1시간 전(UTC)")
	void cutoffsAndSingleBatchWhenEmpty() {
		RetentionCleanup.Result result = cleanup(props(1000, 50000), fixed()).cleanUp();

		assertThat(result).isEqualTo(new RetentionCleanup.Result(0, 0, 0, 0, 0));
		assertThat(result.total()).isZero();
		assertThat(jdbc.of(RetentionCleanup.DELETE_REFRESH_TOKEN_FAMILIES)).singleElement()
			.isEqualTo(new Object[] { AT_NOW.minusDays(7), AT_NOW.minusDays(7), AT_NOW, AT_NOW.minusDays(7), 1000 });
		assertThat(jdbc.of(RetentionCleanup.DELETE_OTP_CHALLENGES)).singleElement()
			.isEqualTo(new Object[] { AT_NOW.minusDays(1), AT_NOW.minusHours(24), 1000 });
		assertThat(jdbc.of(RetentionCleanup.DELETE_POST_VIEWS)).singleElement()
			.isEqualTo(new Object[] { AT_NOW.minusMinutes(30), 1000, AT_NOW.minusMinutes(30) });
		assertThat(jdbc.of(RetentionCleanup.DELETE_RATE_LIMIT_EVENTS)).singleElement()
			.isEqualTo(new Object[] { AT_NOW.minusHours(1), 1000 });
		assertThat(jdbc.of(RetentionCleanup.LOCK_UNUSED_TAGS)).singleElement().isEqualTo(new Object[] { 1000 });
		assertThat(jdbc.of(RetentionCleanup.DELETE_LOCKED_UNUSED_TAGS)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 배치 경계: 배치가 가득 차면 이어 가고, 실행당 상한(max-items)에 닿으면 마지막 limit 을 남은 수로 줄이고 멈춘다")
	void batchesUpToMaxItems() {
		jdbc.answers.put(RetentionCleanup.DELETE_OTP_CHALLENGES, counts(2, 2, 1, 2));

		RetentionCleanup.Result result = cleanup(props(2, 5), fixed()).cleanUp();

		assertThat(result.otpChallenges()).isEqualTo(5);
		assertThat(jdbc.of(RetentionCleanup.DELETE_OTP_CHALLENGES)).extracting(args -> args[2])
			.containsExactly(2, 2, 1);
	}

	@Test
	@DisplayName("TASK-72#1 배치 경계: 덜 찬 배치(limit 미만)가 오면 그 표는 남은 것이 없다고 보고 멈춘다")
	void stopsOnPartialBatch() {
		jdbc.answers.put(RetentionCleanup.DELETE_RATE_LIMIT_EVENTS, counts(2, 1, 2));
		assertThat(cleanup(props(2, 100), fixed()).cleanUp().rateLimitEvents()).isEqualTo(3);
		assertThat(jdbc.of(RetentionCleanup.DELETE_RATE_LIMIT_EVENTS)).hasSize(2);
	}

	@Test
	@DisplayName("TASK-72#1 refresh 토큰: 지운 행 수는 돌려받은 family_id 개수, 배치 계속 여부는 family 개수(중복 제외)로 정한다")
	void refreshTokensCountRowsButBatchByFamily() {
		UUID a = UUID.randomUUID();
		UUID b = UUID.randomUUID();
		Deque<List<UUID>> batches = new ArrayDeque<>(List.of(List.of(a, a, b), List.of(a)));
		jdbc.answers.put(RetentionCleanup.DELETE_REFRESH_TOKEN_FAMILIES,
				args -> batches.isEmpty() ? List.of() : batches.poll());

		RetentionCleanup.Result result = cleanup(props(2, 100), fixed()).cleanUp();

		assertThat(result.refreshTokens()).isEqualTo(4);
		assertThat(jdbc.of(RetentionCleanup.DELETE_REFRESH_TOKEN_FAMILIES)).hasSize(2);
	}

	@Test
	@DisplayName("TASK-72#1 미사용 태그: 잠근 id 를 배열 하나로 넘겨 지우고, 처리 수는 잠근 개수")
	void unusedTagsLockedThenDeleted() {
		jdbc.answers.put(RetentionCleanup.LOCK_UNUSED_TAGS, args -> List.of(3L, 4L));
		jdbc.answers.put(RetentionCleanup.DELETE_LOCKED_UNUSED_TAGS, args -> 1);

		assertThat(cleanup(props(1000, 50000), fixed()).deleteUnusedTags(10)).isEqualTo(2);

		assertThat(jdbc.of(RetentionCleanup.DELETE_LOCKED_UNUSED_TAGS)).singleElement()
			.satisfies(args -> assertThat((Long[]) args[0]).containsExactly(3L, 4L));
	}

	@Test
	@DisplayName("TASK-72#1 실패 격리: 한 표의 배치가 예외면 그 표만 멈추고(이미 지운 수는 남김) 다음 표는 그대로 정리한다")
	void failureStopsOnlyThatTable() {
		Deque<Object> otp = new ArrayDeque<>(List.of(2, new DataAccessResourceFailureException("down",
				new SQLException("down", "08006"))));
		jdbc.answers.put(RetentionCleanup.DELETE_OTP_CHALLENGES, args -> {
			Object next = otp.poll();
			if (next instanceof RuntimeException ex) {
				throw ex;
			}
			return next;
		});
		jdbc.answers.put(RetentionCleanup.DELETE_POST_VIEWS, counts(1));

		RetentionCleanup.Result result = cleanup(props(2, 100), fixed()).cleanUp();

		assertThat(result.otpChallenges()).isEqualTo(2);
		assertThat(result.postViews()).isEqualTo(1);
		assertThat(jdbc.of(RetentionCleanup.DELETE_RATE_LIMIT_EVENTS)).hasSize(1);
	}

	@Test
	@DisplayName("TASK-72#1 시간 예산: 시작 + max-duration 에 닿으면 지금 표를 멈추고 남은 표는 건너뛴다(다음 실행 몫)")
	void timeBudgetSkipsRemainingTables() {
		Clock clock = sequence(NOW, NOW, NOW.plus(Duration.ofMinutes(10)));
		Deque<List<UUID>> batches = new ArrayDeque<>(List.of(List.of(UUID.randomUUID(), UUID.randomUUID())));
		jdbc.answers.put(RetentionCleanup.DELETE_REFRESH_TOKEN_FAMILIES,
				args -> batches.isEmpty() ? List.of() : batches.poll());

		RetentionCleanup.Result result = cleanup(props(2, 100), clock).cleanUp();

		assertThat(result.refreshTokens()).isEqualTo(2);
		assertThat(jdbc.of(RetentionCleanup.DELETE_REFRESH_TOKEN_FAMILIES)).hasSize(1);
		assertThat(jdbc.of(RetentionCleanup.DELETE_OTP_CHALLENGES)).isEmpty();
		assertThat(jdbc.of(RetentionCleanup.LOCK_UNUSED_TAGS)).isEmpty();
		assertThat(jdbc.of(RetentionCleanup.DELETE_RATE_LIMIT_EVENTS)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 결과 합계: total 은 다섯 표의 합")
	void resultTotal() {
		assertThat(new RetentionCleanup.Result(1, 2, 3, 4, 5).total()).isEqualTo(15);
	}

	// == Coverage ==

}
