// ---
// title: PostRepositoryJpaTest
// description: 게시글 저장소·SQL 슬라이스 — 검색(부분 일치·전문·LIKE 이스케이프)·가시성·카테고리/태그 필터·정렬(latest·popular)·상세 fetch join·FOR SHARE/FOR NO KEY UPDATE 잠금·좋아요/조회수/태그 SQL·제약을 @DataJpaTest + PostgreSQL 컨테이너로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 저장소 쿼리와 SQL 서비스(좋아요·조회수·태그)는 전체 기동 통합 테스트로만 확인됐다 — 쿼리 하나를 보려 해도 웹·보안·MinIO 까지 떴다(카드 AC 3).
// [동작] 준비: @DataJpaTest(JPA·Flyway·JdbcTemplate 만) + BoardJpaSliceConfiguration(PostgreSQL 18 컨테이너, 고정 Clock, SQL 서비스) — 테스트마다
//   EntityManager·JdbcTemplate 으로 사용자·글·태그를 넣고 카운터·숨김은 SQL 로 바꾼다(테스트 트랜잭션은 롤백) → 실행: 저장소 메서드·Specification·
//   서비스 SQL → 단언: 결과 id 순서, 지연 로딩 초기화 여부, 다른 커넥션의 NOWAIT 잠금 시도 결과(SQLState 55P03), 제약 위반 예외.
//   잠금 테스트만 트랜잭션 밖(NOT_SUPPORTED)에서 커밋한 데이터로 돌고 끝에 지운다 — 다른 커넥션이 행을 봐야 하기 때문이다.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=integration --tests "com.example.board.post.PostRepositoryJpaTest"' — 결과는 카드 노트.
// [한계] 컨테이너를 쓰므로 층은 integration 이다(층 지킴이 규칙). 동시 요청 경합(교착·직렬화)은 통합 *RaceTest 가 본다 — 여기서는 잠금 모드만 본다.
//   검색 실행 계획(BitmapOr·인덱스 사용)은 PostSearchSchemaTest 몫이다.
// TASK-72: 게시글 저장소 @DataJpaTest + Testcontainers 슬라이스(검색·정렬·잠금·제약)
package com.example.board.post;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;

import javax.sql.DataSource;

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
import org.springframework.data.domain.PageRequest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.test.annotation.DirtiesContext;

import com.example.board.auth.AuthUser;
import com.example.board.category.Category;
import com.example.board.category.CategoryRepository;
import com.example.board.common.ApiException;
import com.example.board.tag.TagController;
import com.example.board.tag.TagController.TagCount;
import com.example.board.tag.TagService;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserStatus;

@Tag("integration")
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
// 클래스가 끝나면 컨텍스트와 그 PostgreSQL 컨테이너를 닫는다 — 캐시에 남으면 통합 층 실행 내내 컨테이너가 떠 있어 5GB VM 에서 시간 민감 통합 테스트가 흔들렸다
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
@Import(BoardJpaSliceConfiguration.class)
class PostRepositoryJpaTest {

	private static final String LOCK_NOT_AVAILABLE = "55P03";

	@Autowired
	private PostRepository posts;

	@Autowired
	private CategoryRepository categories;

	@Autowired
	private EntityManager em;

	@Autowired
	private JdbcTemplate jdbc;

	@Autowired
	private DataSource dataSource;

	@Autowired
	private PlatformTransactionManager transactionManager;

	@Autowired
	private PostLikeService likes;

	@Autowired
	private PostViewService views;

	@Autowired
	private TagService tagService;

	@Autowired
	private TagController tagController;

	private User user(String nickname) {
		User user = User.create(nickname);
		em.persist(user);
		return user;
	}

	private com.example.board.tag.Tag tag(String name) {
		com.example.board.tag.Tag tag = com.example.board.tag.Tag.named(name);
		em.persist(tag);
		return tag;
	}

	private Post post(User author, Category category, String title, String content, Instant createdAt, com.example.board.tag.Tag... tags) {
		Post post = Post.write(author, category, title, content, createdAt);
		post.replaceTags(List.of(tags));
		em.persist(post);
		return post;
	}

	private Category free() {
		return categories.findBySlug("free").orElseThrow();
	}

	private Category notice() {
		return categories.findBySlug("notice").orElseThrow();
	}

	private void flushAndClear() {
		em.flush();
		em.clear();
	}

	private List<Long> search(PostQuery query) {
		return posts.findAll(PostSpecifications.of(query), PageRequest.of(0, 50, query.sort().sort()))
			.map(Post::getId)
			.getContent();
	}

	private static PostQuery q(String term) {
		return new PostQuery(null, null, false, PostSort.LATEST, term);
	}

	private static AuthUser member(User user) {
		return new AuthUser(user.getId(), Role.USER, UserStatus.ACTIVE);
	}

	/** 다른 커넥션(자동 커밋)에서 잠금 문장을 NOWAIT 로 시도한다. 잠기면 SQLState 55P03, 아니면 null. */
	private String tryLockElsewhere(String lockClause, long postId) throws SQLException {
		try (Connection other = dataSource.getConnection();
				PreparedStatement statement = other
					.prepareStatement("select id from posts where id = ? " + lockClause + " nowait")) {
			statement.setLong(1, postId);
			statement.executeQuery().close();
			return null;
		}
		catch (SQLException ex) {
			return ex.getSQLState();
		}
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#3 검색: 제목·본문 부분 일치(한국어, 대소문자 무시)와 전문 검색 단어가 모두 맞고, 맞지 않는 글은 빠진다")
	void searchMatchesTitleContentAndWords() {
		User alice = user("alice");
		Instant t = BoardJpaSliceConfiguration.NOW;
		Post title = post(alice, null, "스프링 부트 입문", "내용", t.minusSeconds(30));
		Post content = post(alice, null, "다른 글", "본문에 부트스트랩 이야기", t.minusSeconds(20));
		Post english = post(alice, null, "Hello World", "Testing Containers quickly", t.minusSeconds(10));
		post(alice, null, "무관한 글", "아무것도 없음", t);
		flushAndClear();

		assertThat(search(q("부트"))).containsExactly(content.getId(), title.getId());
		assertThat(search(q("WORLD"))).containsExactly(english.getId());
		assertThat(search(q("containers quickly"))).containsExactly(english.getId());
		assertThat(search(q("없는검색어"))).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 검색: %·_·\\ 는 글자 그대로 찾는다(LIKE 와일드카드로 쓰이지 않는다)")
	void searchEscapesLikeWildcards() {
		User alice = user("alice");
		Instant t = BoardJpaSliceConfiguration.NOW;
		Post percent = post(alice, null, "할인 50% 확정", "x", t.minusSeconds(3));
		post(alice, null, "할인 500 확정", "x", t.minusSeconds(2));
		Post underscore = post(alice, null, "snake_case 이름", "x", t.minusSeconds(1));
		post(alice, null, "snakeXcase 이름", "x", t);
		Post backslash = post(alice, null, "경로 c:\\temp", "x", t.minusSeconds(4));
		flushAndClear();

		assertThat(search(q("0%"))).containsExactly(percent.getId());
		assertThat(search(q("e_c"))).containsExactly(underscore.getId());
		assertThat(search(q(":\\t"))).containsExactly(backslash.getId());
	}

	@Test
	@DisplayName("TASK-72#3 목록 필터: 숨김·삭제 글은 includeHidden 일 때만, 카테고리·태그·검색어는 AND 로 조합")
	void filtersCombine() {
		User alice = user("alice");
		Instant t = BoardJpaSliceConfiguration.NOW;
		com.example.board.tag.Tag java = tag("java");
		com.example.board.tag.Tag kotlin = tag("kotlin");
		Post freeJava = post(alice, free(), "자바 글", "x", t.minusSeconds(5), java);
		Post freeKotlin = post(alice, free(), "코틀린 글", "x", t.minusSeconds(4), kotlin);
		Post noticeJava = post(alice, notice(), "자바 공지", "x", t.minusSeconds(3), java, kotlin);
		Post hidden = post(alice, free(), "숨긴 자바 글", "x", t.minusSeconds(2), java);
		Post deleted = post(alice, free(), "지운 자바 글", "x", t.minusSeconds(1), java);
		hidden.hide(t);
		deleted.softDelete(t);
		flushAndClear();

		assertThat(search(new PostQuery(null, null, false, PostSort.LATEST, null)))
			.containsExactly(noticeJava.getId(), freeKotlin.getId(), freeJava.getId());
		assertThat(search(new PostQuery(null, null, true, PostSort.LATEST, null))).containsExactly(deleted.getId(),
				hidden.getId(), noticeJava.getId(), freeKotlin.getId(), freeJava.getId());
		assertThat(search(new PostQuery("free", "java", false, PostSort.LATEST, null))).containsExactly(freeJava.getId());
		assertThat(search(new PostQuery(null, "java", false, PostSort.LATEST, "공지"))).containsExactly(noticeJava.getId());
		assertThat(search(new PostQuery("free", "java", true, PostSort.LATEST, "자바"))).containsExactly(deleted.getId(),
				hidden.getId(), freeJava.getId());
		assertThat(search(new PostQuery("none", null, false, PostSort.LATEST, null))).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 정렬: latest 는 (created_at, id) 내림차순 — 같은 시각은 id 큰 것 먼저, popular 는 like_count 먼저 그다음 latest 순서")
	void sortOrders() {
		User alice = user("alice");
		Instant t = BoardJpaSliceConfiguration.NOW;
		Post older = post(alice, null, "a", "x", t.minusSeconds(60));
		Post sameTime1 = post(alice, null, "b", "x", t);
		Post sameTime2 = post(alice, null, "c", "x", t);
		flushAndClear();
		jdbc.update("update posts set like_count = 5 where id = ?", older.getId());
		jdbc.update("update posts set like_count = 1 where id = ?", sameTime1.getId());

		assertThat(search(new PostQuery(null, null, false, PostSort.LATEST, null)))
			.containsExactly(sameTime2.getId(), sameTime1.getId(), older.getId());
		assertThat(search(new PostQuery(null, null, false, PostSort.POPULAR, null)))
			.containsExactly(older.getId(), sameTime1.getId(), sameTime2.getId());
	}

	@Test
	@DisplayName("TASK-72#3 상세 조회: findDetailById·fetchDetails 는 작성자·카테고리·태그를 한 번에 읽는다(지연 로딩 없음), 없는 id 는 빈 결과")
	void fetchJoins() {
		User alice = user("alice");
		Post tagged = post(alice, free(), "t", "x", BoardJpaSliceConfiguration.NOW, tag("b"), tag("a"));
		Post plain = post(alice, null, "p", "x", BoardJpaSliceConfiguration.NOW);
		flushAndClear();

		Post detail = posts.findDetailById(tagged.getId()).orElseThrow();
		assertThat(Hibernate.isInitialized(detail.getAuthor())).isTrue();
		assertThat(Hibernate.isInitialized(detail.getCategory())).isTrue();
		assertThat(Hibernate.isInitialized(detail.getTags())).isTrue();
		assertThat(detail.getTags()).extracting(com.example.board.tag.Tag::getName).containsExactlyInAnyOrder("a", "b");
		assertThat(posts.findDetailById(-1L)).isEmpty();
		em.clear();
		List<Post> loaded = posts.fetchDetails(List.of(tagged.getId(), plain.getId()));
		assertThat(loaded).extracting(Post::getId).containsExactlyInAnyOrder(tagged.getId(), plain.getId());
		assertThat(loaded).allSatisfy(p -> assertThat(Hibernate.isInitialized(p.getAuthor())).isTrue());
	}

	@Test
	@Transactional(propagation = Propagation.NOT_SUPPORTED)
	@DisplayName("TASK-72#3 잠금: findForShareById 는 FOR SHARE(삭제 UPDATE 는 막고 FK 확인 KEY SHARE 는 통과), 좋아요는 FOR NO KEY UPDATE(다른 좋아요의 잠금도 막는다)")
	void lockModes() throws SQLException {
		TransactionTemplate tx = new TransactionTemplate(transactionManager);
		Long[] ids = tx.execute(status -> {
			User alice = User.create("locker");
			em.persist(alice);
			Post post = Post.write(alice, null, "잠금", "x", BoardJpaSliceConfiguration.NOW);
			em.persist(post);
			return new Long[] { alice.getId(), post.getId() };
		});
		long postId = ids[1];
		try {
			tx.executeWithoutResult(status -> {
				assertThat(posts.findForShareById(postId)).isPresent();
				try {
					assertThat(tryLockElsewhere("for update", postId)).isEqualTo(LOCK_NOT_AVAILABLE);
					assertThat(tryLockElsewhere("for no key update", postId)).isEqualTo(LOCK_NOT_AVAILABLE);
					assertThat(tryLockElsewhere("for key share", postId)).isNull();
					assertThat(tryLockElsewhere("for share", postId)).isNull();
				}
				catch (SQLException ex) {
					throw new IllegalStateException(ex);
				}
			});
			tx.executeWithoutResult(status -> {
				likes.like(postId, new AuthUser(ids[0], Role.USER, UserStatus.ACTIVE));
				try {
					assertThat(tryLockElsewhere("for share", postId)).isEqualTo(LOCK_NOT_AVAILABLE);
					assertThat(tryLockElsewhere("for no key update", postId)).isEqualTo(LOCK_NOT_AVAILABLE);
					assertThat(tryLockElsewhere("for key share", postId)).isNull();
				}
				catch (SQLException ex) {
					throw new IllegalStateException(ex);
				}
				status.setRollbackOnly();
			});
			assertThat(tryLockElsewhere("for update", postId)).isNull();
		}
		finally {
			jdbc.update("delete from posts where id = ?", postId);
			jdbc.update("delete from users where id = ?", ids[0]);
		}
	}

	@Test
	@DisplayName("TASK-72#3 좋아요 SQL: 같은 사용자의 중복 좋아요는 PK 충돌을 무시하고 카운터는 행 수와 같다, 숨김 글은 404")
	void likeCounterMatchesRows() {
		User alice = user("alice");
		User bob = user("bob");
		Post target = post(alice, null, "t", "x", BoardJpaSliceConfiguration.NOW);
		Post hidden = post(alice, null, "h", "x", BoardJpaSliceConfiguration.NOW);
		hidden.hide(BoardJpaSliceConfiguration.NOW);
		flushAndClear();

		assertThat(likes.like(target.getId(), member(alice)).likeCount()).isEqualTo(1);
		assertThat(likes.like(target.getId(), member(alice)).likeCount()).isEqualTo(1);
		assertThat(likes.like(target.getId(), member(bob)).likeCount()).isEqualTo(2);
		assertThat(likes.isLiked(target.getId(), member(bob))).isTrue();
		assertThat(likes.unlike(target.getId(), member(bob)).likeCount()).isEqualTo(1);
		assertThat(likes.unlike(target.getId(), member(bob)).likeCount()).isEqualTo(1);
		assertThat(jdbc.queryForObject("select count(*) from post_likes where post_id = ?", Long.class, target.getId()))
			.isEqualTo(1);
		assertThat(catchThrowable(() -> likes.like(hidden.getId(), member(bob)))).isInstanceOf(ApiException.class);
		assertThat(catchThrowable(() -> likes.like(-1L, member(bob)))).isInstanceOf(ApiException.class);
	}

	@Test
	@DisplayName("TASK-72#3 조회수 SQL: 같은 방문자는 30분 창에 한 번, 마지막 집계가 30분 지났으면(경계 포함) 다시 센다")
	void viewWindow() {
		Post target = post(user("alice"), null, "t", "x", BoardJpaSliceConfiguration.NOW);
		flushAndClear();
		Long id = target.getId();

		assertThat(views.record(id, "u:1")).isTrue();
		assertThat(views.record(id, "u:1")).isFalse();
		assertThat(views.record(id, "u:2")).isTrue();
		jdbc.update("update post_views set viewed_at = ? where post_id = ? and viewer_key = 'u:1'",
				Timestamp.from(BoardJpaSliceConfiguration.NOW.minus(PostViewService.WINDOW).plusSeconds(1)), id);
		assertThat(views.record(id, "u:1")).isFalse();
		jdbc.update("update post_views set viewed_at = ? where post_id = ? and viewer_key = 'u:1'",
				Timestamp.from(BoardJpaSliceConfiguration.NOW.minus(PostViewService.WINDOW)), id);
		assertThat(views.record(id, "u:1")).isTrue();
		assertThat(jdbc.queryForObject("select view_count from posts where id = ?", Long.class, id)).isEqualTo(3);
	}

	@Test
	@DisplayName("TASK-72#3 태그 SQL: resolve 는 있는 태그를 재사용하고 없는 것만 만든다, 태그 목록은 보이는 글만 글 수·이름 순으로 접두어·limit 적용")
	void tagsResolveAndAggregate() {
		User alice = user("alice");
		com.example.board.tag.Tag existing = tag("java");
		flushAndClear();

		List<com.example.board.tag.Tag> resolved = tagService.resolve(List.of("Java", "Spring", "spring"));
		assertThat(resolved).extracting(com.example.board.tag.Tag::getName).containsExactlyInAnyOrder("java", "spring");
		assertThat(resolved).filteredOn(t -> t.getName().equals("java")).extracting(com.example.board.tag.Tag::getId)
			.containsExactly(existing.getId());

		com.example.board.tag.Tag java = em.find(com.example.board.tag.Tag.class, existing.getId());
		com.example.board.tag.Tag spring = resolved.stream().filter(t -> t.getName().equals("spring")).findFirst().orElseThrow();
		com.example.board.tag.Tag sql = tag("s%ql");
		Instant t = BoardJpaSliceConfiguration.NOW;
		post(alice, null, "1", "x", t, java, spring);
		post(alice, null, "2", "x", t, spring, sql);
		post(alice, null, "3", "x", t, java);
		Post hidden = post(alice, null, "4", "x", t, sql);
		hidden.hide(t);
		Post deleted = post(alice, null, "5", "x", t, sql);
		deleted.softDelete(t);
		flushAndClear();

		assertThat(tagController.list(null, 20)).containsExactly(new TagCount("java", 2), new TagCount("spring", 2),
				new TagCount("s%ql", 1));
		assertThat(tagController.list(" S", 20)).containsExactly(new TagCount("spring", 2), new TagCount("s%ql", 1));
		assertThat(tagController.list("s%", 20)).containsExactly(new TagCount("s%ql", 1));
		assertThat(tagController.list(null, 1)).containsExactly(new TagCount("java", 2));
	}

	@Test
	@DisplayName("TASK-72#3 제약: like_count 는 음수가 될 수 없다(posts_like_count_ck)")
	void likeCountCheckConstraint() {
		Post target = post(user("alice"), null, "t", "x", BoardJpaSliceConfiguration.NOW);
		flushAndClear();

		assertThat(catchThrowable(() -> jdbc.update("update posts set like_count = -1 where id = ?", target.getId())))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	@Test
	@DisplayName("TASK-72#3 제약: 태그 이름은 UNIQUE(tags_name_uk)")
	void tagNameUnique() {
		tag("dup");
		em.flush();

		assertThat(catchThrowable(() -> jdbc.update("insert into tags (name) values ('dup')")))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	// == Coverage ==

}
