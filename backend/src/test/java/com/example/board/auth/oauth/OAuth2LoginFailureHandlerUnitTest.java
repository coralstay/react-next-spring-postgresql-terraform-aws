// ---
// title: OAuth2LoginFailureHandlerUnitTest
// description: OAuth 로그인 실패 처리(OAuth2LoginFailureHandler·OAuth2Logs·OAuth2Redirects)의 분기 — 원인 사슬의 오류 코드 고르기와 모양 검사, 연결 모드면 계정 화면·아니면 로그인 화면으로 보내기, 등록 id 정리, 로그용 HTTP 상태·예외 사슬 — 을 스프링 없이 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
// [왜] OAuth 실패 처리는 OAuth2CallbackFailureTest·OAuth2FailureLogTest(전체 기동 + stub 제공자)로만 덮였다. 오류 코드가 리다이렉트 URL 에 그대로
//   들어가므로(?error=) 모양이 이상한 코드는 일반 코드로 바꾸는 분기, 연결 모드 분기, 로그 사슬의 깊이 상한을 경계값까지 단위로 고정한다(카드 AC 1, AC 4).
// [동작] 준비: MockHttpServletRequest(세션에 LinkIntent 유무, 요청 경로), 예외 사슬 표 → 실행: onAuthenticationFailure·errorCode·OAuth2Logs
//   → 단언: Location 헤더(경로·error 값), 세션에서 LinkIntent 가 지워졌는지, 오류 코드, 로그 문자열.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.oauth.OAuth2LoginFailureHandlerUnitTest"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 실제 제공자 응답·Spring Security 가 어떤 예외로 감싸는지는 통합 테스트(OAuth2ProviderFailureTest 등)가 본다. 로그에 비밀이 없는지는 OAuth2FailureLogTest.
// TASK-72: OAuth 로그인 실패 처리 분기 단위 테스트
package com.example.board.auth.oauth;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.oauth2.core.OAuth2AuthenticationException;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.web.client.HttpClientErrorException;

// == AC/DoD ==
/** TASK-72#1 OAuth 로그인 실패 처리 단위. */
class OAuth2LoginFailureHandlerUnitTest {

	final OAuth2Redirects redirects = new OAuth2Redirects(new PublicUrls("https://board.test"),
			new OAuth2Properties(null, null, null, null));

	final OAuth2LoginFailureHandler handler = new OAuth2LoginFailureHandler(redirects);

	static OAuth2AuthenticationException oauth2(String code) {
		return new OAuth2AuthenticationException(new OAuth2Error(code));
	}

	static MockHttpServletRequest callback(String uri) {
		MockHttpServletRequest request = new MockHttpServletRequest("GET", uri);
		request.setRequestURI(uri);
		return request;
	}

	@ParameterizedTest(name = "TASK-72#1 code [{0}] → {1}")
	@CsvSource({ "access_denied, access_denied", "invalid_token_response, invalid_token_response", "a1_b2, a1_b2",
			"Access_Denied, oauth2_failed", "bad-code, oauth2_failed", "'with space', oauth2_failed",
			"'<script>', oauth2_failed" })
	@DisplayName("TASK-72#1 TASK-25 오류 코드: 소문자·숫자·밑줄 1~64자만 그대로, 그 밖의 모양은 일반 코드 oauth2_failed")
	void errorCodeShape(String code, String expected) {
		assertThat(OAuth2LoginFailureHandler.errorCode(oauth2(code))).isEqualTo(expected);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25 오류 코드: 64자까지는 그대로, 65자는 일반 코드")
	void errorCodeLengthBoundary() {
		assertThat(OAuth2LoginFailureHandler.errorCode(oauth2("a".repeat(64)))).isEqualTo("a".repeat(64));
		assertThat(OAuth2LoginFailureHandler.errorCode(oauth2("a".repeat(65)))).isEqualTo("oauth2_failed");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25 오류 코드: 원인 사슬에서 처음 만나는 OAuth2 예외의 코드, 없으면 일반 코드")
	void errorCodeFromCauseChain() {
		BadCredentialsException wrapped = new BadCredentialsException("x",
				new IllegalStateException("y", oauth2("invalid_user_info_response")));

		assertThat(OAuth2LoginFailureHandler.errorCode(wrapped)).isEqualTo("invalid_user_info_response");
		assertThat(OAuth2LoginFailureHandler.errorCode(new BadCredentialsException("x"))).isEqualTo("oauth2_failed");
		assertThat(OAuth2LoginFailureHandler.errorCode(null)).isEqualTo("oauth2_failed");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4 로그인 모드: 세션에 연결 의도가 없으면 로그인 콜백 화면으로 ?error=코드")
	void loginModeRedirect() throws Exception {
		MockHttpServletResponse response = new MockHttpServletResponse();

		handler.onAuthenticationFailure(callback("/login/oauth2/code/google"), response, oauth2("access_denied"));

		assertThat(response.getRedirectedUrl()).isEqualTo("https://board.test/auth/callback/?error=access_denied");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4#3 연결 모드: 세션의 연결 의도를 꺼내 지우고 계정 화면으로 ?error=코드")
	void linkModeRedirectConsumesIntent() throws Exception {
		MockHttpServletRequest request = callback("/login/oauth2/code/github");
		LinkIntent.start(request, new LinkIntent(1L, "github", Instant.parse("2026-12-09T00:10:00Z")));
		MockHttpServletResponse response = new MockHttpServletResponse();

		handler.onAuthenticationFailure(request, response, new BadCredentialsException("x"));

		assertThat(response.getRedirectedUrl()).isEqualTo("https://board.test/account/?error=oauth2_failed");
		assertThat(request.getSession(false).getAttribute(LinkIntent.SESSION_ATTRIBUTE)).isNull();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4 세션 속성이 LinkIntent 가 아니면(옛 직렬화 등) 로그인 모드로 보고 속성은 지운다")
	void foreignSessionAttributeIsLoginMode() throws Exception {
		MockHttpServletRequest request = callback("/login/oauth2/code/kakao");
		request.getSession(true).setAttribute(LinkIntent.SESSION_ATTRIBUTE, "garbage");
		MockHttpServletResponse response = new MockHttpServletResponse();

		handler.onAuthenticationFailure(request, response, oauth2("server_error"));

		assertThat(response.getRedirectedUrl()).isEqualTo("https://board.test/auth/callback/?error=server_error");
		assertThat(request.getSession(false).getAttribute(LinkIntent.SESSION_ATTRIBUTE)).isNull();
	}

	@ParameterizedTest(name = "TASK-72#1 uri [{0}]")
	@ValueSource(strings = { "/login/oauth2/code/google", "/login/oauth2/code/", "/login/oauth2/code/<x>",
			"/login/oauth2/code/" + "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" })
	@DisplayName("TASK-72#1 TASK-25#2 요청 경로의 등록 id 가 비거나 모양이 이상해도(사용자 입력) 처리는 같고 리다이렉트만 한다")
	void oddRegistrationIdStillRedirects(String uri) throws Exception {
		MockHttpServletResponse response = new MockHttpServletResponse();

		handler.onAuthenticationFailure(callback(uri), response, oauth2("access_denied"));

		assertThat(response.getStatus()).isEqualTo(HttpStatus.FOUND.value());
		assertThat(response.getRedirectedUrl()).endsWith("?error=access_denied");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#2 로그 HTTP 상태: 사슬에 제공자 HTTP 오류가 있으면 \" status=코드\", 없으면 빈 문자열")
	void logHttpStatus() {
		Exception withStatus = new BadCredentialsException("x",
				new IllegalStateException(HttpClientErrorException.create(HttpStatus.UNAUTHORIZED, "u", HttpHeaders.EMPTY, new byte[0], null)));

		assertThat(OAuth2Logs.httpStatus(withStatus)).isEqualTo(" status=401");
		assertThat(OAuth2Logs.httpStatus(new BadCredentialsException("x"))).isEmpty();
		assertThat(OAuth2Logs.httpStatus(null)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#2 로그 예외 사슬: 클래스 이름만 <- 로 잇고 8단계에서 자른다, 9단계 아래의 HTTP 상태는 보지 않는다")
	void logCausesDepthCap() {
		Throwable chain = HttpClientErrorException.create(HttpStatus.FORBIDDEN, "f", HttpHeaders.EMPTY, new byte[0], null);
		for (int i = 0; i < 8; i++) {
			chain = new IllegalStateException("level " + i, chain);
		}

		assertThat(OAuth2Logs.causes(chain).split(" <- ")).hasSize(8).containsOnly("IllegalStateException");
		assertThat(OAuth2Logs.httpStatus(chain)).isEmpty();
		assertThat(OAuth2Logs.causes(new BadCredentialsException("x", new IllegalStateException("y"))))
			.isEqualTo("BadCredentialsException <- IllegalStateException");
	}

	@ParameterizedTest(name = "TASK-72#1 {0}")
	@CsvSource({ "login-ok, https://board.test/auth/callback/?status=ok",
			"login-failed, https://board.test/auth/callback/?error=access_denied",
			"linked, https://board.test/account/?linked=google",
			"link-failed, https://board.test/account/?error=access_denied" })
	@DisplayName("TASK-72#1 TASK-4 리다이렉트 주소: 공개 주소 + 설정 경로 + 쿼리 하나")
	void redirectUrls(String kind, String expected) {
		String actual = switch (kind) {
			case "login-ok" -> redirects.loginSucceeded();
			case "login-failed" -> redirects.loginFailed("access_denied");
			case "linked" -> redirects.linked("google");
			default -> redirects.linkFailed("access_denied");
		};
		assertThat(actual).isEqualTo(expected);
	}

	// == Coverage ==

}
