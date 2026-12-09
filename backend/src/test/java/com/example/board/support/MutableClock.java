// ---
// title: MutableClock
// description: 실제 시각에 조절 가능한 오프셋을 더해 만료·레이트리밋을 sleep 없이 시험하게 하는 테스트용 Clock (TASK-7)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-09'
// ---
package com.example.board.support;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.concurrent.atomic.AtomicReference;

/**
 * TASK-7 테스트용 시계: 실제 시각 + 조절 가능한 오프셋. 만료·레이트리밋을 sleep 없이 확인한다. 컨텍스트를 모든 통합 테스트가
 * 같이 쓰므로, 시계를 움직인 테스트는 끝날 때 {@link #reset()} 한다.
 */
public final class MutableClock extends Clock {

	private final AtomicReference<Duration> offset = new AtomicReference<>(Duration.ZERO);

	private final Clock base = Clock.systemUTC();

	/** freeze() 뒤의 기준 시각. null 이면 실제 시각과 함께 흐른다. */
	private final AtomicReference<Instant> frozen = new AtomicReference<>();

	public void advance(Duration duration) {
		offset.updateAndGet(current -> current.plus(duration));
	}

	/**
	 * 지금 시각에 멈춘다(advance 만 움직인다). 기대값이 초 단위로 정확해야 하는 테스트용 — 실제 시간이 흐르면 올림한 Retry-After 가 1초 흔들린다
	 * (TASK-72: AuthRateLimitTest.stepUpSlidingWindow 891 > 890). reset() 이 푼다.
	 */
	public void freeze() {
		frozen.set(base.instant());
	}

	public void reset() {
		offset.set(Duration.ZERO);
		frozen.set(null);
	}

	/** 운영 시계(ClockConfiguration)처럼 마이크로초로 절삭한다(TASK-19#4: DB 정밀도와 같게). */
	@Override
	public Instant instant() {
		Instant now = frozen.get();
		return (now == null ? base.instant() : now).plus(offset.get()).truncatedTo(ChronoUnit.MICROS);
	}

	@Override
	public ZoneId getZone() {
		return ZoneOffset.UTC;
	}

	@Override
	public Clock withZone(ZoneId zone) {
		throw new UnsupportedOperationException();
	}

}
