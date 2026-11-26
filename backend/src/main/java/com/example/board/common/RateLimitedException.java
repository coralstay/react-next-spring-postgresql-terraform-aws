// ---
// title: RateLimitedException
// description: 요청 한도 초과 시 429 rate_limited 와 Retry-After(초, 최소 1) 헤더로 응답하게 하는 API 예외
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board.common;

import org.springframework.http.HttpStatus;

public class RateLimitedException extends ApiException {

	private static final long serialVersionUID = 1L;

	public static final String CODE = "rate_limited";

	private final long retryAfterSeconds;

	public RateLimitedException(long retryAfterSeconds, String message) {
		super(HttpStatus.TOO_MANY_REQUESTS, CODE, message);
		this.retryAfterSeconds = Math.max(1, retryAfterSeconds);
	}

	public long getRetryAfterSeconds() {
		return retryAfterSeconds;
	}

}
