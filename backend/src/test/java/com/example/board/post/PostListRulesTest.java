// ---
// title: PostListRulesTest
// description: 글 목록 입력 규칙의 경계값 — 정렬 파싱(대소문자·공백·잘못된 값 400), 검색어 2~100자(코드 포인트), LIKE 이스케이프, 목록 excerpt 200자 — 을 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 목록의 정렬·검색어·excerpt 경계값은 통합 테스트(PostSearchTest·PostReadTest)로만 덮여 경계 하나를 보려 해도 컨테이너가 떴다(카드 AC 1).
// [동작] 준비 없음(순수 함수) → 실행: 정적 메서드에 경계값을 넣는다 → 단언: 반환값 또는 400 validation + fields{이름}.
// [확인] 이 파일. 실행 명령·결과는 PostServiceTest 와 같다(카드 노트).
// [한계] 같은 규칙이 HTTP 파라미터로 들어올 때의 응답 모양은 PostControllerSliceTest, 실제 SQL 검색 결과는 PostRepositoryJpaTest 가 본다.
// TASK-72: 글 목록 입력 규칙 경계값 단위 테스트(PostSort·PostController.searchTerm·PostSpecifications.escapeLike·PostResponses.excerpt)
package com.example.board.post;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;

import java.util.Map;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.NullSource;
import org.junit.jupiter.params.provider.ValueSource;

import com.example.board.common.ApiException;

class PostListRulesTest {

	private static void assertInvalidParam(Throwable thrown, String name) {
		assertThat(thrown).isInstanceOfSatisfying(ApiException.class, ex -> {
			assertThat(ex.getStatus().value()).isEqualTo(400);
			assertThat(ex.getError()).isEqualTo("validation");
			assertThat(ex.getFields()).containsOnlyKeys(name);
		});
	}

	// == AC/DoD ==

	@ParameterizedTest(name = "TASK-72#1 정렬 [{0}] → LATEST")
	@NullSource
	@ValueSource(strings = { "", "   ", "latest", "LATEST", " Latest " })
	@DisplayName("TASK-72#1 정렬: 생략·빈 값·대소문자·앞뒤 공백은 latest 로 읽는다")
	void sortDefaultsToLatest(String raw) {
		assertThat(PostSort.parse(raw)).isEqualTo(PostSort.LATEST);
	}

	@Test
	@DisplayName("TASK-72#1 정렬: popular 는 (likeCount, createdAt, id) 내림차순, latest 는 (createdAt, id) 내림차순")
	void sortOrders() {
		assertThat(PostSort.parse("Popular")).isEqualTo(PostSort.POPULAR);
		assertThat(PostSort.POPULAR.sort().toList()).extracting(o -> o.getProperty() + " " + o.getDirection())
			.containsExactly("likeCount DESC", "createdAt DESC", "id DESC");
		assertThat(PostSort.LATEST.sort().toList()).extracting(o -> o.getProperty() + " " + o.getDirection())
			.containsExactly("createdAt DESC", "id DESC");
	}

	@ParameterizedTest(name = "TASK-72#1 정렬 [{0}] → 400")
	@ValueSource(strings = { "oldest", "views", "latest,popular" })
	@DisplayName("TASK-72#1 정렬: 지원하지 않는 값은 400 validation + fields.sort")
	void sortRejectsUnknown(String raw) {
		assertInvalidParam(catchThrowable(() -> PostSort.parse(raw)), "sort");
	}

	@Test
	@DisplayName("TASK-72#1 검색어: 생략·공백뿐이면 검색하지 않고(null), 앞뒤 공백을 자른다")
	void searchTermBlank() {
		assertThat(PostController.searchTerm(null)).isNull();
		assertThat(PostController.searchTerm("   ")).isNull();
		assertThat(PostController.searchTerm("  ab  ")).isEqualTo("ab");
	}

	@Test
	@DisplayName("TASK-72#1 검색어 경계값: 자른 뒤 1자·101자는 400 fields.q, 2자·100자는 통과 — 길이는 코드 포인트로 센다")
	void searchTermBounds() {
		assertInvalidParam(catchThrowable(() -> PostController.searchTerm(" a ")), "q");
		assertThat(PostController.searchTerm("ab")).isEqualTo("ab");
		assertThat(PostController.searchTerm("가".repeat(100))).hasSize(100);
		assertInvalidParam(catchThrowable(() -> PostController.searchTerm("가".repeat(101))), "q");
		String emoji = "😀";
		assertInvalidParam(catchThrowable(() -> PostController.searchTerm(emoji)), "q");
		assertThat(PostController.searchTerm(emoji.repeat(2))).isEqualTo(emoji.repeat(2));
		assertThat(PostController.searchTerm(emoji.repeat(100))).hasSize(200);
		assertInvalidParam(catchThrowable(() -> PostController.searchTerm(emoji.repeat(101))), "q");
	}

	@Test
	@DisplayName("TASK-72#1 LIKE 이스케이프: \\ · % · _ 를 글자 그대로 찾도록 백슬래시를 붙인다(백슬래시 먼저)")
	void escapeLike() {
		Map.of("50%", "50\\%", "a_b", "a\\_b", "c:\\dir", "c:\\\\dir", "\\%", "\\\\\\%", "plain", "plain")
			.forEach((raw, escaped) -> assertThat(PostSpecifications.escapeLike(raw)).as(raw).isEqualTo(escaped));
	}

	@Test
	@DisplayName("TASK-72#1 excerpt 경계값: 공백을 한 칸으로 접고, 200자(코드 포인트)까지는 그대로, 201자부터 200자 + …")
	void excerptBounds() {
		assertThat(PostResponses.excerpt("  a\n\n b\t c  ")).isEqualTo("a b c");
		assertThat(PostResponses.excerpt("가".repeat(200))).isEqualTo("가".repeat(200));
		assertThat(PostResponses.excerpt("가".repeat(201))).isEqualTo("가".repeat(200) + "…");
		String emoji = "😀";
		assertThat(PostResponses.excerpt(emoji.repeat(201))).isEqualTo(emoji.repeat(200) + "…");
	}

	// == Coverage ==

}
