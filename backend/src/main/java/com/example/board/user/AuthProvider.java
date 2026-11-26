// ---
// title: AuthProvider
// description: 로그인 수단 enum(LOCAL·소셜·COGNITO·PHONE) — DB CHECK 제약과 함께 관리
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 로그인 수단 (decision-4). 새 수단은 여기에 값 하나를 더하고 마이그레이션의 CHECK 제약도 같이 고친다.
package com.example.board.user;

public enum AuthProvider {
	LOCAL, GOOGLE, GITHUB, NAVER, KAKAO, COGNITO, PHONE
}
