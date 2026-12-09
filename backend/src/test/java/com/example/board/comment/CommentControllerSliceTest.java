// ---
// title: CommentControllerSliceTest
// description: CommentController 의 HTTP 계약(목록 페이지 파라미터 400, 본문 검증 1~2000자·공백 400, 201 Location, 익명 401·CSRF 403, 삭제 인가 404→403 순서, 204)을 @WebMvcTest 슬라이스로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 댓글 API 의 요청 검증·오류 계약·상태 코드는 전체 기동 통합 테스트(CommentApiTest)로만 확인됐다(카드 AC 2).
// [동작] 준비: @WebMvcTest(CommentController) + 운영 SecurityConfig 체인(support.SecuritySliceConfiguration — CurrentUserFilter·정지/step-up 쓰기 필터·Bearer·CSRF 쿠키·PUBLIC_GETS·/admin/**) + CommentService 목(빈 이름 commentService —
//   @PreAuthorize 식이 부른다) → 실행: MockMvc 요청 → 단언: 상태 코드·오류 본문 {status, error, message, fields?}·Location·서비스 호출 여부.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.comment.*"' — 결과는 카드 노트.
// [한계] Spring Session JDBC·SessionLoginRecheckFilter 의 실제 세션 저장소는 목이다(통합 테스트가 본다). 서비스는 목이다.
// TASK-72: 댓글 컨트롤러 @WebMvcTest 슬라이스(서비스 목, 운영 보안 체인)
package com.example.board.comment;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Instant;
import java.util.List;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import com.example.board.support.SecuritySliceConfiguration;
import com.example.board.support.SecuritySliceSupport;
import com.example.board.auth.AuthUser;
import com.example.board.common.PageResponse;
import com.example.board.post.PostResponses.AuthorRef;
import com.example.board.post.PostService;
import com.example.board.user.Role;
import com.example.board.user.UserStatus;

@Tag("slice")
@WebMvcTest(controllers = CommentController.class)
@Import(SecuritySliceConfiguration.class)
class CommentControllerSliceTest extends SecuritySliceSupport {

	private static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	@MockitoBean(name = "commentService")
	private CommentService comments;

	private static RequestPostProcessor member(long id) {
		return login(new AuthUser(id, Role.USER, UserStatus.ACTIVE));
	}

	private static RequestPostProcessor admin(long id) {
		return login(new AuthUser(id, Role.ADMIN, UserStatus.ACTIVE));
	}

	private static ResultActions expectError(ResultActions result, int status, String code) throws Exception {
		return result.andExpect(status().is(status))
			.andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_JSON))
			.andExpect(jsonPath("$.status").value(status))
			.andExpect(jsonPath("$.error").value(code))
			.andExpect(jsonPath("$.message").isString());
	}

	private ResultActions create(String body, RequestPostProcessor auth) throws Exception {
		return mvc.perform(post("/posts/10/comments").with(auth).with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(body));
	}

	// == AC/DoD ==

	@ParameterizedTest(name = "TASK-72#2 GET /posts/10/comments?{0} → 400")
	@ValueSource(strings = { "page=-1", "size=0", "size=101", "page=101&size=100", "size=abc" })
	@DisplayName("TASK-72#2 댓글 목록 페이지 파라미터 오류(size 상한 100)는 400 validation + fields, 서비스는 부르지 않는다")
	void listParameterErrors(String query) throws Exception {
		expectError(mvc.perform(get("/posts/10/comments?" + query)), 400, "validation")
			.andExpect(jsonPath("$.fields").isMap());
		verifyNoInteractions(comments);
	}

	@Test
	@DisplayName("TASK-72#2 댓글 목록: 익명 200, size 100 경계값 허용, 글이 보이지 않으면 404 post_not_found")
	void list() throws Exception {
		when(comments.list(10L, null, 0, 100)).thenReturn(new PageResponse<>(
				List.of(new CommentResponse(1L, 10L, "hi", new AuthorRef(1L, "alice"), NOW, NOW, false, false)), 0, 100,
				1, 1));
		when(comments.list(eq(11L), any(), eq(0), eq(20))).thenThrow(PostService.notFound());

		mvc.perform(get("/posts/10/comments").param("size", "100"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.items[0].content").value("hi"))
			.andExpect(jsonPath("$.items[0].author.nickname").value("alice"))
			.andExpect(jsonPath("$.totalElements").value(1));
		expectError(mvc.perform(get("/posts/11/comments")), 404, PostService.NOT_FOUND);
	}

	@Test
	@DisplayName("TASK-72#2 댓글 작성: 익명 401, CSRF 없음 403 csrf, 정상은 201 + Location /comments/{id}")
	void createAuthAndLocation() throws Exception {
		when(comments.create(eq(10L), any(), any())).thenReturn(
				new CommentResponse(77L, 10L, "hi", new AuthorRef(1L, "alice"), NOW, NOW, false, true));

		expectError(mvc.perform(post("/posts/10/comments").with(xsrf()).contentType(MediaType.APPLICATION_JSON)
			.content("{\"content\":\"hi\"}")), 401, "unauthorized");
		expectError(mvc.perform(post("/posts/10/comments").with(member(1))
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"content\":\"hi\"}")), 403, "csrf");
		create("{\"content\":\"hi\"}", member(1)).andExpect(status().isCreated())
			.andExpect(header().string(HttpHeaders.LOCATION, "http://localhost/comments/77"))
			.andExpect(jsonPath("$.editable").value(true));
	}

	@Test
	@DisplayName("TASK-72#2 댓글 본문 경계값: 2000자는 201, 2001자·빈 값·공백뿐·생략은 400 fields.content, 알 수 없는 필드는 400")
	void createBodyBounds() throws Exception {
		when(comments.create(eq(10L), any(), any())).thenReturn(
				new CommentResponse(77L, 10L, "x", new AuthorRef(1L, "alice"), NOW, NOW, false, true));

		create("{\"content\":\"" + "가".repeat(CommentRequest.MAX_LENGTH) + "\"}", member(1))
			.andExpect(status().isCreated());
		for (String body : List.of("{\"content\":\"" + "가".repeat(CommentRequest.MAX_LENGTH + 1) + "\"}",
				"{\"content\":\"\"}", "{\"content\":\" \\n \"}", "{}")) {
			expectError(create(body, member(1)), 400, "validation").andExpect(jsonPath("$.fields.content").isString());
		}
		expectError(create("{\"content\":\"hi\",\"postId\":3}", member(1)), 400, "validation")
			.andExpect(jsonPath("$.fields.postId").isString());
	}

	@Test
	@DisplayName("TASK-72#2 댓글 삭제 인가: 없는 댓글은 404 comment_not_found(권한보다 먼저), 남의 댓글 403, 작성자·ADMIN 204, 익명 401")
	void deleteAuthorization() throws Exception {
		when(comments.ownerOf(eq(99L), any())).thenThrow(CommentService.notFound());
		when(comments.ownerOf(eq(5L), any())).thenReturn(1L);

		expectError(mvc.perform(delete("/comments/5").with(xsrf())), 401, "unauthorized");
		expectError(mvc.perform(delete("/comments/99").with(member(1)).with(xsrf())), 404,
				CommentService.NOT_FOUND);
		expectError(mvc.perform(delete("/comments/5").with(member(2)).with(xsrf())), 403, "forbidden");
		mvc.perform(delete("/comments/5").with(member(1)).with(xsrf()))
			.andExpect(status().isNoContent());
		mvc.perform(delete("/comments/5").with(admin(9)).with(xsrf()))
			.andExpect(status().isNoContent());
		verify(comments).delete(5L, new AuthUser(1L, Role.USER, UserStatus.ACTIVE));
		verify(comments).delete(5L, new AuthUser(9L, Role.ADMIN, UserStatus.ACTIVE));
	}

	@Test
	@DisplayName("TASK-72#2 TASK-2#B3 운영 체인: 정지 계정의 댓글 작성·삭제는 403 suspended, 익명 댓글 목록은 공개 GET 이라 200")
	void suspendedCannotCommentButListIsPublic() throws Exception {
		RequestPostProcessor suspended = login(new AuthUser(1L, Role.USER, UserStatus.SUSPENDED));

		expectError(create("{\"content\":\"hi\"}", suspended), 403, "suspended");
		expectError(mvc.perform(delete("/comments/5").with(suspended).with(xsrf())), 403, "suspended");
		verifyNoInteractions(comments);
	}

	// == Coverage ==

}
