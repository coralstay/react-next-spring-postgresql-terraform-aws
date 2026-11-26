// ---
// title: OAuth2LoginSuccessHandler
// description: OAuth 콜백 성공 뒤 제공자 응답으로 계정을 찾거나 만들어 SessionLogin 세션을 열거나(로그인 모드) 현재 사용자에게 identity 를 붙이는(연결 모드) 핸들러
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] OAuth 콜백 성공(토큰 교환, id_token·userinfo 검증까지 끝남) 뒤의 처리.
// 스프링이 만든 `OAuth2AuthenticationToken` 은 세션에 저장하지 않는다(로그인 필터의 저장소를 Null 로 바꿈,
// `OAuth2LoginCustomizer`). 대신 제공자 응답을 매퍼로 정규화하고 `IdentityResolver` 로 우리 계정을 찾거나 만든 뒤,
// LOCAL 로그인과 같은 `SessionLogin` 으로 세션을 만든다(세션 ID 교체 + `AuthUser` 저장 + CSRF 토큰 교체). 그래서
// 이후 요청의 principal 은 수단과 상관없이 항상 `AuthUser` 다.
// SUSPENDED 계정은 세션을 만들지 않고 `?error=suspended` 로 돌려보낸다.
// 휴대폰 로그인의 제한 세션(TASK-7 B4)에서 로그인 모드로 들어오면, 찾은 계정으로 `SessionLogin` 이 제한 없는 새 세션을
// 만든다 — 같은 계정의 소셜·Cognito identity 로 로그인하는 것이 곧 step-up 이다.
// 연결 모드(세션에 `LinkIntent`): 로그인하지 않고, 세션의 현재 사용자(로그인 필터가 세션의 SecurityContext 를
// 건드리지 않으므로 그대로 남아 있다)에게 identity 를 붙인 뒤 계정 화면으로 보낸다. 플래그가 그 사용자·제공자의 것이 아니거나
// 만료됐으면 `link_expired`, 이미 다른 계정의 identity 면 `identity_in_use`(B2), 정지 계정이면 `suspended`.
// 예외(TASK-25#1, BE-19): 계정 처리(DB 오류 등) 중 예외가 나면 500 JSON 대신 프론트로 302 `?error=server_error`
// (로그인은 로그인 콜백, 연결은 계정 화면 — B1 브라우저 흐름은 어떤 실패에도 프론트로 돌아간다). 모드는 연결 플래그를 꺼낸 결과로 정하고, 꺼내기
// 자체가 실패하면 로그인 콜백으로 보낸다. 이번 요청이 세션 로그인까지 한 뒤 실패했을 때만 그 인증을 걷어 낸다(`SessionLogin#discardLogin`) —
// 그 전에 실패했으면 기존 세션(제한 세션, 연결하려던 로그인 사용자)은 그대로 남는다. 로그는 ERROR 한 줄(등록 id·모드·예외 클래스 사슬)이고 메시지·이메일·토큰 같은 값은 싣지 않는다.
package com.example.board.auth.oauth;

import java.io.IOException;
import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;

import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.client.authentication.OAuth2AuthenticationToken;
import org.springframework.security.web.authentication.AuthenticationSuccessHandler;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;

import com.example.board.auth.AuthUser;
import com.example.board.auth.SessionLogin;
import com.example.board.auth.identity.IdentityInUseException;
import com.example.board.auth.identity.IdentityResolver;
import com.example.board.security.StepUpRequiredException;
import com.example.board.user.User;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

public final class OAuth2LoginSuccessHandler implements AuthenticationSuccessHandler {

	public static final String SUSPENDED = "suspended";

	public static final String INVALID_USER_INFO = "invalid_user_info";

	public static final String LINK_EXPIRED = "link_expired";

	public static final String SERVER_ERROR = "server_error";

	private static final Log log = LogFactory.getLog(OAuth2LoginSuccessHandler.class);

	private final Map<String, OAuth2UserInfoMapper> mappers;

	private final IdentityResolver resolver;

	private final SessionLogin sessionLogin;

	private final OAuth2Redirects redirects;

	private final UserRepository users;

	/** 연결 플래그(LinkIntent) 만료 판정 시각 (TASK-23#6). */
	private final Clock clock;

	public OAuth2LoginSuccessHandler(List<OAuth2UserInfoMapper> mappers, IdentityResolver resolver,
			SessionLogin sessionLogin, OAuth2Redirects redirects, UserRepository users, Clock clock) {
		this.clock = clock;
		this.mappers = mappers.stream()
			.collect(Collectors.toUnmodifiableMap(OAuth2UserInfoMapper::registrationId, Function.identity()));
		this.resolver = resolver;
		this.sessionLogin = sessionLogin;
		this.redirects = redirects;
		this.users = users;
	}

	@Override
	public void onAuthenticationSuccess(HttpServletRequest request, HttpServletResponse response,
			Authentication authentication) throws IOException {
		SecurityContextHolder.clearContext();  // ---- 1
		OAuth2AuthenticationToken token = (OAuth2AuthenticationToken) authentication;
		String registrationId = token.getAuthorizedClientRegistrationId();
		Mode mode = Mode.UNKNOWN;  // ---- 2
		String location;
		try {
			LinkIntent intent = LinkIntent.take(request);
			mode = intent != null ? Mode.LINK : Mode.LOGIN;
			location = intent != null ? link(intent, registrationId, userInfo(token), request)
					: login(userInfo(token), request, response);
		}
		catch (RuntimeException ex) {
			log.error("OAuth 콜백 처리 실패 → ?error=" + SERVER_ERROR + ": registration=" + registrationId + " mode="
					+ mode.label + " 오류=" + OAuth2Logs.causes(ex));
			if (response.isCommitted()) {
				throw ex;
			}
			discardLogin(request);
			response.resetBuffer();
			location = mode == Mode.LINK ? redirects.linkFailed(SERVER_ERROR) : redirects.loginFailed(SERVER_ERROR);
		}
		response.sendRedirect(location);
	}

	/** 로그인 모드 처리 후 돌려보낼 URL. */
	private String login(OAuth2UserInfo info, HttpServletRequest request, HttpServletResponse response) {
		if (info == null) {
			return redirects.loginFailed(INVALID_USER_INFO);
		}
		User user = resolveForLogin(info);
		if (user.getStatus() != UserStatus.ACTIVE) {
			return redirects.loginFailed(SUSPENDED);
		}
		sessionLogin.login(user, request, response);
		return redirects.loginSucceeded();
	}

	/**
	 * 실패: 이번 요청이 세션 로그인까지 했으면 넣은 인증을 걷어 낸다(실패 응답인데 로그인된 세션이 남지 않게). 로그인 전에 실패했으면 기존 세션(제한
	 * 세션·연결하려던 로그인 사용자)은 건드리지 않는다.
	 */
	private void discardLogin(HttpServletRequest request) {
		try {
			sessionLogin.discardLogin(request);
		}
		catch (RuntimeException ex) {
			log.warn("OAuth 콜백 실패 뒤 세션 인증 제거 실패: 오류=" + ex.getClass().getSimpleName());
		}
	}

	private enum Mode {

		LOGIN("login"), LINK("link"), UNKNOWN("unknown");

		private final String label;

		Mode(String label) {
			this.label = label;
		}

	}

	/** 연결 모드 처리 후 돌려보낼 URL. */
	private String link(LinkIntent intent, String registrationId, OAuth2UserInfo info, HttpServletRequest request) {
		AuthUser current = sessionUser(request);
		if (!intent.isValidFor(current, registrationId, clock.instant())) {
			return redirects.linkFailed(LINK_EXPIRED);
		}
		if (current.stepUpRequired()) {
			return redirects.linkFailed(StepUpRequiredException.CODE);  // ---- 3
		}
		UserStatus status = users.findStatusById(current.id()).orElse(null);
		if (status == null) {
			return redirects.linkFailed(LINK_EXPIRED);
		}
		if (status != UserStatus.ACTIVE) {
			return redirects.linkFailed(SUSPENDED);
		}
		if (info == null) {
			return redirects.linkFailed(INVALID_USER_INFO);
		}
		try {
			resolver.link(current.id(), info);
		}
		catch (IdentityInUseException | DataIntegrityViolationException ex) {
			return redirects.linkFailed(IdentityInUseException.CODE);  // ---- 4
		}
		return redirects.linked(registrationId);
	}

	/** 세션에 저장된 현재 사용자 (이 요청의 SecurityContextHolder 는 스프링의 OAuth2 인증으로 바뀌었으므로 세션을 직접 본다). */
	private static AuthUser sessionUser(HttpServletRequest request) {
		HttpSession session = request.getSession(false);
		if (session == null) {
			return null;
		}
		Object value = session.getAttribute(HttpSessionSecurityContextRepository.SPRING_SECURITY_CONTEXT_KEY);
		if (value instanceof SecurityContext context && context.getAuthentication() != null
				&& context.getAuthentication().getPrincipal() instanceof AuthUser user) {
			return user;
		}
		return null;
	}

	private OAuth2UserInfo userInfo(OAuth2AuthenticationToken token) {
		OAuth2UserInfoMapper mapper = mappers.get(token.getAuthorizedClientRegistrationId());
		if (mapper == null) {
			return null;
		}
		try {
			return mapper.map(token.getPrincipal());
		}
		catch (RuntimeException ex) {
			// TASK-25#2 BE-20: 원인을 남긴다. 메시지·속성 값(이메일·이름·제공자 원문)은 싣지 않는다.
			log.warn("OAuth 사용자 정보 매핑 실패 → ?error=" + INVALID_USER_INFO + ": registration="
					+ token.getAuthorizedClientRegistrationId() + " 오류=" + OAuth2Logs.causes(ex));
			return null;
		}
	}

	/** 같은 새 identity 로 동시에 들어와 UNIQUE 에 진 쪽은 이긴 쪽이 만든 계정으로 다시 찾는다. */
	private User resolveForLogin(OAuth2UserInfo info) {
		try {
			return resolver.resolveForLogin(info);
		}
		catch (DataIntegrityViolationException ex) {
			return resolver.resolveForLogin(info);
		}
	}

}

// ======== 노트 ========
// 1 스프링 인증 즉시 비우기
//   설명: 스프링의 OAuth2 인증은 이 요청 안에서도 쓰지 않는다. principal 은 SessionLogin 이 넣는 AuthUser 뿐이다.
//   관련: OAuth2LoginCustomizer
// 2 모드 기본값 UNKNOWN
//   설명: 모드는 연결 플래그를 꺼낸 결과로 정한다. 꺼내다 실패하면(UNKNOWN) 연결인지 알 수 없으므로 로그인 콜백으로 보낸다(B1).
//   관련: LinkIntent, TASK-25#1
// 3 제한 세션은 연결 불가
//   설명: 제한 세션(TASK-7 B4)은 수단을 연결할 수 없다. 연결 시작에서 이미 막지만 콜백에서도 확인한다.
//   관련: TASK-7, StepUpRequiredException
//   개념: step-up
// 4 동시 연결 경합도 identity_in_use
//   설명: 동시에 다른 계정이 같은 identity 를 가져간 경우(UNIQUE 위반, DataIntegrityViolationException)도 B2 와 같게 처리한다.
//   관련: IdentityInUseException
//   개념: UNIQUE 제약 경합
