// ---
// title: CommentServiceTest
// description: CommentService 의 목록·작성·삭제·ownerOf 분기(글 가시성, 삭제 댓글 자리표시, editable, 레이트리밋 규칙, 숨김 글 작성 금지, 없는 계정, 작성자/ADMIN 권한)를 저장소·시계를 가짜로 둔 단위 테스트로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 댓글의 가시성·권한·자리표시 분기는 통합 테스트(CommentApiTest)로만 덮였다(카드 AC 1).
// [동작] 준비: CommentRepository·PostRepository·UserRepository·RateLimiter 는 Mockito 목, RateLimitProperties 는 기본값, Clock 은 고정,
//   엔티티 id 는 리플렉션으로 채운다 → 실행: 서비스 메서드 하나 → 단언: 응답(자리표시·editable·작성자)·ApiException(상태·코드)·
//   레이트리밋 규칙(bucket comment, 키 사용자 id)·soft delete 시각이 시계 값인지.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.comment.*"' — 결과는 카드 노트.
// [한계] @PreAuthorize·트랜잭션·FOR SHARE 잠금은 돌지 않는다(인가 식은 CommentControllerSliceTest, 잠금은 PostRepositoryJpaTest·통합 테스트).
// TASK-72: CommentService 분기 단위 테스트(저장소·시계·레이트리밋 가짜)
package com.example.board.comment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.security.authentication.TestingAuthenticationToken;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.AuthUser;
import com.example.board.auth.AuthUserAuthentication;
import com.example.board.common.ApiException;
import com.example.board.common.PageResponse;
import com.example.board.common.RateLimitProperties;
import com.example.board.common.RateLimiter;
import com.example.board.post.Post;
import com.example.board.post.PostRepository;
import com.example.board.post.PostService;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

class CommentServiceTest {

	private static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	private final CommentRepository comments = mock(CommentRepository.class);

	private final PostRepository posts = mock(PostRepository.class);

	private final UserRepository users = mock(UserRepository.class);

	private final RateLimiter rateLimiter = mock(RateLimiter.class);

	private final RateLimitProperties limits = new RateLimitProperties(null, null, null, null, null, null, null, null,
			null);

	private final CommentService service = new CommentService(comments, posts, users, Clock.fixed(NOW, ZoneOffset.UTC),
			rateLimiter, limits);

	private final User alice = withId(User.create("alice"), 1L);

	private final User bob = withId(User.create("bob"), 2L);

	private Post visible;

	private Post hidden;

	@BeforeEach
	void setUp() {
		visible = withId(Post.write(alice, null, "글", "본문", NOW.minusSeconds(60)), 10L);
		hidden = withId(Post.write(alice, null, "숨김", "본문", NOW.minusSeconds(60)), 11L);
		hidden.hide(NOW);
		when(posts.findById(10L)).thenReturn(Optional.of(visible));
		when(posts.findById(11L)).thenReturn(Optional.of(hidden));
		when(posts.findById(12L)).thenReturn(Optional.empty());
	}

	private static <T> T withId(T entity, long id) {
		ReflectionTestUtils.setField(entity, "id", id);
		return entity;
	}

	private static AuthUser member(long id) {
		return new AuthUser(id, Role.USER, UserStatus.ACTIVE);
	}

	private static AuthUser admin(long id) {
		return new AuthUser(id, Role.ADMIN, UserStatus.ACTIVE);
	}

	private Comment comment(long id, Post post, User author) {
		return withId(Comment.write(post, author, "댓글 " + id, NOW.minusSeconds(30)), id);
	}

	private static void assertApiError(Throwable thrown, int status, String code) {
		assertThat(thrown).isInstanceOfSatisfying(ApiException.class, ex -> {
			assertThat(ex.getStatus().value()).isEqualTo(status);
			assertThat(ex.getError()).isEqualTo(code);
		});
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#1 목록: 없는 글·숨김 글(비ADMIN)은 404 post_not_found, 댓글 저장소는 보지 않는다")
	void listInvisiblePost() {
		assertApiError(catchThrowable(() -> service.list(12L, null, 0, 20)), 404, PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.list(11L, member(1), 0, 20)), 404, PostService.NOT_FOUND);
		verifyNoInteractions(comments);
	}

	@Test
	@DisplayName("TASK-72#1 목록: 오래된 순 페이지, 삭제 댓글은 내용·작성자 없는 자리표시, editable 은 작성자·ADMIN 만(익명 false)")
	void listMapsPlaceholdersAndEditable() {
		Comment mine = comment(100, visible, alice);
		Comment theirs = comment(101, visible, bob);
		Comment gone = comment(102, visible, alice);
		gone.softDelete(NOW);
		when(comments.findPageByPostId(any(), any(Pageable.class)))
			.thenReturn(new PageImpl<>(List.of(mine, theirs, gone), PageRequest.of(0, 20), 3));

		PageResponse<CommentResponse> page = service.list(10L, member(1), 0, 20);

		assertThat(page.items()).extracting(CommentResponse::editable).containsExactly(true, false, false);
		CommentResponse placeholder = page.items().get(2);
		assertThat(placeholder.deleted()).isTrue();
		assertThat(placeholder.content()).isNull();
		assertThat(placeholder.author()).isNull();
		assertThat(placeholder.updatedAt()).isEqualTo(NOW);
		assertThat(page.items().get(1).author().nickname()).isEqualTo("bob");
		assertThat(page.items()).extracting(CommentResponse::postId).containsOnly(10L);
		ArgumentCaptor<Pageable> pageable = ArgumentCaptor.forClass(Pageable.class);
		verify(comments).findPageByPostId(eq(10L), pageable.capture());
		assertThat(pageable.getValue().getSort())
			.isEqualTo(Sort.by(Sort.Order.asc("createdAt"), Sort.Order.asc("id")));

		assertThat(service.list(10L, admin(9), 0, 20).items()).extracting(CommentResponse::editable)
			.containsExactly(true, true, false);
		assertThat(service.list(10L, null, 0, 20).items()).extracting(CommentResponse::editable)
			.containsOnly(false);
	}

	@Test
	@DisplayName("TASK-72#1 목록: ADMIN 은 숨김 글의 댓글도 본다")
	void listHiddenPostForAdmin() {
		when(comments.findPageByPostId(any(), any(Pageable.class)))
			.thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 20), 0));

		assertThat(service.list(11L, admin(9), 0, 20).items()).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 작성: 레이트리밋(bucket comment, 키 사용자 id)을 먼저 걸고, 넘치면 글도 읽지 않는다")
	void createRateLimitedFirst() {
		RuntimeException limited = new RuntimeException("429");
		doThrow(limited).when(rateLimiter).hit(any(RateLimiter.Rule[].class));

		assertThat(catchThrowable(() -> service.create(10L, member(1), new CommentRequest("hi")))).isSameAs(limited);
		ArgumentCaptor<RateLimiter.Rule> rule = ArgumentCaptor.forClass(RateLimiter.Rule.class);
		verify(rateLimiter).hit(rule.capture());
		assertThat(rule.getValue().bucket()).isEqualTo(CommentService.COMMENT);
		assertThat(rule.getValue().key()).isEqualTo("1");
		assertThat(rule.getValue().policy()).isEqualTo(limits.comment());
		verifyNoInteractions(posts);
	}

	@Test
	@DisplayName("TASK-72#1 작성: 숨김·삭제·없는 글에는 ADMIN 도 쓸 수 없다 — 404 post_not_found(FOR SHARE 조회 결과로 판정)")
	void createOnInvisiblePost() {
		Post deleted = withId(Post.write(alice, null, "삭제", "본문", NOW), 13L);
		deleted.softDelete(NOW);
		when(posts.findForShareById(11L)).thenReturn(Optional.of(hidden));
		when(posts.findForShareById(13L)).thenReturn(Optional.of(deleted));
		when(posts.findForShareById(12L)).thenReturn(Optional.empty());

		assertApiError(catchThrowable(() -> service.create(11L, admin(9), new CommentRequest("x"))), 404,
				PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.create(13L, admin(9), new CommentRequest("x"))), 404,
				PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.create(12L, member(1), new CommentRequest("x"))), 404,
				PostService.NOT_FOUND);
		verify(comments, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 작성: 계정이 없으면 401 unauthorized, 있으면 Clock 시각으로 저장하고 editable=true")
	void create() {
		when(posts.findForShareById(10L)).thenReturn(Optional.of(visible));
		when(users.findById(1L)).thenReturn(Optional.of(alice));
		when(users.findById(3L)).thenReturn(Optional.empty());
		when(comments.saveAndFlush(any(Comment.class))).thenAnswer(inv -> withId(inv.getArgument(0), 200L));

		assertApiError(catchThrowable(() -> service.create(10L, member(3), new CommentRequest("x"))), 401,
				"unauthorized");
		CommentResponse created = service.create(10L, member(1), new CommentRequest("안녕"));
		assertThat(created.id()).isEqualTo(200L);
		assertThat(created.postId()).isEqualTo(10L);
		assertThat(created.content()).isEqualTo("안녕");
		assertThat(created.author().id()).isEqualTo(1L);
		assertThat(created.createdAt()).isEqualTo(NOW);
		assertThat(created.editable()).isTrue();
		assertThat(created.deleted()).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 삭제: 작성자·ADMIN 은 Clock 시각으로 soft delete, 남의 댓글은 403 forbidden(심층 방어)")
	void delete() {
		Comment mine = comment(100, visible, alice);
		Comment other = comment(101, visible, alice);
		when(comments.findWithPostById(100L)).thenReturn(Optional.of(mine));
		when(comments.findWithPostById(101L)).thenReturn(Optional.of(other));

		assertApiError(catchThrowable(() -> service.delete(100L, member(2))), 403, "forbidden");
		service.delete(100L, member(1));
		service.delete(101L, admin(9));

		assertThat(mine.getDeletedAt()).isEqualTo(NOW);
		assertThat(mine.getUpdatedAt()).isEqualTo(NOW);
		assertThat(other.isDeleted()).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 삭제: 없는 댓글·이미 삭제된 댓글·숨김 글의 댓글(비ADMIN)은 404 comment_not_found")
	void deleteTargets() {
		Comment gone = comment(100, visible, alice);
		gone.softDelete(NOW.minusSeconds(5));
		Comment onHidden = comment(101, hidden, alice);
		when(comments.findWithPostById(99L)).thenReturn(Optional.empty());
		when(comments.findWithPostById(100L)).thenReturn(Optional.of(gone));
		when(comments.findWithPostById(101L)).thenReturn(Optional.of(onHidden));

		assertApiError(catchThrowable(() -> service.delete(99L, member(1))), 404, CommentService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.delete(100L, admin(9))), 404, CommentService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.delete(101L, member(1))), 404, CommentService.NOT_FOUND);
		assertThat(gone.getDeletedAt()).isEqualTo(NOW.minusSeconds(5));
		service.delete(101L, admin(9));
		assertThat(onHidden.isDeleted()).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 ownerOf: 대상 댓글의 작성자 id, 익명·다른 주체 타입은 숨김 글 댓글에 404")
	void ownerOf() {
		when(comments.findWithPostById(100L)).thenReturn(Optional.of(comment(100, visible, bob)));
		when(comments.findWithPostById(101L)).thenReturn(Optional.of(comment(101, hidden, bob)));

		assertThat(service.ownerOf(100L, null)).isEqualTo(2L);
		assertThat(service.ownerOf(101L, AuthUserAuthentication.of(admin(9)))).isEqualTo(2L);
		assertApiError(catchThrowable(() -> service.ownerOf(101L, null)), 404, CommentService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.ownerOf(101L, new TestingAuthenticationToken("x", null))), 404,
				CommentService.NOT_FOUND);
	}

	// == Coverage ==

}
