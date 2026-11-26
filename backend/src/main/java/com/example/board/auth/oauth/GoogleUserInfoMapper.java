// ---
// title: GoogleUserInfoMapper
// description: Google OIDC 로그인의 sub·이메일·이름 클레임을 OAuth2UserInfo 로 바꾸는 매퍼(id_token 은 스프링이 JWKS 로 서명·iss·aud·nonce 검증)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.oauth;

import org.springframework.security.config.oauth2.client.CommonOAuth2Provider;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.core.oidc.user.OidcUser;
import org.springframework.security.oauth2.core.user.OAuth2User;
import org.springframework.stereotype.Component;

import com.example.board.user.AuthProvider;

@Component
public class GoogleUserInfoMapper implements OAuth2UserInfoMapper {

	@Override
	public AuthProvider provider() {
		return AuthProvider.GOOGLE;
	}

	@Override
	public ClientRegistration.Builder registration() {
		return CommonOAuth2Provider.GOOGLE.getBuilder(registrationId());  // ---- 1
	}

	@Override
	public OAuth2UserInfo map(OAuth2User user) {
		OidcUser oidc = (OidcUser) user;
		String email = OAuth2UserInfoMapper.normalizeEmail(oidc.getEmail());
		boolean verified = email != null && Boolean.TRUE.equals(oidc.getEmailVerified());
		String name = oidc.getFullName();
		if (name == null || name.isBlank()) {
			name = oidc.getGivenName();
		}
		if ((name == null || name.isBlank()) && email != null) {
			name = email.substring(0, email.indexOf('@') < 0 ? email.length() : email.indexOf('@'));
		}
		return new OAuth2UserInfo(provider(), oidc.getSubject(), email, verified, name);
	}

}

// ======== 노트 ========
// 1 스프링 내장 Google 등록
//   설명: CommonOAuth2Provider.GOOGLE 이 scope(openid, profile, email), issuer https://accounts.google.com, JWKS,
//   userinfo 엔드포인트, userNameAttribute sub 를 정해 준다.
//   개념: CommonOAuth2Provider, OIDC
