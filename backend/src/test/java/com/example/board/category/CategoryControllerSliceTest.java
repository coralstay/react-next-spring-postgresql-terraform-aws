// ---
// title: CategoryControllerSliceTest
// description: CategoryController(GET /categories)가 익명에게 정렬 순서대로 {id, slug, name, sortOrder, adminOnly} 를 돌려주고 쓰기 메서드는 막히는지 @WebMvcTest 슬라이스로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 카테고리 목록의 응답 모양(adminOnly 포함 — 프론트 작성 폼이 쓴다)과 공개 여부는 통합 테스트(CategoryTagApiTest)로만 확인됐다(카드 AC 2).
// [동작] 준비: @WebMvcTest(CategoryController) + 운영 SecurityConfig 체인(support.SecuritySliceConfiguration — CurrentUserFilter·정지/step-up 쓰기 필터·Bearer·CSRF 쿠키·PUBLIC_GETS·/admin/**) + CategoryRepository @MockitoBean → 실행: GET·POST /categories →
//   단언: 200 배열 순서·필드, 저장소의 정렬 메서드를 부르는지, 익명 POST 는 401.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.category.*"' — 결과는 카드 노트.
// [한계] 정렬 쿼리(sort_order, id) 자체는 CategoryRepositoryJpaTest(저장소 슬라이스)가 본다. 관리 API(AdminCategoryController)는 admin 묶음 몫이다.
// TASK-72: 카테고리 목록 컨트롤러 @WebMvcTest 슬라이스(저장소 목)
package com.example.board.category;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.support.SecuritySliceConfiguration;
import com.example.board.support.SecuritySliceSupport;

@Tag("slice")
@WebMvcTest(controllers = CategoryController.class)
@Import(SecuritySliceConfiguration.class)
class CategoryControllerSliceTest extends SecuritySliceSupport {

	@MockitoBean
	private CategoryRepository categories;

	private static Category category(long id, String slug, int sortOrder, boolean adminOnly) {
		Category category = Category.create(slug, slug + " 이름", sortOrder, adminOnly);
		ReflectionTestUtils.setField(category, "id", id);
		return category;
	}

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#2 카테고리 목록: 익명 200, 저장소의 (sort_order, id) 순서 그대로 {id, slug, name, sortOrder, adminOnly}")
	void list() throws Exception {
		when(categories.findAllByOrderBySortOrderAscIdAsc())
			.thenReturn(List.of(category(1, "notice", 0, true), category(2, "free", 10, false)));

		mvc.perform(get("/categories"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$.length()").value(2))
			.andExpect(jsonPath("$[0].slug").value("notice"))
			.andExpect(jsonPath("$[0].adminOnly").value(true))
			.andExpect(jsonPath("$[0].sortOrder").value(0))
			.andExpect(jsonPath("$[1].id").value(2))
			.andExpect(jsonPath("$[1].name").value("free 이름"))
			.andExpect(jsonPath("$[1].adminOnly").value(false));
	}

	@Test
	@DisplayName("TASK-72#2 카테고리 목록: 비었으면 200 [], 익명 POST 는 401 unauthorized(공개는 GET 만)")
	void emptyAndWriteBlocked() throws Exception {
		when(categories.findAllByOrderBySortOrderAscIdAsc()).thenReturn(List.of());

		mvc.perform(get("/categories")).andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(0));
		mvc.perform(post("/categories").with(xsrf()))
			.andExpect(status().isUnauthorized())
			.andExpect(jsonPath("$.error").value("unauthorized"));
	}

	// == Coverage ==

}
