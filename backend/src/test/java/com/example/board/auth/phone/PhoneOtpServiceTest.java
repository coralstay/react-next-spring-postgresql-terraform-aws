// ---
// title: PhoneOtpServiceTest
// description: PhoneOtpService 의 발송(정규화·한도 먼저·해시 저장·SMS 실패 503)과 검증(없음·만료 경계·소멸·시도 한도 잠금·틀린 코드 시도 증가·성공 소멸)·소모 되돌리기 분기를 고정 시계와 가짜 저장소로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. OTP 상태 규칙(TASK-7 규칙 B1 만료·소멸, B2 시도 한도, TASK-25 AC 5 소모 되돌리기)은 PhoneVerify*Test(통합)로만 덮였다.
//   만료 시각과 같은 순간, 시도 횟수가 한도-1·한도일 때 같은 경계를 컨테이너 없이 고정한다.
// [동작] 준비: OtpChallengeRepository·OtpRateLimiter·SmsSender·PlatformTransactionManager 목, 실제 PhoneNumbers(KR)·OtpCodes, 고정 Clock →
//   실행: send·verify·release → 단언: 저장한 챌린지(번호·해시·만료·IP), SMS 본문의 코드와 해시 일치, 결과 Optional, attempts·consumedAt, 예외 코드.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 트랜잭션 매니저가 목이라 FOR UPDATE 직렬화와 "실패도 커밋된다"는 성질은 보지 않는다(통합 PhoneVerifyAttemptsTest·PhoneVerifyRecoveryTest).
// TASK-72: PhoneOtpService 분기 단위 테스트(발송·검증 시도/잠금 상태·소모 되돌리기)
package com.example.board.auth.phone;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.transaction.PlatformTransactionManager;

import com.example.board.common.ApiException;
import com.example.board.common.RateLimitedException;
import com.example.board.sms.PhoneNumbers;
import com.example.board.sms.SmsDeliveryException;
import com.example.board.sms.SmsSender;

// == AC/DoD ==
/** TASK-72#1 PhoneOtpService 분기 단위 테스트. */
class PhoneOtpServiceTest {

	static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	static final String KEY = "unit-test-otp-hash-key-0123456789abcdef";

	static final String PHONE = "+821012345678";

	final OtpProperties properties = new OtpProperties(Duration.ofMinutes(3), 5, KEY, null, null, null);

	final OtpCodes codes = new OtpCodes(KEY);

	OtpChallengeRepository challenges;

	OtpRateLimiter rateLimiter;

	SmsSender sms;

	PhoneOtpService service;

	@BeforeEach
	void setUp() {
		challenges = mock(OtpChallengeRepository.class);
		rateLimiter = mock(OtpRateLimiter.class);
		sms = mock(SmsSender.class);
		when(challenges.saveAndFlush(any(OtpChallenge.class))).thenAnswer(inv -> inv.getArgument(0));
		service = new PhoneOtpService(challenges, new PhoneNumbers("KR", Set.of("KR")), sms, properties,
				Clock.fixed(NOW, ZoneOffset.UTC), mock(PlatformTransactionManager.class), rateLimiter);
	}

	OtpChallenge challenge(UUID id, String code, Instant expiresAt) {
		OtpChallenge challenge = OtpChallenge.issue(id, PHONE, codes.hash(id, PHONE, code), NOW.minusSeconds(10),
				expiresAt, "203.0.113.1");
		when(challenges.findForUpdateById(id)).thenReturn(Optional.of(challenge));
		return challenge;
	}

	@Test
	@DisplayName("TASK-72#1 발송: 번호를 E.164 로 정규화, 한도 확인 뒤 코드 해시만 저장(만료 = 지금 + TTL), SMS 본문의 코드가 그 해시와 맞다")
	void sendStoresHashAndSendsCode() {
		OtpChallengeResponse response = service.send("010-1234-5678", "203.0.113.9");

		verify(rateLimiter).check(PHONE, "203.0.113.9", NOW);
		ArgumentCaptor<OtpChallenge> saved = ArgumentCaptor.forClass(OtpChallenge.class);
		verify(challenges).saveAndFlush(saved.capture());
		OtpChallenge challenge = saved.getValue();
		assertThat(challenge.getId()).isEqualTo(response.challengeId());
		assertThat(challenge.getPhone()).isEqualTo(PHONE);
		assertThat(challenge.getExpiresAt()).isEqualTo(NOW.plus(Duration.ofMinutes(3)));
		assertThat(challenge.getCreatedAt()).isEqualTo(NOW);
		assertThat(challenge.isNew()).isTrue();
		assertThat(response.expiresIn()).isEqualTo(180);
		ArgumentCaptor<String> message = ArgumentCaptor.forClass(String.class);
		verify(sms).send(eq(PHONE), message.capture());
		Matcher code = Pattern.compile("인증번호 (\\d{6}) \\(3분").matcher(message.getValue());
		assertThat(code.find()).isTrue();
		assertThat(challenge.getCodeHash()).isNotEqualTo(code.group(1));
		assertThat(codes.matches(challenge.getCodeHash(), challenge.getId(), PHONE, code.group(1))).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 발송: 잘못된 번호는 400 invalid_phone — 한도를 세지도, 저장·발송하지도 않는다")
	void sendInvalidPhoneRejectedBeforeLimit() {
		assertThatThrownBy(() -> service.send("12", "203.0.113.9")).isInstanceOfSatisfying(ApiException.class,
				ex -> assertThat(ex.getError()).isEqualTo(PhoneNumbers.INVALID_PHONE));
		verify(rateLimiter, never()).check(any(), any(), any());
		verify(challenges, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B3 발송: 한도 초과(429)면 저장·발송하지 않는다")
	void sendRateLimitedStopsBeforeSave() {
		doThrow(new RateLimitedException(42, "x")).when(rateLimiter).check(any(), any(), any());

		assertThatThrownBy(() -> service.send("010-1234-5678", null)).isInstanceOf(RateLimitedException.class);
		verify(challenges, never()).saveAndFlush(any());
		verify(sms, never()).send(anyString(), anyString());
	}

	@Test
	@DisplayName("TASK-72#1 발송: SMS 발송 실패는 503 sms_unavailable(챌린지는 이미 저장 — 한도에 포함)")
	void sendSmsFailureIs503() {
		doThrow(new SmsDeliveryException("down", null)).when(sms).send(anyString(), anyString());

		assertThatThrownBy(() -> service.send("010-1234-5678", "203.0.113.9")).isInstanceOfSatisfying(
				ApiException.class, ex -> {
					assertThat(ex.getStatus().value()).isEqualTo(503);
					assertThat(ex.getError()).isEqualTo(PhoneOtpService.SMS_UNAVAILABLE);
				});
		verify(challenges).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 검증: 없는 챌린지는 빈 값")
	void verifyUnknownChallenge() {
		when(challenges.findForUpdateById(any())).thenReturn(Optional.empty());

		assertThat(service.verify(UUID.randomUUID(), "123456")).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 검증 성공: 번호를 돌려주고 챌린지를 지금 시각으로 소멸, 앞뒤 공백은 무시")
	void verifySuccessConsumes() {
		UUID id = UUID.randomUUID();
		OtpChallenge challenge = challenge(id, "123456", NOW.plusSeconds(1));

		assertThat(service.verify(id, " 123456 ")).contains(PHONE);
		assertThat(challenge.getConsumedAt()).isEqualTo(NOW);
		assertThat(challenge.getAttempts()).isZero();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B1 검증: 만료 시각과 같은 순간이면 맞는 코드도 빈 값(만료 경계), 시도도 늘지 않는다")
	void verifyAtExpiryBoundary() {
		UUID id = UUID.randomUUID();
		OtpChallenge challenge = challenge(id, "123456", NOW);

		assertThat(service.verify(id, "123456")).isEmpty();
		assertThat(challenge.getConsumedAt()).isNull();
		assertThat(challenge.getAttempts()).isZero();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B1 검증: 이미 쓴(소멸된) 챌린지는 맞는 코드라도 빈 값")
	void verifyConsumedChallenge() {
		UUID id = UUID.randomUUID();
		OtpChallenge challenge = challenge(id, "123456", NOW.plusSeconds(60));
		challenge.consume(NOW.minusSeconds(1));

		assertThat(service.verify(id, "123456")).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B2 검증: 틀린 코드는 attempts+1, null 코드도 틀린 것, 한도(5)에 이르면 맞는 코드도 빈 값(잠김)")
	void wrongCodesLockAtMaxAttempts() {
		UUID id = UUID.randomUUID();
		OtpChallenge challenge = challenge(id, "123456", NOW.plusSeconds(60));

		for (int i = 1; i <= 4; i++) {
			assertThat(service.verify(id, i == 1 ? null : "000000")).isEmpty();
			assertThat(challenge.getAttempts()).isEqualTo(i);
		}
		assertThat(challenge.isUsable(NOW, 5)).isTrue();
		assertThat(service.verify(id, "999999")).isEmpty();
		assertThat(challenge.getAttempts()).isEqualTo(5);

		assertThat(service.verify(id, "123456")).isEmpty();
		assertThat(challenge.getAttempts()).isEqualTo(5);
		assertThat(challenge.getConsumedAt()).isNull();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B2 검증: 시도 한도-1 에서 맞는 코드는 아직 성공한다")
	void correctCodeJustBelowLimit() {
		UUID id = UUID.randomUUID();
		OtpChallenge challenge = challenge(id, "123456", NOW.plusSeconds(60));
		for (int i = 0; i < 4; i++) {
			challenge.failedAttempt();
		}

		assertThat(service.verify(id, "123456")).contains(PHONE);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#5 되돌리기: 저장소 release 를 부르고 원래 예외는 건드리지 않는다")
	void releaseCallsRepository() {
		UUID id = UUID.randomUUID();
		RuntimeException cause = new IllegalStateException("account failed");

		service.release(id, cause);

		verify(challenges).release(id);
		assertThat(cause.getSuppressed()).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-25#5 되돌리기 실패(DB)는 던지지 않고 원래 예외에 suppressed 로 붙인다")
	void releaseFailureIsSuppressed() {
		UUID id = UUID.randomUUID();
		RuntimeException cause = new IllegalStateException("account failed");
		DataAccessResourceFailureException dbDown = new DataAccessResourceFailureException("down");
		when(challenges.release(id)).thenThrow(dbDown);

		service.release(id, cause);

		assertThat(cause.getSuppressed()).containsExactly(dbDown);
	}

	// == Coverage ==

}
