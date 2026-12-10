// ---
// title: ContractResponseFilter
// description: 통합 테스트 컨텍스트의 모든 /api 응답 본문을 커밋된 계약 스펙(contract/openapi.json)으로 검사해 위반을 모으는 서블릿 필터 — ContractViolationsExtension 이 테스트마다 꺼내 실패시킨다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 통합 테스트는 HTTP 클라이언트가 여러 가지(Api·AuthClient·직접 HttpClient)라 클라이언트 쪽 훅으로는 빠지는 요청이 생긴다. 서버 쪽 필터 하나면
//   어떤 클라이언트로 부르든 앱이 실제로 내보낸 응답을 모두 스펙으로 볼 수 있다(TASK-73 리뷰: 손으로 적은 null 필드 목록·문서용 @ApiResponse 검증).
// [동작] 가장 바깥 필터(REQUEST 디스패치) → 응답을 ContentCachingResponseWrapper 로 감싸 체인 실행 → /api 아래 응답의 메서드·경로·상태·Content-Type·본문을
//   ContractResponseValidator.shared() 로 검사 → 위반을 정적 큐에 쌓고 본문을 원래 응답으로 흘려보낸다. 검사한 응답 수도 센다.
// [확인] ContractResponseFilterTest(통합 — 필터가 걸려 있고 실제 응답을 센다), 모든 @IntegrationTest(ContractViolationsExtension).
// [한계] 컨테이너 오류 디스패치(sendError)·체인 밖으로 던져진 예외의 오류 본문, 테스트가 끝난 뒤 도착한 응답은 그 테스트에 묶이지 않는다. 응답을 메모리에 담으므로 큰 스트리밍 응답에는 맞지 않다(이 앱에는 없다).
// TASK-73: 실제 /api 응답을 계약 스펙으로 검사해 위반을 모으는 필터(테스트 도우미, 테스트 메서드 없음)
package com.example.board.support;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Queue;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.atomic.AtomicLong;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.util.ContentCachingResponseWrapper;

import com.example.board.contract.ContractResponseValidator;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 통합 테스트 전용. TestFixturesConfiguration 이 가장 높은 순서로 등록한다. */
public class ContractResponseFilter extends OncePerRequestFilter {

	private static final Queue<String> VIOLATIONS = new ConcurrentLinkedQueue<>();

	private static final AtomicLong CHECKED = new AtomicLong();

	@Override
	protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
			throws ServletException, IOException {
		ContentCachingResponseWrapper wrapper = new ContentCachingResponseWrapper(response);
		boolean completed = false;
		try {
			chain.doFilter(request, wrapper);
			completed = true;
		}
		finally {
			String path = request.getRequestURI().substring(request.getContextPath().length());
			if (completed && !request.isAsyncStarted()) {  // ---- 1
				String body = new String(wrapper.getContentAsByteArray(), StandardCharsets.UTF_8);
				VIOLATIONS.addAll(ContractResponseValidator.shared()
					.validate(request.getMethod(), path, wrapper.getStatus(), wrapper.getContentType(), body));
				CHECKED.incrementAndGet();
			}
			wrapper.copyBodyToResponse();
		}
	}

	/** 지금까지 모인 위반을 꺼내고 비운다. */
	public static List<String> takeViolations() {
		List<String> out = new ArrayList<>();
		for (String v; (v = VIOLATIONS.poll()) != null;) {
			out.add(v);
		}
		return out;
	}

	/** 검사한 응답 수(필터가 실제로 걸려 있는지 보는 테스트용). */
	public static long checked() {
		return CHECKED.get();
	}

}

// ======== 노트 ========
// 1 체인이 예외로 끝난 응답은 보지 않는다
//   설명: 안쪽 필터가 예외를 던지면 상태·본문은 이 필터 밖(컨테이너 오류 처리)에서 정해진다 — 여기서 보면 아직 200 인 빈 응답이다.
//   RequestBodyLimitTest 의 chunked form 413 이 그랬다(TASK-73 실측: 클라이언트는 413, 필터는 200 으로 보고). 그런 오류 본문은 ErrorContractTest 가 본다.
