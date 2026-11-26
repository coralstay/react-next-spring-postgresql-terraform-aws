// ---
// title: OAuth2Logs
// description: OAuth 실패 로그에 예외 메시지 대신 예외 클래스 이름 사슬과 제공자 HTTP 상태만 남기는 원인 요약 도우미
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] OAuth 흐름 로그용 원인 요약 (TASK-25#1·#2). 예외 메시지는 싣지 않는다 — 스프링·제공자 예외 메시지에는 제공자 원문 응답 본문,
// error_description, 이메일 같은 값이 들어갈 수 있다. 클래스 이름 사슬만 남긴다(예: `OAuth2AuthenticationException <-
// OAuth2AuthorizationException <- ResourceAccessException <- HttpTimeoutException`).
package com.example.board.auth.oauth;

import java.util.StringJoiner;

import org.springframework.web.client.RestClientResponseException;

final class OAuth2Logs {

	private static final int MAX_DEPTH = 8;

	private OAuth2Logs() {
	}

	/** 원인 사슬에 제공자 HTTP 응답 오류가 있으면 {@code " status=401"}, 없으면 빈 문자열. 본문은 보지 않는다. */
	static String httpStatus(Throwable exception) {
		int depth = 0;
		for (Throwable t = exception; t != null && depth < MAX_DEPTH; t = t.getCause(), depth++) {
			if (t instanceof RestClientResponseException response) {
				return " status=" + response.getStatusCode().value();
			}
		}
		return "";
	}

	static String causes(Throwable exception) {
		StringJoiner chain = new StringJoiner(" <- ");
		int depth = 0;
		for (Throwable t = exception; t != null && depth < MAX_DEPTH; t = t.getCause(), depth++) {
			chain.add(t.getClass().getSimpleName());
			if (t.getCause() == t) {
				break;
			}
		}
		return chain.toString();
	}

}
