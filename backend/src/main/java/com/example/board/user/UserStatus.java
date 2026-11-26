// ---
// title: UserStatus
// description: 계정 상태 enum(ACTIVE·SUSPENDED) — SUSPENDED 면 로그아웃 등 예외 경로를 뺀 쓰기 요청이 403 이다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 계정 상태. SUSPENDED 면 쓰기 요청이 모두 403 이다 (TASK-2 B3).
package com.example.board.user;

public enum UserStatus {
	ACTIVE, SUSPENDED
}
