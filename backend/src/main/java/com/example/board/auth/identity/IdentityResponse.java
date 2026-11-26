// ---
// title: IdentityResponse
// description: 내 로그인 수단 한 건 응답(subject 는 내보내지 않고, email 은 그 수단이 알려 준 값)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.identity;

import java.time.Instant;

import com.example.board.user.AuthProvider;
import com.example.board.user.UserIdentity;

public record IdentityResponse(Long id, AuthProvider provider, String email, Instant linkedAt) {

	public static IdentityResponse of(UserIdentity identity) {
		return new IdentityResponse(identity.getId(), identity.getProvider(), identity.getEmail(),
				identity.getLinkedAt());
	}

}
