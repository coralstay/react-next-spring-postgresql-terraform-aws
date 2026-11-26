// ---
// title: ApiErrorController
// description: 컨트롤러 밖(필터·sendError·컨테이너)에서 난 오류를 /error 로 받아 ApiErrors 모양 JSON 으로만 내는 오류 출구
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] `/error`: 컨트롤러 밖(필터, `sendError`, 컨테이너)에서 난 오류의 출구 (TASK-20#1). Boot 의 BasicErrorController
// (`{timestamp,status,error:"Not Found",path}` 또는 HTML)를 대신해 `ApiErrors` 모양만 낸다. 내부 메시지
// (`jakarta.servlet.error.message`, 예외)는 응답에 넣지 않고 5xx 일 때 서버 로그에만 남긴다(B1).
package com.example.board.common;

import jakarta.servlet.RequestDispatcher;
import jakarta.servlet.http.HttpServletRequest;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.webmvc.error.ErrorController;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ApiErrorController implements ErrorController {

	private static final Logger log = LoggerFactory.getLogger(ApiErrorController.class);

	@RequestMapping("${server.error.path:/error}")
	public ResponseEntity<Object> error(HttpServletRequest request) {  // ---- 1
		HttpStatusCode status = status(request);
		if (status.is5xxServerError() && request.getAttribute(RequestDispatcher.ERROR_EXCEPTION) == null) {  // ---- 2
			log.error("서버 오류 {}: {}", status.value(), request.getAttribute(RequestDispatcher.ERROR_REQUEST_URI));
		}
		return ApiErrors.response(status, ApiErrors.code(status), ApiErrors.message(status), null);
	}

	/** 오류 전달이 아닌 직접 호출({@code GET /api/error})은 상태 정보가 없으므로 404 로 본다. */
	private static HttpStatusCode status(HttpServletRequest request) {
		Object code = request.getAttribute(RequestDispatcher.ERROR_STATUS_CODE);
		if (code instanceof Integer value && value >= 400 && value <= 599) {
			return HttpStatusCode.valueOf(value);
		}
		return HttpStatus.NOT_FOUND;
	}

}

// ======== 노트 ========
// 1 오류 출구 진입점
//   설명: 필터·sendError·컨테이너 오류가 전달되는 /error 진입점. 응답 본문은 ApiErrors 모양만 쓰고 내부 메시지는 넣지 않는다.
//   관련: TASK-20#1, ApiErrors
// 2 5xx 로그 중복 방지
//   설명: 예외가 있으면 서블릿 컨테이너가 이미 ERROR 로 남겼다. 예외 없는 5xx(sendError)만 여기서 남긴다(중복 로그 방지).
//   관련: TASK-20 L7
