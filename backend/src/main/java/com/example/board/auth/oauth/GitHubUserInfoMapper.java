// ---
// title: GitHubUserInfoMapper
// description: GitHub OAuth2 사용자 정보를 숫자 id 를 subject 로, 공개 이메일을 검증된 이메일로 보는 OAuth2UserInfo 로 바꾸는 매퍼
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] GitHub (OAuth2, OIDC 아님). subject 는 `/user` 응답의 숫자 `id` 를 문자열로 (login 은 바뀔 수 있다).
// email 은 사용자가 공개한 이메일만 오고 없으면 null 이다. 공개 이메일은 GitHub 에서 검증된 주소만 고를 수 있으므로
// 검증됨으로 본다. 비공개 이메일까지 받으려면 `user:email` scope + `/user/emails`(primary·verified) 조회가 필요한데,
// email 은 로그인 키가 아니라 표시용이라 하지 않는다.
package com.example.board.auth.oauth;

import org.springframework.security.config.oauth2.client.CommonOAuth2Provider;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.core.user.OAuth2User;
import org.springframework.stereotype.Component;

import com.example.board.user.AuthProvider;

@Component
public class GitHubUserInfoMapper implements OAuth2UserInfoMapper {

	@Override
	public AuthProvider provider() {
		return AuthProvider.GITHUB;
	}

	@Override
	public ClientRegistration.Builder registration() {
		return CommonOAuth2Provider.GITHUB.getBuilder(registrationId());  // ---- 1
	}

	@Override
	public OAuth2UserInfo map(OAuth2User user) {
		Object id = user.getAttribute("id");
		String email = OAuth2UserInfoMapper.normalizeEmail(user.getAttribute("email"));
		Object name = user.getAttribute("name");
		Object login = user.getAttribute("login");
		String displayName = name instanceof String s && !s.isBlank() ? s : (login instanceof String l ? l : null);
		return new OAuth2UserInfo(provider(), id == null ? null : String.valueOf(id), email, email != null, displayName);
	}

}

// ======== 노트 ========
// 1 스프링 내장 GitHub 등록
//   설명: CommonOAuth2Provider.GITHUB 이 scope read:user 와 userNameAttribute id 를 정해 준다.
//   개념: CommonOAuth2Provider
