// ---
// title: OtpChallengeResponse
// description: POST /api/auth/phone/otp 의 202 응답(challengeId, 초 단위 expiresIn) — 계정 존재 여부는 싣지 않는다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.phone;

import java.util.UUID;

public record OtpChallengeResponse(UUID challengeId, long expiresIn) {
}
