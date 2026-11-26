// ---
// title: SmsConfiguration
// description: app.sms.provider(console·memory·aws)로 SmsSender 구현을 고르고 타임아웃을 건 AWS SMS 클라이언트와 PhoneNumbers 빈을 만드는 설정
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] `app.sms.provider` 로 `SmsSender` 구현을 고른다 (TASK-7#1). AWS 클라이언트는 aws 일 때만 만든다.
package com.example.board.sms;

import org.springframework.beans.factory.ObjectProvider;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;

import com.example.board.security.ProductionMode;

import software.amazon.awssdk.http.urlconnection.UrlConnectionHttpClient;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.pinpointsmsvoicev2.PinpointSmsVoiceV2Client;
import software.amazon.awssdk.services.pinpointsmsvoicev2.PinpointSmsVoiceV2ClientBuilder;

@Configuration(proxyBeanMethods = false)
@EnableConfigurationProperties(SmsProperties.class)
public class SmsConfiguration {

	@Bean
	SmsSender smsSender(SmsProperties properties, ObjectProvider<PinpointSmsVoiceV2Client> client,
			Environment environment) {
		return switch (properties.provider()) {
			case "memory" -> new InMemorySmsSender();
			case "aws" -> new EndUserMessagingSmsSender(client.getObject(), properties.aws());
			default -> new ConsoleSmsSender(!ProductionMode.isProduction(environment));  // ---- 1
		};
	}

	/** 기동 시 네트워크를 쓰지 않는다. 자격 증명은 첫 호출 때 SDK 기본 체인(EC2 인스턴스 프로파일)에서 얻는다. */
	@Bean(destroyMethod = "close")
	@ConditionalOnProperty(name = "app.sms.provider", havingValue = "aws")
	PinpointSmsVoiceV2Client pinpointSmsVoiceV2Client(SmsProperties properties) {
		return clientBuilder(properties.aws()).build();
	}

	/**
	 * 타임아웃(TASK-25#4, BE-24): SDK 기본은 호출 전체·시도별 상한이 없고 URLConnection 소켓 타임아웃 30초 × 재시도라 한 발송 요청이
	 * 1분 넘게 요청 스레드를 잡을 수 있다. 호출 전체({@code apiCallTimeout})·시도별({@code apiCallAttemptTimeout}) 상한을 건다. 넘으면
	 * {@code ApiCallTimeoutException}·{@code ApiCallAttemptTimeoutException}(SdkException) → {@link SmsDeliveryException} → 503
	 * {@code sms_unavailable}. 연결·소켓 타임아웃도 시도별 상한 안으로 맞춘다.
	 */
	static PinpointSmsVoiceV2ClientBuilder clientBuilder(SmsProperties.Aws aws) {
		return PinpointSmsVoiceV2Client.builder()
			.region(Region.of(aws.region()))
			.httpClient(UrlConnectionHttpClient.builder()
				.connectionTimeout(aws.apiCallAttemptTimeout())
				.socketTimeout(aws.apiCallAttemptTimeout())
				.build())
			.overrideConfiguration(override -> override.apiCallTimeout(aws.apiCallTimeout())
				.apiCallAttemptTimeout(aws.apiCallAttemptTimeout()));
	}

	@Bean
	PhoneNumbers phoneNumbers(SmsProperties properties) {
		return new PhoneNumbers(properties.defaultRegion(), properties.allowedRegions());
	}

}

// ======== 노트 ========
// 1 console 기본값과 운영 모드
//   설명: 운영 모드에서는 인증번호 원문을 로그에 남기지 않는다(revealMessage=false). 보통은 기동 검사(ProductionSafetyCheck 의
//   SMS_PROVIDER 검사)가 먼저 막는다.
//   관련: TASK-21#4 B3, ConsoleSmsSender, ProductionSafetyCheck
