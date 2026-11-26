// ---
// title: OAuth2Redirects
// description: OAuth 로그인·계정 연결이 끝난 뒤 브라우저를 돌려보낼 프론트 절대 URL(?status=ok·?linked=·?error=)을 공개 주소 기준으로 만든다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] OAuth 흐름이 끝난 뒤 브라우저를 돌려보낼 프론트 URL (모두 공개 주소 기준 절대 URL).
// - 로그인 성공 `{login}?status=ok`, 실패 `{login}?error=코드`
// - 연결 성공 `{link}?linked=제공자`, 실패 `{link}?error=코드`
// 기본 경로는 `/auth/callback/` 와 `/account/` (Next static export 의 trailingSlash). 화면은 TASK-13.
package com.example.board.auth.oauth;

import org.springframework.web.util.UriComponentsBuilder;

public final class OAuth2Redirects {

	private final PublicUrls urls;

	private final OAuth2Properties properties;

	public OAuth2Redirects(PublicUrls urls, OAuth2Properties properties) {
		this.urls = urls;
		this.properties = properties;
	}

	public String loginSucceeded() {
		return url(properties.loginRedirectPath(), "status", "ok");
	}

	public String loginFailed(String error) {
		return url(properties.loginRedirectPath(), "error", error);
	}

	public String linked(String registrationId) {
		return url(properties.linkRedirectPath(), "linked", registrationId);
	}

	public String linkFailed(String error) {
		return url(properties.linkRedirectPath(), "error", error);
	}

	private String url(String path, String name, String value) {
		return UriComponentsBuilder.fromUriString(urls.url(path)).queryParam(name, value).encode().build().toUriString();
	}

}
