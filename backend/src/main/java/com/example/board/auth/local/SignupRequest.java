// ---
// title: SignupRequest
// description: POST /api/auth/signup 본문 — 이메일 형식·비밀번호 정책·닉네임 2~20자를 검증하고 이메일·닉네임 앞뒤 공백을 뗀다(비밀번호는 그대로)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.local;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record SignupRequest(
		@NotBlank(message = "이메일을 입력하세요") @Size(max = 320, message = "이메일이 너무 깁니다")
		@Email(regexp = Emails.SHAPE, message = "이메일 형식이 아닙니다") String email,
		@PasswordPolicy String password,
		@NotBlank(message = "닉네임을 입력하세요")
		@Size(min = 2, max = 20, message = "닉네임은 2~20자입니다") String nickname) {

	public SignupRequest {
		email = email == null ? null : email.strip();
		nickname = nickname == null ? null : nickname.strip();
	}

}
