// ---
// title: TagControllerSliceTest
// description: TagController(GET /tags)의 HTTP 계약 — limit 1~100 경계값 400, 접두어 정규화·LIKE 이스케이프 후 SQL 파라미터, 익명 200 응답 모양 — 을 @WebMvcTest 슬라이스로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 태그 목록의 limit 경계·접두어 처리·응답 모양은 통합 테스트(CategoryTagApiTest)로만 확인됐다(카드 AC 2).
// [동작] 준비: @WebMvcTest(TagController) + 운영 SecurityConfig 체인(support.SecuritySliceConfiguration — CurrentUserFilter·정지/step-up 쓰기 필터·Bearer·CSRF 쿠키·PUBLIC_GETS·/admin/**) + JdbcTemplate @MockitoBean(행 매퍼는 목 ResultSet 에 실제로 적용) →
//   실행: GET /tags?q=&limit= → 단언: 400 validation fields.limit, SQL 에 넘긴 LIKE 패턴·limit, 응답 [{name, postCount}].
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.tag.*"' — 결과는 카드 노트.
// [한계] 집계 SQL(보이는 글만·글 수 순·이름 순) 자체는 PostRepositoryJpaTest(저장소 슬라이스, 실제 PostgreSQL)가 본다.
// TASK-72: 태그 목록 컨트롤러 @WebMvcTest 슬라이스(JdbcTemplate 목)
package com.example.board.tag;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.sql.ResultSet;
import java.util.List;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

import com.example.board.support.SecuritySliceConfiguration;
import com.example.board.support.SecuritySliceSupport;

@Tag("slice")
@WebMvcTest(controllers = TagController.class)
@Import(SecuritySliceConfiguration.class)
class TagControllerSliceTest extends SecuritySliceSupport {

	@MockitoBean
	private JdbcTemplate jdbc;

	// == AC/DoD ==

	@ParameterizedTest(name = "TASK-72#2 GET /tags?limit={0} → 400 fields.limit")
	@ValueSource(strings = { "0", "-1", "101" })
	@DisplayName("TASK-72#2 태그 limit 경계값: 0·101 은 400 validation fields.limit, DB 를 보지 않는다")
	void limitBounds(String limit) throws Exception {
		mvc.perform(get("/tags").param("limit", limit))
			.andExpect(status().isBadRequest())
			.andExpect(jsonPath("$.error").value("validation"))
			.andExpect(jsonPath("$.fields.limit").isString());
		verifyNoInteractions(jdbc);
	}

	@Test
	@DisplayName("TASK-72#2 태그 목록: 익명 200, 접두어는 소문자·공백 정리 후 %·_·\\ 를 이스케이프해 접두 LIKE 로, limit 1·100 경계 허용")
	@SuppressWarnings("unchecked")
	void listPrefixAndShape() throws Exception {
		ResultSet row = mock(ResultSet.class);
		when(row.getString("name")).thenReturn("spring_boot");
		when(row.getLong("post_count")).thenReturn(4L);
		doAnswer(inv -> List.of(inv.<RowMapper<TagController.TagCount>>getArgument(1).mapRow(row, 0))).when(jdbc)
			.query(anyString(), any(RowMapper.class), eq("spring\\_b\\%%"), eq(100));

		mvc.perform(get("/tags").param("q", "  Spring_B% ").param("limit", "100"))
			.andExpect(status().isOk())
			.andExpect(jsonPath("$[0].name").value("spring_boot"))
			.andExpect(jsonPath("$[0].postCount").value(4));
		mvc.perform(get("/tags").param("limit", "1")).andExpect(status().isOk());
		mvc.perform(get("/tags")).andExpect(status().isOk());

		verify(jdbc).query(anyString(), any(RowMapper.class), eq("%"), eq(1));
		verify(jdbc).query(anyString(), any(RowMapper.class), eq("%"), eq(20));
	}

	// == Coverage ==

}
