// ---
// title: ContractResponseFilterTest
// description: 통합 컨텍스트에 실제 응답 계약 검사 필터(ContractResponseFilter)가 걸려 있어 /api 응답마다 검사하고, 맞는 응답에는 위반이 없음을 보는 통합 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 필터 등록이 빠지면 모든 통합 테스트가 검사 없이 녹색이다 — 필터가 실제 요청에 걸리는지 고정한다(TASK-73 리뷰).
// [동작] 준비: @IntegrationTest 공유 컨텍스트 → 실행: GET /api/categories·/api/posts·/api/auth/csrf(실제 포트) → 단언: 검사한 응답 수가 늘었다,
//   위반이 없다(공개 목록·CSRF 응답이 스펙과 같다).
// [확인] 이 파일(make test·make test-integration·make test-contract).
// [한계] 위반이 있을 때 테스트를 실패시키는 경로는 ContractViolationsExtension 이 맡는다 — 여기서는 검사기가 잡는 경우를 만들지 않는다(ContractResponseValidatorTest).
// TASK-73: 통합 테스트 실제 응답 계약 검사 필터가 걸려 있다
package com.example.board.contract;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.web.server.LocalServerPort;

import com.example.board.support.Api;
import com.example.board.support.ContractResponseFilter;
import com.example.board.support.IntegrationTest;

@IntegrationTest
@Tag("contract")
class ContractResponseFilterTest {

	@LocalServerPort
	int port;

	// == AC/DoD ==

	@Test
	@DisplayName("TASK-73#1 /api 응답마다 커밋된 스펙으로 검사한다 — 공개 목록·CSRF 응답은 위반이 없다")
	void filterChecksRealResponses() {
		long before = ContractResponseFilter.checked();
		Api api = new Api(port);
		assertThat(api.get("/categories").send().statusCode()).isEqualTo(200);
		assertThat(api.get("/posts").send().statusCode()).isEqualTo(200);
		assertThat(api.get("/auth/csrf").send().statusCode()).isEqualTo(200);
		assertThat(ContractResponseFilter.checked() - before).isGreaterThanOrEqualTo(3);
		assertThat(ContractResponseFilter.takeViolations()).isEmpty();
	}

	// == Coverage ==

}
