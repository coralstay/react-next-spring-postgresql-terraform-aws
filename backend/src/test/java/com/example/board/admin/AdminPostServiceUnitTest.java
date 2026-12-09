// ---
// title: AdminPostServiceUnitTest
// description: AdminPostService 의 숨김·숨김 해제·삭제 복구 분기(없는 글 404, 숨김 시각은 처음 값 유지, 복구는 숨김을 건드리지 않음, 액션마다 감사 기록)와 AdminAudit 의 사유 정리를 목 저장소·고정 시계로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 관리자 글 관리(숨김·복구)는 AdminPostApiTest(전체 기동)로만 덮였다. 카드 AC 1: 없는 글, 상태 전이의 멱등·독립성, 감사 기록 인자.
// [동작] 준비: PostRepository·AdminAudit 목(또는 AdminActionRepository 목), 고정 Clock, Post.write 로 만든 글(id 는 리플렉션)
//   → 실행: hide·unhide·restore·record → 단언: 응답의 hidden·deleted·시각, 감사 기록 인자, 저장한 AdminAction 필드.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.admin.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] @Transactional(MANDATORY) 전파 규칙은 스프링 프록시가 없어 보지 않는다(통합 테스트 몫).
// TASK-72: AdminPostService·AdminAudit 분기 단위 테스트
package com.example.board.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.http.HttpStatus;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.AuthUser;
import com.example.board.common.ApiException;
import com.example.board.post.Post;
import com.example.board.post.PostRepository;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#1 AdminPostService·AdminAudit 단위. */
class AdminPostServiceUnitTest {

	private static final Instant NOW = Instant.parse("2026-12-08T00:00:00Z");

	private static final AuthUser ADMIN = new AuthUser(1L, Role.ADMIN, UserStatus.ACTIVE);

	private final Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);

	private PostRepository posts;

	private AdminAudit audit;

	private AdminPostService service;

	@BeforeEach
	void setUp() {
		posts = mock(PostRepository.class);
		audit = mock(AdminAudit.class);
		service = new AdminPostService(posts, audit, clock);
		when(posts.saveAndFlush(any(Post.class))).thenAnswer(call -> call.getArgument(0));
	}

	private Post post(long id) {
		Post post = Post.write(User.create("writer"), null, "제목", "본문", NOW.minusSeconds(3600));
		ReflectionTestUtils.setField(post, "id", id);
		when(posts.findById(id)).thenReturn(Optional.of(post));
		return post;
	}

	@Test
	@DisplayName("TASK-72#1 없는 글은 숨김·해제·복구 모두 404 post_not_found 이고 감사 기록이 없다")
	void missingPost() {
		when(posts.findById(9L)).thenReturn(Optional.empty());
		for (Runnable call : new Runnable[] { () -> service.hide(ADMIN, 9L, null), () -> service.unhide(ADMIN, 9L, null),
				() -> service.restore(ADMIN, 9L, null) }) {
			try {
				call.run();
				throw new AssertionError("404 가 나지 않았다");
			}
			catch (ApiException ex) {
				assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
				assertThat(ex.getError()).isEqualTo("post_not_found");
			}
		}
		verifyNoInteractions(audit);
	}

	@Test
	@DisplayName("TASK-72#1 숨김: 고정 시각으로 숨기고 감사 POST_HIDE(사유), 다시 숨겨도 처음 숨긴 시각을 유지한다(멱등)")
	void hide() {
		post(5L);
		AdminPostService.AdminPostResponse first = service.hide(ADMIN, 5L, "광고");
		assertThat(first.hidden()).isTrue();
		assertThat(first.hiddenAt()).isEqualTo(NOW);
		verify(audit).record(1L, AdminAction.Type.POST_HIDE, 5L, "광고");

		AdminPostService later = new AdminPostService(posts, audit, Clock.fixed(NOW.plusSeconds(60), ZoneOffset.UTC));
		assertThat(later.hide(ADMIN, 5L, null).hiddenAt()).isEqualTo(NOW);
	}

	@Test
	@DisplayName("TASK-72#1 숨김 해제: hiddenAt 을 지우고 감사 POST_UNHIDE")
	void unhide() {
		Post post = post(5L);
		post.hide(NOW);
		AdminPostService.AdminPostResponse response = service.unhide(ADMIN, 5L, null);
		assertThat(response.hidden()).isFalse();
		assertThat(response.hiddenAt()).isNull();
		verify(audit).record(1L, AdminAction.Type.POST_UNHIDE, 5L, null);
	}

	@Test
	@DisplayName("TASK-72#1 복구: 삭제를 되돌리되 숨김은 그대로 두고 감사 POST_RESTORE")
	void restoreKeepsHidden() {
		Post post = post(5L);
		post.softDelete(NOW);
		post.hide(NOW);
		AdminPostService.AdminPostResponse response = service.restore(ADMIN, 5L, "오삭제");
		assertThat(response.deleted()).isFalse();
		assertThat(response.deletedAt()).isNull();
		assertThat(response.hidden()).isTrue();
		verify(audit).record(1L, AdminAction.Type.POST_RESTORE, 5L, "오삭제");
	}

	@Test
	@DisplayName("TASK-72#1 AdminAudit: 사유의 앞뒤 공백을 자르고 빈 사유는 null, 대상 종류는 액션에서, 시각은 고정 시계")
	void auditRecord() {
		AdminActionRepository actions = mock(AdminActionRepository.class);
		AdminAudit real = new AdminAudit(actions, clock);

		real.record(1L, AdminAction.Type.CATEGORY_DELETE, 3L, "  slug=old ");
		real.record(1L, AdminAction.Type.USER_SUSPEND, 4L, "   ");

		ArgumentCaptor<AdminAction> saved = ArgumentCaptor.forClass(AdminAction.class);
		verify(actions, org.mockito.Mockito.times(2)).save(saved.capture());
		AdminAction first = saved.getAllValues().get(0);
		assertThat(first.getReason()).isEqualTo("slug=old");
		assertThat(first.getTargetType()).isEqualTo(AdminAction.Target.CATEGORY);
		assertThat(first.getTargetId()).isEqualTo(3L);
		assertThat(first.getAdminId()).isEqualTo(1L);
		assertThat(first.getCreatedAt()).isEqualTo(NOW);
		AdminAction second = saved.getAllValues().get(1);
		assertThat(second.getReason()).isNull();
		assertThat(second.getTargetType()).isEqualTo(AdminAction.Target.USER);
		assertThat(AdminAudit.blankToNull(null)).isNull();
	}

	// == Coverage ==

}
