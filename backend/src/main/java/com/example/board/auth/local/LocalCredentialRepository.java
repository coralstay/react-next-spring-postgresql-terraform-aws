// ---
// title: LocalCredentialRepository
// description: local_credentials(LOCAL 비밀번호 해시) JPA 저장소, 키는 identity id
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.local;

import org.springframework.data.jpa.repository.JpaRepository;

public interface LocalCredentialRepository extends JpaRepository<LocalCredential, Long> {

}
