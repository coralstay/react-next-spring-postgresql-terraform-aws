// ---
// title: PhoneStepUpIdentityWebMvcTest
// description: PhoneAuthController(OTP 발송·검증·연결), StepUpController, IdentityController 를 실제 보안 체인과 함께 @WebMvcTest 로 띄워 요청 검증·오류 계약·상태 코드·CSRF·제한 세션 규칙·OTP 소모 되돌리기 호출을 확인하는 슬라이스 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 카드 AC 2. 휴대폰 로그인(TASK-7 규칙 B4 제한 세션, TASK-25 AC 5 실패 시 OTP 되돌리기), step-up, 계정 연결 시작의 HTTP 계약은
//   PhoneVerify*Test·PhoneStepUpTest·IdentitiesApiTest(통합)로만 확인됐다.
// [동작] 준비: AuthControllerWebMvcTest 와 같은 @WebMvcTest·SecuritySliceConfiguration(같은 캐시 컨텍스트), PhoneOtpService·PhoneIdentityService·IdentityService·
//   LocalAccountService·TokenService 목 → 실행: MockMvc 요청(세션·Bearer·CSRF) → 단언: 상태, JSON 오류 코드, 리다이렉트, 목 호출(release·issueForLogin 인자).
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=slice --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 실제 SMS·OTP 저장·OAuth 제공자 콜백은 없다(목, 등록된 제공자 0개). 연결 성공 리다이렉트(등록된 제공자)는 통합 IdentityLinkTest 가 본다.
// TASK-72: 휴대폰 OTP·step-up·로그인 수단 컨트롤러 슬라이스 테스트
package com.example.board.auth;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.ResultActions;

import com.example.board.support.SecuritySliceConfiguration;
import com.example.board.auth.identity.IdentityController;
import com.example.board.auth.identity.IdentityInUseException;
import com.example.board.auth.identity.IdentityService;
import com.example.board.auth.local.LocalAccountService;
import com.example.board.auth.phone.OtpChallengeResponse;
import com.example.board.auth.phone.PhoneAuthController;
import com.example.board.auth.token.TokenResponse;
import com.example.board.common.ApiException;
import com.example.board.user.AuthProvider;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#2 휴대폰 OTP·step-up·로그인 수단 슬라이스. */
@Tag("slice")
@WebMvcTest(controllers = { AuthController.class, CsrfController.class, StepUpController.class,
		PhoneAuthController.class, IdentityController.class })
@Import(SecuritySliceConfiguration.class)
class PhoneStepUpIdentityWebMvcTest extends AuthWebSliceSupport {

	static final AuthUser ALICE = new AuthUser(1L, Role.USER, UserStatus.ACTIVE);

	static final AuthUser RESTRICTED = new AuthUser(1L, Role.USER, UserStatus.ACTIVE, true);

	static final String PHONE = "+821012345678";

	static final UUID CHALLENGE = UUID.fromString("11111111-2222-3333-4444-555555555555");

	static final String VERIFY = "{\"challengeId\":\"" + CHALLENGE + "\",\"code\":\"123456\"}";

	static User alice() {
		User user = User.create("alice");
		ReflectionTestUtils.setField(user, "id", 1L);
		return user;
	}

	static ResultActions error(ResultActions actions, int status, String code) throws Exception {
		return actions.andExpect(status().is(status))
			.andExpect(jsonPath("$.status").value(status))
			.andExpect(jsonPath("$.error").value(code));
	}

	ResultActions verifyRequest(String query, org.springframework.test.web.servlet.request.RequestPostProcessor... extra)
			throws Exception {
		var builder = post("/auth/phone/verify" + query).contentType(MediaType.APPLICATION_JSON).content(VERIFY);
		for (var processor : extra) {
			builder = builder.with(processor);
		}
		return mvc.perform(builder);
	}

	@Test
	@DisplayName("TASK-72#2 OTP 발송: 202 {challengeId, expiresIn}, 클라이언트 IP 를 넘긴다 — CSRF 없으면 403 csrf, 빈 번호는 400 validation")
	void sendOtp() throws Exception {
		when(otp.send("010-1234-5678", IP)).thenReturn(new OtpChallengeResponse(CHALLENGE, 180));

		mvc.perform(post("/auth/phone/otp").with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"phone\":\"010-1234-5678\"}"))
			.andExpect(status().isAccepted())
			.andExpect(jsonPath("$.challengeId").value(CHALLENGE.toString()))
			.andExpect(jsonPath("$.expiresIn").value(180));
		error(mvc.perform(post("/auth/phone/otp").contentType(MediaType.APPLICATION_JSON)
			.content("{\"phone\":\"010-1234-5678\"}")), 403, "csrf");
		error(mvc.perform(post("/auth/phone/otp").with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"phone\":\"\"}")), 400, "validation").andExpect(jsonPath("$.fields.phone").isString());
	}

	@Test
	@DisplayName("TASK-72#2 OTP 검증: UUID 가 아닌 challengeId·틀린 코드는 같은 401 invalid_otp(되돌리기 없음)")
	void verifyInvalidOtp() throws Exception {
		error(mvc.perform(post("/auth/phone/verify?token=jwt").contentType(MediaType.APPLICATION_JSON)
			.content("{\"challengeId\":\"nope\",\"code\":\"123456\"}")), 401, "invalid_otp");
		verify(otp, never()).verify(any(), any());

		when(otp.verify(CHALLENGE, "123456")).thenReturn(Optional.empty());
		error(verifyRequest("?token=jwt"), 401, "invalid_otp");
		verify(otp, never()).release(any(), any());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-7#B4 OTP 토큰 로그인: CSRF 면제, 다른 수단도 있는 계정이면 제한 토큰(stepUpRequired=true)으로 발급")
	void verifyTokenLoginRestricted() throws Exception {
		User user = alice();
		when(otp.verify(CHALLENGE, "123456")).thenReturn(Optional.of(PHONE));
		when(phoneIdentities.resolveForLogin(PHONE)).thenReturn(user);
		when(identities.existsByUserIdAndProviderNot(1L, AuthProvider.PHONE)).thenReturn(true);
		when(tokens.issueForLogin(user, true)).thenReturn(TokenResponse.bearer("a", "r", 900));

		verifyRequest("?token=jwt").andExpect(status().isOk()).andExpect(jsonPath("$.accessToken").value("a"));
		verify(tokens).issueForLogin(user, true);
	}

	@Test
	@DisplayName("TASK-72#2 OTP 세션 로그인: CSRF 필요, 휴대폰만 있는 계정은 제한 없는 세션 요약")
	void verifySessionLogin() throws Exception {
		when(otp.verify(CHALLENGE, "123456")).thenReturn(Optional.of(PHONE));
		when(phoneIdentities.resolveForLogin(PHONE)).thenReturn(alice());
		when(identities.findProvidersByUserId(1L)).thenReturn(List.of(AuthProvider.PHONE));

		error(verifyRequest(""), 403, "csrf");
		verifyRequest("", xsrf()).andExpect(status().isOk())
			.andExpect(jsonPath("$.stepUpRequired").value(false))
			.andExpect(jsonPath("$.providers[0]").value("PHONE"));
	}

	@Test
	@DisplayName("TASK-72#2 TASK-25#5 OTP 로그인: 코드가 맞은 뒤 정지 계정이면 403 suspended 이고 OTP 소모를 되돌린다")
	void verifySuspendedReleasesOtp() throws Exception {
		User user = alice();
		user.suspend();
		when(otp.verify(CHALLENGE, "123456")).thenReturn(Optional.of(PHONE));
		when(phoneIdentities.resolveForLogin(PHONE)).thenReturn(user);

		error(verifyRequest("?token=jwt"), 403, AuthErrors.SUSPENDED);
		verify(otp).release(eq(CHALLENGE), any(ApiException.class));
		verify(tokens, never()).issueForLogin(any(), eq(false));
	}

	@Test
	@DisplayName("TASK-72#2 OTP 검증: ?token=jwt 가 아닌 값은 400 validation, Bearer 세션 로그인은 400 bad_request")
	void verifyBadModes() throws Exception {
		error(verifyRequest("?token=x", xsrf()), 400, "validation")
			.andExpect(jsonPath("$.fields.token").isString());
		error(verifyRequest("", bearer(ALICE)), 400, "bad_request");
		verify(otp, never()).verify(any(), any());
	}

	@Test
	@DisplayName("TASK-72#2 OTP 연결: 익명은 401, token 과 같이 쓰면 400, 제한 세션은 403 step_up_required — 모두 코드를 소모하지 않는다")
	void linkRejections() throws Exception {
		error(verifyRequest("?link=true", xsrf()), 401, "unauthorized");
		error(verifyRequest("?link=true&token=jwt", bearer(ALICE)), 400, "bad_request");
		error(verifyRequest("?link=true", bearer(RESTRICTED)), 403, "step_up_required");
		verify(otp, never()).verify(any(), any());
	}

	@Test
	@DisplayName("TASK-72#2 TASK-3#3 OTP 연결은 CSRF 면제가 아니다: 세션 + ?link=true&token=jwt 도 CSRF 없으면 403 csrf")
	void linkNotCsrfExempt() throws Exception {
		error(mvc.perform(post("/auth/phone/verify?link=true&token=jwt").session(session(ALICE))
			.contentType(MediaType.APPLICATION_JSON)
			.content(VERIFY)), 403, "csrf");
	}

	@Test
	@DisplayName("TASK-72#2 OTP 연결 성공: 현재 계정에 번호를 붙이고 요약, 다른 계정의 번호면 409 identity_in_use + 소모 되돌리기")
	void linkSuccessAndConflict() throws Exception {
		when(otp.verify(CHALLENGE, "123456")).thenReturn(Optional.of(PHONE));
		when(users.findById(1L)).thenReturn(Optional.of(alice()));
		when(identities.findProvidersByUserId(1L)).thenReturn(List.of(AuthProvider.LOCAL, AuthProvider.PHONE));

		verifyRequest("?link=true", bearer(ALICE)).andExpect(status().isOk())
			.andExpect(jsonPath("$.providers.length()").value(2));
		verify(phoneIdentities).link(1L, PHONE);

		doThrow(new IdentityInUseException()).when(phoneIdentities).link(1L, PHONE);
		error(verifyRequest("?link=true", bearer(ALICE)), 409, IdentityInUseException.CODE);
		verify(otp).release(eq(CHALLENGE), any(IdentityInUseException.class));
	}

	@Test
	@DisplayName("TASK-72#2 step-up: LOCAL 없음 400 step_up_unavailable, 틀림 401, Bearer 성공은 본문 family 폐기 + 제한 없는 토큰")
	void stepUpLocal() throws Exception {
		String body = "{\"password\":\"passw0rd!\",\"refreshToken\":\"old\"}";
		when(localAccounts.verifyPassword(1L, "passw0rd!")).thenReturn(false)
			.thenThrow(LocalAccountService.invalidCredentials())
			.thenReturn(true);
		User user = alice();
		when(users.findById(1L)).thenReturn(Optional.of(user));
		when(tokens.issueForLogin(user, false)).thenReturn(TokenResponse.bearer("a", "r", 900));

		error(mvc.perform(post("/auth/step-up/local").with(bearer(RESTRICTED))
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)), 400, StepUpController.STEP_UP_UNAVAILABLE);
		error(mvc.perform(post("/auth/step-up/local").with(bearer(RESTRICTED))
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)), 401, LocalAccountService.INVALID_CREDENTIALS);
		mvc.perform(post("/auth/step-up/local").with(bearer(RESTRICTED))
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)).andExpect(status().isOk()).andExpect(jsonPath("$.accessToken").value("a"));
		verify(tokens).revokeFamilyOf(1L, "old");
	}

	@Test
	@DisplayName("TASK-72#2 step-up(세션): CSRF 필요, 성공하면 제한 없는 세션 요약, 정지 계정은 403 suspended, 빈 비밀번호는 400")
	void stepUpSession() throws Exception {
		User user = alice();
		when(localAccounts.verifyPassword(1L, "passw0rd!")).thenReturn(true);
		when(users.findById(1L)).thenReturn(Optional.of(user));
		String body = "{\"password\":\"passw0rd!\"}";

		error(mvc.perform(post("/auth/step-up/local").session(session(RESTRICTED))
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)), 403, "csrf");
		mvc.perform(post("/auth/step-up/local").session(session(RESTRICTED))
			.with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)).andExpect(status().isOk()).andExpect(jsonPath("$.stepUpRequired").value(false));
		error(mvc.perform(post("/auth/step-up/local").session(session(RESTRICTED))
			.with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"password\":\"\"}")), 400, "validation").andExpect(jsonPath("$.fields.password").isString());

		user.suspend();
		error(mvc.perform(post("/auth/step-up/local").session(session(RESTRICTED))
			.with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content(body)), 403, AuthErrors.SUSPENDED);
	}

	@Test
	@DisplayName("TASK-72#2 step-up 은 인증이 필요하다: 익명은 401")
	void stepUpRequiresAuthentication() throws Exception {
		error(mvc.perform(post("/auth/step-up/local").with(xsrf())
			.contentType(MediaType.APPLICATION_JSON)
			.content("{\"password\":\"x\"}")), 401, "unauthorized");
		verify(localAccounts, never()).verifyPassword(any(), anyString());
	}

	@Test
	@DisplayName("TASK-72#2 로그인 수단: 목록 200, 해제 204, 마지막 하나는 409 last_identity, 남의 것은 404, 익명은 401")
	void identities() throws Exception {
		when(identityService.list(1L)).thenReturn(List.of());
		mvc.perform(get("/me/identities").with(bearer(ALICE))).andExpect(status().isOk()).andExpect(jsonPath("$").isArray());

		mvc.perform(delete("/me/identities/5").with(bearer(ALICE))).andExpect(status().isNoContent());
		verify(identityService).unlink(1L, 5L);

		doThrow(new ApiException(HttpStatus.CONFLICT, IdentityService.LAST_IDENTITY, "x")).when(identityService)
			.unlink(1L, 6L);
		error(mvc.perform(delete("/me/identities/6").with(bearer(ALICE))), 409, IdentityService.LAST_IDENTITY);
		doThrow(new ApiException(HttpStatus.NOT_FOUND, IdentityService.NOT_FOUND, "x")).when(identityService)
			.unlink(1L, 7L);
		error(mvc.perform(delete("/me/identities/7").with(bearer(ALICE))), 404, IdentityService.NOT_FOUND);

		error(mvc.perform(get("/me/identities")), 401, "unauthorized");
	}

	@Test
	@DisplayName("TASK-72#2 TASK-20#4 로그인 수단 해제: 숫자가 아닌 id 는 400 validation + fields.id")
	void unlinkBadId() throws Exception {
		error(mvc.perform(delete("/me/identities/abc").with(bearer(ALICE))), 400, "validation")
			.andExpect(jsonPath("$.fields.id").isString());
	}

	@Test
	@DisplayName("TASK-72#2 연결 시작: Bearer 는 400, 제한 세션은 403 step_up_required, 등록되지 않은 제공자는 404 unknown_provider")
	void startLink() throws Exception {
		error(mvc.perform(get("/me/identities/link/google").with(bearer(ALICE))), 400, "bad_request");
		error(mvc.perform(get("/me/identities/link/google").session(session(RESTRICTED))), 403, "step_up_required");
		error(mvc.perform(get("/me/identities/link/Google").session(session(ALICE))), 404, "unknown_provider");
	}

	// == Coverage ==

}
