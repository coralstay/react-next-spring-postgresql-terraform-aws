// ---
// title: PostServiceTest
// description: PostService 의 목록·상세·작성·수정·삭제·ownerOf 분기(가시성·소유권·ADMIN 전용 카테고리·레이트리밋·없는 계정·부분 수정)를 저장소·시계를 가짜로 둔 단위 테스트로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 글 서비스의 권한·가시성·카테고리·부분 수정 분기는 지금까지 전체 기동 통합 테스트(PostWriteTest·PostReadTest)로만 덮였다(카드 AC 1).
//   분기 하나를 고쳐도 컨테이너를 띄워야 했고, 실패 원인이 서비스인지 필터·SQL 인지 바로 보이지 않았다.
// [동작] 준비: PostRepository·CategoryRepository·UserRepository·TagService·PostLikeService·AttachmentService·RateLimiter 는 Mockito 목,
//   RateLimitProperties 는 기본값, Clock 은 고정(PostUnitFixtures.CLOCK) → 실행: 서비스 메서드 하나 → 단언: 반환값·던진 ApiException(상태·코드)·
//   저장소/협력자 호출(레이트리밋 규칙, 태그 해석, 첨부 연결, saveAndFlush·flush)·엔티티 시각이 고정 시계 값인지.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.post.*"' — 결과는 카드 노트.
// [한계] @Transactional·@PreAuthorize 는 프록시가 없어 돌지 않는다(인가 식은 PostControllerSliceTest, 트랜잭션·SQL 은 통합·저장소 슬라이스).
//   레이트리밋 한도 계산 자체는 RateLimiter 쪽 테스트 몫이고, 여기서는 어떤 규칙으로 부르는지만 본다.
// TASK-72: PostService 분기 단위 테스트(저장소·시계·레이트리밋·첨부·태그 가짜)
package com.example.board.post;

import static com.example.board.post.PostUnitFixtures.CLOCK;
import static com.example.board.post.PostUnitFixtures.NOW;
import static com.example.board.post.PostUnitFixtures.admin;
import static com.example.board.post.PostUnitFixtures.category;
import static com.example.board.post.PostUnitFixtures.member;
import static com.example.board.post.PostUnitFixtures.post;
import static com.example.board.post.PostUnitFixtures.tag;
import static com.example.board.post.PostUnitFixtures.user;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.authentication.TestingAuthenticationToken;

import com.example.board.attachment.AttachmentService;
import com.example.board.auth.AuthUser;
import com.example.board.auth.AuthUserAuthentication;
import com.example.board.category.Category;
import com.example.board.category.CategoryRepository;
import com.example.board.common.ApiException;
import com.example.board.common.PageResponse;
import com.example.board.common.RateLimitProperties;
import com.example.board.common.RateLimiter;
import com.example.board.post.PostResponses.PostDetail;
import com.example.board.post.PostResponses.PostSummary;
import com.example.board.tag.TagService;
import com.example.board.user.User;
import com.example.board.user.UserRepository;

class PostServiceTest {

	private final PostRepository posts = mock(PostRepository.class);

	private final CategoryRepository categories = mock(CategoryRepository.class);

	private final UserRepository users = mock(UserRepository.class);

	private final TagService tags = mock(TagService.class);

	private final PostLikeService likes = mock(PostLikeService.class);

	private final AttachmentService attachments = mock(AttachmentService.class);

	private final RateLimiter rateLimiter = mock(RateLimiter.class);

	private final RateLimitProperties limits = new RateLimitProperties(null, null, null, null, null, null, null, null,
			null);

	private PostService service;

	private final User alice = user(1, "alice");

	private final Category free = category(10, "free", false);

	private final Category notice = category(11, "notice", true);

	@BeforeEach
	void setUp() {
		service = new PostService(posts, categories, users, tags, likes, attachments, rateLimiter, limits, CLOCK);
		when(attachments.forPost(anyLong())).thenReturn(List.of());
		when(categories.findBySlug("free")).thenReturn(Optional.of(free));
		when(categories.findBySlug("notice")).thenReturn(Optional.of(notice));
		when(categories.findBySlug("nope")).thenReturn(Optional.empty());
	}

	private static void assertApiError(Throwable thrown, int status, String code) {
		assertThat(thrown).isInstanceOfSatisfying(ApiException.class, ex -> {
			assertThat(ex.getStatus().value()).isEqualTo(status);
			assertThat(ex.getError()).isEqualTo(code);
		});
	}

	private static PostRequests.Create create(String title, String category, List<String> tagNames,
			List<Long> attachmentIds) {
		return new PostRequests.Create(title, "본문", category, tagNames, attachmentIds);
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#1 목록: 페이지가 비면 상세 붙이기(fetchDetails)를 부르지 않는다")
	@SuppressWarnings("unchecked")
	void listEmptySkipsFetch() {
		when(posts.findAll(any(Specification.class), any(Pageable.class)))
			.thenReturn(new PageImpl<Post>(List.of(), PageRequest.of(0, 20), 0));

		PageResponse<PostSummary> page = service.list(new PostQuery(null, null, false, PostSort.LATEST, null), 0, 20);

		assertThat(page.items()).isEmpty();
		assertThat(page.totalElements()).isZero();
		verify(posts, never()).fetchDetails(anyList());
	}

	@Test
	@DisplayName("TASK-72#1 목록: 페이지 순서를 지키며 fetchDetails 로 읽은 인스턴스로 바꾸고, 못 읽은 글은 페이지 것을 그대로 쓴다")
	@SuppressWarnings("unchecked")
	void listKeepsPageOrderAndFallsBack() {
		Post first = post(2, alice, free);
		Post second = post(3, alice, null);
		Post detailed = post(2, alice, free);
		detailed.replaceTags(List.of(tag(5, "java")));
		when(posts.findAll(any(Specification.class), any(Pageable.class)))
			.thenReturn(new PageImpl<>(List.of(first, second), PageRequest.of(0, 2), 5));
		when(posts.fetchDetails(List.of(2L, 3L))).thenReturn(List.of(detailed));

		PageResponse<PostSummary> page = service.list(new PostQuery(null, null, false, PostSort.POPULAR, null), 0, 2);

		assertThat(page.items()).extracting(PostSummary::id).containsExactly(2L, 3L);
		assertThat(page.items().get(0).tags()).containsExactly("java");
		assertThat(page.items().get(1).category()).isNull();
		assertThat(page.totalElements()).isEqualTo(5);
		assertThat(page.totalPages()).isEqualTo(3);
		ArgumentCaptor<Pageable> pageable = ArgumentCaptor.forClass(Pageable.class);
		verify(posts).findAll(any(Specification.class), pageable.capture());
		assertThat(pageable.getValue().getSort()).isEqualTo(PostSort.POPULAR.sort());
	}

	@Test
	@DisplayName("TASK-72#1 상세: 없는 글은 404 post_not_found")
	void getMissing() {
		when(posts.findDetailById(9L)).thenReturn(Optional.empty());

		assertApiError(catchThrowable(() -> service.get(9L, member(1))), 404, PostService.NOT_FOUND);
	}

	@Test
	@DisplayName("TASK-72#1 상세: 숨김·삭제 글은 익명·일반 사용자에게 404, ADMIN 에게는 보이되 삭제 글은 editable=false")
	void getHiddenAndDeleted() {
		Post hidden = post(2, alice, null);
		hidden.hide(NOW);
		Post deleted = post(3, alice, null);
		deleted.softDelete(NOW);
		when(posts.findDetailById(2L)).thenReturn(Optional.of(hidden));
		when(posts.findDetailById(3L)).thenReturn(Optional.of(deleted));

		assertApiError(catchThrowable(() -> service.get(2L, null)), 404, PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.get(2L, member(1))), 404, PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.get(3L, member(1))), 404, PostService.NOT_FOUND);
		assertThat(service.get(2L, admin(99))).satisfies(detail -> {
			assertThat(detail.hidden()).isTrue();
			assertThat(detail.editable()).isTrue();
		});
		assertThat(service.get(3L, admin(99))).satisfies(detail -> {
			assertThat(detail.deleted()).isTrue();
			assertThat(detail.editable()).isFalse();
		});
	}

	@Test
	@DisplayName("TASK-72#1 상세: editable 은 작성자·ADMIN 만, likedByMe 는 좋아요 서비스 값, 익명은 editable=false")
	void getEditableAndLiked() {
		Post visible = post(2, alice, free);
		when(posts.findDetailById(2L)).thenReturn(Optional.of(visible));
		when(likes.isLiked(2L, member(1))).thenReturn(true);

		PostDetail owner = service.get(2L, member(1));
		assertThat(owner.editable()).isTrue();
		assertThat(owner.likedByMe()).isTrue();
		assertThat(owner.category().slug()).isEqualTo("free");
		assertThat(service.get(2L, member(2)).editable()).isFalse();
		assertThat(service.get(2L, admin(3)).editable()).isTrue();
		assertThat(service.get(2L, null).editable()).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 작성: 1분·1시간 두 규칙(사용자 id 키)으로 레이트리밋을 먼저 건다 — 한도 초과면 저장하지 않는다")
	void createHitsRateLimitFirst() {
		RuntimeException limited = new RuntimeException("429");
		doThrow(limited).when(rateLimiter).hit(any(RateLimiter.Rule[].class));

		assertThat(catchThrowable(() -> service.create(member(1), create("t", null, null, null)))).isSameAs(limited);
		ArgumentCaptor<RateLimiter.Rule> rules = ArgumentCaptor.forClass(RateLimiter.Rule.class);
		verify(rateLimiter).hit(rules.capture(), rules.capture());
		assertThat(rules.getAllValues()).extracting(RateLimiter.Rule::bucket)
			.containsExactly(PostService.POST_MINUTE, PostService.POST_HOUR);
		assertThat(rules.getAllValues()).extracting(RateLimiter.Rule::key).containsOnly("1");
		assertThat(rules.getAllValues()).extracting(RateLimiter.Rule::policy)
			.containsExactly(limits.postMinute(), limits.postHour());
		verifyNoInteractions(users);
		verify(posts, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 작성: 계정이 없으면 401 unauthorized")
	void createWithoutAccount() {
		when(users.findById(1L)).thenReturn(Optional.empty());

		assertApiError(catchThrowable(() -> service.create(member(1), create("t", null, null, null))), 401,
				"unauthorized");
	}

	@Test
	@DisplayName("TASK-72#1 작성: 제목 앞뒤 공백을 자르고, 작성·수정 시각은 Clock 값, 태그·첨부를 생략하면 부르지 않는다, 빈 카테고리는 없음")
	void createMinimal() {
		when(users.findById(1L)).thenReturn(Optional.of(alice));

		PostDetail detail = service.create(member(1), create("  제목  ", "  ", null, null));

		assertThat(detail.title()).isEqualTo("제목");
		assertThat(detail.createdAt()).isEqualTo(NOW);
		assertThat(detail.updatedAt()).isEqualTo(NOW);
		assertThat(detail.category()).isNull();
		assertThat(detail.editable()).isTrue();
		assertThat(detail.likedByMe()).isFalse();
		verify(posts).saveAndFlush(any(Post.class));
		verifyNoInteractions(tags);
		verify(attachments, never()).replaceLinks(any(), any(), any(), any());
		verifyNoInteractions(categories);
	}

	@Test
	@DisplayName("TASK-72#1 작성: 태그는 TagService 로 해석해 붙이고, 첨부 id 는 작성자 기준으로 연결한다")
	void createWithTagsAndAttachments() {
		when(users.findById(1L)).thenReturn(Optional.of(alice));
		when(tags.resolve(List.of("Java", "java"))).thenReturn(List.of(tag(5, "java")));

		PostDetail detail = service.create(member(1), create("t", "free", List.of("Java", "java"), List.of(7L)));

		assertThat(detail.tags()).containsExactly("java");
		assertThat(detail.category().slug()).isEqualTo("free");
		verify(attachments).replaceLinks(any(), eq(1L), eq(member(1)), eq(List.of(7L)));
	}

	@Test
	@DisplayName("TASK-72#1 작성: 없는 카테고리 slug 는 400 unknown_category(앞뒤 공백은 자르고 찾는다)")
	void createUnknownCategory() {
		when(users.findById(1L)).thenReturn(Optional.of(alice));
		when(categories.findBySlug("nope")).thenReturn(Optional.empty());

		assertApiError(catchThrowable(() -> service.create(member(1), create("t", " nope ", null, null))), 400,
				PostService.UNKNOWN_CATEGORY);
		verify(categories).findBySlug("nope");
	}

	@Test
	@DisplayName("TASK-72#1 작성: ADMIN 전용 카테고리는 일반 사용자 403 category_admin_only, ADMIN 은 쓸 수 있다")
	void createAdminOnlyCategory() {
		User root = user(99, "root");
		when(users.findById(1L)).thenReturn(Optional.of(alice));
		when(users.findById(99L)).thenReturn(Optional.of(root));

		assertApiError(catchThrowable(() -> service.create(member(1), create("t", "notice", null, null))), 403,
				PostService.CATEGORY_ADMIN_ONLY);
		assertThat(service.create(admin(99), create("t", "notice", null, null)).category().slug()).isEqualTo("notice");
	}

	@Test
	@DisplayName("TASK-72#1 수정: 없거나 삭제된 글은 404, 숨김 글은 일반 사용자 404·ADMIN 수정 가능")
	void updateTargets() {
		Post deleted = post(3, alice, null);
		deleted.softDelete(NOW);
		Post hidden = post(4, alice, null);
		hidden.hide(NOW);
		when(posts.findDetailById(2L)).thenReturn(Optional.empty());
		when(posts.findDetailById(3L)).thenReturn(Optional.of(deleted));
		when(posts.findDetailById(4L)).thenReturn(Optional.of(hidden));
		PostRequests.Update noop = new PostRequests.Update(null, null, null, null, null);

		assertApiError(catchThrowable(() -> service.update(2L, member(1), noop)), 404, PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.update(3L, admin(99), noop)), 404, PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.update(4L, member(1), noop)), 404, PostService.NOT_FOUND);
		assertThat(service.update(4L, admin(99), noop).hidden()).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 수정: @PreAuthorize 를 거치지 않은 호출도 남의 글이면 403 forbidden(심층 방어)")
	void updateForbiddenForOthers() {
		when(posts.findDetailById(2L)).thenReturn(Optional.of(post(2, alice, null)));

		assertApiError(
				catchThrowable(() -> service.update(2L, member(2), new PostRequests.Update("x", null, null, null, null))),
				403, "forbidden");
		assertApiError(catchThrowable(() -> service.delete(2L, member(2))), 403, "forbidden");
	}

	@Test
	@DisplayName("TASK-72#1 수정: null 필드는 그대로 두고 시각만 갱신(touch)한 뒤 flush 한다")
	void updateNothingTouches() {
		Post target = post(2, alice, free);
		target.replaceTags(List.of(tag(5, "java")));
		when(posts.findDetailById(2L)).thenReturn(Optional.of(target));
		when(likes.isLiked(2L, member(1))).thenReturn(true);

		PostDetail detail = service.update(2L, member(1), new PostRequests.Update(null, null, null, null, null));

		assertThat(detail.title()).isEqualTo("제목 2");
		assertThat(detail.content()).isEqualTo("본문 2");
		assertThat(detail.category().slug()).isEqualTo("free");
		assertThat(detail.tags()).containsExactly("java");
		assertThat(detail.updatedAt()).isEqualTo(NOW);
		assertThat(detail.likedByMe()).isTrue();
		verify(posts).flush();
		verifyNoInteractions(tags);
		verify(attachments, never()).replaceLinks(any(), any(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 수정: 모든 필드를 바꾸고, 빈 slug 는 카테고리 해제, 빈 태그 목록은 태그 비우기, 첨부는 원 작성자 기준")
	void updateEverything() {
		Post target = post(2, alice, free);
		when(posts.findDetailById(2L)).thenReturn(Optional.of(target));
		when(tags.resolve(List.of())).thenReturn(List.of());

		PostDetail detail = service.update(2L, admin(99),
				new PostRequests.Update("  새 제목 ", "새 본문", "", List.of(), List.of()));

		assertThat(detail.title()).isEqualTo("새 제목");
		assertThat(detail.content()).isEqualTo("새 본문");
		assertThat(detail.category()).isNull();
		assertThat(detail.tags()).isEmpty();
		verify(attachments).replaceLinks(2L, 1L, admin(99), List.of());
	}

	@Test
	@DisplayName("TASK-72#1 수정: 일반 사용자가 ADMIN 전용 카테고리로 옮기면 403 category_admin_only")
	void updateIntoAdminOnlyCategory() {
		when(posts.findDetailById(2L)).thenReturn(Optional.of(post(2, alice, free)));

		assertApiError(catchThrowable(
				() -> service.update(2L, member(1), new PostRequests.Update(null, null, "notice", null, null))), 403,
				PostService.CATEGORY_ADMIN_ONLY);
	}

	@Test
	@DisplayName("TASK-72#1 삭제: soft delete 시각은 Clock 값이고, 이미 삭제된 글은 404")
	void deleteSoftly() {
		Post target = post(2, alice, null);
		when(posts.findDetailById(2L)).thenReturn(Optional.of(target));

		service.delete(2L, member(1));

		assertThat(target.getDeletedAt()).isEqualTo(NOW);
		assertApiError(catchThrowable(() -> service.delete(2L, member(1))), 404, PostService.NOT_FOUND);
	}

	@Test
	@DisplayName("TASK-72#1 ownerOf: 인가 전에 404 를 판정한다 — 없음·삭제·숨김(비ADMIN)·익명/다른 주체 타입은 숨김 글을 못 본다")
	void ownerOf() {
		Post visible = post(2, alice, null);
		Post hidden = post(3, alice, null);
		hidden.hide(NOW);
		Post deleted = post(4, alice, null);
		deleted.softDelete(NOW);
		when(posts.findById(2L)).thenReturn(Optional.of(visible));
		when(posts.findById(3L)).thenReturn(Optional.of(hidden));
		when(posts.findById(4L)).thenReturn(Optional.of(deleted));
		when(posts.findById(5L)).thenReturn(Optional.empty());

		assertThat(service.ownerOf(2L, null)).isEqualTo(1L);
		assertThat(service.ownerOf(2L, AuthUserAuthentication.of(member(7)))).isEqualTo(1L);
		assertThat(service.ownerOf(3L, AuthUserAuthentication.of(admin(99)))).isEqualTo(1L);
		assertApiError(catchThrowable(() -> service.ownerOf(3L, AuthUserAuthentication.of(member(1)))), 404,
				PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.ownerOf(3L, new TestingAuthenticationToken("someone", null))), 404,
				PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.ownerOf(4L, AuthUserAuthentication.of(admin(99)))), 404,
				PostService.NOT_FOUND);
		assertApiError(catchThrowable(() -> service.ownerOf(5L, null)), 404, PostService.NOT_FOUND);
	}

	@Test
	@DisplayName("TASK-72#1 정적 규칙: canSee(보이는 글 또는 ADMIN)·canModify(삭제 아님 + 작성자|ADMIN, 익명 불가)·isAdmin(null 안전)")
	void staticRules() {
		Post visible = post(2, alice, null);
		Post deleted = post(3, alice, null);
		deleted.softDelete(NOW);
		AuthUser owner = member(1);

		assertThat(PostService.isAdmin(null)).isFalse();
		assertThat(PostService.canSee(visible, null)).isTrue();
		assertThat(PostService.canSee(deleted, owner)).isFalse();
		assertThat(PostService.canSee(deleted, admin(9))).isTrue();
		assertThat(PostService.canModify(visible, null)).isFalse();
		assertThat(PostService.canModify(visible, owner)).isTrue();
		assertThat(PostService.canModify(visible, member(2))).isFalse();
		assertThat(PostService.canModify(visible, admin(9))).isTrue();
		assertThat(PostService.canModify(deleted, owner)).isFalse();
		assertThat(PostService.canModify(deleted, admin(9))).isFalse();
	}

	// == Coverage ==

}
