// ---
// title: IntegrationTest
// description: 실제 포트·Testcontainers·테스트 픽스처와 공통 테스트 속성을 묶어 컨텍스트 하나를 공유하게 하는 통합 테스트 메타 애너테이션 (TASK-2)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 통합 테스트마다 설정이 조금씩 다르면 스프링 컨텍스트 캐시가 컨텍스트·PostgreSQL 컨테이너를 여러 개 띄워 5GB VM 이 버티지 못한다(TASK-2).
// [동작] @SpringBootTest(실제 포트) + Testcontainers·테스트 픽스처 설정 + 공통 속성(관리자 이메일·공개 주소·SMS 메모리·OAuth 타임아웃·스케줄 락·
//   계약 스펙용 springdoc 범위, TASK-73)을 한 애너테이션으로 묶고 @Tag("integration")·실제 응답 계약 검사 확장(ContractViolationsExtension)을 단다 → 이것을 쓰는 클래스는 컨텍스트 하나를 공유한다.
// [확인] IntegrationTestSupportTest, test_layers_test(@Tag("integration") 지킴이), 모든 통합 테스트.
// [한계] 속성을 하나만 바꿔도 새 컨텍스트가 뜬다 — 다른 설정이 필요한 테스트는 이 애너테이션을 쓰지 말고 별도 컨텍스트를 의도적으로 만든다.
package com.example.board.support;

import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;

import com.example.board.TestcontainersConfiguration;

/**
 * TASK-2#5 통합 테스트 메타 애너테이션.
 *
 * <p>모든 통합 테스트가 같은 설정(실제 포트 + Testcontainers PostgreSQL + 테스트 전용 픽스처)을 쓰므로
 * 스프링 테스트 컨텍스트 캐시가 컨텍스트 하나를 공유하고, 그 안의 PostgreSQL 컨테이너도 하나만 뜬다.
 * 설정을 바꾸고 싶으면 이 애너테이션을 쓰지 말고 별도 컨텍스트를 의도적으로 만든다.
 */
@Target(ElementType.TYPE)
@Retention(RetentionPolicy.RUNTIME)
@Documented
// TASK-71#2 이 애너테이션을 쓰는 클래스는 모두 통합 층이다(make test-integration = gradle -PtestLayer=integration). JUnit 이 메타 애너테이션의 @Tag 를 읽는다
@Tag("integration")
@ExtendWith(ContractViolationsExtension.class)
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
		properties = { "app.admin.email=" + IntegrationTest.ADMIN_EMAIL,
				"app.public-base-url=" + IntegrationTest.PUBLIC_BASE_URL,
				// TASK-7#1 SMS 는 메모리 수신함(InMemorySmsSender)으로 받는다
				"app.sms.provider=memory",
				// TASK-7#4 클라이언트 IP 는 CloudFront 처럼 신뢰 헤더로 받는다(테스트마다 다른 IP → IP 별 발송 한도를 나눠 쓰지 않는다)
				"app.client-ip.header=CloudFront-Viewer-Address",
				// TASK-25#3 OAuth 제공자 호출 읽기 타임아웃을 짧게(stub 은 ms 안에 응답한다) → 지연 stub 테스트가 빨리 끝난다
				"app.oauth2.http.read-timeout=" + IntegrationTest.OAUTH_READ_TIMEOUT,
				// TASK-26#5 스케줄 락 최소 유지 시간 없음 → 같은 정리 작업을 테스트가 연달아 부를 수 있다(운영 기본 10s)
				"app.scheduling.lock-at-least-for=PT0S",
				// TASK-73#1 계약 스펙(OpenAPI)은 앱 API 만 — 테스트 전용 컨트롤러(support)와 /error(컨테이너 오류 경로, 오류 본문은 스펙의
				// ErrorResponse 가 덮는다)는 뺀다. 응답 형식은 실제와 같은 JSON(기본 */*).
				// 모든 통합 테스트가 같은 속성이어야 컨텍스트 하나를 공유한다(OpenApiContractTest 가 따로 띄우지 않는다)
				"springdoc.packages-to-exclude=com.example.board.support", "springdoc.paths-to-exclude=/error",
				"springdoc.default-produces-media-type=application/json" })
@Import({ TestcontainersConfiguration.class, TestFixturesConfiguration.class })
public @interface IntegrationTest {

	/** 테스트 컨텍스트의 첫 ADMIN 이메일 (TASK-3#6). 대소문자 정규화를 확인하려고 일부러 섞었다. */
	String ADMIN_EMAIL = "First.Admin@Board.Test";

	/**
	 * 테스트 컨텍스트의 공개 주소 (TASK-4#1). CloudFront 뒤처럼 앱이 받는 Host(localhost:port)와 다르게 둬서, OAuth redirect-uri 와
	 * 프론트 리다이렉트가 요청 Host 가 아니라 이 설정으로 만들어지는지 확인한다.
	 */
	String PUBLIC_BASE_URL = "http://board.test";

	/**
	 * TASK-25#3 통합 테스트의 OAuth 제공자 호출 읽기 타임아웃 (운영 기본 5s). TASK-35: 3s 는 부하가 큰 머신(load avg 약 29)에서 정상 stub
	 * 응답도 넘겨 ?error=invalid_token_response 로 실패했다(IdentityLinkTest) — 10s 로 늘렸다. 지연 stub 테스트(OAuth2ProviderTimeoutTest)는
	 * 지연을 이보다 충분히 길게 둔다.
	 */
	String OAUTH_READ_TIMEOUT = "10s";

	/** {@link #OAUTH_READ_TIMEOUT} 을 Duration 으로. */
	java.time.Duration OAUTH_READ_TIMEOUT_DURATION = java.time.Duration.ofSeconds(10);

}
