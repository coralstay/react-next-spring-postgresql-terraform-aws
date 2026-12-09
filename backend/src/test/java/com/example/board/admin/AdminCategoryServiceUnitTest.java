// ---
// title: AdminCategoryServiceUnitTest
// description: AdminCategoryService 의 만들기·고치기·지우기 분기(slug 중복 409, 유니크 제약 경쟁 → slug_taken, 다른 무결성 위반은 다시 던짐, 맨 뒤 정렬 값의 상·하한 경계, 부분 수정, 없는 카테고리 404, 감사 기록)를 목 저장소로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카테고리 관리의 분기는 AdminCategoryApiTest·AdminCategorySortOrderTest(전체 기동)로만 덮였다. 카드 AC 1:
//   sortOrder 생략 때 "최대 + 1" 의 경계(빈 표·상한 10000·int 최댓값·음수), slug 경쟁, 부분 수정.
// [동작] 준비: CategoryRepository·AdminAudit 목 → 실행: create·update·delete → 단언: 저장한 Category 필드, ApiException 상태·코드,
//   감사 기록 인자. 유니크 위반은 Hibernate ConstraintViolationException(제약 이름)을 DataIntegrityViolationException 으로 감싸 흉내 낸다.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.admin.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 실제 유니크 제약 이름(V5 categories_slug_uk)과 맞는지는 AdminCategoryIntegrityTest(통합)가 본다.
// TASK-72: AdminCategoryService 분기 단위 테스트
package com.example.board.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.sql.SQLException;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicLong;

import org.hibernate.exception.ConstraintViolationException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.AuthUser;
import com.example.board.category.Category;
import com.example.board.category.CategoryController.CategoryResponse;
import com.example.board.category.CategoryRepository;
import com.example.board.common.ApiException;
import com.example.board.user.Role;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#1 AdminCategoryService 단위. */
class AdminCategoryServiceUnitTest {

	private static final AuthUser ADMIN = new AuthUser(1L, Role.ADMIN, UserStatus.ACTIVE);

	private CategoryRepository categories;

	private AdminAudit audit;

	private AdminCategoryService service;

	private final AtomicLong ids = new AtomicLong(10);

	@BeforeEach
	void setUp() {
		categories = mock(CategoryRepository.class);
		audit = mock(AdminAudit.class);
		service = new AdminCategoryService(categories, audit);
		when(categories.saveAndFlush(any(Category.class))).thenAnswer(call -> {
			Category category = call.getArgument(0);
			if (category.getId() == null) {
				ReflectionTestUtils.setField(category, "id", ids.incrementAndGet());
			}
			return category;
		});
	}

	private Category existing(long id, String slug) {
		Category category = Category.create(slug, "이름", 3, false);
		ReflectionTestUtils.setField(category, "id", id);
		when(categories.findById(id)).thenReturn(Optional.of(category));
		return category;
	}

	private static DataIntegrityViolationException violation(String constraint) {
		return new DataIntegrityViolationException("dup",
				new ConstraintViolationException("dup", new SQLException("dup", "23505"), constraint));
	}

	private static ApiException apiError(Runnable call) {
		try {
			call.run();
		}
		catch (ApiException ex) {
			return ex;
		}
		throw new AssertionError("ApiException 이 나지 않았다");
	}

	@Test
	@DisplayName("TASK-72#1 만들기: 이미 있는 slug 는 409 slug_taken 이고 저장·감사가 없다")
	void createSlugTaken() {
		when(categories.existsBySlug("news")).thenReturn(true);
		ApiException ex = apiError(() -> service.create(ADMIN, new AdminCategoryRequests.Create("news", "뉴스", 1, null)));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.CONFLICT);
		assertThat(ex.getError()).isEqualTo(AdminCategoryService.SLUG_TAKEN);
		verify(categories, never()).saveAndFlush(any());
		verifyNoInteractions(audit);
	}

	@Test
	@DisplayName("TASK-72#1 만들기: 이름 앞뒤 공백을 자르고, adminOnly 생략은 false, 준 sortOrder 는 그대로, 감사 CATEGORY_CREATE")
	void createWithExplicitOrder() {
		CategoryResponse response = service.create(ADMIN, new AdminCategoryRequests.Create("news", "  뉴스 ", 7, null));
		assertThat(response.name()).isEqualTo("뉴스");
		assertThat(response.sortOrder()).isEqualTo(7);
		assertThat(response.adminOnly()).isFalse();
		verify(categories, never()).findMaxSortOrder();
		verify(audit).record(1L, AdminAction.Type.CATEGORY_CREATE, response.id(), null);
	}

	@ParameterizedTest(name = "TASK-72#1 sortOrder 생략: 현재 최대 {0} → 맨 뒤 {1}(하한 0·상한 10000, 오버플로 없음)")
	@CsvSource(value = { "null, 0", "5, 6", "9999, 10000", "10000, 10000", "2147483647, 10000", "-5, 0" },
			nullValues = "null")
	void createAppendsAtEnd(Integer max, int expected) {
		when(categories.findMaxSortOrder()).thenReturn(max);
		assertThat(service.create(ADMIN, new AdminCategoryRequests.Create("tail", "끝", null, true)).sortOrder())
			.isEqualTo(expected);
	}

	@Test
	@DisplayName("TASK-72#1 만들기 경쟁: 저장 때 slug 유니크 제약(categories_slug_uk) 위반은 409 slug_taken, 다른 제약 위반은 그대로 던진다")
	void createRaceOnUniqueConstraint() {
		when(categories.saveAndFlush(any(Category.class))).thenThrow(violation(AdminCategoryService.SLUG_UNIQUE));
		assertThat(apiError(() -> service.create(ADMIN, new AdminCategoryRequests.Create("a1", "가", 1, false))).getError())
			.isEqualTo(AdminCategoryService.SLUG_TAKEN);

		when(categories.saveAndFlush(any(Category.class))).thenThrow(violation("categories_other_ck"));
		assertThatThrownBy(() -> service.create(ADMIN, new AdminCategoryRequests.Create("a2", "나", 1, false)))
			.isInstanceOf(DataIntegrityViolationException.class);
		verifyNoInteractions(audit);
	}

	@Test
	@DisplayName("TASK-72#1 고치기: 없는 카테고리는 404 category_not_found")
	void updateMissing() {
		when(categories.findById(9L)).thenReturn(Optional.empty());
		ApiException ex = apiError(
				() -> service.update(ADMIN, 9L, new AdminCategoryRequests.Update(null, "x", null, null)));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
		assertThat(ex.getError()).isEqualTo("category_not_found");
	}

	@Test
	@DisplayName("TASK-72#1 고치기: 다른 slug 로 바꾸는데 이미 있으면 409, 같은 slug 를 다시 보내면 중복 검사 없이 통과")
	void updateSlug() {
		existing(3L, "news");
		when(categories.existsBySlug("blog")).thenReturn(true);
		assertThat(apiError(() -> service.update(ADMIN, 3L, new AdminCategoryRequests.Update("blog", null, null, null)))
			.getError()).isEqualTo(AdminCategoryService.SLUG_TAKEN);

		assertThat(service.update(ADMIN, 3L, new AdminCategoryRequests.Update("news", null, null, null)).slug())
			.isEqualTo("news");
		verify(categories, never()).existsBySlug("news");
	}

	@Test
	@DisplayName("TASK-72#1 고치기는 부분 수정: 보낸 필드만 바꾸고(이름은 공백 자름) 감사 CATEGORY_UPDATE")
	void updatePartial() {
		existing(3L, "news");
		CategoryResponse response = service.update(ADMIN, 3L,
				new AdminCategoryRequests.Update(null, " 새 이름 ", null, true));
		assertThat(response.slug()).isEqualTo("news");
		assertThat(response.name()).isEqualTo("새 이름");
		assertThat(response.sortOrder()).isEqualTo(3);
		assertThat(response.adminOnly()).isTrue();
		verify(audit).record(1L, AdminAction.Type.CATEGORY_UPDATE, 3L, null);
		verify(categories, never()).existsBySlug(anyString());
	}

	@Test
	@DisplayName("TASK-72#1 지우기: 없는 카테고리는 404, 있으면 지우고 flush 한 뒤 감사 CATEGORY_DELETE(사유에 slug)")
	void delete() {
		when(categories.findById(9L)).thenReturn(Optional.empty());
		assertThat(apiError(() -> service.delete(ADMIN, 9L)).getStatus()).isEqualTo(HttpStatus.NOT_FOUND);

		Category category = existing(3L, "news");
		service.delete(ADMIN, 3L);
		verify(categories).delete(category);
		verify(categories).flush();
		verify(audit).record(1L, AdminAction.Type.CATEGORY_DELETE, 3L, "slug=news");
	}

	// == Coverage ==

}
