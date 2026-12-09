// ---
// title: CategoryRepositoryJpaTest
// description: 카테고리 저장소 슬라이스 — 시드(notice·free), (sort_order, id) 정렬, slug 조회·존재 확인, 최대 정렬 값, slug UNIQUE 제약, 카테고리 삭제 시 글의 category_id SET NULL 을 @DataJpaTest + PostgreSQL 컨테이너로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카테고리 정렬·조회 쿼리와 제약은 전체 기동 통합 테스트(CategoryTagApiTest·관리 API 테스트)로만 확인됐다(카드 AC 3).
// [동작] 준비: @DataJpaTest + BoardJpaSliceConfiguration(PostgreSQL 컨테이너, Flyway 시드 notice·free, 고정 Clock) → 실행: 저장소 메서드·SQL →
//   단언: slug 순서, 조회 결과, 최대 정렬 값, 생성 시각이 Clock 값인지, 제약 위반 예외, 글의 category_id 가 NULL 이 되는지.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=integration --tests "com.example.board.category.CategoryRepositoryJpaTest"' — 결과는 카드 노트.
// [한계] 컨테이너를 쓰므로 층은 integration 이다(층 지킴이 규칙). 카테고리가 하나도 없을 때 findMaxSortOrder 가 null 인지는 시드를 지워야 해서 보지 않는다.
// TASK-72: 카테고리 저장소 @DataJpaTest + Testcontainers 슬라이스(정렬·조회·제약)
package com.example.board.category;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;

import jakarta.persistence.EntityManager;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jdbc.test.autoconfigure.AutoConfigureTestDatabase;
import org.springframework.context.annotation.Import;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.annotation.DirtiesContext;

import com.example.board.post.BoardJpaSliceConfiguration;
import com.example.board.post.Post;
import com.example.board.user.User;

@Tag("integration")
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
// 클래스가 끝나면 컨텍스트와 그 PostgreSQL 컨테이너를 닫는다 — 캐시에 남으면 통합 층 실행 내내 컨테이너가 떠 있어 5GB VM 에서 시간 민감 통합 테스트가 흔들렸다
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
@Import(BoardJpaSliceConfiguration.class)
class CategoryRepositoryJpaTest {

	@Autowired
	private CategoryRepository categories;

	@Autowired
	private EntityManager em;

	@Autowired
	private JdbcTemplate jdbc;

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#3 정렬: (sort_order, id) 오름차순 — 시드 notice(0)·free(10) 사이에 끼우고, 같은 sort_order 는 id 순, 최대 정렬 값")
	void orderAndMax() {
		Category qna = categories.saveAndFlush(Category.create("qna", "질문", 5, false));
		Category tie = categories.saveAndFlush(Category.create("tips", "팁", 5, false));
		Category last = categories.saveAndFlush(Category.create("archive", "보관", 99, true));

		assertThat(categories.findAllByOrderBySortOrderAscIdAsc()).extracting(Category::getSlug)
			.containsExactly("notice", "qna", "tips", "free", "archive");
		assertThat(qna.getId()).isLessThan(tie.getId());
		assertThat(categories.findMaxSortOrder()).isEqualTo(99);
		assertThat(last.getCreatedAt()).isEqualTo(BoardJpaSliceConfiguration.NOW);
	}

	@Test
	@DisplayName("TASK-72#3 조회: slug 로 찾기(시드 notice 는 adminOnly), 없는 slug 는 빈 결과, existsBySlug")
	void bySlug() {
		assertThat(categories.findBySlug("notice")).get().extracting(Category::isAdminOnly).isEqualTo(true);
		assertThat(categories.findBySlug("free")).get().extracting(Category::isAdminOnly).isEqualTo(false);
		assertThat(categories.findBySlug("nope")).isEmpty();
		assertThat(categories.existsBySlug("free")).isTrue();
		assertThat(categories.existsBySlug("FREE")).isFalse();
	}

	@Test
	@DisplayName("TASK-72#3 제약: 카테고리를 지우면 그 글은 카테고리 없음이 된다(ON DELETE SET NULL)")
	void deleteSetsPostCategoryNull() {
		Category temp = categories.saveAndFlush(Category.create("temp", "임시", 50, false));
		User alice = User.create("alice");
		em.persist(alice);
		Post post = Post.write(alice, temp, "글", "본문", BoardJpaSliceConfiguration.NOW);
		em.persist(post);
		em.flush();
		em.clear();

		jdbc.update("delete from categories where id = ?", temp.getId());

		assertThat(jdbc.queryForObject("select category_id from posts where id = ?", Long.class, post.getId())).isNull();
	}

	@Test
	@DisplayName("TASK-72#3 제약: slug 는 UNIQUE(categories_slug_uk)")
	void slugUnique() {
		assertThat(catchThrowable(() -> categories.saveAndFlush(Category.create("free", "중복", 1, false))))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	// == Coverage ==

}
