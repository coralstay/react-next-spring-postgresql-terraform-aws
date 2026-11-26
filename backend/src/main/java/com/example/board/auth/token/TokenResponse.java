// ---
// title: TokenResponse
// description: JWT 로그인·refresh 응답 레코드(access 토큰, 불투명 refresh 토큰, Bearer, access 수명 초)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] JWT 로그인·refresh 응답. `expiresIn` 은 access 토큰 수명(초).
// refresh 토큰은 JWT 가 아닌 불투명 랜덤 값이고 서버에는 해시만 있다.
package com.example.board.auth.token;

public record TokenResponse(String accessToken, String refreshToken, String tokenType, long expiresIn) {

	public static TokenResponse bearer(String accessToken, String refreshToken, long expiresIn) {
		return new TokenResponse(accessToken, refreshToken, "Bearer", expiresIn);
	}

}
