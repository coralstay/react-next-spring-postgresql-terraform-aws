// ---
// title: SecuritySliceSupport
// description: 컨트롤러 @WebMvcTest 슬라이스의 상위 클래스 — 운영 보안 체인(SecuritySliceConfiguration)이 요구하는 저장소·세션·IdentityResolver 목과, DB 가 principal 과 같은 역할·상태를 돌려주는 기본 스텁, CSRF 더블 서브밋·Bearer·세션 요청 도우미
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
// [왜] 운영 체인의 CurrentUserFilter 는 요청마다 DB(UserRepository)에서 최신 역할·상태를 다시 읽는다. 슬라이스마다 목·스텁을 따로 두면 빠뜨린 슬라이스는 모든 인증 요청이
//   익명이 되고, spring-security-test 의 csrf() 는 운영 쿠키 저장소를 세션 저장소로 바꿔 끼워 캐시된 컨텍스트에 남는다(TASK-72 실측). 한곳에 둔다.
// [동작] @MockitoBean UserRepository·UserSessions·IdentityResolver. @BeforeEach: findRoleAndStatusById(id) 는 지금 SecurityContext 의 AuthUser 가 같은 id 면 그 역할·상태
//   (= DB 가 principal 과 같다), 아니면 비어 있음. findStatusById 는 ACTIVE. 도우미: xsrf()(XSRF-TOKEN 쿠키 = X-XSRF-TOKEN 헤더), bearer(AuthUser)(실제 서명 토큰),
//   session(AuthUser)(SecurityContext 를 담은 세션). @DirtiesContext(AFTER_CLASS) 로 클래스마다 컨텍스트를 닫는다(전체 실행의 힙). 하위 클래스는 @WebMvcTest(controllers) 와 @Import(SecuritySliceConfiguration) 를 단다.
// [확인] 이 클래스를 상속한 슬라이스들이 통과하면 맞다(gradle test -PtestLayer=slice). 결과는 TASK-72 카드 노트.
// [한계] DB 최신 상태가 principal 과 다른 경우(강등·정지 직후)는 기본 스텁이 만들지 않는다 — 필요한 테스트가 직접 스텁하고, 실제 경로는 RoleFreshnessTest(통합)가 본다.
// TASK-72: 컨트롤러 슬라이스 공용 목·도우미(운영 보안 체인용, 테스트 메서드 없음)
package com.example.board.support;

import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.when;

import java.util.Arrays;
import java.util.Optional;

import jakarta.servlet.http.Cookie;

import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.context.SecurityContextImpl;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

import com.example.board.auth.AuthUser;
import com.example.board.auth.AuthUserAuthentication;
import com.example.board.auth.UserSessions;
import com.example.board.auth.identity.IdentityResolver;
import com.example.board.auth.jwt.JwtTokenService;
import com.example.board.user.UserRepository;
import com.example.board.user.UserRepository.RoleAndStatus;
import com.example.board.user.UserStatus;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/**
 * 운영 보안 체인을 쓰는 컨트롤러 슬라이스의 공용 목·도우미. 클래스가 끝나면 컨텍스트를 닫는다(@Inherited) — 운영 체인을 올린 슬라이스 컨텍스트 16개가
 * 캐시에 남으면 전체 실행(make test·test-coverage)의 힙이 모자라 시간 민감 통합 테스트(DbFailureTest 기동 등)가 흔들렸다(TASK-72 실측).
 */
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
public abstract class SecuritySliceSupport {

	public static final String XSRF = "slice-xsrf-token";

	@Autowired
	protected MockMvc mvc;

	@Autowired
	protected JwtTokenService jwt;

	@MockitoBean
	protected UserRepository users;

	@MockitoBean
	protected UserSessions userSessions;

	@MockitoBean
	protected IdentityResolver identityResolver;

	@BeforeEach
	void principalMatchesDatabase() {
		when(users.findRoleAndStatusById(anyLong())).thenAnswer(invocation -> {
			Long id = invocation.getArgument(0);
			Authentication current = SecurityContextHolder.getContext().getAuthentication();
			if (current != null && current.getPrincipal() instanceof AuthUser user && id.equals(user.id())) {
				return Optional.of(new RoleAndStatus(user.role(), user.status()));
			}
			return Optional.empty();
		});
		when(users.findStatusById(anyLong())).thenReturn(Optional.of(UserStatus.ACTIVE));
	}

	/**
	 * 운영 CookieCsrfTokenRepository 를 지나는 더블 서브밋(XSRF-TOKEN 쿠키 = X-XSRF-TOKEN 헤더). spring-security-test 의 csrf() 는 체인의
	 * 저장소를 세션 저장소(X-CSRF-TOKEN)로 바꿔 끼워 캐시된 컨텍스트에 남으므로 쓰지 않는다.
	 */
	public static RequestPostProcessor xsrf() {
		return request -> {
			Cookie[] old = request.getCookies();
			Cookie[] cookies = old == null ? new Cookie[1] : Arrays.copyOf(old, old.length + 1);
			cookies[cookies.length - 1] = new Cookie("XSRF-TOKEN", XSRF);
			request.setCookies(cookies);
			request.addHeader("X-XSRF-TOKEN", XSRF);
			return request;
		};
	}

	/** 실제 서명한 access 토큰을 Authorization 헤더로(Bearer 경로 — CSRF 면제). */
	protected RequestPostProcessor bearer(AuthUser user) {
		String token = jwt.issueAccessToken(user);
		return request -> {
			request.addHeader("Authorization", "Bearer " + token);
			return request;
		};
	}

	/** SecurityContext 를 담은 세션(세션 로그인한 브라우저). */
	public static MockHttpSession session(AuthUser user) {
		MockHttpSession session = new MockHttpSession();
		session.setAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY,
				new SecurityContextImpl(AuthUserAuthentication.of(user)));
		return session;
	}

	/** 세션 로그인한 사용자로 요청(운영 세션 경로 — CSRF 대상). spring-security-test 의 authentication() 대신 쓴다. */
	public static RequestPostProcessor login(AuthUser user) {
		MockHttpSession session = session(user);
		return request -> {
			request.setSession(session);
			return request;
		};
	}

}
