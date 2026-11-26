// ---
// title: Timestamped
// description: ClockEntityListener 가 저장 직전에 Clock 빈의 시각을 넣어 주는 엔티티의 생성·수정 시각 콜백 인터페이스
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] `ClockEntityListener` 가 저장 직전에 Clock 빈의 시각을 넣어 주는 엔티티 (TASK-23#6, BE-7).
package com.example.board.common;

import java.time.Instant;

public interface Timestamped {

	/** 처음 저장(INSERT) 직전. */
	void onCreate(Instant now);

	/** 변경 저장(UPDATE) 직전. 기본은 아무것도 하지 않는다. */
	default void onUpdate(Instant now) {
	}

}
