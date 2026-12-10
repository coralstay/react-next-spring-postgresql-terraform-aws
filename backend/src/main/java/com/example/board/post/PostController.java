// ---
// title: PostController
// description: 게시글 목록·상세·작성·수정·삭제 REST API — 검색어 검증, 상세 조회 시 조회수 집계(실패해도 200)를 맡는 컨트롤러
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 게시글 API (TASK-8). 목록·상세는 공개(익명 가능, SecurityConfig permitAll). 쓰기는 인증 필요(세션이면 CSRF), 정지 계정·제한 세션은 보안 체인의 공통 필터가 403 으로 막는다.
// [동작] 목록(GET /posts: 카테고리·태그·검색어·정렬·페이지) → PostService 조회 → PageResponse, 상세(GET /posts/{id}) → 조회수 집계 후 PostDetail,
//   작성(POST, 201 + Location) · 부분 수정(PATCH) · 삭제(DELETE, 204). @ApiResponse 는 계약 스펙(OpenAPI)에 201 을 알리는 문서용이다(TASK-73) —
//   springdoc 은 ResponseEntity.created 를 보지 못해 200 으로 적었다. 동작은 바뀌지 않는다(운영 클래스패스에는 애너테이션이 없다).
// [확인] PostWriteTest·PostReadTest·PostControllerSliceTest, 계약: OpenApiContractTest(contract/openapi.json 의 POST /posts 201).
// [한계] 응답 상태를 애너테이션과 코드에 두 번 적는다 — 코드만 바꾸면 스펙이 틀린다(프론트 MSW 모의의 201 과 맞춰 본 것은 계약 테스트다).
package com.example.board.post;

import java.net.URI;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;

import com.example.board.auth.AuthUser;
import com.example.board.common.ApiErrors;
import com.example.board.common.PageResponse;
import com.example.board.common.Paging;
import com.example.board.common.SqlErrors;
import com.example.board.post.PostResponses.PostDetail;
import com.example.board.post.PostResponses.PostSummary;
import com.example.board.tag.TagNames;

import io.swagger.v3.oas.annotations.responses.ApiResponse;

@RestController
public class PostController {

	static final int MAX_PAGE_SIZE = 50;

	private static final Logger log = LoggerFactory.getLogger(PostController.class);

	private final PostService posts;

	private final PostViewService views;

	private final ViewerKeys viewerKeys;

	public PostController(PostService posts, PostViewService views, ViewerKeys viewerKeys) {
		this.posts = posts;
		this.views = views;
		this.viewerKeys = viewerKeys;
	}

	/**
	 * 목록 (TASK-8#2). {@code includeHidden=true} 는 ADMIN 일 때만 효과가 있고(삭제·숨김 글 포함), 그 밖에는 무시한다(B2).
	 * {@code q} 는 제목·본문 검색(TASK-10#3)이고 category·tag·sort 와 AND 로 조합된다.
	 */
	@GetMapping("/posts")
	public PageResponse<PostSummary> list(@RequestParam(required = false) String category,
			@RequestParam(required = false) String tag, @RequestParam(defaultValue = "0") int page,
			@RequestParam(defaultValue = "20") int size, @RequestParam(defaultValue = "latest") String sort,
			@RequestParam(defaultValue = "false") boolean includeHidden, @RequestParam(required = false) String q,
			@AuthenticationPrincipal AuthUser viewer) {
		Paging.check(page, size, MAX_PAGE_SIZE);
		PostQuery query = new PostQuery(blankToNull(category), tag == null || tag.isBlank() ? null : TagNames.normalize(tag),
				includeHidden && PostService.isAdmin(viewer), PostSort.parse(sort), searchTerm(q));
		return posts.list(query, page, size);
	}

	/**
	 * 상세 (TASK-8#2). 삭제·숨김 글은 ADMIN 이 아니면 404(B2).
	 *
	 * <p>조회수 (TASK-9#3): 읽기 트랜잭션이 끝난 뒤 별도 트랜잭션에서 집계한다. 보이는 글(삭제·숨김 아님)만 세고, 같은 방문자는 30분에
	 * 1회(TASK-9 B2, {@link PostViewService}). 익명 방문자에게는 세션 대신 VID 쿠키를 준다({@link ViewerKeys}).
	 *
	 * <p>집계 실패 (TASK-27#2, BE-28): 읽기는 이미 끝났으므로 집계가 DB 오류 등으로 실패해도 상세를 200 으로 돌려주고 WARN 로그(글 id·예외
	 * 종류·SQLState)만 남긴다 — 이번 조회는 세지 않는다. 집계는 자기 트랜잭션이고 바깥 트랜잭션이 없어서(읽기 트랜잭션은 끝났다) 롤백은 집계에만
	 * 미치고 응답을 rollback-only 로 만들지 않는다. 방문자 키(사용자 id·VID 해시)는 로그에 남기지 않는다.
	 */
	@GetMapping("/posts/{id}")
	public PostDetail get(@PathVariable Long id, @AuthenticationPrincipal AuthUser viewer, HttpServletRequest request,
			HttpServletResponse response) {
		PostDetail detail = posts.get(id, viewer);
		if (detail.deleted() || detail.hidden()) {
			return detail;
		}
		String viewerKey = viewerKeys.resolve(viewer, request, response);
		try {
			return views.record(id, viewerKey) ? detail.withCountedView() : detail;
		}
		catch (RuntimeException ex) {
			log.warn("조회수 집계 실패(상세는 그대로 응답, 이번 조회는 세지 않음): post={} cause={} sqlState={}", id,
					ex.getClass().getSimpleName(), SqlErrors.sqlState(ex));
			return detail;
		}
	}

	/** 작성 (TASK-8#3). 201 + Location + 상세. */
	@PostMapping("/posts")
	@ApiResponse(responseCode = "201", description = "작성됨(Location 헤더)", useReturnTypeSchema = true)
	public ResponseEntity<PostDetail> create(@Valid @RequestBody PostRequests.Create request,
			@AuthenticationPrincipal AuthUser user) {
		PostDetail created = posts.create(user, request);
		URI location = ServletUriComponentsBuilder.fromCurrentRequest().path("/{id}").buildAndExpand(created.id()).toUri();
		return ResponseEntity.created(location).body(created);
	}

	/** 부분 수정 (TASK-8#3). 작성자 또는 ADMIN(B1): 없으면 404, 남의 글이면 403. */
	@PatchMapping("/posts/{id}")
	@PreAuthorize("@ownership.canModify(authentication, @postService.ownerOf(#id, authentication))")
	public PostDetail update(@PathVariable Long id, @Valid @RequestBody PostRequests.Update request,
			@AuthenticationPrincipal AuthUser user) {
		return posts.update(id, user, request);
	}

	/** soft delete (TASK-8#3). 204. 작성자 또는 ADMIN(B1). */
	@DeleteMapping("/posts/{id}")
	@PreAuthorize("@ownership.canModify(authentication, @postService.ownerOf(#id, authentication))")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	public void delete(@PathVariable Long id, @AuthenticationPrincipal AuthUser user) {
		posts.delete(id, user);
	}

	/** 검색어 (TASK-10#3): 앞뒤 공백을 자르고, 비었으면 검색하지 않는다. 자른 뒤 2~100자(코드 포인트)가 아니면 400. */
	static String searchTerm(String q) {
		String term = blankToNull(q);
		if (term == null) {
			return null;
		}
		int length = term.codePointCount(0, term.length());
		if (length < PostQuery.MIN_Q || length > PostQuery.MAX_Q) {
			throw ApiErrors.invalidParam("q",
					"검색어는 " + PostQuery.MIN_Q + "~" + PostQuery.MAX_Q + "자여야 합니다");
		}
		return term;
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.strip();
	}

}
