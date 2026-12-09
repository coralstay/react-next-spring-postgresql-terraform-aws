// ---
// title: RateLimiterUnitTest
// description: DB 슬라이딩 창 한도기(RateLimiter)의 분기 — 규칙 정렬 순서대로 잠금, 한도 아래면 규칙마다 이벤트 기록, 하나라도 넘으면 아무것도 기록하지 않고 429, Retry-After 는 가장 늦게 풀리는 규칙 기준·초 올림, 예약 해제 — 를 기록용 가짜 JdbcTemplate 과 고정 시계로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
// [왜] 로그인·가입·글·댓글·presign 한도가 모두 이 클래스를 지나는데, 분기(여러 규칙 중 가장 늦은 해제 시각, 초 올림, 거부 때 기록 없음, 빈 예약)는
//   AuthRateLimitTest 등 전체 기동 테스트로만 덮였다. 실제 SQL 없이 자바 쪽 판단만 경계값까지 고정한다(카드 AC 1, AC 4).
// [동작] 준비: SQL 종류(advisory 잠금·창 안 n번째 이벤트·insert·delete)마다 응답을 정하고 호출을 남기는 가짜 JdbcTemplate, 목 트랜잭션 관리자, 고정 Clock
//   → 실행: hit·reserve·release → 단언: 호출 순서(잠금 → 조회 → 기록), 넘긴 인자(창 시작·offset), RateLimitedException 의 Retry-After, 트랜잭션 전파.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.common.RateLimiterUnitTest"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] SQL 의 의미(창 경계 포함 여부, advisory 잠금의 직렬화, 경쟁)는 실제 PostgreSQL 로 AuthRateLimitTest·*RaceTest(통합)가 본다.
// TASK-72: RateLimiter 슬라이딩 창 판단 단위 테스트
package com.example.board.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;

import com.example.board.common.RateLimitProperties.Policy;
import com.example.board.common.RateLimiter.Rule;

// == AC/DoD ==
/** TASK-72#1 RateLimiter 단위. */
class RateLimiterUnitTest {

	static final Instant NOW = Instant.parse("2026-12-09T00:00:00Z");

	/** SQL 종류마다 응답을 정하고 호출을 남기는 JdbcTemplate. DataSource 없이 쓴다. */
	static final class FakeJdbc extends JdbcTemplate {

		final List<String> calls = new ArrayList<>();

		final List<Object[]> windowArgs = new ArrayList<>();

		/** bucket → 창 안 n번째 최근 이벤트(없으면 한도 아래). */
		final Map<String, OffsetDateTime> blockers = new HashMap<>();

		Object[] deleted;

		long nextId = 100;

		@Override
		@SuppressWarnings("unchecked")
		public <T> List<T> queryForList(String sql, Class<T> elementType, Object... args) {
			if (sql.contains("pg_advisory_xact_lock")) {
				calls.add("lock " + ((String) args[0]).substring(0, ((String) args[0]).indexOf(':')));
				return List.of();
			}
			String bucket = (String) args[0];
			calls.add("select " + bucket);
			windowArgs.add(args);
			OffsetDateTime blocker = blockers.get(bucket);
			return blocker == null ? List.of() : (List<T>) List.of(blocker);
		}

		@Override
		@SuppressWarnings("unchecked")
		public <T> T queryForObject(String sql, Class<T> requiredType, Object... args) {
			calls.add("insert " + args[0]);
			return (T) Long.valueOf(nextId++);
		}

		@Override
		public int update(String sql, Object... args) {
			calls.add("delete");
			deleted = (Object[]) args[0];
			return deleted.length;
		}

	}

	final FakeJdbc jdbc = new FakeJdbc();

	final PlatformTransactionManager transactions = mock(PlatformTransactionManager.class);

	final RateLimiter limiter = new RateLimiter(jdbc, Clock.fixed(NOW, ZoneOffset.UTC), transactions);

	static Rule rule(String bucket, int max, Duration window) {
		return new Rule(bucket, "key-" + bucket, new Policy(max, window));
	}

	/** 창 길이 window 인 규칙이 NOW 기준 freedIn 뒤에 풀리도록 n번째 이벤트 시각을 정한다. */
	void blockFor(String bucket, Duration window, Duration freedIn) {
		jdbc.blockers.put(bucket, NOW.minus(window).plus(freedIn).atOffset(ZoneOffset.UTC));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#1 한도 아래: 규칙을 bucket 순서로 모두 잠근 뒤 조회하고, 규칙마다 이벤트 하나씩 기록한다")
	void underLimitRecordsEachRule() {
		limiter.hit(rule("signup-ip", 10, Duration.ofHours(1)), rule("login-ip", 30, Duration.ofHours(1)));

		assertThat(jdbc.calls).containsExactly("lock login-ip", "lock signup-ip", "select login-ip", "select signup-ip",
				"insert login-ip", "insert signup-ip");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#B1 창 조회 인자: (bucket, 키 해시, 창 시작, 지금, offset = max - 1)")
	void windowQueryArguments() {
		limiter.hit(rule("comment", 10, Duration.ofMinutes(1)));

		Object[] args = jdbc.windowArgs.get(0);
		assertThat(args[0]).isEqualTo("comment");
		assertThat((String) args[1]).hasSize(64).matches("[0-9a-f]+");
		assertThat(args[2]).isEqualTo(NOW.minus(Duration.ofMinutes(1)).atOffset(ZoneOffset.UTC));
		assertThat(args[3]).isEqualTo(NOW.atOffset(ZoneOffset.UTC));
		assertThat(args[4]).isEqualTo(9);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#1 키 해시: bucket·key 가 같으면 같고, 둘 중 하나가 다르면 다르다(원문은 저장하지 않는다)")
	void keyHashDependsOnBucketAndKey() {
		Policy policy = new Policy(1, Duration.ofMinutes(1));

		assertThat(new Rule("b", "k", policy).keyHash()).isEqualTo(new Rule("b", "k", policy).keyHash())
			.isNotEqualTo(new Rule("b", "k2", policy).keyHash())
			.isNotEqualTo(new Rule("b2", "k", policy).keyHash())
			.doesNotContain("k");
	}

	@ParameterizedTest(name = "TASK-72#1 {0}ms 뒤 풀림 → Retry-After {1}")
	@CsvSource({ "1, 1", "500, 1", "999, 1", "1000, 1", "1001, 2", "10000, 10", "899999, 900" })
	@DisplayName("TASK-72#1 TASK-22#1 한도에 이르면 429 rate_limited, Retry-After 는 풀릴 때까지 남은 시간을 초로 올림(최소 1)")
	void retryAfterRoundsUp(long millis, long expected) {
		blockFor("login-account", Duration.ofMinutes(15), Duration.ofMillis(millis));

		assertThatThrownBy(() -> limiter.hit(rule("login-account", 5, Duration.ofMinutes(15))))
			.isInstanceOfSatisfying(RateLimitedException.class,
					ex -> assertThat(ex.getRetryAfterSeconds()).isEqualTo(expected));
	}

	@ParameterizedTest(name = "TASK-72#1 막힌 규칙 순서 {0}")
	@CsvSource({ "a-first", "b-first" })
	@DisplayName("TASK-72#1 TASK-22#1 여러 규칙이 막히면 가장 늦게 풀리는 규칙 기준이고, 아무 이벤트도 기록하지 않는다")
	void latestBlockerWinsAndNothingRecorded(String order) {
		boolean aFirst = order.equals("a-first");
		blockFor("a", Duration.ofMinutes(15), Duration.ofSeconds(aFirst ? 30 : 600));
		blockFor("b", Duration.ofHours(1), Duration.ofSeconds(aFirst ? 600 : 30));

		assertThatThrownBy(() -> limiter.hit(rule("a", 5, Duration.ofMinutes(15)), rule("b", 30, Duration.ofHours(1)),
				rule("c", 3, Duration.ofMinutes(1))))
			.isInstanceOfSatisfying(RateLimitedException.class,
					ex -> assertThat(ex.getRetryAfterSeconds()).isEqualTo(600));
		assertThat(jdbc.calls).noneMatch(call -> call.startsWith("insert")).contains("select c");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#B2 reserve: 별도 트랜잭션(REQUIRES_NEW)으로 기록하고 넣은 이벤트 id 를 정렬 순서대로 돌려준다")
	void reserveRequiresNew() {
		RateLimiter.Reservation reservation = limiter.reserve(rule("z", 5, Duration.ofMinutes(1)),
				rule("a", 5, Duration.ofMinutes(1)));

		assertThat(reservation.ids()).containsExactly(100L, 101L);
		assertThat(jdbc.calls).containsSubsequence("insert a", "insert z");
		ArgumentCaptor<TransactionDefinition> definition = ArgumentCaptor.forClass(TransactionDefinition.class);
		verify(transactions).getTransaction(definition.capture());
		assertThat(definition.getValue().getPropagationBehavior())
			.isEqualTo(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#B2 hit: 호출한 쪽 트랜잭션에 합류한다(REQUIRED)")
	void hitJoinsTransaction() {
		limiter.hit(rule("a", 5, Duration.ofMinutes(1)));

		ArgumentCaptor<TransactionDefinition> definition = ArgumentCaptor.forClass(TransactionDefinition.class);
		verify(transactions).getTransaction(definition.capture());
		assertThat(definition.getValue().getPropagationBehavior()).isEqualTo(TransactionDefinition.PROPAGATION_REQUIRED);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-22#B2 release: 예약한 id 를 한 번에 지우고, 빈 예약이면 DB 를 부르지 않는다")
	void release() {
		limiter.release(new RateLimiter.Reservation(List.of()));
		assertThat(jdbc.calls).isEmpty();

		limiter.release(new RateLimiter.Reservation(List.of(7L, 8L)));
		assertThat(jdbc.calls).containsExactly("delete");
		assertThat(jdbc.deleted).containsExactly(7L, 8L);
		verify(transactions).commit(any());
	}

	// == Coverage ==

}
