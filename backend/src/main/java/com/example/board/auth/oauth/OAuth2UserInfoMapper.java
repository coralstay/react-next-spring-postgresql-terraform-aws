// ---
// title: OAuth2UserInfoMapper
// description: 소셜 로그인 제공자 하나를 붙이는 확장 지점 — 등록 기본값과 제공자 응답 정규화, 공용 이메일 정규화를 정의하는 인터페이스
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 제공자 하나를 붙이는 확장 지점 (doc-1 "새 로그인 수단 = enum + 매퍼 + 설정").
// 새 제공자(예: TASK-5 Naver·Kakao)는 이 인터페이스의 `@Component` 하나와 `app.oauth2.registrations.<id>.*`
// 설정만 더하면 된다. 등록(`OAuth2ClientRegistrations`), 로그인·연결 처리(`OAuth2LoginSuccessHandler`)는 매퍼
// 목록을 보고 자동으로 따라온다.
package com.example.board.auth.oauth;

import java.util.Locale;

import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.core.user.OAuth2User;

import com.example.board.user.AuthProvider;

public interface OAuth2UserInfoMapper {

	AuthProvider provider();

	/** 등록 id. URL({@code /api/oauth2/authorization/{id}}, 콜백)과 설정 키에 쓴다. 기본은 provider 소문자. */
	default String registrationId() {
		return provider().name().toLowerCase(Locale.ROOT);
	}

	/**
	 * 제공자 기본값(엔드포인트, scope, 클라이언트 인증 방식, userNameAttribute)을 채운 빌더. client-id/secret 과 redirect-uri 는
	 * 등록 시 설정으로 채운다.
	 */
	ClientRegistration.Builder registration();

	/**
	 * 설정({@code app.oauth2.registrations.<id>.*})을 보고 기본값을 만드는 제공자용 (TASK-6 Cognito: 도메인·issuer 로 엔드포인트).
	 * 기본은 {@link #registration()}. 설정의 개별 엔드포인트 값은 이 뒤에 덮어쓴다.
	 */
	default ClientRegistration.Builder registration(OAuth2Properties.Registration config) {
		return registration();
	}

	/** 제공자 응답(OIDC 면 {@link org.springframework.security.oauth2.core.oidc.user.OidcUser})을 정규화한다. */
	OAuth2UserInfo map(OAuth2User user);

	/** 이메일 정규화: 앞뒤 공백 제거 + 소문자. 빈 값이나 320자 초과는 null. */
	static String normalizeEmail(Object value) {
		if (!(value instanceof String email) || email.isBlank()) {
			return null;
		}
		String normalized = email.strip().toLowerCase(Locale.ROOT);
		return normalized.length() > 320 ? null : normalized;
	}

}
