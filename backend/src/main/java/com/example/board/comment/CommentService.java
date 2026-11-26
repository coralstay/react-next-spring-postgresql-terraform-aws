// ---
// title: CommentService
// description: 댓글 목록·작성·soft delete 를 글 가시성·레이트리밋·작성자/ADMIN 권한 규칙에 맞춰 처리하는 서비스
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 댓글 (TASK-9#1). 빈 이름 `commentService` 는 `@PreAuthorize` 식에서 쓴다.
// - 목록: 글이 보는 사람에게 보여야 한다(`PostService#canSee`, 아니면 404 `post_not_found`). 오래된 순. 삭제된 댓글은 자리표시로 남는다(`CommentResponse`).
// - 작성(B3): 삭제·숨김 글에는 누구도(ADMIN 포함) 쓸 수 없다 → 404 `post_not_found`. 글 행을 FOR SHARE 로 읽어 확인과 삽입 사이에 글이 삭제되지 않게 한다.
// - 삭제: 작성자 또는 ADMIN(`@ownership`), soft delete. 없거나 이미 삭제됐거나 글이 보이지 않으면 404 `comment_not_found`(권한 403 보다 먼저).
package com.example.board.comment;

import java.time.Clock;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.example.board.auth.AuthUser;
import com.example.board.common.ApiException;
import com.example.board.common.RateLimitProperties;
import com.example.board.common.RateLimiter;
import com.example.board.common.PageResponse;
import com.example.board.post.Post;
import com.example.board.post.PostRepository;
import com.example.board.post.PostService;
import com.example.board.user.User;
import com.example.board.user.UserRepository;

@Service("commentService")
public class CommentService {

	public static final String NOT_FOUND = "comment_not_found";

	/** 레이트리밋 bucket (TASK-22#2). */
	static final String COMMENT = "comment";

	private static final Sort OLDEST_FIRST = Sort.by(Sort.Order.asc("createdAt"), Sort.Order.asc("id"));

	private final CommentRepository comments;

	private final PostRepository posts;

	private final UserRepository users;

	private final Clock clock;

	private final RateLimiter rateLimiter;

	private final RateLimitProperties rateLimits;

	public CommentService(CommentRepository comments, PostRepository posts, UserRepository users, Clock clock,
			RateLimiter rateLimiter, RateLimitProperties rateLimits) {
		this.rateLimiter = rateLimiter;
		this.rateLimits = rateLimits;
		this.comments = comments;
		this.posts = posts;
		this.users = users;
		this.clock = clock;
	}

	@Transactional(readOnly = true)
	public PageResponse<CommentResponse> list(Long postId, AuthUser viewer, int page, int size) {
		posts.findById(postId).filter(post -> PostService.canSee(post, viewer)).orElseThrow(PostService::notFound);
		Page<Comment> result = comments.findPageByPostId(postId, PageRequest.of(page, size, OLDEST_FIRST));
		return PageResponse.of(result, comment -> CommentResponse.of(comment, postId, canModify(comment, viewer)));
	}

	/** 작성. 사용자별 1분 한도를 넘으면 429 (TASK-22#2, ADMIN 도 예외 없음, 롤백된 작성은 세지 않는다). */
	@Transactional
	public CommentResponse create(Long postId, AuthUser writer, CommentRequest request) {
		rateLimiter.hit(new RateLimiter.Rule(COMMENT, String.valueOf(writer.id()), rateLimits.comment()));
		Post post = posts.findForShareById(postId).filter(Post::isVisible).orElseThrow(PostService::notFound);  // ---- 1
		User author = users.findById(writer.id())
			.orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "unauthorized", "계정을 찾을 수 없습니다"));
		Comment comment = comments.saveAndFlush(Comment.write(post, author, request.content(), clock.instant()));
		return CommentResponse.of(comment, postId, true);
	}

	@Transactional
	public void delete(Long id, AuthUser editor) {
		Comment comment = target(id, editor);
		if (!canModify(comment, editor)) {
			throw new ApiException(HttpStatus.FORBIDDEN, "forbidden", "권한이 없습니다");  // ---- 2
		}
		comment.softDelete(clock.instant());
	}

	/** {@code @PreAuthorize} 용: 지울 수 있는 대상 댓글의 작성자 id. 대상이 아니면 404 {@code comment_not_found}. */
	@Transactional(readOnly = true)
	public Long ownerOf(Long id, Authentication authentication) {
		AuthUser viewer = authentication != null && authentication.getPrincipal() instanceof AuthUser user ? user : null;
		return target(id, viewer).getOwnerId();
	}

	/** 삭제되지 않았고, 글이 보는 사람에게 보이는 댓글. */
	private Comment target(Long id, AuthUser viewer) {
		return comments.findWithPostById(id)
			.filter(comment -> !comment.isDeleted() && PostService.canSee(comment.getPost(), viewer))
			.orElseThrow(CommentService::notFound);
	}

	private static boolean canModify(Comment comment, AuthUser viewer) {
		return viewer != null && !comment.isDeleted() && (viewer.isAdmin() || viewer.id().equals(comment.getOwnerId()));
	}

	static ApiException notFound() {
		return new ApiException(HttpStatus.NOT_FOUND, NOT_FOUND, "댓글을 찾을 수 없습니다");
	}

}

// ======== 노트 ========
// 1 보이는 글에만 작성(B3)
//   설명: 삭제·숨김 글에는 쓸 수 없다(ADMIN 포함) → 404 post_not_found. 글 행을 FOR SHARE 로 읽어 확인과 삽입 사이에 글이
//   삭제되지 않게 한다.
//   관련: TASK-9#1 B3, PostRepository.findForShareById
//   개념: 공유 잠금(FOR SHARE)
// 2 이중 권한 확인
//   설명: @PreAuthorize 를 거치지 않은 호출에 대한 방어다. 컨트롤러 경로에서는 @ownership 식이 먼저 막는다.
//   관련: CommentController.delete, ownerOf
//   개념: 심층 방어
