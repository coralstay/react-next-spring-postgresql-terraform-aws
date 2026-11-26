// ---
// title: RefreshTokenRepository
// description: refresh_tokens 저장소 — 로테이션용 행 잠금 조회, 잠금 없는 주인 조회, family·사용자 단위 일괄 폐기
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.auth.token;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;

import jakarta.persistence.LockModeType;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface RefreshTokenRepository extends JpaRepository<RefreshToken, Long> {

	Optional<RefreshToken> findByTokenHash(String tokenHash);

	/**
	 * 로테이션용: 해당 행을 {@code SELECT ... FOR UPDATE} 로 잠근다. 같은 토큰으로 동시에 refresh 하면 뒤 요청은 앞 요청의
	 * 커밋을 기다렸다가 "이미 로테이션된 토큰"을 보게 된다 (B3 재사용 감지).
	 */
	@Lock(LockModeType.PESSIMISTIC_WRITE)
	@Query("select t from RefreshToken t where t.tokenHash = :tokenHash")
	Optional<RefreshToken> findForUpdateByTokenHash(String tokenHash);

	/**
	 * 잠그지 않고 토큰 주인만 읽는다 (TASK-24#3: 로테이션이 토큰 행보다 사용자 행을 먼저 잠그려고). 엔티티를 영속성 컨텍스트에 올리지 않아
	 * 뒤의 {@link #findForUpdateByTokenHash} 가 최신 행을 읽는다.
	 */
	@Query("select t.userId from RefreshToken t where t.tokenHash = :tokenHash")
	Optional<Long> findUserIdByTokenHash(String tokenHash);

	/** family 의 아직 살아 있는 토큰을 모두 폐기한다. 바뀐 행 수를 돌려준다. */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query("update RefreshToken t set t.revokedAt = :now where t.familyId = :familyId and t.revokedAt is null")
	int revokeFamily(UUID familyId, Instant now);

	/** 사용자의 살아 있는 refresh 토큰을 family 구분 없이 모두 폐기한다 (TASK-12 관리자 정지). 바뀐 행 수를 돌려준다. */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query("update RefreshToken t set t.revokedAt = :now where t.userId = :userId and t.revokedAt is null")
	int revokeAllOfUser(Long userId, Instant now);

}
