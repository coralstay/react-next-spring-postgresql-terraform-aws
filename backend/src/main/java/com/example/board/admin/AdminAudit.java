// ---
// title: AdminAudit
// description: 관리 서비스의 트랜잭션 안에서만(MANDATORY) 감사 로그 한 행을 남기는 기록기
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 감사 로그 기록 (TASK-12). 호출한 관리 서비스의 트랜잭션 안에서만 쓴다(`MANDATORY`):
// - 관리 액션이 롤백되면 기록도 같이 롤백된다.
// - 기록이 실패하면 관리 액션도 커밋되지 않는다.
package com.example.board.admin;

import java.time.Clock;

import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Component
public class AdminAudit {

	private final AdminActionRepository actions;

	private final Clock clock;

	public AdminAudit(AdminActionRepository actions, Clock clock) {
		this.actions = actions;
		this.clock = clock;
	}

	@Transactional(propagation = Propagation.MANDATORY)  // ---- 1
	public void record(Long adminId, AdminAction.Type action, Long targetId, String reason) {
		actions.save(AdminAction.of(adminId, action, targetId, blankToNull(reason), clock.instant()));
	}

	static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.strip();
	}

}

// ======== 노트 ========
// 1 MANDATORY 전파
//   설명: 호출자 트랜잭션이 없으면 예외다. 감사 로그와 관리 액션이 같이 커밋·롤백되어 기록 없는 관리 액션이 생기지 않는다.
//   관련: TASK-12
//   개념: 트랜잭션 전파
