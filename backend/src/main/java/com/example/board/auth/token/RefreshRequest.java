// ---
// title: RefreshRequest
// description: refresh 토큰 원문을 담는 요청 본문(/auth/token/refresh 에서는 필수, Bearer 로그아웃에서는 선택)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.token;

import jakarta.validation.constraints.NotBlank;

public record RefreshRequest(@NotBlank(message = "refreshToken 을 입력하세요") String refreshToken) {
}
