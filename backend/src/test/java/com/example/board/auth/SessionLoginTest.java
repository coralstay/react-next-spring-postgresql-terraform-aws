// ---
// title: SessionLoginTest
// description: SessionLogin 의 세션 로그인(세션 ID 교체·SecurityContext 저장·요청 속성·CSRF 토큰 교체), 실패 뒤 인증 걷어 내기, 로그아웃 분기와 UserSessions 일괄 삭제를 목 저장소와 MockHttpServletRequest 로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 세션 로그인 순서(decision-5: 세션 ID 교체 → 컨텍스트 저장 → CSRF 교체)와 실패 시 걷어 내기(TASK-25)는 LoginTest·PhoneVerifyRecoveryTest(통합)로만 덮였다.
//   "이번 요청이 로그인하지 않았으면 기존 세션을 건드리지 않는다"는 분기를 직접 고정한다.
// [동작] 준비: SecurityContextRepository·CsrfTokenRepository·FindByIndexNameSessionRepository 목, MockHttpServletRequest(세션 있음·없음) →
//   실행: login·discardLogin·logout·deleteAll → 단언: 세션 ID 변화, 저장한 컨텍스트의 principal, 요청 속성, CSRF 저장 호출, 세션 속성·무효화.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] Spring Session JDBC 저장·쿠키 발급은 보지 않는다(통합 LoginTest·LogoutTest).
// TASK-72: SessionLogin·UserSessions 분기 단위 테스트(세션 고정 방지·걷어 내기·로그아웃)
package com.example.board.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.Map;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.security.web.context.SecurityContextRepository;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.security.web.csrf.CsrfTokenRepository;
import org.springframework.security.web.csrf.DefaultCsrfToken;
import org.springframework.session.FindByIndexNameSessionRepository;
import org.springframework.session.Session;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.user.User;

// == AC/DoD ==
/** TASK-72#1 SessionLogin·UserSessions 단위 테스트. */
class SessionLoginTest {

	SecurityContextRepository contexts;

	CsrfTokenRepository csrf;

	SessionLogin sessionLogin;

	MockHttpServletRequest request;

	MockHttpServletResponse response;

	User alice;

	final CsrfToken token = new DefaultCsrfToken("X-XSRF-TOKEN", "_csrf", "fresh");

	@BeforeEach
	void setUp() {
		contexts = mock(SecurityContextRepository.class);
		csrf = mock(CsrfTokenRepository.class);
		when(csrf.generateToken(any())).thenReturn(token);
		sessionLogin = new SessionLogin(contexts, csrf);
		request = new MockHttpServletRequest("POST", "/auth/login");
		response = new MockHttpServletResponse();
		alice = User.create("alice");
		ReflectionTestUtils.setField(alice, "id", 5L);
	}

	@AfterEach
	void clear() {
		SecurityContextHolder.clearContext();
	}

	@Test
	@DisplayName("TASK-72#1 로그인: 기존 세션이 있으면 세션 ID 를 바꾸고, AuthUser 컨텍스트를 저장하고, 요청 속성·새 CSRF 토큰을 남긴다")
	void loginRotatesSessionAndStoresContext() {
		MockHttpSession session = new MockHttpSession();
		request.setSession(session);
		String before = session.getId();

		sessionLogin.login(alice, true, request, response);

		assertThat(request.getSession(false).getId()).isNotEqualTo(before);
		ArgumentCaptor<SecurityContext> saved = ArgumentCaptor.forClass(SecurityContext.class);
		verify(contexts).saveContext(saved.capture(), eq(request), eq(response));
		assertThat(saved.getValue().getAuthentication().getPrincipal())
			.isEqualTo(new AuthUser(5L, alice.getRole(), alice.getStatus(), true));
		assertThat(SecurityContextHolder.getContext()).isSameAs(saved.getValue());
		assertThat(request.getAttribute(SessionLogin.LOGGED_IN_USER_ID)).isEqualTo(5L);
		verify(csrf).saveToken(token, request, response);
	}

	@Test
	@DisplayName("TASK-72#1 로그인: 세션이 없으면 ID 교체 없이(새 세션은 저장소가 만든다) 제한 없는 컨텍스트를 저장한다")
	void loginWithoutSession() {
		sessionLogin.login(alice, request, response);

		assertThat(request.getSession(false)).isNull();
		ArgumentCaptor<SecurityContext> saved = ArgumentCaptor.forClass(SecurityContext.class);
		verify(contexts).saveContext(saved.capture(), any(), any());
		assertThat(((AuthUser) saved.getValue().getAuthentication().getPrincipal()).stepUpRequired()).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#5 걷어 내기: 이번 요청이 로그인하지 않았으면 false, 기존 세션 인증은 그대로")
	void discardWithoutLoginKeepsSession() {
		MockHttpSession session = new MockHttpSession();
		session.setAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY, "existing");
		request.setSession(session);

		assertThat(sessionLogin.discardLogin(request)).isFalse();
		assertThat(session.getAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY))
			.isEqualTo("existing");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#5 걷어 내기: 로그인한 요청이면 컨텍스트·요청 속성·세션의 인증을 지우고 true(세션이 없어도 true)")
	void discardAfterLogin() {
		request.setSession(new MockHttpSession());
		sessionLogin.login(alice, request, response);
		request.getSession(false).setAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY, "ctx");

		assertThat(sessionLogin.discardLogin(request)).isTrue();
		assertThat(request.getAttribute(SessionLogin.LOGGED_IN_USER_ID)).isNull();
		assertThat(request.getSession(false).getAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY))
			.isNull();
		assertThat(SecurityContextHolder.getContext().getAuthentication()).isNull();

		MockHttpServletRequest noSession = new MockHttpServletRequest();
		noSession.setAttribute(SessionLogin.LOGGED_IN_USER_ID, 5L);
		assertThat(sessionLogin.discardLogin(noSession)).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 로그아웃: 세션을 무효화하고 CSRF 토큰을 지운다, 세션이 없어도 CSRF 는 지운다")
	void logoutInvalidatesSession() {
		MockHttpSession session = new MockHttpSession();
		request.setSession(session);

		sessionLogin.logout(request, response);
		assertThat(session.isInvalid()).isTrue();
		verify(csrf).saveToken(isNull(), eq(request), eq(response));

		MockHttpServletRequest noSession = new MockHttpServletRequest();
		sessionLogin.logout(noSession, response);
		verify(csrf).saveToken(isNull(), eq(noSession), eq(response));
		verify(contexts, never()).saveContext(any(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 UserSessions: principal name(사용자 id 문자열)으로 찾은 세션을 모두 지우고 개수를 돌려준다")
	@SuppressWarnings("unchecked")
	void userSessionsDeleteAll() {
		FindByIndexNameSessionRepository<Session> repository = mock(FindByIndexNameSessionRepository.class);
		when(repository.findByPrincipalName("5")).thenReturn(Map.of("s1", mock(Session.class), "s2", mock(Session.class)));

		assertThat(new UserSessions(repository).deleteAll(5L)).isEqualTo(2);
		verify(repository).deleteById("s1");
		verify(repository).deleteById("s2");
	}

	// == Coverage ==

}
