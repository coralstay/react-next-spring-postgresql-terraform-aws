// ---
// title: StepUpController
// description: 휴대폰으로 로그인한 제한 세션·토큰을 같은 계정의 LOCAL 비밀번호로 다시 인증해 제한 없는 세션·토큰으로 바꾸는 step-up API
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 재활용 번호 보호의 step-up (TASK-7 B4). 휴대폰으로 로그인한 제한 세션·토큰을, 같은 계정의 기존 수단으로 다시 인증해 제한 없는
//   세션·토큰으로 바꾼다.
// [동작] 입력: 비밀번호(+ Bearer 면 refreshToken) → 같은 계정 LOCAL 확인 → 세션이면 사용자 요약, Bearer 면 새 토큰(@ApiResponse oneOf 는 계약 스펙용 문서, TASK-73).
//   - LOCAL: `POST /api/auth/step-up/local {password}` (여기).
//   - 소셜·Cognito: 같은 계정의 identity 로 OAuth 로그인(`/api/oauth2/authorization/{p}`)을 다시 하면 된다.
//     IdentityResolver 가 같은 계정을 찾고 `SessionLogin` 이 제한 없는 새 세션을 만든다(별도 엔드포인트 없음).
//   인증 필요(보안 체인 기본 규칙). 세션은 CSRF 검사 대상이고, 제한 쓰기 필터·정지 필터 순서상 정지 계정은 403 suspended 다.
// [확인] PhoneStepUpTest, 계약: OpenApiContractTest·통합 테스트의 실제 응답 스펙 검사.
// [한계] 응답 모양을 애너테이션과 코드에 두 번 적는다 — 어긋나면 실제 응답 검사가 잡는다.
package com.example.board.auth;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import com.example.board.auth.local.LocalAccountService;
import com.example.board.auth.token.TokenResponse;
import com.example.board.auth.token.TokenService;
import com.example.board.common.ApiException;
import com.example.board.security.BearerRequests;
import com.example.board.user.User;
import com.example.board.user.UserIdentityRepository;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;

@RestController
public class StepUpController {

	public static final String STEP_UP_UNAVAILABLE = "step_up_unavailable";

	private final LocalAccountService localAccounts;

	private final UserRepository users;

	private final UserIdentityRepository identities;

	private final SessionLogin sessionLogin;

	private final TokenService tokens;

	private final AuthRateLimits rateLimits;

	public StepUpController(LocalAccountService localAccounts, UserRepository users,
			UserIdentityRepository identities, SessionLogin sessionLogin, TokenService tokens,
			AuthRateLimits rateLimits) {
		this.rateLimits = rateLimits;
		this.localAccounts = localAccounts;
		this.users = users;
		this.identities = identities;
		this.sessionLogin = sessionLogin;
		this.tokens = tokens;
	}

	/**
	 * 비밀번호가 맞으면: 세션은 세션 ID 를 바꾼 제한 없는 세션(응답은 사용자 요약), Bearer 는 제한 없는 새 access+refresh(본문의
	 * refreshToken family 는 폐기). 틀리면 401 invalid_credentials, LOCAL 이 없는 계정은 400 step_up_unavailable. 사용자별로
	 * 15분 창 안 실패 5회(슬라이딩 창)에 이르면 비밀번호를 검사하지 않고 429 (TASK-22 B1, 제한 세션의 비밀번호 추측 차단).
	 */
	@PostMapping("/auth/step-up/local")
	@ApiResponse(responseCode = "200", description = "세션이면 사용자 요약, Bearer 면 새 토큰",
			content = @Content(mediaType = "application/json", schema = @Schema(oneOf = { UserSummary.class, TokenResponse.class })))
	public Object local(@Valid @RequestBody StepUpLocalRequest body, @AuthenticationPrincipal AuthUser principal,
			HttpServletRequest request, HttpServletResponse response) {
		if (!rateLimits.stepUp(principal.id(), () -> localAccounts.verifyPassword(principal.id(), body.password()))) {  // ---- 1
			throw new ApiException(HttpStatus.BAD_REQUEST, STEP_UP_UNAVAILABLE,
					"이 계정에는 비밀번호 로그인 수단이 없습니다. 연결된 다른 수단으로 다시 로그인하세요");
		}
		User user = users.findById(principal.id())
			.orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "unauthorized", "인증이 필요합니다"));
		if (user.getStatus() != UserStatus.ACTIVE) {
			throw AuthErrors.suspendedLogin();
		}
		if (BearerRequests.isBearer(request)) {
			if (body.refreshToken() != null && !body.refreshToken().isBlank()) {
				tokens.revokeFamilyOf(user.getId(), body.refreshToken());
			}
			return tokens.issueForLogin(user, false);
		}
		sessionLogin.login(user, false, request, response);
		return UserSummary.of(user, identities.findProvidersByUserId(user.getId()), false);
	}

}

// ======== 노트 ========
// 1 사용자별 실패 한도 안에서 비밀번호 확인
//   설명: 레이트리밋이 먼저 사용자별 실패 횟수를 보고, 한도 안일 때만 비밀번호를 검사한다(TASK-22 B1). verifyPassword 가 false 면 LOCAL 수단이 없는 계정이라 400
//   step_up_unavailable 이다.
//   관련: AuthRateLimits#stepUp, LocalAccountService#verifyPassword, TASK-22
//   개념: 레이트리밋
