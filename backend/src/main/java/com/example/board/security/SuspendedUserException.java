// ---
// title: SuspendedUserException
// description: SUSPENDED 계정의 쓰기 시도를 403 suspended 로 알리는 접근 거부 예외
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] SUSPENDED 계정의 쓰기 시도 (TASK-2 B3). 403 JSON `error=suspended` 로 응답한다.
package com.example.board.security;

import org.springframework.security.access.AccessDeniedException;

public class SuspendedUserException extends AccessDeniedException {

	private static final long serialVersionUID = 1L;

	public SuspendedUserException() {
		super("정지된 계정은 쓰기 요청을 할 수 없습니다");
	}

}
