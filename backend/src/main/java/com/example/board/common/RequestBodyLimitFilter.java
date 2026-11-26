// ---
// title: RequestBodyLimitFilter
// description: 요청 본문을 기본 64KB 로 제한해 Content-Length 초과·chunked 본문 초과·큰 form 본문을 413 payload_too_large JSON 으로 막는 필터
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 요청 본문 크기 상한 (TASK-23#2, BE-4). 기본 64KB(`app.request.max-body-size`). 가장 큰 정상 요청은 글 작성·수정(한글 제목 100자 +
// 본문 20000자 ≈ 60KB, UTF-8 3바이트)이다. 첨부 이미지는 S3 presigned PUT 으로 올리므로 API 본문으로 오지 않는다.
// - `Content-Length` 가 넘으면 본문을 읽지 않고 바로 413 `payload_too_large` JSON.
// - 길이를 모르는(chunked) 본문은 읽는 만큼 센다. 넘는 순간 `TooLargeException` 을 던지고 `ApiExceptionHandler` 가
//   같은 413 으로 바꾼다.
// - chunked form 본문(`application/x-www-form-urlencoded`)은 컨테이너가 `getParameter` 때 이 스트림을 거치지 않고 직접
//   읽는다(CSRF 필터의 `_csrf` 조회 등). 그래서 여기서 먼저 파싱하게 하고(상한은 `server.tomcat.max-http-form-post-size`),
//   컨테이너가 너무 크다고 버렸으면 같은 413.
// - multipart 는 파싱하지 않는다(`spring.servlet.multipart.enabled=false`) — 본문은 읽히지 않고 415 등으로 끝난다.
package com.example.board.common;

import java.io.BufferedReader;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ReadListener;
import jakarta.servlet.ServletException;
import jakarta.servlet.ServletInputStream;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.web.filter.OncePerRequestFilter;

import tools.jackson.databind.json.JsonMapper;

public class RequestBodyLimitFilter extends OncePerRequestFilter {

	/** Tomcat 이 파라미터 파싱에 실패한 이유를 싣는 요청 속성(Globals.PARAMETER_PARSE_FAILED_REASON_ATTR). */
	static final String PARSE_FAILED_REASON = "org.apache.catalina.parameter_parse_failed_reason";

	private final long maxBytes;

	private final JsonMapper json;

	public RequestBodyLimitFilter(long maxBytes, JsonMapper json) {
		this.maxBytes = maxBytes;
		this.json = json;
	}

	@Override
	protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
			throws ServletException, IOException {
		long length = request.getContentLengthLong();
		if (length > maxBytes || (length < 0 && isForm(request) && formTooLarge(request))) {  // ---- 1
			tooLarge(response);
			return;
		}
		chain.doFilter(length < 0 ? new LimitedRequest(request, maxBytes) : request, response);  // ---- 2
	}

	private static boolean isForm(HttpServletRequest request) {
		String type = request.getContentType();
		if (type == null) {
			return false;
		}
		try {
			return MediaType.APPLICATION_FORM_URLENCODED.includes(MediaType.parseMediaType(type));
		}
		catch (IllegalArgumentException ex) {
			return false;
		}
	}

	/** 컨테이너가 form 본문을 상한(max-http-form-post-size)까지만 읽고 버렸는가. 파라미터는 여기서 한 번 파싱된다(뒤에서는 캐시를 쓴다). */
	private static boolean formTooLarge(HttpServletRequest request) {
		request.getParameterMap();  // ---- 3
		return "POST_TOO_LARGE".equals(String.valueOf(request.getAttribute(PARSE_FAILED_REASON)));
	}

	private void tooLarge(HttpServletResponse response) throws IOException {
		HttpStatus status = HttpStatus.CONTENT_TOO_LARGE;
		response.setStatus(status.value());
		response.setContentType(MediaType.APPLICATION_JSON_VALUE);
		response.getOutputStream()
			.write(json.writeValueAsBytes(ApiErrors.body(status, ApiErrors.code(status), ApiErrors.message(status), null)));
	}

	/** 길이를 모르는 본문이 상한을 넘었다. 413 {@code payload_too_large} 로 응답한다. */
	public static final class TooLargeException extends IOException {

		private static final long serialVersionUID = 1L;

		TooLargeException(long maxBytes) {
			super("요청 본문이 " + maxBytes + "바이트를 넘었습니다");
		}

	}

	private static final class LimitedRequest extends HttpServletRequestWrapper {

		private final long maxBytes;

		private ServletInputStream stream;

		LimitedRequest(HttpServletRequest request, long maxBytes) {
			super(request);
			this.maxBytes = maxBytes;
		}

		@Override
		public ServletInputStream getInputStream() throws IOException {
			if (stream == null) {
				stream = new LimitedInputStream(super.getInputStream(), maxBytes);
			}
			return stream;
		}

		@Override
		public BufferedReader getReader() throws IOException {
			String encoding = getCharacterEncoding();
			Charset charset = encoding == null ? StandardCharsets.UTF_8 : Charset.forName(encoding);
			return new BufferedReader(new InputStreamReader(getInputStream(), charset));
		}

	}

	private static final class LimitedInputStream extends ServletInputStream {

		private final ServletInputStream delegate;

		private final long maxBytes;

		private long read;

		LimitedInputStream(ServletInputStream delegate, long maxBytes) {
			this.delegate = delegate;
			this.maxBytes = maxBytes;
		}

		@Override
		public int read() throws IOException {
			int b = delegate.read();
			if (b >= 0) {
				count(1);
			}
			return b;
		}

		@Override
		public int read(byte[] buffer, int offset, int length) throws IOException {
			int n = delegate.read(buffer, offset, length);
			if (n > 0) {
				count(n);
			}
			return n;
		}

		private void count(int n) throws TooLargeException {
			read += n;
			if (read > maxBytes) {
				throw new TooLargeException(maxBytes);
			}
		}

		@Override
		public boolean isFinished() {
			return delegate.isFinished();
		}

		@Override
		public boolean isReady() {
			return delegate.isReady();
		}

		@Override
		public void setReadListener(ReadListener listener) {
			delegate.setReadListener(listener);
		}

	}

}

// ======== 노트 ========
// 1 길이를 아는 본문·chunked form 본문 즉시 거절
//   설명: Content-Length 가 상한을 넘으면 본문을 읽지 않고 바로 413. 길이를 모르는 form 본문은 컨테이너가 이 스트림을 거치지 않고 읽으므로 여기서 먼저 파싱해 확인한다.
//   관련: TASK-23#2
// 2 길이를 모르는 본문은 읽는 만큼 세기
//   설명: chunked 본문은 LimitedRequest 로 감싸 읽는 만큼 센다. 넘는 순간 TooLargeException 을 던지고 ApiExceptionHandler 가 같은 413 으로 바꾼다.
//   관련: ApiExceptionHandler
// 3 form 파라미터 선파싱
//   설명: 컨테이너가 form 본문을 max-http-form-post-size 까지만 읽고 버렸는지 Tomcat 의 파싱 실패 이유 속성(POST_TOO_LARGE)으로 판단한다. 파라미터는 여기서 한 번 파싱되고 뒤에서는 캐시를 쓴다.
//   개념: server.tomcat.max-http-form-post-size
