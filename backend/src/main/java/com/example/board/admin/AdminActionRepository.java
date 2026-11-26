// ---
// title: AdminActionRepository
// description: 감사 로그(admin_actions)를 created_at·id 내림차순으로 페이지 조회하는 JPA 리포지토리
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.admin;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AdminActionRepository extends JpaRepository<AdminAction, Long> {

	Page<AdminAction> findAllByOrderByCreatedAtDescIdDesc(Pageable pageable);

}
