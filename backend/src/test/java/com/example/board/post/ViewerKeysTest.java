// ---
// title: ViewerKeysTest
// description: ViewerKeys 가 로그인 사용자는 u:<id>, 익명은 VID 쿠키 SHA-256 키를 쓰고, 쿠키가 없거나 형식이 틀리면 HttpOnly·SameSite=Lax·30일 쿠키를 새로 발급하는지 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 방문자 키의 분기(로그인·유효 쿠키·쿠키 없음·형식 틀림·다른 이름 쿠키)와 쿠키 속성은 통합 테스트(PostViewTest)로만 덮였다(카드 AC 1).
// [동작] 준비: spring-test 의 MockHttpServletRequest·Response(스프링 컨텍스트 없음) → 실행: resolve(viewer, 요청, 응답) →
//   단언: 키 접두어·해시 길이·같은 VID 는 같은 키, Set-Cookie 유무와 속성(HttpOnly, SameSite=Lax, Path=/, Max-Age=30일, Secure 설정 반영).
// [확인] 이 파일. 실행 명령·결과는 PostServiceTest 와 같다(카드 노트).
// [한계] 브라우저가 쿠키를 실제로 되돌려 보내는지는 보지 않는다(E2E 몫).
// TASK-72: ViewerKeys 분기 단위 테스트(서블릿 목 요청·응답)
package com.example.board.post;

import static com.example.board.post.PostUnitFixtures.member;
import static org.assertj.core.api.Assertions.assertThat;

import jakarta.servlet.http.Cookie;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

class ViewerKeysTest {

	private static final String VALID_VID = "AAAAAAAAAAAAAAAAAAAAAA";

	private final ViewerKeys keys = new ViewerKeys(false);

	private final MockHttpServletRequest request = new MockHttpServletRequest();

	private final MockHttpServletResponse response = new MockHttpServletResponse();

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-72#1 로그인 사용자는 쿠키와 무관하게 u:<id>, 쿠키를 발급하지 않는다")
	void loggedIn() {
		request.setCookies(new Cookie(ViewerKeys.COOKIE, VALID_VID));

		assertThat(keys.resolve(member(7), request, response)).isEqualTo("u:7");
		assertThat(response.getHeaders(HttpHeaders.SET_COOKIE)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 익명 + 유효한 VID 쿠키: s:<SHA-256 hex 64자>, 같은 VID 는 같은 키, 새 쿠키 없음")
	void anonymousWithValidCookie() {
		request.setCookies(new Cookie("other", "x"), new Cookie(ViewerKeys.COOKIE, VALID_VID));

		String key = keys.resolve(null, request, response);

		assertThat(key).startsWith("s:").hasSize(2 + 64).doesNotContain(VALID_VID);
		assertThat(keys.resolve(null, request, new MockHttpServletResponse())).isEqualTo(key);
		assertThat(response.getHeaders(HttpHeaders.SET_COOKIE)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 익명 + 쿠키 없음: 22자 VID 를 HttpOnly·SameSite=Lax·Path=/·30일로 발급하고 그 해시를 키로 쓴다")
	void anonymousWithoutCookieIssues() {
		String key = keys.resolve(null, request, response);

		String setCookie = response.getHeader(HttpHeaders.SET_COOKIE);
		assertThat(setCookie).matches("VID=[A-Za-z0-9_-]{22}; .*").contains("HttpOnly", "SameSite=Lax", "Path=/",
				"Max-Age=" + ViewerKeys.COOKIE_MAX_AGE.toSeconds()).doesNotContain("Secure");
		String issued = setCookie.substring(4, 26);
		MockHttpServletRequest again = new MockHttpServletRequest();
		again.setCookies(new Cookie(ViewerKeys.COOKIE, issued));
		assertThat(keys.resolve(null, again, new MockHttpServletResponse())).isEqualTo(key);
	}

	@Test
	@DisplayName("TASK-72#1 익명 + 형식이 틀린 VID(길이·문자)·다른 이름 쿠키뿐: 새로 발급한다")
	void anonymousWithInvalidCookieIssues() {
		request.setCookies(new Cookie(ViewerKeys.COOKIE, "short"), new Cookie(ViewerKeys.COOKIE, "A".repeat(21) + "!"),
				new Cookie("vid", VALID_VID));

		keys.resolve(null, request, response);

		assertThat(response.getHeaders(HttpHeaders.SET_COOKIE)).singleElement().asString().startsWith("VID=");
	}

	@Test
	@DisplayName("TASK-72#1 app.security.cookie-secure=true 면 VID 쿠키에 Secure 가 붙는다")
	void secureCookie() {
		new ViewerKeys(true).resolve(null, request, response);

		assertThat(response.getHeader(HttpHeaders.SET_COOKIE)).contains("Secure");
	}

	// == Coverage ==

}
