// ---
// title: PostViewServiceTest
// description: PostViewService 가 upsert 영향 행 수가 1일 때만 view_count 를 올리고, 30분 창 기준 시각을 고정 Clock 에서 계산하는지 JdbcTemplate 목으로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 조회수 집계의 분기(처음·30분 경과 = 1행 → +1, 30분 안 = 0행 → 그대로)와 창 경계 시각 계산이 통합 테스트(PostViewTest)로만 덮였다(카드 AC 1).
// [동작] 준비: JdbcTemplate 목이 upsert 에 1 또는 0 을 돌려준다, 시계는 고정 → 실행: record(글, 방문자 키) →
//   단언: 반환값, upsert 에 넘긴 시각 두 개(지금·지금-30분), 1행일 때만 view_count UPDATE.
// [확인] 이 파일. 실행 명령·결과는 PostServiceTest 와 같다(카드 노트).
// [한계] ON CONFLICT ... WHERE 가 실제로 창 안 재조회를 0행으로 만드는지는 PostgreSQL 이 있어야 보인다 — PostRepositoryJpaTest(저장소 슬라이스)가 본다.
// TASK-72: PostViewService 분기 단위 테스트(JdbcTemplate 목, 고정 시계)
package com.example.board.post;

import static com.example.board.post.PostUnitFixtures.CLOCK;
import static com.example.board.post.PostUnitFixtures.NOW;
import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.startsWith;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.sql.Timestamp;
import java.time.Duration;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

class PostViewServiceTest {

	private static final String UPSERT = "insert into post_views";

	private static final String BUMP = "update posts set view_count = view_count + 1 where id = ?";

	private final JdbcTemplate jdbc = mock(JdbcTemplate.class);

	private final PostViewService service = new PostViewService(jdbc, CLOCK);

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#1 조회수: upsert 가 1행(처음이거나 30분 지남)이면 view_count +1 하고 true, 시각은 지금·지금-30분")
	void countsWhenUpsertTouchesRow() {
		when(jdbc.update(startsWith(UPSERT), eq(5L), eq("u:1"), eq(Timestamp.from(NOW)),
				eq(Timestamp.from(NOW.minus(Duration.ofMinutes(30)))))).thenReturn(1);

		assertThat(service.record(5L, "u:1")).isTrue();
		verify(jdbc).update(BUMP, 5L);
	}

	@Test
	@DisplayName("TASK-72#1 조회수: 30분 창 안의 재조회(0행)는 세지 않는다")
	void skipsInsideWindow() {
		when(jdbc.update(startsWith(UPSERT), eq(5L), eq("u:1"), eq(Timestamp.from(NOW)),
				eq(Timestamp.from(NOW.minus(PostViewService.WINDOW))))).thenReturn(0);

		assertThat(service.record(5L, "u:1")).isFalse();
		verify(jdbc, never()).update(BUMP, 5L);
	}

	@Test
	@DisplayName("TASK-72#1 조회수: 창 길이는 30분이다(경계값)")
	void windowIsThirtyMinutes() {
		assertThat(PostViewService.WINDOW).isEqualTo(Duration.ofMinutes(30));
	}

	// == Coverage ==

}
