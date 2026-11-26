// ---
// title: SuspendedUserWriteFilter
// description: 최신 status 가 ACTIVE 가 아닌 계정의 쓰기 요청을 예외 경로 외에는 403 으로 막는 보안 필터
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] SUSPENDED 계정의 모든 쓰기 요청(POST/PUT/PATCH/DELETE)을 403 으로 막는다 (TASK-2 B3). 읽기는 막지 않는다.
// 보안 체인의 `AuthorizationFilter` 바로 뒤에 붙어 URL 규칙·컨트롤러·`@PreAuthorize` 와 상관없이 한곳에서 적용된다. 세션·토큰에 실린 status 는 발급 시점 값이라 낡을 수 있으므로 DB 의 최신 status 를 본다 — 그 값은 앞의 `CurrentUserFilter` 가 요청마다 principal 에 채운다(TASK-24#2; 계정이 없어졌으면 이미 익명이라 보호된 쓰기는 401). 정지된 사용자도 해야 하는 쓰기(TASK-3 의 로그아웃, TASK-24#4 의 로그인 계열 — `SecurityConfig.SUSPENDED_EXEMPT`)는 `exemptions` 로 뺀다.
package com.example.board.security;

import java.io.IOException;
import java.util.List;
import java.util.Set;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.util.matcher.RequestMatcher;
import org.springframework.web.filter.OncePerRequestFilter;

import com.example.board.auth.AuthUser;
import com.example.board.user.UserStatus;

public class SuspendedUserWriteFilter extends OncePerRequestFilter {

	private static final Set<String> WRITE_METHODS = Set.of("POST", "PUT", "PATCH", "DELETE");

	private final List<RequestMatcher> exemptions;

	public SuspendedUserWriteFilter(List<RequestMatcher> exemptions) {
		this.exemptions = List.copyOf(exemptions);
	}

	@Override
	protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
			throws ServletException, IOException {
		if (isWrite(request) && !isExempt(request)) {
			Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
			if (authentication != null && authentication.getPrincipal() instanceof AuthUser user && user.status() != UserStatus.ACTIVE) {
				throw new SuspendedUserException();
			}
		}
		chain.doFilter(request, response);
	}

	private static boolean isWrite(HttpServletRequest request) {
		return WRITE_METHODS.contains(request.getMethod());
	}

	private boolean isExempt(HttpServletRequest request) {
		return exemptions.stream().anyMatch(matcher -> matcher.matches(request));
	}

}
