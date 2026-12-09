// ---
// title: PostLikeServiceTest
// description: PostLikeService 의 좋아요·취소 분기(영향 행 수로만 카운터 ±1, 이미 누른/안 누른 경우 재조회, 보이지 않거나 없는 글 404, 익명 isLiked=false)를 JdbcTemplate 목으로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 좋아요의 멱등·카운터 규칙(영향 행 수가 1일 때만 ±1)과 404 분기(숨김·삭제·행 없음)는 통합 테스트(PostLikeTest)로만 덮였다(카드 AC 1).
// [동작] 준비: JdbcTemplate 목 — 가시성 조회(ResultSetExtractor)·INSERT/DELETE 영향 행 수·카운터 UPDATE/SELECT(RowMapper)를 문장 머리로 구분해
//   돌려주고, 추출기·매퍼 람다는 목 ResultSet 에 실제로 적용한다. 시계는 고정 → 실행: like·unlike·isLiked → 단언: 응답(liked·likeCount),
//   카운터 UPDATE 를 불렀는지(1행일 때만), INSERT 시각이 시계 값인지, 404 post_not_found.
// [확인] 이 파일. 실행 명령·결과는 PostServiceTest 와 같다(카드 노트).
// [한계] SQL 문장 자체(ON CONFLICT·FOR NO KEY UPDATE 잠금)의 의미는 여기서 보지 않는다 — 실제 PostgreSQL 은 PostRepositoryJpaTest
//   (저장소 슬라이스, 잠금 확인)와 통합 테스트(PostLikeTest·PostLikeVisibilityLockTest)가 본다.
// TASK-72: PostLikeService 분기 단위 테스트(JdbcTemplate 목, 고정 시계)
package com.example.board.post;

import static com.example.board.post.PostUnitFixtures.CLOCK;
import static com.example.board.post.PostUnitFixtures.NOW;
import static com.example.board.post.PostUnitFixtures.member;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.startsWith;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.util.List;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.ResultSetExtractor;
import org.springframework.jdbc.core.RowMapper;

import com.example.board.common.ApiException;
import com.example.board.post.PostLikeService.LikeResponse;

class PostLikeServiceTest {

	private static final long POST = 42L;

	private static final String VISIBLE = "select deleted_at is null and hidden_at is null";

	private static final String ADJUST = "update posts set like_count";

	private static final String COUNT = "select like_count";

	private final JdbcTemplate jdbc = mock(JdbcTemplate.class);

	private final PostLikeService service = new PostLikeService(jdbc, CLOCK);

	/** 가시성 조회: row 가 null 이면 행 없음, 아니면 그 값 한 행. 추출기 람다는 목 ResultSet 에 실제로 적용한다. */
	private void visibility(Boolean row) throws SQLException {
		ResultSet rs = mock(ResultSet.class);
		when(rs.next()).thenReturn(row != null);
		when(rs.getBoolean(1)).thenReturn(row != null && row);
		doAnswer(inv -> inv.<ResultSetExtractor<Boolean>>getArgument(1).extractData(rs)).when(jdbc)
			.query(startsWith(VISIBLE), any(ResultSetExtractor.class), eq(POST));
	}

	/** 카운터 UPDATE·SELECT 결과: value 가 null 이면 행 없음. 매퍼 람다는 목 ResultSet 에 실제로 적용한다. */
	private void counter(String head, Long value) throws SQLException {
		ResultSet rs = value == null ? null : longRow(value);
		doAnswer(inv -> rs == null ? List.of() : List.of(inv.<RowMapper<Long>>getArgument(1).mapRow(rs, 0))).when(jdbc)
			.query(startsWith(head), any(RowMapper.class), any(Object[].class));
	}

	private static ResultSet longRow(long value) throws SQLException {
		ResultSet rs = mock(ResultSet.class);
		when(rs.getLong(1)).thenReturn(value);
		return rs;
	}

	private static void assertNotFound(Throwable thrown) {
		assertThat(thrown).isInstanceOfSatisfying(ApiException.class, ex -> {
			assertThat(ex.getStatus().value()).isEqualTo(404);
			assertThat(ex.getError()).isEqualTo(PostService.NOT_FOUND);
		});
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#1 좋아요: 새 행(1행)이면 같은 트랜잭션에서 카운터 +1 한 값을 돌려주고, 행 시각은 Clock 값이다")
	void likeInsertsAndIncrements() throws SQLException {
		visibility(true);
		when(jdbc.update(startsWith("insert into post_likes"), eq(POST), eq(7L), eq(Timestamp.from(NOW))))
			.thenReturn(1);
		counter(ADJUST, 5L);

		assertThat(service.like(POST, member(7))).isEqualTo(new LikeResponse(true, 5));
		verify(jdbc).query(startsWith(ADJUST), any(RowMapper.class), eq(1), eq(POST));
		verify(jdbc, never()).query(startsWith(COUNT), any(RowMapper.class), any(Object[].class));
	}

	@Test
	@DisplayName("TASK-72#1 좋아요: 이미 누른 좋아요(0행)는 카운터를 바꾸지 않고 현재 값을 읽어 200(멱등)")
	void likeAgainIsIdempotent() throws SQLException {
		visibility(true);
		when(jdbc.update(startsWith("insert into post_likes"), eq(POST), eq(7L), any(Timestamp.class))).thenReturn(0);
		counter(COUNT, 4L);

		assertThat(service.like(POST, member(7))).isEqualTo(new LikeResponse(true, 4));
		verify(jdbc, never()).query(startsWith(ADJUST), any(RowMapper.class), any(Object[].class));
	}

	@Test
	@DisplayName("TASK-72#1 취소: 지운 행(1행)이면 카운터 -1, 누르지 않은 취소(0행)는 현재 값")
	void unlike() throws SQLException {
		visibility(true);
		when(jdbc.update(startsWith("delete from post_likes"), eq(POST), eq(7L))).thenReturn(1);
		when(jdbc.update(startsWith("delete from post_likes"), eq(POST), eq(8L))).thenReturn(0);
		counter(ADJUST, 3L);
		counter(COUNT, 3L);

		assertThat(service.unlike(POST, member(7))).isEqualTo(new LikeResponse(false, 3));
		verify(jdbc).query(startsWith(ADJUST), any(RowMapper.class), eq(-1), eq(POST));
		assertThat(service.unlike(POST, member(8))).isEqualTo(new LikeResponse(false, 3));
	}

	@Test
	@DisplayName("TASK-72#1 좋아요·취소: 숨김·삭제 글(false)과 없는 글(행 없음)은 404 post_not_found — 쓰기 전에 막는다")
	void invisibleOrMissingPost() throws SQLException {
		visibility(false);
		assertNotFound(catchThrowable(() -> service.like(POST, member(7))));
		assertNotFound(catchThrowable(() -> service.unlike(POST, member(7))));

		visibility(null);
		assertNotFound(catchThrowable(() -> service.like(POST, member(7))));
		verify(jdbc, never()).update(startsWith("insert"), any(Object[].class));
		verify(jdbc, never()).update(startsWith("delete"), any(Object[].class));
	}

	@Test
	@DisplayName("TASK-72#1 좋아요: 확인 뒤 글 행이 사라져 카운터 UPDATE·SELECT 가 0행이면 500 이 아니라 404")
	void rowVanishesAfterCheck() throws SQLException {
		visibility(true);
		when(jdbc.update(startsWith("insert into post_likes"), eq(POST), eq(7L), any(Timestamp.class)))
			.thenReturn(1);
		counter(ADJUST, null);
		assertNotFound(catchThrowable(() -> service.like(POST, member(7))));

		when(jdbc.update(startsWith("delete from post_likes"), eq(POST), eq(7L))).thenReturn(0);
		counter(COUNT, null);
		assertNotFound(catchThrowable(() -> service.unlike(POST, member(7))));
	}

	@Test
	@DisplayName("TASK-72#1 isLiked: 익명은 DB 를 보지 않고 false, 로그인 사용자는 exists 결과(null 은 false)")
	void isLiked() {
		assertThat(service.isLiked(POST, null)).isFalse();
		verifyNoInteractions(jdbc);

		when(jdbc.queryForObject(startsWith("select exists"), eq(Boolean.class), eq(POST), eq(7L))).thenReturn(true);
		when(jdbc.queryForObject(startsWith("select exists"), eq(Boolean.class), eq(POST), eq(8L))).thenReturn(false);
		when(jdbc.queryForObject(startsWith("select exists"), eq(Boolean.class), eq(POST), eq(9L))).thenReturn(null);
		assertThat(service.isLiked(POST, member(7))).isTrue();
		assertThat(service.isLiked(POST, member(8))).isFalse();
		assertThat(service.isLiked(POST, member(9))).isFalse();
	}

	// == Coverage ==

}
