// ---
// title: PhoneOtpRequest
// description: POST /api/auth/phone/otp 요청 본문(phone) — E.164 정규화 형식 검사는 서비스가 한다(400 invalid_phone)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.phone;

import jakarta.validation.constraints.NotBlank;

public record PhoneOtpRequest(@NotBlank(message = "휴대폰 번호를 입력하세요") String phone) {
}
