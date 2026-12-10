// ---
// title: ContractViolationsExtension
// description: 테스트가 끝날 때 ContractResponseFilter 가 모은 계약 위반(실제 응답 ↔ contract/openapi.json)을 꺼내 있으면 그 테스트를 실패시키는 JUnit 확장
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 필터는 서버 스레드에서 돌아 테스트를 직접 실패시킬 수 없다. 위반을 만든 테스트가 실패해야 어느 요청이 계약을 어겼는지 바로 보인다(TASK-73 리뷰).
// [동작] beforeEach: 앞 테스트가 남긴 위반을 버린다(늦게 도착한 응답) → afterEach: 위반을 꺼내 있으면 AssertionError(스펙을 고치거나 make contract-update 안내).
// [확인] @IntegrationTest 가 이 확장을 단다 — 모든 통합 테스트가 이 검사 아래 돈다. ContractResponseFilterTest.
// [한계] 비동기로 늦게 끝난 응답의 위반은 다음 테스트 시작 때 버려진다(보고하지 않는다).
// TASK-73: 모인 계약 위반으로 테스트를 실패시키는 JUnit 확장(테스트 도우미, 테스트 메서드 없음)
package com.example.board.support;

import java.util.List;

import org.junit.jupiter.api.extension.AfterEachCallback;
import org.junit.jupiter.api.extension.BeforeEachCallback;
import org.junit.jupiter.api.extension.ExtensionContext;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** @IntegrationTest 메타 애너테이션에 달린다. */
public class ContractViolationsExtension implements BeforeEachCallback, AfterEachCallback {

	@Override
	public void beforeEach(ExtensionContext context) {
		ContractResponseFilter.takeViolations();
	}

	@Override
	public void afterEach(ExtensionContext context) {
		List<String> violations = ContractResponseFilter.takeViolations();
		if (!violations.isEmpty()) {
			throw new AssertionError("실제 응답이 API 계약(contract/openapi.json)과 다르다 — 코드가 맞으면 스펙(애너테이션·NULLABLE_RESPONSE_FIELDS)을 고치고 "
					+ "make contract-update:\n  " + String.join("\n  ", violations));
		}
	}

}
