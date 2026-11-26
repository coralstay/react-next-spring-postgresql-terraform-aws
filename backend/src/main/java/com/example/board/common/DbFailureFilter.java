// ---
// title: DbFailureFilter
// description: 필터 단계(Spring Session 조회·저장 등)에서 난 DB 장애·락·타임아웃을 /error 를 거치지 않고 바로 JSON 오류로 내는 최외곽 필터
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 필터 단계(Spring Session 의 세션 조회·저장, 정지 계정 확인 등)에서 난 DB 장애·락·타임아웃을 `DbErrors` 의 JSON 으로 바로 낸다
// (TASK-23#1, B2). 컨테이너의 `/error` 로 넘기면 오류 디스패치가 같은 필터(세션 조회)를 다시 거치며 또 실패해서 HTML 500 이
// 나간다. 그래서 모든 필터보다 바깥에서 받는다. MVC 안의 DB 오류는 `ApiExceptionHandler` 가 이미 같은 코드로 바꾼다.
package com.example.board.common;

import java.io.IOException;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.MediaType;
import org.springframework.web.filter.OncePerRequestFilter;

import tools.jackson.databind.json.JsonMapper;

public class DbFailureFilter extends OncePerRequestFilter {

	private static final Logger log = LoggerFactory.getLogger(DbFailureFilter.class);

	private final JsonMapper json;

	public DbFailureFilter(JsonMapper json) {
		this.json = json;
	}

	@Override
	protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
			throws ServletException, IOException {
		try {
			chain.doFilter(request, response);
		}
		catch (ServletException | IOException | RuntimeException ex) {
			ApiException db = DbErrors.classify(ex);
			if (db == null || response.isCommitted()) {
				throw ex;
			}
			log.warn("DB 오류 {} (SQLState {}, 필터 단계): {} {}", db.getError(), SqlErrors.sqlState(ex),
					request.getMethod(), request.getRequestURI());
			response.resetBuffer();  // ---- 1
			response.setStatus(db.getStatus().value());
			response.setContentType(MediaType.APPLICATION_JSON_VALUE);
			response.getOutputStream()
				.write(json.writeValueAsBytes(ApiErrors.body(db.getStatus(), db.getError(), db.getMessage(), null)));
		}
		finally {
			DbErrors.clearSessionTimedOut();  // ---- 2
		}
	}

}

// ======== 노트 ========
// 1 /error 로 넘기지 않고 직접 응답
//   설명: /error 디스패치는 같은 필터(세션 조회)를 다시 거쳐 또 실패하고 HTML 500 이 나가므로, 버퍼를 비우고 여기서 JSON 을 바로 쓴다.
//   관련: TASK-23#1, DbErrors
// 2 요청 끝에 세션 타임아웃 표시 정리
//   설명: DbSessionTimeoutOverride 가 이 스레드에 남긴 표시를 요청마다 지워, 같은 스레드를 쓰는 다음 요청이 잘못 db_timeout 으로 분류되지 않게 한다.
//   관련: DbSessionTimeoutOverride
//   개념: ThreadLocal 정리
