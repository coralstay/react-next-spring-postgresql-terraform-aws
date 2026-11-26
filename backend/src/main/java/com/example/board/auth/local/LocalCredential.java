// ---
// title: LocalCredential
// description: LOCAL identity 의 비밀번호 해시 엔티티(local_credentials, DelegatingPasswordEncoder 형식만 저장)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] LOCAL identity 의 비밀번호 (local_credentials). 해시는 `DelegatingPasswordEncoder` 형식(`{bcrypt}...`)만 저장한다
// (TASK-3 B4).
package com.example.board.auth.local;

import java.time.Instant;
import java.util.Objects;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EntityListeners;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import com.example.board.common.ClockEntityListener;
import com.example.board.common.Timestamped;

@Entity
@EntityListeners(ClockEntityListener.class)
@Table(name = "local_credentials")
public class LocalCredential implements Timestamped {

	@Id
	@Column(name = "identity_id")
	private Long identityId;

	@Column(name = "password_hash", nullable = false, length = 255)
	private String passwordHash;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected LocalCredential() {
	}

	private LocalCredential(Long identityId, String passwordHash) {
		this.identityId = Objects.requireNonNull(identityId, "identityId");
		this.passwordHash = Objects.requireNonNull(passwordHash, "passwordHash");
	}

	public static LocalCredential of(Long identityId, String passwordHash) {
		return new LocalCredential(identityId, passwordHash);
	}

	@Override
	public void onCreate(Instant now) {
		this.updatedAt = now;
	}

	@Override
	public void onUpdate(Instant now) {
		this.updatedAt = now;
	}

	public Long getIdentityId() {
		return identityId;
	}

	public String getPasswordHash() {
		return passwordHash;
	}

}
