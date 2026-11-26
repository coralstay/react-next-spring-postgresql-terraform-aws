// ---
// title: CsrfController
// description: SPA 첫 로드 때 XSRF-TOKEN 쿠키를 내려 주는 GET /api/auth/csrf (토큰 원문은 본문에 싣지 않음)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] SPA 가 처음 로드될 때 호출해 `XSRF-TOKEN` 쿠키를 받는다. 이후 상태 변경 요청에는 그 쿠키 값을
// `X-XSRF-TOKEN` 헤더로 보낸다. 토큰 원문은 응답 본문에 싣지 않는다(쿠키가 원본이다).
package com.example.board.auth;

import java.util.Map;

import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class CsrfController {

	@GetMapping("/auth/csrf")
	public Map<String, String> csrf(CsrfToken token) {
		token.getToken();  // ---- 1
		return Map.of("headerName", token.getHeaderName(), "cookieName", "XSRF-TOKEN");
	}

}

// ======== 노트 ========
// 1 지연 토큰을 꺼내야 쿠키가 나간다
//   설명: Spring Security 의 CSRF 토큰은 지연 로딩이라 값을 처음 읽을 때 만들어 저장하고, 그때 쿠키를 응답에 붙인다.
//   반환값은 쓰지 않지만 이 호출을 지우면 XSRF-TOKEN 쿠키가 나가지 않는다.
//   관련: SessionLogin, SecurityConfig
//   개념: 지연 CSRF 토큰(deferred token)
