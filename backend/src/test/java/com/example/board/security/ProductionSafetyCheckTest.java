// ---
// title: ProductionSafetyCheckTest
// description: 운영 모드 판정과 공개된 dev 비밀값·같은/저엔트로피 비밀값·비보안 쿠키·기본 DB 비밀번호·IP 헤더 누락·aws 아닌 SMS에서 기동을 막는 안전 검사를 검증하고 로컬 http는 허용하는지 확인 (TASK-21)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-08'
// ---
package com.example.board.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Map;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.WebApplicationType;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.core.env.SystemEnvironmentPropertySource;
import org.springframework.mock.env.MockEnvironment;

import com.example.board.BoardApplication;

/** TASK-21 운영 모드 판정과 기동 시 안전 설정 검사 (doc-2 BE-8). */
@ExtendWith(OutputCaptureExtension.class)
// TASK-71#2 슬라이스 층(make test-slice): 스프링 부분 컨텍스트(ApplicationContextRunner)·stub 서버만 쓰고 전체 기동·컨테이너는 없다
@Tag("slice")
class ProductionSafetyCheckTest {

	static final String DEV_JWT = "dev-only-insecure-jwt-secret-change-me-0123456789";

	static final String DEV_OTP = "dev-only-insecure-otp-hash-key-change-me-0123456789";

	/** 운영에 맞는 설정. 각 테스트가 하나씩 망가뜨린다. */
	static MockEnvironment safeProduction() {
		return new MockEnvironment().withProperty("app.public-base-url", "https://board.example.com")
			.withProperty("app.jwt.secret", "Zt0q9w1Lr3m8Xc5Vb7Nn2Kk4Jj6Hh8Gg0Ff2Dd4Ss6Aa")
			.withProperty("app.otp.hash-key", "Qw8Er7Ty6Ui5Op4As3Df2Gh1Jk0Lz9Xc8Vb7Nm6Qa5W")
			.withProperty("app.security.cookie-secure", "true")
			.withProperty("spring.datasource.password", "R4nd0m-db-p4ssw0rd-from-ssm")
			.withProperty("app.client-ip.header", "CloudFront-Viewer-Address")
			.withProperty("app.sms.provider", "aws");
	}

	@Test
	@DisplayName("TASK-21#1 운영 모드 판정: PUBLIC_BASE_URL 이 https 면 운영, http 면 아니다. production-mode=true|false 로 강제할 수 있다")
	void productionModeDetection() {
		assertThat(ProductionMode.isProduction(new MockEnvironment())).as("기본(로컬 http)").isFalse();
		assertThat(ProductionMode.isProduction(
				new MockEnvironment().withProperty("app.public-base-url", "http://localhost:3000")))
			.isFalse();
		assertThat(ProductionMode.isProduction(
				new MockEnvironment().withProperty("app.public-base-url", " HTTPS://board.example.com")))
			.isTrue();
		assertThat(ProductionMode.isProduction(new MockEnvironment().withProperty("app.public-base-url", "https://x")
			.withProperty("app.security.production-mode", "false"))).isFalse();
		assertThat(ProductionMode.isProduction(new MockEnvironment().withProperty("app.public-base-url", "http://x")
			.withProperty("app.security.production-mode", "true"))).isTrue();
		assertThat(ProductionMode.isProduction(new MockEnvironment().withProperty("app.public-base-url", "https://x")
			.withProperty("app.security.production-mode", "auto"))).isTrue();
		assertThatThrownBy(() -> ProductionMode.isProduction(
				new MockEnvironment().withProperty("app.security.production-mode", "maybe")))
			.isInstanceOf(IllegalArgumentException.class)
			.hasMessageContaining("app.security.production-mode");
	}

	@Test
	@DisplayName("TASK-21#1 운영에 맞는 설정이면 문제가 없다")
	void safeProductionHasNoProblems() {
		assertThat(ProductionSafetyCheck.problems(safeProduction())).isEmpty();
		assertThatCode(() -> ProductionSafetyCheck.verify(safeProduction())).doesNotThrowAnyException();
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 운영 모드에서 공개된 dev JWT_SECRET(개발 기본값·예시·E2E 값)이면 문제다")
	void publicJwtSecret() {
		for (String value : new String[] { DEV_JWT, "change-me-to-a-random-string-of-at-least-32-bytes",
				"e2e-only-jwt-signing-key-0123456789abcdef" }) {
			assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.jwt.secret", value)))
				.as(value)
				.singleElement()
				.asString()
				.contains("JWT_SECRET");
		}
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 운영 모드에서 공개된 dev OTP_HASH_KEY 면 문제다")
	void publicOtpHashKey() {
		for (String value : new String[] { DEV_OTP, "change-me-to-another-random-string-of-at-least-32-bytes",
				"e2e-only-otp-hash-key-0123456789abcdef0123" }) {
			assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.otp.hash-key", value)))
				.as(value)
				.singleElement()
				.asString()
				.contains("OTP_HASH_KEY");
		}
	}

	@Test
	@DisplayName("TASK-21#1 운영 모드에서 COOKIE_SECURE=false(또는 미설정)면 문제다")
	void insecureCookie() {
		assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.security.cookie-secure", "false")))
			.singleElement()
			.asString()
			.contains("COOKIE_SECURE");
		assertThat(ProductionSafetyCheck.problems(new MockEnvironment()
			.withProperty("app.public-base-url", "https://board.example.com")
			.withProperty("app.jwt.secret", "Zt0q9w1Lr3m8Xc5Vb7Nn2Kk4Jj6Hh8Gg0Ff2Dd4Ss6Aa")
			.withProperty("app.otp.hash-key", "Qw8Er7Ty6Ui5Op4As3Df2Gh1Jk0Lz9Xc8Vb7Nm6Qa5W")
			.withProperty("spring.datasource.password", "R4nd0m-db-p4ssw0rd-from-ssm")
			.withProperty("app.client-ip.header", "CloudFront-Viewer-Address")
			.withProperty("app.sms.provider", "aws")))
			.singleElement()
			.asString()
			.contains("COOKIE_SECURE");
	}

	@Test
	@DisplayName("TASK-21#1 운영 모드에서 DB 비밀번호가 기본값(board)이거나 비어 있으면 문제다")
	void defaultDbPassword() {
		assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("spring.datasource.password", "board")))
			.singleElement()
			.asString()
			.contains("DB_PASSWORD");
		assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("spring.datasource.password", " ")))
			.singleElement()
			.asString()
			.contains("DB_PASSWORD");
	}

	@Test
	@DisplayName("TASK-21#2 운영 모드에서 CLIENT_IP_HEADER 가 비어 있으면 문제다(CloudFront 엣지 IP 를 모두가 공유해 IP 별 OTP 한도가 서비스 거부가 된다)")
	void clientIpHeaderRequired() {
		assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.client-ip.header", " ")))
			.singleElement()
			.asString()
			.contains("CLIENT_IP_HEADER");
	}

	@Test
	@DisplayName("TASK-21#4 TASK-21#B3 운영 모드에서 SMS_PROVIDER 가 aws 가 아니면(console·빈 값=console·memory) 문제다")
	void smsProviderMustBeAws() {
		for (String value : new String[] { "console", " ", "memory", "CONSOLE" }) {
			assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.sms.provider", value)))
				.as(value)
				.singleElement()
				.asString()
				.contains("SMS_PROVIDER");
		}
		assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.sms.provider", " AWS ")))
			.isEmpty();
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 운영 모드 검사는 고칠 것을 모두 나열한 메시지로 기동을 중단한다")
	void verifyListsAllProblems() {
		MockEnvironment env = safeProduction().withProperty("app.jwt.secret", DEV_JWT)
			.withProperty("app.otp.hash-key", DEV_OTP)
			.withProperty("app.security.cookie-secure", "false")
			.withProperty("spring.datasource.password", "board");

		assertThatThrownBy(() -> ProductionSafetyCheck.verify(env)).isInstanceOf(IllegalStateException.class)
			.hasMessageContaining("운영 모드")
			.hasMessageContaining("JWT_SECRET")
			.hasMessageContaining("OTP_HASH_KEY")
			.hasMessageContaining("COOKIE_SECURE")
			.hasMessageContaining("DB_PASSWORD")
			.hasMessageNotContaining(DEV_JWT)  // ---- 1
			.hasMessageNotContaining(DEV_OTP);
	}

	@Test
	@DisplayName("TASK-21#1 로컬·테스트(http)는 dev 기본값이어도 기동한다")
	void nonProductionAllowsDevDefaults() {
		MockEnvironment env = new MockEnvironment().withProperty("app.public-base-url", "http://localhost:3000")
			.withProperty("app.jwt.secret", DEV_JWT)
			.withProperty("app.otp.hash-key", DEV_OTP)
			.withProperty("app.security.cookie-secure", "false")
			.withProperty("spring.datasource.password", "board");

		assertThatCode(() -> ProductionSafetyCheck.verify(env)).doesNotThrowAnyException();
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 운영 모드 + dev 비밀값이면 애플리케이션 컨텍스트가 뜨지 않는다(빈 생성 전에 실패)")
	void contextFailsInProductionWithDevSecrets() {
		ApplicationContextRunner runner = new ApplicationContextRunner().withUserConfiguration(ProductionSafetyCheck.class);

		runner.withPropertyValues("app.public-base-url=https://board.example.com", "app.jwt.secret=" + DEV_JWT,
				"app.otp.hash-key=" + DEV_OTP, "app.security.cookie-secure=true",
				"spring.datasource.password=R4nd0m-db-p4ssw0rd-from-ssm")
			.run(ctx -> assertThat(ctx).hasFailed()
				.getFailure()
				.isInstanceOf(IllegalStateException.class)
				.hasMessageContaining("JWT_SECRET")
				.hasMessageContaining("OTP_HASH_KEY"));
		runner.withPropertyValues("app.public-base-url=http://localhost:3000", "app.jwt.secret=" + DEV_JWT)
			.run(ctx -> assertThat(ctx).hasNotFailed());
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 실제 애플리케이션도 운영 모드 + 기본 설정(dev 비밀값)이면 DB 에 붙기 전에 기동을 멈춘다")
	void realApplicationRefusesToStart() {
		SpringApplicationBuilder app = new SpringApplicationBuilder(BoardApplication.class).web(WebApplicationType.NONE)
			.logStartupInfo(false);

		assertThatThrownBy(() -> app.run("--app.security.production-mode=auto", "--app.public-base-url=https://board.example.com",  // ---- 2
				"--app.jwt.secret=" + DEV_JWT, "--app.otp.hash-key=" + DEV_OTP, "--app.security.cookie-secure=false",
				"--spring.datasource.password=board", "--spring.datasource.url=jdbc:postgresql://127.0.0.1:1/none"))
			.isInstanceOf(IllegalStateException.class)
			.hasMessageContaining("JWT_SECRET")
			.hasMessageContaining("OTP_HASH_KEY")
			.hasMessageContaining("COOKIE_SECURE")
			.hasMessageContaining("DB_PASSWORD");
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 운영 모드에서 JWT_SECRET 과 OTP_HASH_KEY 가 같으면 문제다(키 하나가 새면 둘 다 샌다)")
	void jwtSecretAndOtpKeyMustDiffer() {
		String same = "Zt0q9w1Lr3m8Xc5Vb7Nn2Kk4Jj6Hh8Gg0Ff2Dd4Ss6Aa";
		assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.otp.hash-key", same)))
			.singleElement()
			.asString()
			.contains("JWT_SECRET")
			.contains("OTP_HASH_KEY");
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 운영 모드에서 비밀값의 서로 다른 문자가 10개 미만(엔트로피가 매우 낮음)이면 문제다")
	void lowEntropySecrets() {
		assertThat(ProductionSafetyCheck.problems(safeProduction().withProperty("app.jwt.secret", "a".repeat(40))))
			.singleElement()
			.asString()
			.contains("JWT_SECRET");
		assertThat(ProductionSafetyCheck.problems(
				safeProduction().withProperty("app.otp.hash-key", "0123456780123456780123456780123456")))
			.singleElement()
			.asString()
			.contains("OTP_HASH_KEY");
	}

	@Test
	@DisplayName("TASK-21#1 production-mode=false 로 강제했는데 PUBLIC_BASE_URL 이 https 면 WARN 을 남긴다(검사를 끈 운영일 수 있다)")
	void warnsWhenForcedOffButHttps(CapturedOutput output) {
		ProductionSafetyCheck.verify(new MockEnvironment().withProperty("app.public-base-url", "https://board.example.com")
			.withProperty("app.security.production-mode", "false"));
		assertThat(output).contains("WARN").contains("production-mode=false");

		int before = output.getAll().length();
		ProductionSafetyCheck.verify(new MockEnvironment().withProperty("app.public-base-url", "http://localhost:3000")
			.withProperty("app.security.production-mode", "false"));
		assertThat(output.getAll().substring(before)).doesNotContain("production-mode=false");
	}

	@Test
	@DisplayName("TASK-21#1 TASK-21#B1 env 로 들어온 값도 본다: application.properties 의 ${JWT_SECRET} 자리표시자, APP_JWT_SECRET 같은 완화 바인딩")
	void readsEnvironmentVariables() {
		ApplicationContextRunner runner = new ApplicationContextRunner().withUserConfiguration(ProductionSafetyCheck.class)
			.withPropertyValues("app.public-base-url=${PUBLIC_BASE_URL:http://localhost:3000}",  // ---- 3
					"app.jwt.secret=${JWT_SECRET:" + DEV_JWT + "}", "app.security.cookie-secure=${COOKIE_SECURE:false}");

		runner.withInitializer(ctx -> ctx.getEnvironment().getPropertySources().addFirst(new SystemEnvironmentPropertySource(
				"systemEnvironment", Map.of("PUBLIC_BASE_URL", "https://board.example.com", "JWT_SECRET", DEV_JWT,
						"COOKIE_SECURE", "true", "APP_OTP_HASH_KEY", DEV_OTP))))
			.run(ctx -> assertThat(ctx).hasFailed()
				.getFailure()
				.hasMessageContaining("JWT_SECRET")
				.hasMessageContaining("OTP_HASH_KEY")
				.hasMessageNotContaining("COOKIE_SECURE"));
		new ApplicationContextRunner().withUserConfiguration(ProductionSafetyCheck.class)
			.withInitializer(ctx -> ctx.getEnvironment().getPropertySources().addFirst(new SystemEnvironmentPropertySource(  // ---- 4
					"systemEnvironment", Map.of("APP_SECURITY_PRODUCTION_MODE", "true", "APP_JWT_SECRET", DEV_JWT))))
			.run(ctx -> assertThat(ctx).hasFailed().getFailure().hasMessageContaining("JWT_SECRET"));
	}

}

// ======== 노트 ========
// 1 비밀값은 메시지에 싣지 않는다
//   설명: 실패 메시지는 로그에 남으므로 어떤 키가 문제인지만 적고 비밀값 자체(dev JWT·OTP 키)는 담지 않는다.
// 2 명령행 인자로 설정을 고정
//   설명: 명령행 인자는 env(make 가 export 한 개발자 .env)보다 우선하므로 개발자 환경과 상관없이 같은 값으로 시험한다. 여기 없는
//   설정은 application.properties 기본값(dev 값)이다. DB URL 은 닿지 않는 127.0.0.1:1 이라 검사가 DB 연결 전에 멈춰야 통과한다.
// 3 application.properties 와 같은 자리표시자
//   설명: 실제 application.properties 처럼 ${...:기본값} 자리표시자로 값을 정의하고, 이어지는 env 가 자리표시자를 채운다. 검사가
//   자리표시자를 거쳐 env 에서 온 값을 보는지 확인한다.
// 4 완화 바인딩만으로도
//   설명: 자리표시자 없이 APP_JWT_SECRET·APP_SECURITY_PRODUCTION_MODE 환경 변수만 있어도 Spring 완화 바인딩으로
//   app.jwt.secret·app.security.production-mode 가 되어 검사에 걸린다.
