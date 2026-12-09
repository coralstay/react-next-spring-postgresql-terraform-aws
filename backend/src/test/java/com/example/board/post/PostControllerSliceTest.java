// ---
// title: PostControllerSliceTest
// description: PostController·PostLikeController 의 HTTP 계약(쿼리 파라미터 검증 400, 요청 본문 검증·알 수 없는 필드 400, 201 Location, 404/403 오류 본문, 익명 401·CSRF 403, includeHidden 은 ADMIN 만, 조회수 집계·실패 무시·VID 쿠키)을 @WebMvcTest 슬라이스로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 글 API 의 요청 검증·오류 계약(ErrorContract 모양 {status, error, message, fields?})·상태 코드는 전체 기동 통합 테스트로만 확인됐다(카드 AC 2).
//   컨트롤러·검증 메시지 하나를 고쳐도 컨테이너 두 개(PostgreSQL·MinIO)를 띄워야 했다.
// [동작] 준비: @WebMvcTest(PostController, PostLikeController) + 운영 ApiExceptionHandler·InputIntegrityConfiguration(슬라이스가 자동으로 올린다)
//   + 운영 SecurityConfig 체인(support.SecuritySliceConfiguration — CurrentUserFilter·정지/step-up 쓰기 필터·Bearer·CSRF 쿠키·PUBLIC_GETS·/admin/**) + 실제 ViewerKeys, PostService(빈 이름 postService — @PreAuthorize 식이 부른다)·PostViewService·PostLikeService 는
//   @MockitoBean → 실행: MockMvc 요청(인증은 SecuritySliceSupport.login(세션)·bearer(실제 토큰), CSRF 는 xsrf()(쿠키 = 헤더)) → 단언: 상태 코드·오류 본문·Location·Set-Cookie·
//   서비스에 넘긴 PostQuery·호출 여부.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.post.*"' — 결과는 카드 노트.
// [한계] Spring Session JDBC·SessionLoginRecheckFilter 의 실제 세션 저장소는 목이다(통합 테스트가 본다). 요청 본문 크기 필터·DB 장애 필터는 통합 테스트가 맡는다. 서비스는 목이라 SQL·트랜잭션은 돌지 않는다. context-path(/api)는 MockMvc 에 없다.
// TASK-72: 글·좋아요 컨트롤러 @WebMvcTest 슬라이스(서비스 목, 운영 보안 체인)
package com.example.board.post;

import static com.example.board.post.PostUnitFixtures.NOW;
import static com.example.board.post.PostUnitFixtures.admin;
import static com.example.board.post.PostUnitFixtures.member;
import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.cookie;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.mockito.ArgumentCaptor;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.dao.QueryTimeoutException;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import com.example.board.user.UserRepository.RoleAndStatus;
import com.example.board.user.UserStatus;
import com.example.board.user.Role;
import com.example.board.support.SecuritySliceConfiguration;
import com.example.board.support.SecuritySliceSupport;
import com.example.board.auth.AuthUser;
import com.example.board.common.PageResponse;
import com.example.board.common.RateLimitedException;
import com.example.board.post.PostLikeService.LikeResponse;
import com.example.board.post.PostResponses.AuthorRef;
import com.example.board.post.PostResponses.PostDetail;

@Tag("slice")
@WebMvcTest(controllers = { PostController.class, PostLikeController.class })
@Import({ SecuritySliceConfiguration.class, ViewerKeys.class })
class PostControllerSliceTest extends SecuritySliceSupport {

	@MockitoBean(name = "postService")
	private PostService posts;

	@MockitoBean
	private PostViewService views;

	@MockitoBean
	private PostLikeService likes;

	private static RequestPostProcessor as(AuthUser user) {
		return login(user);
	}

	private static PostDetail detail(long id, boolean deleted, boolean hidden) {
		return new PostDetail(id, "제목", "본문", new AuthorRef(1L, "alice"), null, List.of(), NOW, NOW, false, deleted,
				hidden, 0, false, 7, List.of());
	}

	private static ResultActions expectError(ResultActions result, int status, String code) throws Exception {
		return result.andExpect(status().is(status))
			.andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_JSON))
			.andExpect(jsonPath("$.status").value(status))
			.andExpect(jsonPath("$.error").value(code))
			.andExpect(jsonPath("$.message").isString());
	}

	private ResultActions postJson(String body, RequestPostProcessor auth) throws Exception {
		return mvc.perform(post("/posts").with(auth).with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(body));
	}

	// == AC/DoD ==

	@ParameterizedTest(name = "TASK-72#2 GET /posts?{0} → 400 fields.{1}")
	@CsvSource(delimiter = '|', value = { "page=-1|page", "size=0|size", "size=51|size", "page=201&size=50|page",
			"sort=oldest|sort", "q=a|q", "page=x|page" })
	@DisplayName("TASK-72#2 목록 쿼리 파라미터 오류는 400 validation + fields{파라미터} 이고 서비스는 부르지 않는다")
	void listParameterErrors(String query, String field) throws Exception {
		expectError(mvc.perform(get("/posts?" + query)), 400, "validation").andExpect(jsonPath("$.fields." + field)
			.isString());
		verifyNoInteractions(posts);
	}

	@Test
	@DisplayName("TASK-72#2 목록: 익명 200, 기본값(page 0·size 20·latest), 태그·카테고리·검색어 정리, includeHidden 은 ADMIN 일 때만 참")
	void listPassesNormalizedQuery() throws Exception {
		when(posts.list(any(), anyInt(), anyInt())).thenReturn(new PageResponse<>(List.of(), 0, 20, 0, 0));

		mvc.perform(get("/posts").param("tag", "  Spring  Boot ").param("category", " free ").param("q", "  검색  ")
			.param("includeHidden", "true")).andExpect(status().isOk()).andExpect(jsonPath("$.items").isArray());
		mvc.perform(get("/posts").param("includeHidden", "true").param("sort", "POPULAR").param("tag", " ")
			.with(as(admin(9)))).andExpect(status().isOk());

		ArgumentCaptor<PostQuery> query = ArgumentCaptor.forClass(PostQuery.class);
		verify(posts, org.mockito.Mockito.times(2)).list(query.capture(), eq(0), eq(20));
		assertThat(query.getAllValues().get(0))
			.isEqualTo(new PostQuery("free", "spring boot", false, PostSort.LATEST, "검색"));
		assertThat(query.getAllValues().get(1)).isEqualTo(new PostQuery(null, null, true, PostSort.POPULAR, null));
	}

	@Test
	@DisplayName("TASK-72#2 상세: 익명은 VID 쿠키를 받고(운영 체인의 XSRF-TOKEN 쿠키와 같이), 집계되면 viewCount+1 로 200")
	void getCountsViewForAnonymous() throws Exception {
		when(posts.get(5L, null)).thenReturn(detail(5, false, false));
		when(views.record(eq(5L), anyString())).thenReturn(true);

		mvc.perform(get("/posts/5"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.viewCount").value(8))
			.andExpect(cookie().exists("VID"));
		ArgumentCaptor<String> key = ArgumentCaptor.forClass(String.class);
		verify(views).record(eq(5L), key.capture());
		assertThat(key.getValue()).startsWith("s:");
	}

	@Test
	@DisplayName("TASK-72#2 상세: 집계가 DB 오류로 실패해도 200(이번 조회는 세지 않음), 로그인 사용자 키는 u:<id>")
	void getIgnoresViewFailure() throws Exception {
		when(posts.get(5L, member(1))).thenReturn(detail(5, false, false));
		when(views.record(5L, "u:1")).thenThrow(new QueryTimeoutException("timeout"));

		mvc.perform(get("/posts/5").with(as(member(1))))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.viewCount").value(7))
			.andExpect(cookie().doesNotExist("VID"));
	}

	@Test
	@DisplayName("TASK-72#2 상세: 삭제·숨김 글(ADMIN 이 보는 경우)은 조회수를 세지 않는다, 집계 안 됨(false)은 그대로")
	void getSkipsCountingForDeletedOrHidden() throws Exception {
		when(posts.get(eq(5L), any())).thenReturn(detail(5, true, false));
		when(posts.get(eq(6L), any())).thenReturn(detail(6, false, true));
		when(posts.get(eq(7L), any())).thenReturn(detail(7, false, false));
		when(views.record(eq(7L), anyString())).thenReturn(false);

		mvc.perform(get("/posts/5").with(as(admin(9)))).andExpect(jsonPath("$.deleted").value(true));
		mvc.perform(get("/posts/6").with(as(admin(9)))).andExpect(jsonPath("$.hidden").value(true));
		mvc.perform(get("/posts/7")).andExpect(jsonPath("$.viewCount").value(7));
		verify(views, never()).record(eq(5L), anyString());
		verify(views, never()).record(eq(6L), anyString());
	}

	@Test
	@DisplayName("TASK-72#2 상세: 서비스의 404 post_not_found 는 같은 오류 본문으로, 경로 id 타입 오류는 400 validation fields.id")
	void getNotFoundAndBadId() throws Exception {
		when(posts.get(eq(404L), isNull())).thenThrow(PostService.notFound());

		expectError(mvc.perform(get("/posts/404")), 404, PostService.NOT_FOUND);
		expectError(mvc.perform(get("/posts/abc")), 400, "validation");
	}

	@Test
	@DisplayName("TASK-72#2 작성: 익명은 401 unauthorized(JSON), 로그인했어도 CSRF 토큰이 없으면 403 csrf")
	void createRequiresAuthAndCsrf() throws Exception {
		expectError(mvc.perform(post("/posts").with(xsrf()).contentType(MediaType.APPLICATION_JSON)
			.content("{\"title\":\"t\",\"content\":\"c\"}")), 401, "unauthorized");
		expectError(mvc.perform(post("/posts").with(as(member(1)))
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"title\":\"t\",\"content\":\"c\"}")), 403, "csrf");
		verifyNoInteractions(posts);
	}

	@ParameterizedTest(name = "TASK-72#2 작성 본문 {0} → 400 fields.{1}")
	@CsvSource(delimiter = '|', value = { "{\"content\":\"c\"}|title", "{\"title\":\"   \",\"content\":\"c\"}|title",
			"{\"title\":\"t\",\"content\":\"\"}|content", "{\"title\":\"t\",\"content\":\"c\",\"extra\":1}|extra",
			"{\"title\":\"t\",\"content\":\"c\",\"attachmentIds\":[null]}|attachmentIds[0]" })
	@DisplayName("TASK-72#2 작성 본문 검증·알 수 없는 필드는 400 validation + fields")
	void createBodyValidation(String body, String field) throws Exception {
		expectError(postJson(body, as(member(1))), 400, "validation")
			.andExpect(jsonPath("$.fields['" + field + "']").isString());
		verifyNoInteractions(posts);
	}

	@Test
	@DisplayName("TASK-72#2 작성 경계값: 제목 100자는 201 + Location, 101자는 400 fields.title, 태그 21개는 400 fields.tags")
	void createBounds() throws Exception {
		when(posts.create(eq(member(1)), any())).thenReturn(detail(5, false, false));

		postJson("{\"title\":\"" + "가".repeat(100) + "\",\"content\":\"c\"}", as(member(1)))
			.andExpect(status().isCreated())
			.andExpect(header().string(HttpHeaders.LOCATION, "http://localhost/posts/5"))
			.andExpect(jsonPath("$.id").value(5));
		expectError(postJson("{\"title\":\"" + "가".repeat(101) + "\",\"content\":\"c\"}", as(member(1))), 400,
				"validation").andExpect(jsonPath("$.fields.title").isString());
		String tags = String.join(",", java.util.Collections.nCopies(21, "\"t\""));
		expectError(postJson("{\"title\":\"t\",\"content\":\"c\",\"tags\":[" + tags + "]}", as(member(1))), 400,
				"validation").andExpect(jsonPath("$.fields.tags").isString());
	}

	@Test
	@DisplayName("TASK-72#2 작성: 서비스의 429 는 같은 오류 본문 + Retry-After")
	void createRateLimited() throws Exception {
		when(posts.create(any(), any())).thenThrow(new RateLimitedException(30, "요청이 너무 많습니다"));

		expectError(postJson("{\"title\":\"t\",\"content\":\"c\"}", as(member(1))), 429, RateLimitedException.CODE)
			.andExpect(header().string(HttpHeaders.RETRY_AFTER, "30"));
	}

	@Test
	@DisplayName("TASK-72#2 수정·삭제 인가: 없는 글은 권한보다 먼저 404, 남의 글은 403 forbidden, 작성자는 200/204, ADMIN 은 남의 글도 가능")
	void modifyAuthorization() throws Exception {
		when(posts.ownerOf(eq(404L), any())).thenThrow(PostService.notFound());
		when(posts.ownerOf(eq(5L), any())).thenReturn(1L);
		when(posts.update(eq(5L), any(), any())).thenReturn(detail(5, false, false));
		String body = "{\"title\":\"새 제목\"}";

		expectError(mvc.perform(patch("/posts/404").with(as(member(1))).with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)), 404, PostService.NOT_FOUND);
		expectError(mvc.perform(patch("/posts/5").with(as(member(2))).with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)), 403, "forbidden");
		expectError(mvc.perform(delete("/posts/5").with(as(member(2))).with(xsrf())), 403, "forbidden");
		mvc.perform(patch("/posts/5").with(as(member(1))).with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)).andExpect(status().isOk());
		mvc.perform(delete("/posts/5").with(as(admin(9))).with(xsrf()))
			.andExpect(status().isNoContent());
		verify(posts).delete(5L, admin(9));
		verify(posts, never()).delete(5L, member(2));
	}

	@Test
	@DisplayName("TASK-72#2 수정 본문: 빈 제목(\"\")·공백 본문은 400 validation, 생략은 허용")
	void updateBodyValidation() throws Exception {
		when(posts.ownerOf(eq(5L), any())).thenReturn(1L);

		expectError(mvc.perform(patch("/posts/5").with(as(member(1))).with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"title\":\"\",\"content\":\" \"}")), 400, "validation")
			.andExpect(jsonPath("$.fields.title").isString())
			.andExpect(jsonPath("$.fields.content").isString());
	}

	@Test
	@DisplayName("TASK-72#2 좋아요: 익명 401, 로그인 + CSRF 는 200 {liked, likeCount}, 취소도 200, 보이지 않는 글은 404")
	void likeEndpoints() throws Exception {
		when(likes.like(5L, member(1))).thenReturn(new LikeResponse(true, 3));
		when(likes.unlike(5L, member(1))).thenReturn(new LikeResponse(false, 2));
		when(likes.like(6L, member(1))).thenThrow(PostService.notFound());

		expectError(mvc.perform(post("/posts/5/like").with(xsrf())), 401, "unauthorized");
		mvc.perform(post("/posts/5/like").with(as(member(1))).with(xsrf()))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.liked").value(true))
			.andExpect(jsonPath("$.likeCount").value(3));
		mvc.perform(delete("/posts/5/like").with(as(member(1))).with(xsrf()))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.liked").value(false))
			.andExpect(jsonPath("$.likeCount").value(2));
		expectError(mvc.perform(post("/posts/6/like").with(as(member(1))).with(xsrf())), 404,
				PostService.NOT_FOUND);
	}

	@Test
	@DisplayName("TASK-72#2 TASK-2#B3 운영 체인: 정지 계정(세션)의 글쓰기·좋아요는 CSRF 가 맞아도 403 suspended 이고 서비스는 부르지 않는다, 읽기는 200")
	void suspendedSessionCannotWrite() throws Exception {
		AuthUser suspended = new AuthUser(1L, Role.USER, UserStatus.SUSPENDED);
		when(posts.get(5L, suspended)).thenReturn(detail(5, false, false));

		expectError(postJson("{\"title\":\"t\",\"content\":\"c\"}", as(suspended)), 403, "suspended");
		expectError(mvc.perform(post("/posts/5/like").with(as(suspended)).with(xsrf())), 403, "suspended");
		mvc.perform(get("/posts/5").with(as(suspended))).andExpect(status().isOk());
		verify(posts, never()).create(any(), any());
		verifyNoInteractions(likes);
	}

	@Test
	@DisplayName("TASK-72#2 TASK-24#2 운영 체인: 세션은 ADMIN 이어도 DB 에서 강등됐으면(CurrentUserFilter) includeHidden 은 거짓, 계정이 지워졌으면 쓰기는 401")
	void currentUserFilterRefreshesPrincipal() throws Exception {
		when(posts.list(any(), anyInt(), anyInt())).thenReturn(new PageResponse<>(List.of(), 0, 20, 0, 0));
		when(users.findRoleAndStatusById(9L)).thenReturn(Optional.of(new RoleAndStatus(Role.USER, UserStatus.ACTIVE)));
		when(users.findRoleAndStatusById(1L)).thenReturn(Optional.empty());

		mvc.perform(get("/posts").param("includeHidden", "true").with(as(admin(9)))).andExpect(status().isOk());
		expectError(postJson("{\"title\":\"t\",\"content\":\"c\"}", as(member(1))), 401, "unauthorized");

		ArgumentCaptor<PostQuery> query = ArgumentCaptor.forClass(PostQuery.class);
		verify(posts).list(query.capture(), eq(0), eq(20));
		assertThat(query.getValue().includeHidden()).isFalse();
	}

	@Test
	@DisplayName("TASK-72#2 TASK-3#3 운영 체인: Bearer 토큰 글쓰기는 CSRF 면제라 X-XSRF-TOKEN 없이 201, 세션 글쓰기는 CSRF 가 없으면 403 csrf")
	void bearerWriteIsCsrfExempt() throws Exception {
		when(posts.create(eq(member(1)), any())).thenReturn(detail(5, false, false));

		mvc.perform(post("/posts").with(bearer(member(1))).contentType(MediaType.APPLICATION_JSON)
			.content("{\"title\":\"t\",\"content\":\"c\"}")).andExpect(status().isCreated());
		expectError(mvc.perform(post("/posts").with(as(member(1))).contentType(MediaType.APPLICATION_JSON)
			.content("{\"title\":\"t\",\"content\":\"c\"}")), 403, "csrf");
	}

	// == Coverage ==

}
