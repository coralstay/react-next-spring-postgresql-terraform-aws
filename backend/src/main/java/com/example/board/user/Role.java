// ---
// title: Role
// description: 계정 역할 enum(USER·ADMIN)과 ROLE_ 접두사 권한 문자열
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 계정 역할. 권한 문자열은 `ROLE_` 접두사를 붙여 쓴다.
package com.example.board.user;

public enum Role {
	USER, ADMIN;

	public String authority() {
		return "ROLE_" + name();
	}
}
