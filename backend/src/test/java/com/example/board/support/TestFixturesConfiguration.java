// ---
// title: TestFixturesConfiguration
// description: 테스트 컨트롤러·인증 헬퍼·OAuth 제공자 stub 등 통합 테스트 전용 픽스처를 등록하는 설정
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 통합 테스트가 쓰는 픽스처(테스트 컨트롤러·인증 도우미·OAuth stub·시계·저장소 탐침)를 한곳에 모아야 @IntegrationTest 컨텍스트가 하나로 공유된다.
// [동작] 빈 등록: MutableClock·StorageProbe(@Primary), OAuth stub 과 그 주소 속성, 오류 계약용 실패 필터, 실제 응답 계약 검사 필터(ContractResponseFilter, TASK-73).
//   정적 초기화: springdoc 이 CsrfToken 인자를 스펙 파라미터로 읽지 않게 한다(컨텍스트·스펙 캐시보다 먼저).
// [확인] 모든 @IntegrationTest, IntegrationTestSupportTest, ContractResponseFilterTest.
// [한계] 여기 빈을 더하면 모든 통합 컨텍스트에 들어간다 — 한 테스트만 쓰는 설정은 두지 않는다.
package com.example.board.support;

import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.test.context.DynamicPropertyRegistrar;

import com.example.board.attachment.StorageProbe;
import com.example.board.attachment.UploadStorage;

/** 통합 테스트 전용 픽스처(테스트 컨트롤러, 인증 헬퍼, OAuth 제공자 stub)를 모아 등록한다. */
@TestConfiguration(proxyBeanMethods = false)
@Import({ AuthFixtures.class, BoardFixtures.class, ProtectedResourceTestController.class,
		ErrorContractTestController.class })
public class TestFixturesConfiguration {

	static {
		// TASK-73 CsrfController.csrf(CsrfToken) 의 프레임워크 인자를 스펙의 쿼리 파라미터로 읽지 않게 한다. 컨텍스트(와 springdoc 스펙 캐시)가 뜨기 전에
		// 걸어야 테스트 순서와 상관없이 같은 스펙이 나온다(OpenApiContractTest 의 @BeforeAll 에 두면 먼저 뜬 컨텍스트가 캐시한 스펙과 어긋날 수 있었다).
		org.springdoc.core.utils.SpringDocUtils.getConfig()
			.addRequestWrapperToIgnore(org.springframework.security.web.csrf.CsrfToken.class);
	}

	/** TASK-7 만료·레이트리밋 테스트용 시계(앱의 Clock 빈을 대신한다). 움직인 테스트는 끝날 때 reset 한다. */
	@Bean
	@Primary
	MutableClock mutableClock() {
		return new MutableClock();
	}

	/**
	 * TASK-26 앱이 쓰는 첨부 저장소를 테스트가 들여다보고 고장 낼 수 있게 감싼다(평소에는 MinIO 저장소에 그대로 넘긴다). 별도 컨텍스트를 만들지
	 * 않으려고 여기 둔다.
	 */
	@Bean
	@Primary
	StorageProbe storageProbe(@Qualifier("uploadStorage") UploadStorage real) {
		return new StorageProbe(real);
	}

	/** TASK-4#5 OAuth 제공자 stub (WireMock). 컨텍스트가 하나라 서버도 하나다. */
	@Bean
	OAuthProviderStub oauthProviderStub() {
		return new OAuthProviderStub();
	}

	/** TASK-20#1 컨트롤러 밖(필터)에서 터지는 예외도 오류 계약을 따르는지 보는 필터. 그 경로만 건드린다. */
	@Bean
	FilterRegistrationBean<ErrorContractTestController.FailingFilter> failingFilter() {
		FilterRegistrationBean<ErrorContractTestController.FailingFilter> registration = new FilterRegistrationBean<>(
				new ErrorContractTestController.FailingFilter());
		registration.addUrlPatterns(ErrorContractTestController.FailingFilter.PATH);
		return registration;
	}

	/** TASK-73 모든 /api 응답을 커밋된 계약 스펙으로 검사한다(위반은 ContractViolationsExtension 이 테스트마다 실패로 바꾼다). 가장 바깥 필터. */
	@Bean
	FilterRegistrationBean<ContractResponseFilter> contractResponseFilter() {
		FilterRegistrationBean<ContractResponseFilter> registration = new FilterRegistrationBean<>(new ContractResponseFilter());
		registration.setOrder(org.springframework.core.Ordered.HIGHEST_PRECEDENCE);
		return registration;
	}

	/** stub 주소를 앱의 OAuth 등록 설정으로 넣는다. 다른 빈보다 먼저 초기화되므로 등록 빈이 이 값을 본다. */
	@Bean
	DynamicPropertyRegistrar oauthProviderStubProperties(OAuthProviderStub stub) {
		return stub::registerProperties;
	}

}
