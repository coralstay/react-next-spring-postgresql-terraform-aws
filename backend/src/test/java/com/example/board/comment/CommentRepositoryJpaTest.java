// ---
// title: CommentRepositoryJpaTest
// description: 댓글 저장소 슬라이스 — 글별 페이지(그 글의 댓글만, 오래된 순·같은 시각은 id 순, 작성자 함께 로드)·댓글+글 조회·글 삭제 시 CASCADE·본문 길이 제약을 @DataJpaTest + PostgreSQL 컨테이너로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 댓글 저장소 쿼리(엔티티 그래프·join fetch)와 정렬·제약은 전체 기동 통합 테스트(CommentApiTest)로만 확인됐다(카드 AC 3).
// [동작] 준비: @DataJpaTest + BoardJpaSliceConfiguration(PostgreSQL 컨테이너·고정 Clock), EntityManager 로 사용자·글·댓글을 넣는다(롤백) →
//   실행: findPageByPostId·findWithPostById·SQL → 단언: id 순서·전체 개수·지연 로딩 초기화 여부·제약 위반 예외.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=integration --tests "com.example.board.comment.CommentRepositoryJpaTest"' — 결과는 카드 노트.
// [한계] 컨테이너를 쓰므로 층은 integration 이다(층 지킴이 규칙). 댓글 작성 중 글 삭제 경합(FOR SHARE)은 PostRepositoryJpaTest 의 잠금 확인과 통합 테스트 몫이다.
// TASK-72: 댓글 저장소 @DataJpaTest + Testcontainers 슬라이스(페이지·정렬·fetch·제약)
package com.example.board.comment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;

import java.time.Instant;

import jakarta.persistence.EntityManager;

import org.hibernate.Hibernate;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jdbc.test.autoconfigure.AutoConfigureTestDatabase;
import org.springframework.context.annotation.Import;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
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
class CommentRepositoryJpaTest {

	private static final Instant NOW = BoardJpaSliceConfiguration.NOW;

	private static final Sort OLDEST_FIRST = Sort.by(Sort.Order.asc("createdAt"), Sort.Order.asc("id"));

	@Autowired
	private CommentRepository comments;

	@Autowired
	private EntityManager em;

	@Autowired
	private JdbcTemplate jdbc;

	private User user(String nickname) {
		User user = User.create(nickname);
		em.persist(user);
		return user;
	}

	private Post post(User author) {
		Post post = Post.write(author, null, "글", "본문", NOW);
		em.persist(post);
		return post;
	}

	private Comment comment(Post post, User author, Instant at) {
		Comment comment = Comment.write(post, author, "댓글", at);
		em.persist(comment);
		return comment;
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#3 댓글 페이지: 그 글의 댓글만, 오래된 순(같은 시각은 id 순), 페이지 크기·전체 개수, 작성자는 함께 로드")
	void pageByPost() {
		User alice = user("alice");
		User bob = user("bob");
		Post target = post(alice);
		Post other = post(alice);
		Comment newest = comment(target, bob, NOW);
		Comment first = comment(target, alice, NOW.minusSeconds(10));
		Comment tie1 = comment(target, bob, NOW.minusSeconds(5));
		Comment tie2 = comment(target, alice, NOW.minusSeconds(5));
		comment(other, alice, NOW.minusSeconds(100));
		em.flush();
		em.clear();

		Page<Comment> page0 = comments.findPageByPostId(target.getId(), PageRequest.of(0, 3, OLDEST_FIRST));
		Page<Comment> page1 = comments.findPageByPostId(target.getId(), PageRequest.of(1, 3, OLDEST_FIRST));

		assertThat(page0.getContent()).extracting(Comment::getId).containsExactly(first.getId(), tie1.getId(),
				tie2.getId());
		assertThat(page1.getContent()).extracting(Comment::getId).containsExactly(newest.getId());
		assertThat(page0.getTotalElements()).isEqualTo(4);
		assertThat(page0.getContent()).allSatisfy(c -> assertThat(Hibernate.isInitialized(c.getAuthor())).isTrue());
		assertThat(comments.findPageByPostId(-1L, PageRequest.of(0, 3, OLDEST_FIRST))).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 댓글+글 조회: findWithPostById 는 글을 함께 읽어(삭제 인가의 가시성 판정) 지연 로딩이 없고, 없는 id 는 빈 결과")
	void withPost() {
		User alice = user("alice");
		Comment saved = comment(post(alice), alice, NOW);
		em.flush();
		em.clear();

		Comment loaded = comments.findWithPostById(saved.getId()).orElseThrow();
		assertThat(Hibernate.isInitialized(loaded.getPost())).isTrue();
		assertThat(loaded.getPost().isVisible()).isTrue();
		assertThat(comments.findWithPostById(-1L)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 제약: 글 행을 지우면 댓글도 지워진다(ON DELETE CASCADE)")
	void cascadeOnPostDelete() {
		User alice = user("alice");
		Post target = post(alice);
		Comment saved = comment(target, alice, NOW);
		em.flush();
		em.clear();

		jdbc.update("delete from posts where id = ?", target.getId());

		assertThat(jdbc.queryForObject("select count(*) from comments where id = ?", Long.class, saved.getId()))
			.isZero();
	}

	@Test
	@DisplayName("TASK-72#3 제약: 본문은 2000자까지(VARCHAR(2000)) — 2001자는 DB 가 거부한다")
	void contentLength() {
		User alice = user("alice");
		Post target = post(alice);
		em.flush();

		jdbc.update("insert into comments (post_id, author_id, content) values (?, ?, ?)", target.getId(),
				alice.getId(), "가".repeat(CommentRequest.MAX_LENGTH));
		assertThat(catchThrowable(() -> jdbc.update("insert into comments (post_id, author_id, content) values (?, ?, ?)",
				target.getId(), alice.getId(), "가".repeat(CommentRequest.MAX_LENGTH + 1))))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	// == Coverage ==

}
