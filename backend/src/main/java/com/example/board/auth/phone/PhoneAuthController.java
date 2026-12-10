// ---
// title: PhoneAuthController
// description: 휴대폰 OTP 로그인 API(/api/auth/phone/otp·verify) — 발송, 검증 후 세션·토큰 로그인 또는 PHONE identity 연결, 실패 시 OTP 소모 되돌리기
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 휴대폰 OTP 로그인 API (`/api/auth/phone/*`, TASK-7). 공개 엔드포인트. 세션 경로는 CSRF 검사 대상이다.
// [동작] 발송(POST /auth/phone/otp, 202 {challengeId, expiresIn}) → 검증(POST /auth/phone/verify) 후 세션·토큰 로그인 또는 PHONE identity 연결, 실패 시 OTP 소모 되돌리기.
//   @ApiResponse 는 계약 스펙(OpenAPI)에 202 를 알리는 문서용이다(TASK-73, springdoc 은 ResponseEntity.accepted 를 보지 못한다). 동작은 바뀌지 않는다.
// [확인] PhoneOtpSendTest·PhoneVerifyAttemptsTest, 계약: OpenApiContractTest(contract/openapi.json 의 POST /auth/phone/otp 202).
// [한계] 응답 상태를 애너테이션과 코드에 두 번 적는다 — 코드만 바꾸면 스펙이 틀린다. verify 는 Object(세션·토큰 두 모양)라 @ApiResponse 의 oneOf 로 두 모양을 적는다 — 코드와 두 번 적는다.
package com.example.board.auth.phone;

import java.util.Optional;
import java.util.UUID;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Valid;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import com.example.board.auth.AuthController;
import com.example.board.auth.AuthErrors;
import com.example.board.auth.AuthUser;
import com.example.board.auth.SessionLogin;
import com.example.board.auth.UserSummary;
import com.example.board.auth.token.TokenResponse;
import com.example.board.auth.token.TokenService;
import com.example.board.common.ApiException;
import com.example.board.security.BearerRequests;
import com.example.board.security.ClientIpResolver;
import com.example.board.security.StepUpRequiredException;
import com.example.board.user.AuthProvider;
import com.example.board.user.User;
import com.example.board.user.UserIdentityRepository;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;

@RestController
public class PhoneAuthController {

	public static final String INVALID_OTP = "invalid_otp";

	private final PhoneOtpService otp;

	private final PhoneIdentityService phoneIdentities;

	private final ClientIpResolver clientIp;

	private final SessionLogin sessionLogin;

	private final TokenService tokens;

	private final UserRepository users;

	private final UserIdentityRepository identities;

	public PhoneAuthController(PhoneOtpService otp, PhoneIdentityService phoneIdentities, ClientIpResolver clientIp,
			SessionLogin sessionLogin, TokenService tokens, UserRepository users, UserIdentityRepository identities) {
		this.otp = otp;
		this.phoneIdentities = phoneIdentities;
		this.clientIp = clientIp;
		this.sessionLogin = sessionLogin;
		this.tokens = tokens;
		this.users = users;
		this.identities = identities;
	}

	/** 인증번호 발송. 202 {@code {challengeId, expiresIn}}. 계정이 있든 없든 같은 응답이다. */
	@PostMapping("/auth/phone/otp")
	@ApiResponse(responseCode = "202", description = "발송 요청 받음", useReturnTypeSchema = true)
	public ResponseEntity<OtpChallengeResponse> otp(@Valid @RequestBody PhoneOtpRequest body,
			HttpServletRequest request) {
		return ResponseEntity.accepted().body(otp.send(body.phone(), clientIp.resolve(request)));
	}

	/**
	 * 인증번호 검증.
	 *
	 * <ul>
	 * <li>기본: (PHONE, E.164) 계정으로 로그인(없으면 가입)하고 웹 세션을 만든다({@link SessionLogin}). CSRF 검사 대상.</li>
	 * <li>{@code ?token=jwt}: 세션 없이 access+refresh 를 본문으로. LOCAL 의 {@code login?token=jwt} 와 같은 이유로 CSRF 면제
	 * ({@code SecurityConfig#csrfExempt}).</li>
	 * <li>{@code ?link=true}: 로그인한 계정(세션 또는 Bearer)에 PHONE identity 를 붙인다. 앰비언트 자격(세션)을 쓰므로 CSRF 면제가
	 * 아니고 token 과 같이 쓸 수 없다. 다른 계정의 번호면 409 identity_in_use.</li>
	 * </ul>
	 * 코드가 틀리거나 챌린지가 없·만료·소멸·폐기됐으면 모두 같은 401 {@code invalid_otp}. 정지 계정은 403.
	 *
	 * <p>B4 재활용 번호 보호: 로그인한 계정에 PHONE 말고 다른 수단(LOCAL·소셜·Cognito)도 있으면 제한 세션·토큰
	 * ({@code stepUpRequired})이다. 제한 세션은 연결 모드를 쓸 수 없다(403 step_up_required).
	 *
	 * <p>BE-22 (TASK-25#5): 코드가 맞아 챌린지를 소모한 뒤 계정 처리(가입·연결·세션/토큰 발급)에서 예외가 나면 소모를 되돌리고 원래 오류
	 * 응답을 그대로 낸다({@link PhoneOtpService#release}). 사용자는 같은 인증번호로 다시 확인할 수 있다. 불변식: 오류 응답이면 로그인되지
	 * 않았고 OTP 는 다시 쓸 수 있다 — 세션 로그인을 마지막 단계로 두고, 그 도중 실패하면 이 요청이 세션에 넣은 인증을 걷어 낸 뒤 되돌린다
	 * ({@link SessionLogin#discardLogin}). 토큰 모드는 발급(refresh 저장)이 마지막 단계라 실패하면 토큰이 나가지 않는다.
	 */
	@PostMapping("/auth/phone/verify")
	@ApiResponse(responseCode = "200", description = "세션 로그인·연결이면 사용자 요약, ?token=jwt 면 토큰",
			content = @Content(mediaType = "application/json", schema = @Schema(oneOf = { UserSummary.class, TokenResponse.class })))
	public Object verify(@Valid @RequestBody PhoneVerifyRequest body,
			@RequestParam(name = "token", required = false) String token,
			@RequestParam(name = "link", defaultValue = "false") boolean link, @AuthenticationPrincipal AuthUser principal,
			HttpServletRequest request, HttpServletResponse response) {
		if (token != null && !AuthController.TOKEN_MODE_JWT.equals(token)) {
			throw AuthController.unsupportedTokenMode();
		}
		if (link) {
			return link(body, token, principal);
		}
		if (token == null && BearerRequests.isBearer(request)) {
			throw badRequest("Bearer 요청은 ?token=jwt 로 로그인하세요");
		}
		Verified verified = verifiedPhone(body);
		try {
			return login(verified.phone(), token, request, response);
		}
		catch (RuntimeException ex) {
			discardLogin(request, ex);  // ---- 1
			otp.release(verified.challengeId(), ex);
			throw ex;
		}
	}

	private void discardLogin(HttpServletRequest request, RuntimeException cause) {
		try {
			sessionLogin.discardLogin(request);
		}
		catch (RuntimeException ex) {
			cause.addSuppressed(ex);
		}
	}

	private Object login(String phone, String token, HttpServletRequest request, HttpServletResponse response) {
		User user = phoneIdentities.resolveForLogin(phone);
		if (user.getStatus() != UserStatus.ACTIVE) {
			throw AuthErrors.suspendedLogin();
		}
		boolean stepUpRequired = identities.existsByUserIdAndProviderNot(user.getId(), AuthProvider.PHONE);  // ---- 2
		if (token != null) {
			return tokens.issueForLogin(user, stepUpRequired);
		}
		// 세션 로그인은 마지막 단계다(TASK-25#5): 그 뒤에 실패할 일이 없어야 "로그인됐는데 오류 응답 + OTP 재사용"이 생기지 않는다.
		UserSummary summary = UserSummary.of(user, identities.findProvidersByUserId(user.getId()), stepUpRequired);
		sessionLogin.login(user, stepUpRequired, request, response);
		return summary;
	}

	private UserSummary link(PhoneVerifyRequest body, String token, AuthUser principal) {
		if (token != null) {
			throw badRequest("연결(link=true)은 token 과 같이 쓸 수 없습니다");
		}
		if (principal == null) {
			throw new ApiException(HttpStatus.UNAUTHORIZED, "unauthorized", "로그인한 뒤 연결할 수 있습니다");
		}
		if (principal.status() != UserStatus.ACTIVE) {
			// 심층 방어 (TASK-24#4): 정지 필터가 연결 모드를 놓치더라도 정지 계정에 번호를 붙이지 않는다. principal 의 status 는
			// CurrentUserFilter 가 요청마다 DB 최신 값으로 채운다.
			throw AuthErrors.suspendedWrite();
		}
		if (principal.stepUpRequired()) {
			throw StepUpRequiredException.apiException();  // ---- 3
		}
		Verified verified = verifiedPhone(body);
		try {
			phoneIdentities.link(principal.id(), verified.phone());
			User user = users.findById(principal.id())
				.orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "unauthorized", "인증이 필요합니다"));
			return summary(user);
		}
		catch (RuntimeException ex) {
			otp.release(verified.challengeId(), ex);
			throw ex;
		}
	}

	private Verified verifiedPhone(PhoneVerifyRequest body) {
		Optional<UUID> challengeId = parse(body.challengeId());
		Optional<String> phone = challengeId.flatMap(id -> otp.verify(id, body.code()));
		return phone.map(value -> new Verified(challengeId.get(), value))
			.orElseThrow(
					() -> new ApiException(HttpStatus.UNAUTHORIZED, INVALID_OTP, "인증번호가 올바르지 않거나 만료되었습니다"));
	}

	/** 검증에 성공해 소모된 챌린지와 그 번호(E.164). */
	private record Verified(UUID challengeId, String phone) {
	}

	private static Optional<UUID> parse(String challengeId) {
		try {
			return Optional.of(UUID.fromString(challengeId.strip()));
		}
		catch (IllegalArgumentException ex) {
			return Optional.empty();
		}
	}

	private UserSummary summary(User user) {
		return UserSummary.of(user, identities.findProvidersByUserId(user.getId()));
	}

	private static ApiException badRequest(String message) {
		return new ApiException(HttpStatus.BAD_REQUEST, "bad_request", message);
	}

}

// ======== 노트 ========
// 1 실패 시 로그인 걷기 + OTP 되돌리기
//   설명: 오류 응답이면 로그인되지 않은 상태 + OTP 재사용 가능이어야 한다. 세션 로그인 도중 실패했으면 넣은 인증부터 걷어 내고
//   (discardLogin) 챌린지 소모를 되돌린다(otp.release).
//   관련: TASK-25, PhoneOtpService#release, SessionLogin#discardLogin
//   개념: 불변식
// 2 재활용 번호 보호(B4)
//   설명: 다른 수단(LOCAL·소셜·Cognito)도 있는 계정이면 기존 수단으로 다시 인증하기 전까지 제한 세션·토큰(stepUpRequired)이다.
//   관련: TASK-7
//   개념: step-up
// 3 제한 세션의 연결 금지(B4)
//   설명: 제한 세션이 새 수단을 붙여 그 수단으로 step-up 하는 우회를 막는다(403 step_up_required).
//   관련: TASK-7, StepUpRequiredException
//   개념: step-up
