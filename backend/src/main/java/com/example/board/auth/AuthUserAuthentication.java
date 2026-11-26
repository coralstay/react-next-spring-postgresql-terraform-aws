// ---
// title: AuthUserAuthentication
// description: AuthUser 를 principal 로 담아 SecurityContext 에 넣는 인증 완료 토큰(권한은 ROLE_USER 또는 ROLE_ADMIN 하나)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 인증 완료 상태의 `AuthUser` 토큰. JWT 컨버터와 (TASK-3 이후) 세션 로그인 모두 이것을 SecurityContext 에 넣는다.
// 권한은 `ROLE_USER` 또는 `ROLE_ADMIN` 하나다.
package com.example.board.auth;

import java.util.List;

import org.springframework.security.authentication.AbstractAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;

public final class AuthUserAuthentication extends AbstractAuthenticationToken {

	private static final long serialVersionUID = 1L;

	private final AuthUser principal;

	private AuthUserAuthentication(AuthUser principal) {
		super(List.of(new SimpleGrantedAuthority(principal.role().authority())));
		this.principal = principal;
		setAuthenticated(true);
	}

	public static AuthUserAuthentication of(AuthUser user) {
		return new AuthUserAuthentication(user);
	}

	@Override
	public AuthUser getPrincipal() {
		return principal;
	}

	@Override
	public Object getCredentials() {
		return null;
	}

	@Override
	public String getName() {
		return String.valueOf(principal.id());
	}

}
