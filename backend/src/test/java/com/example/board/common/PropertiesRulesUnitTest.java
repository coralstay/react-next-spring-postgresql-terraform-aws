// ---
// title: PropertiesRulesUnitTest
// description: 설정 레코드(app.rate-limit·app.jwt·app.sms·app.uploads·app.otp)의 기본값·정규화·거부 규칙을 경계값 표로 확인하는 단위 테스트 — 스프링 바인딩 없이 생성자만 부른다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
// [왜] 설정 레코드의 compact 생성자는 잘못된 값으로 기동하지 않게 막는 마지막 문(0·음수 창, 짧은 비밀 키, 모르는 지역 코드, 전체보다 긴 시도 타임아웃)인데
//   지금은 부분 컨텍스트·전체 기동 테스트가 몇 값만 지난다. 경계값마다 분기를 단위로 고정해 피라미드 바닥을 넓힌다(카드 AC 4, 분기·경계값은 AC 1 과 같은 기준).
// [동작] 준비: 경계값 표(@ParameterizedTest) → 실행: 레코드 생성자 → 단언: 기본값으로 채워졌는지·정규화된 값, 거부할 값은 IllegalArgumentException 과
//   그 메시지의 설정 키.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.common.PropertiesRulesUnitTest"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] application.yml 키 이름·완화된 바인딩(kebab-case)·@DefaultValue 적용은 보지 않는다 — 스프링 바인딩은 부분 컨텍스트 슬라이스(SmsClientTimeoutTest 등)와 통합 테스트가 본다.
// TASK-72: 설정 레코드(rate-limit·jwt·sms·uploads·otp) 기본값·거부 규칙 단위 테스트
package com.example.board.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatIllegalArgumentException;
import static org.assertj.core.api.Assertions.assertThatNoException;

import java.time.Duration;
import java.util.List;
import java.util.Set;
import java.util.function.Function;
import java.util.stream.Stream;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.MethodSource;
import org.junit.jupiter.params.provider.NullAndEmptySource;
import org.junit.jupiter.params.provider.ValueSource;

import com.example.board.attachment.UploadProperties;
import com.example.board.auth.jwt.JwtProperties;
import com.example.board.auth.phone.OtpProperties;
import com.example.board.common.RateLimitProperties.Policy;
import com.example.board.sms.SmsProperties;

// == AC/DoD ==
/** TASK-72#4 설정 레코드 규칙 단위. */
class PropertiesRulesUnitTest {

	private static final String KEY32 = "k".repeat(32);

	// app.rate-limit

	static Arguments policy(String name, Function<RateLimitProperties, Policy> accessor, int max, Duration window) {
		return Arguments.of(name, accessor, max, window);
	}

	static Stream<Arguments> rateLimitDefaults() {
		return Stream.of(policy("loginAccount", RateLimitProperties::loginAccount, 5, Duration.ofMinutes(15)),
				policy("loginIp", RateLimitProperties::loginIp, 30, Duration.ofHours(1)),
				policy("signupIp", RateLimitProperties::signupIp, 10, Duration.ofHours(1)),
				policy("stepUp", RateLimitProperties::stepUp, 5, Duration.ofMinutes(15)),
				policy("postMinute", RateLimitProperties::postMinute, 3, Duration.ofMinutes(1)),
				policy("postHour", RateLimitProperties::postHour, 30, Duration.ofHours(1)),
				policy("comment", RateLimitProperties::comment, 10, Duration.ofMinutes(1)),
				policy("presign", RateLimitProperties::presign, 60, Duration.ofHours(1)));
	}

	static RateLimitProperties rateLimits(Policy presign, Integer maxPending) {
		return new RateLimitProperties(null, null, null, null, null, null, null, presign, maxPending);
	}

	@ParameterizedTest(name = "TASK-72#4 {0}")
	@MethodSource("rateLimitDefaults")
	@DisplayName("TASK-72#4 app.rate-limit: 정책을 비우면 정책별 기본값(max·window)으로 채운다")
	void rateLimitPolicyDefaults(String name, Function<RateLimitProperties, Policy> policy, int max, Duration window) {
		Policy actual = policy.apply(rateLimits(null, null));

		assertThat(actual.max()).isEqualTo(max);
		assertThat(actual.window()).isEqualTo(window);
	}

	@Test
	@DisplayName("TASK-72#4 app.rate-limit: 대기 첨부 상한 기본 20, 가장 긴 창은 기본 1시간이고 더 긴 창을 주면 그것이다")
	void rateLimitPendingAndLongestWindow() {
		assertThat(rateLimits(null, null).maxPendingAttachments()).isEqualTo(20);
		assertThat(rateLimits(null, null).longestWindow()).isEqualTo(Duration.ofHours(1));
		assertThat(rateLimits(new Policy(null, Duration.ofHours(6)), null).longestWindow()).isEqualTo(Duration.ofHours(6));
	}

	@ParameterizedTest(name = "TASK-72#4 max={0} window={1} → max={2} window={3}")
	@CsvSource(nullValues = "null", value = { "null, null, 60, PT1H", "7, null, 7, PT1H", "null, PT5M, 60, PT5M",
			"1, PT1S, 1, PT1S" })
	@DisplayName("TASK-72#4 app.rate-limit: 정책의 한쪽만 주면 나머지는 기본값(부분 덮어쓰기)")
	void rateLimitPartialPolicy(Integer max, Duration window, int expectedMax, Duration expectedWindow) {
		Policy presign = rateLimits(new Policy(max, window), null).presign();

		assertThat(presign.max()).isEqualTo(expectedMax);
		assertThat(presign.window()).isEqualTo(expectedWindow);
	}

	@ParameterizedTest(name = "TASK-72#4 max={0}")
	@ValueSource(ints = { 0, -1, Integer.MIN_VALUE })
	@DisplayName("TASK-72#4 app.rate-limit: max 가 1 미만이면 기동하지 않는다")
	void rateLimitMaxBelowOne(int max) {
		assertThatIllegalArgumentException().isThrownBy(() -> new Policy(max, null)).withMessageContaining(".max");
	}

	@ParameterizedTest(name = "TASK-72#4 window={0}")
	@ValueSource(strings = { "PT0S", "-PT1S", "-PT1H" })
	@DisplayName("TASK-72#4 app.rate-limit: window 가 0 이거나 음수면 기동하지 않는다")
	void rateLimitWindowNotPositive(Duration window) {
		assertThatIllegalArgumentException().isThrownBy(() -> new Policy(null, window)).withMessageContaining(".window");
	}

	@ParameterizedTest(name = "TASK-72#4 maxPending={0}")
	@ValueSource(ints = { 0, -1 })
	@DisplayName("TASK-72#4 app.rate-limit: 대기 첨부 상한이 1 미만이면 기동하지 않고, 1 은 받는다")
	void rateLimitMaxPendingBelowOne(int maxPending) {
		assertThatIllegalArgumentException().isThrownBy(() -> rateLimits(null, maxPending))
			.withMessageContaining("max-pending-attachments");
		assertThat(rateLimits(null, 1).maxPendingAttachments()).isEqualTo(1);
	}

	// app.jwt

	@ParameterizedTest(name = "TASK-72#4 secret [{0}]")
	@NullAndEmptySource
	@ValueSource(strings = { "k", "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk", "가나다라마바사아자차" })
	@DisplayName("TASK-72#4 app.jwt: 비밀 키가 없거나 32바이트(UTF-8) 미만이면 기동하지 않는다 — 31바이트·한글 10자(30바이트) 포함")
	void jwtSecretTooShort(String secret) {
		assertThatIllegalArgumentException().isThrownBy(() -> new JwtProperties(secret, null, null, null))
			.withMessageContaining("app.jwt.secret");
	}

	@ParameterizedTest(name = "TASK-72#4 secret [{0}]")
	@ValueSource(strings = { "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk", "가나다라마바사아자차카" })
	@DisplayName("TASK-72#4 app.jwt: 32바이트 이상이면 받는다 — 글자 수가 아니라 UTF-8 바이트로 센다(한글 11자 = 33바이트)")
	void jwtSecretBoundaryAccepted(String secret) {
		assertThatNoException().isThrownBy(() -> new JwtProperties(secret, null, null, null));
	}

	@ParameterizedTest(name = "TASK-72#4 issuer [{0}] → {1}")
	@CsvSource(nullValues = "null", value = { "null, board", "'', board", "'   ', board", "my-board, my-board" })
	@DisplayName("TASK-72#4 app.jwt: issuer 가 비면 board, TTL 을 비우면 access 15분·refresh 14일")
	void jwtDefaults(String issuer, String expected) {
		JwtProperties properties = new JwtProperties(KEY32, issuer, null, null);

		assertThat(properties.issuer()).isEqualTo(expected);
		assertThat(properties.accessTokenTtl()).isEqualTo(Duration.ofMinutes(15));
		assertThat(properties.refreshTokenTtl()).isEqualTo(Duration.ofDays(14));
	}

	@Test
	@DisplayName("TASK-72#4 app.jwt: 준 TTL 은 그대로 둔다")
	void jwtGivenTtlKept() {
		JwtProperties properties = new JwtProperties(KEY32, "x", Duration.ofMinutes(1), Duration.ofDays(1));

		assertThat(properties.accessTokenTtl()).isEqualTo(Duration.ofMinutes(1));
		assertThat(properties.refreshTokenTtl()).isEqualTo(Duration.ofDays(1));
	}

	// app.sms

	@ParameterizedTest(name = "TASK-72#4 provider [{0}] → {1}")
	@CsvSource(nullValues = "null", value = { "null, console", "'', console", "'  ', console", "' AWS ', aws",
			"Memory, memory", "console, console" })
	@DisplayName("TASK-72#4 app.sms: provider 는 비면 console, 앞뒤 공백을 떼고 소문자로 맞춘다")
	void smsProviderNormalized(String provider, String expected) {
		assertThat(new SmsProperties(provider, null, null, null).provider()).isEqualTo(expected);
	}

	@ParameterizedTest(name = "TASK-72#4 provider [{0}]")
	@ValueSource(strings = { "twilio", "sns", "a ws" })
	@DisplayName("TASK-72#4 app.sms: 모르는 provider 면 기동하지 않는다")
	void smsUnknownProvider(String provider) {
		assertThatIllegalArgumentException().isThrownBy(() -> new SmsProperties(provider, null, null, null))
			.withMessageContaining("app.sms.provider");
	}

	@Test
	@DisplayName("TASK-72#4 app.sms: 지역을 비우면 기본 지역 KR·허용 지역 {KR}, aws 를 비우면 us-east-1·10초·4초")
	void smsDefaults() {
		SmsProperties properties = new SmsProperties(null, " ", Set.of(), null);

		assertThat(properties.defaultRegion()).isEqualTo("KR");
		assertThat(properties.allowedRegions()).containsExactly("KR");
		assertThat(properties.aws().region()).isEqualTo("us-east-1");
		assertThat(properties.aws().apiCallTimeout()).isEqualTo(Duration.ofSeconds(10));
		assertThat(properties.aws().apiCallAttemptTimeout()).isEqualTo(Duration.ofSeconds(4));
		assertThat(new SmsProperties(null, null, null, null).allowedRegions()).containsExactly("KR");
	}

	@Test
	@DisplayName("TASK-72#4 TASK-22#4 app.sms: 허용 지역은 공백을 떼고 대문자로 맞춘다")
	void smsRegionsNormalized() {
		assertThat(new SmsProperties(null, "US", Set.of(" us ", "kr"), null).allowedRegions())
			.containsExactlyInAnyOrder("US", "KR");
	}

	static Stream<Set<String>> unknownRegions() {
		return Stream.of(Set.of("XX"), Set.of("KR", "ZZ"), Set.of("KOR"));
	}

	@ParameterizedTest(name = "TASK-72#4 {0}")
	@MethodSource("unknownRegions")
	@DisplayName("TASK-72#4 TASK-22#4 app.sms: 허용 지역에 ISO 3166-1 alpha-2 가 아닌 코드가 하나라도 있으면 기동하지 않는다")
	void smsUnknownRegion(Set<String> regions) {
		assertThatIllegalArgumentException().isThrownBy(() -> new SmsProperties(null, null, regions, null))
			.withMessageContaining("app.sms.allowed-regions");
	}

	@ParameterizedTest(name = "TASK-72#4 total={0} attempt={1}")
	@CsvSource({ "PT0S, PT1S", "-PT1S, PT1S", "PT10S, PT0S", "PT10S, -PT1S", "PT3S, PT4S" })
	@DisplayName("TASK-72#4 TASK-25#4 app.sms.aws: 타임아웃이 0·음수이거나 시도 상한이 전체보다 길면 기동하지 않는다")
	void smsAwsTimeoutsRejected(Duration total, Duration attempt) {
		assertThatIllegalArgumentException().isThrownBy(() -> new SmsProperties.Aws(null, null, null, total, attempt))
			.withMessageContaining("app.sms.aws.");
	}

	@ParameterizedTest(name = "TASK-72#4 region [{0}] → {1}")
	@CsvSource(nullValues = "null", value = { "null, us-east-1", "'  ', us-east-1", "ap-northeast-2, ap-northeast-2" })
	@DisplayName("TASK-72#4 app.sms.aws: 리전이 비면 us-east-1, 시도 상한 = 전체 상한은 받는다")
	void smsAwsRegionAndEqualTimeouts(String region, String expected) {
		SmsProperties.Aws aws = new SmsProperties.Aws(region, null, null, Duration.ofSeconds(5), Duration.ofSeconds(5));

		assertThat(aws.region()).isEqualTo(expected);
		assertThat(aws.apiCallAttemptTimeout()).isEqualTo(aws.apiCallTimeout());
	}

	// app.uploads

	/** 기본값(@DefaultValue 와 같은 값)으로 만든 뒤 일부 필드만 바꾼다. */
	static UploadProperties uploads(String bucket, Duration apiCallTimeout, Duration apiCallAttemptTimeout,
			Duration orphanGracePeriod, int cleanupMaxItems, Duration cleanupMaxDuration) {
		return new UploadProperties(bucket, "us-east-1", "", false, "", "", "/uploads/", Duration.ofMinutes(5),
				Duration.ofHours(24), apiCallTimeout, apiCallAttemptTimeout, orphanGracePeriod, cleanupMaxItems,
				cleanupMaxDuration);
	}

	static Stream<Arguments> uploadDurationsRejected() {
		Duration ok = Duration.ofSeconds(5);
		Duration two = Duration.ofSeconds(2);
		Duration week = Duration.ofDays(7);
		Duration ten = Duration.ofMinutes(10);
		return Stream.of(null, Duration.ZERO, Duration.ofSeconds(-1))
			.flatMap(bad -> Stream.of(
					Arguments.of("api-call-timeout", bad, (Runnable) () -> uploads("", bad, two, week, 1, ten)),
					Arguments.of("api-call-attempt-timeout", bad, (Runnable) () -> uploads("", ok, bad, week, 1, ten)),
					Arguments.of("orphan-grace-period", bad, (Runnable) () -> uploads("", ok, two, bad, 1, ten)),
					Arguments.of("cleanup-max-duration", bad, (Runnable) () -> uploads("", ok, two, week, 1, bad))));
	}

	@ParameterizedTest(name = "TASK-72#4 {0} = {1}")
	@MethodSource("uploadDurationsRejected")
	@DisplayName("TASK-72#4 TASK-26#3 TASK-26#4 app.uploads: 시간 설정이 없거나 0·음수면 그 키 이름으로 기동을 거부한다")
	void uploadDurationNotPositive(String key, Duration value, Runnable build) {
		assertThatIllegalArgumentException().isThrownBy(build::run).withMessageContaining("app.uploads." + key);
	}

	@ParameterizedTest(name = "TASK-72#4 cleanup-max-items={0}")
	@ValueSource(ints = { 0, -1 })
	@DisplayName("TASK-72#4 TASK-26#4 app.uploads: 정리 건수 상한이 양수가 아니면 기동하지 않는다")
	void uploadCleanupItemsNotPositive(int items) {
		assertThatIllegalArgumentException()
			.isThrownBy(() -> uploads("", Duration.ofSeconds(5), Duration.ofSeconds(2), Duration.ofDays(7), items,
					Duration.ofMinutes(10)))
			.withMessageContaining("cleanup-max-items");
	}

	@ParameterizedTest(name = "TASK-72#4 cleanup-max-duration={0} 거부={1}")
	@CsvSource({ "PT20M, false", "PT20M1S, true", "PT1S, false", "PT1H, true" })
	@DisplayName("TASK-72#4 TASK-26#4 app.uploads: 정리 시간 상한은 20분(락 30분보다 짧게)까지, 넘으면 기동하지 않는다")
	void uploadCleanupDurationCap(Duration duration, boolean rejected) {
		Runnable build = () -> uploads("", Duration.ofSeconds(5), Duration.ofSeconds(2), Duration.ofDays(7), 1,
				duration);
		if (rejected) {
			assertThatIllegalArgumentException().isThrownBy(build::run).withMessageContaining("cleanup-max-duration");
		}
		else {
			assertThatNoException().isThrownBy(build::run);
		}
	}

	@ParameterizedTest(name = "TASK-72#4 total={0} attempt={1} 거부={2}")
	@CsvSource({ "PT5S, PT2S, false", "PT5S, PT5S, false", "PT5S, PT5.001S, true", "PT1S, PT2S, true" })
	@DisplayName("TASK-72#4 TASK-26#3 app.uploads: 시도 상한은 전체 상한 이하만 받는다")
	void uploadAttemptNotLongerThanTotal(Duration total, Duration attempt, boolean rejected) {
		Runnable build = () -> uploads("", total, attempt, Duration.ofDays(7), 1, Duration.ofMinutes(10));
		if (rejected) {
			assertThatIllegalArgumentException().isThrownBy(build::run).withMessageContaining("api-call-attempt-timeout");
		}
		else {
			assertThatNoException().isThrownBy(build::run);
		}
	}

	@ParameterizedTest(name = "TASK-72#4 bucket [{0}] → {1}")
	@CsvSource(nullValues = "null", value = { "null, false", "'', false", "'   ', false", "board-uploads, true" })
	@DisplayName("TASK-72#4 TASK-11 app.uploads: 버킷이 비면 업로드 기능이 꺼진다")
	void uploadEnabled(String bucket, boolean enabled) {
		assertThat(uploads(bucket, Duration.ofSeconds(5), Duration.ofSeconds(2), Duration.ofDays(7), 1,
				Duration.ofMinutes(10))
			.enabled()).isEqualTo(enabled);
	}

	@ParameterizedTest(name = "TASK-72#4 {0} + {1} → {2}")
	@CsvSource({ "/uploads/, uploads/a/b.png, /uploads/a/b.png", "/uploads, uploads/a.png, /uploads/a.png",
			"http://localhost:9000/board/uploads/, uploads/x.webp, http://localhost:9000/board/uploads/x.webp",
			"/uploads/, other/x.png, /uploads/other/x.png", "/u, uploadsx.png, /u/uploadsx.png" })
	@DisplayName("TASK-72#4 TASK-11 app.uploads: 공개 URL = base(끝 / 보정) + 키에서 uploads/ 뒤(접두어가 없으면 키 전체)")
	void uploadPublicUrl(String base, String key, String expected) {
		assertThat(UploadProperties.publicUrl(base, key)).isEqualTo(expected);
	}

	// app.otp

	@ParameterizedTest(name = "TASK-72#4 hash-key [{0}]")
	@NullAndEmptySource
	@ValueSource(strings = { "short", "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk" })
	@DisplayName("TASK-72#4 app.otp: 해시 키가 없거나 32바이트 미만이면 기동하지 않는다")
	void otpHashKeyTooShort(String key) {
		assertThatIllegalArgumentException().isThrownBy(() -> new OtpProperties(null, null, key, null, null, null))
			.withMessageContaining("app.otp.hash-key");
	}

	@Test
	@DisplayName("TASK-72#4 app.otp: 비우면 TTL 3분·시도 5·번호 쿨다운 60초·번호 하루 10·IP 시간당 20")
	void otpDefaults() {
		OtpProperties properties = new OtpProperties(null, null, KEY32, null, null, null);

		assertThat(List.of(properties.ttl(), properties.phoneCooldown()))
			.containsExactly(Duration.ofMinutes(3), Duration.ofSeconds(60));
		assertThat(List.of(properties.maxAttempts(), properties.phoneDailyLimit(), properties.ipHourlyLimit()))
			.containsExactly(5, 10, 20);
	}

	@ParameterizedTest(name = "TASK-72#4 {0}")
	@CsvSource(nullValues = "null", value = { "max-attempts, 0, null, null", "phone-daily-limit, null, 0, null",
			"ip-hourly-limit, null, null, 0", "max-attempts, -1, null, null" })
	@DisplayName("TASK-72#4 app.otp: 시도·번호 하루·IP 시간당 한도가 1 미만이면 그 키 이름으로 기동을 거부한다")
	void otpLimitsBelowOne(String key, Integer maxAttempts, Integer phoneDaily, Integer ipHourly) {
		assertThatIllegalArgumentException()
			.isThrownBy(() -> new OtpProperties(null, maxAttempts, KEY32, null, phoneDaily, ipHourly))
			.withMessageContaining("app.otp." + key);
	}

	@ParameterizedTest(name = "TASK-72#4 ttl={0}")
	@ValueSource(strings = { "PT0S", "-PT1S" })
	@DisplayName("TASK-72#4 app.otp: TTL 이 0·음수면 기동하지 않는다")
	void otpTtlNotPositive(Duration ttl) {
		assertThatIllegalArgumentException().isThrownBy(() -> new OtpProperties(ttl, null, KEY32, null, null, null))
			.withMessageContaining("app.otp.ttl");
	}

	@ParameterizedTest(name = "TASK-72#4 cooldown={0} 거부={1}")
	@CsvSource({ "-PT1S, true", "PT0S, false", "PT1S, false" })
	@DisplayName("TASK-72#4 app.otp: 번호 쿨다운은 0(끔)까지 받고 음수는 거부한다")
	void otpCooldown(Duration cooldown, boolean rejected) {
		Runnable build = () -> new OtpProperties(null, null, KEY32, cooldown, null, null);
		if (rejected) {
			assertThatIllegalArgumentException().isThrownBy(build::run).withMessageContaining("app.otp.phone-cooldown");
		}
		else {
			assertThatNoException().isThrownBy(build::run);
		}
	}

	// == Coverage ==

}
