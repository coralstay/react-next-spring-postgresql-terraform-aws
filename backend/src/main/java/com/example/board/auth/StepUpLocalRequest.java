// ---
// title: StepUpLocalRequest
// description: step-up(POST /api/auth/step-up/local) 요청 본문 — 비밀번호와, Bearer 클라이언트가 폐기할 제한 refresh 토큰(선택)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth;

import jakarta.validation.constraints.NotBlank;

public record StepUpLocalRequest(@NotBlank(message = "비밀번호를 입력하세요") String password, String refreshToken) {
}
