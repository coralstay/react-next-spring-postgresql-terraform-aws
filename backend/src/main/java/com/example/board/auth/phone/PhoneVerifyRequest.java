// ---
// title: PhoneVerifyRequest
// description: POST /api/auth/phone/verify 요청 본문(challengeId, code) — challengeId 형식이 틀리면 없는 챌린지와 같은 401 이다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.phone;

import jakarta.validation.constraints.NotBlank;

public record PhoneVerifyRequest(@NotBlank(message = "challengeId 를 입력하세요") String challengeId,
		@NotBlank(message = "인증번호를 입력하세요") String code) {
}
