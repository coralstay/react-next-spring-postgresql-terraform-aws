// ---
// title: TagServiceTest
// description: TagService 의 태그 정규화·중복 제거·개수 한도(5개 경계)와 경쟁 안전 resolve(이름 순 upsert, FOR KEY SHARE 로 못 잡은 태그만 재시도, 3회 상한)를 JdbcTemplate·저장소 목으로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 태그 개수 경계와 정리 작업과 겹칠 때의 재시도 분기(잠금 결과에 없는 태그만 다시 upsert, 상한 초과 시 예외)는
//   통합 테스트(PostWriteTest·태그 정리 경합 테스트)로만 덮였고 재시도 상한 분기는 재현이 어려웠다(카드 AC 1).
// [동작] 준비: JdbcTemplate 목 — upsert 는 기록만, FOR KEY SHARE 조회는 시도마다 정해 둔 "잡힌 이름" 목록을 돌려준다; TagRepository 목 →
//   실행: normalizeAll·resolve → 단언: 정규화 결과(이름 순, 중복 제거), 400 코드, upsert 순서·횟수, findByNameIn 에 넘긴 이름, IllegalStateException.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.tag.*"' — 결과는 카드 노트.
// [한계] ON CONFLICT·FOR KEY SHARE 의 실제 잠금 의미와 Propagation.MANDATORY 는 PostgreSQL·트랜잭션 프록시가 있어야 보인다(PostRepositoryJpaTest·통합 테스트).
// TASK-72: TagService 분기 단위 테스트(JdbcTemplate·TagRepository 목)
package com.example.board.tag;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.startsWith;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.util.ArrayDeque;
import java.util.Deque;
import java.util.List;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.InOrder;
import org.springframework.jdbc.core.JdbcTemplate;

import com.example.board.common.ApiException;

class TagServiceTest {

	private static final String UPSERT = "insert into tags (name) values (?) on conflict (name) do nothing";

	private final JdbcTemplate jdbc = mock(JdbcTemplate.class);

	private final TagRepository repository = mock(TagRepository.class);

	private final TagService service = new TagService(jdbc, repository);

	/** FOR KEY SHARE 조회가 시도마다 돌려줄 "잡힌 이름". 마지막 값은 계속 되풀이한다. */
	private void heldPerAttempt(List<List<String>> attempts) {
		Deque<List<String>> queue = new ArrayDeque<>(attempts);
		doAnswer(inv -> queue.size() > 1 ? queue.poll() : queue.peek()).when(jdbc)
			.queryForList(startsWith("select name from tags"), eq(String.class), any(Object[].class));
	}

	private static void assertApiError(Throwable thrown, String code) {
		assertThat(thrown).isInstanceOfSatisfying(ApiException.class, ex -> {
			assertThat(ex.getStatus().value()).isEqualTo(400);
			assertThat(ex.getError()).isEqualTo(code);
		});
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#1 정규화: 소문자·공백 정리 뒤 중복을 빼고 이름 순으로 돌려준다")
	void normalizeAllDedupesAndSorts() {
		assertThat(TagService.normalizeAll(List.of("Spring", " java ", "JAVA", "spring  boot", "Spring")))
			.containsExactly("java", "spring", "spring boot");
	}

	@Test
	@DisplayName("TASK-72#1 개수 경계값: 중복 제거 후 5개는 통과(입력이 더 많아도), 6개는 400 too_many_tags")
	void normalizeAllLimit() {
		assertThat(TagService.normalizeAll(List.of("a", "b", "c", "d", "e", "A", "B"))).hasSize(5);
		assertApiError(catchThrowable(() -> TagService.normalizeAll(List.of("a", "b", "c", "d", "e", "f"))),
				TagService.TOO_MANY);
	}

	@Test
	@DisplayName("TASK-72#1 정규화: 빈 태그가 섞이면 400 invalid_tag(개수 검사보다 먼저)")
	void normalizeAllRejectsInvalid() {
		assertApiError(catchThrowable(() -> TagService.normalizeAll(List.of("ok", "  "))), TagNames.INVALID);
	}

	@Test
	@DisplayName("TASK-72#1 resolve: 빈 목록이면 DB 를 보지 않고 빈 결과")
	void resolveEmpty() {
		assertThat(service.resolve(List.of())).isEmpty();
		verifyNoInteractions(jdbc, repository);
	}

	@Test
	@DisplayName("TASK-72#1 resolve: 이름 순으로 upsert 한 뒤(교착 방지) 모두 잡히면 한 번에 끝나고 저장소에서 엔티티를 읽는다")
	void resolveHappyPath() {
		heldPerAttempt(List.of(List.of("a", "b")));
		List<Tag> loaded = List.of(Tag.named("a"), Tag.named("b"));
		when(repository.findByNameIn(List.of("a", "b"))).thenReturn(loaded);

		assertThat(service.resolve(List.of("B", "a"))).isSameAs(loaded);
		InOrder order = inOrder(jdbc);
		order.verify(jdbc).update(UPSERT, "a");
		order.verify(jdbc).update(UPSERT, "b");
		verify(jdbc, times(1)).queryForList(anyString(), eq(String.class), any(Object[].class));
	}

	@Test
	@DisplayName("TASK-72#1 resolve: 정리 작업이 지운 태그(잠금 결과에 없음)만 다시 upsert 해 두 번째 시도에서 끝난다")
	void resolveRetriesOnlyMissing() {
		heldPerAttempt(List.of(List.of("a"), List.of("a", "b")));
		when(repository.findByNameIn(List.of("a", "b"))).thenReturn(List.of());

		service.resolve(List.of("a", "b"));

		verify(jdbc, times(1)).update(UPSERT, "a");
		verify(jdbc, times(2)).update(UPSERT, "b");
		verify(jdbc, times(2)).queryForList(anyString(), eq(String.class), any(Object[].class));
	}

	@Test
	@DisplayName("TASK-72#1 resolve: 3번 시도해도 못 잡으면 IllegalStateException(500) — 무한 재시도하지 않는다")
	void resolveGivesUpAfterMaxAttempts() {
		heldPerAttempt(List.of(List.of("a")));

		assertThat(catchThrowable(() -> service.resolve(List.of("a", "b")))).isInstanceOf(IllegalStateException.class)
			.hasMessageContaining("1개");
		verify(jdbc, times(TagService.MAX_RESOLVE_ATTEMPTS)).update(UPSERT, "b");
		verify(repository, never()).findByNameIn(any());
	}

	// == Coverage ==

}
