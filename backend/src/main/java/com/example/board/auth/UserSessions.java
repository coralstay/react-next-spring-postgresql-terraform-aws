// ---
// title: UserSessions
// description: principal name 인덱스로 한 사용자의 Spring Session JDBC 웹 세션을 모두 지운다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 세션은 principal name 인덱스(`SPRING_SESSION.PRINCIPAL_NAME`)로
// 찾는다. Spring Session 이 세션의 SecurityContext 에서 `Authentication#getName()`(= `AuthUserAuthentication` 의 사용자
// id)을 뽑아 채우므로 LOCAL·소셜·OTP 세션 로그인이 모두 `String.valueOf(userId)` 로 색인된다.
package com.example.board.auth;

import java.util.Set;

import org.springframework.session.FindByIndexNameSessionRepository;
import org.springframework.stereotype.Component;

@Component
public class UserSessions {

	private final FindByIndexNameSessionRepository<?> sessions;

	public UserSessions(FindByIndexNameSessionRepository<?> sessions) {
		this.sessions = sessions;
	}

	/** 지운 세션 수. */
	public int deleteAll(Long userId) {
		Set<String> ids = sessions.findByPrincipalName(String.valueOf(userId)).keySet();
		ids.forEach(sessions::deleteById);
		return ids.size();
	}

}
