// ---
// title: UploadConfigurationTest
// description: 업로드 설정(버킷 없으면 비활성 저장소, presign·공개 경로·유예 기간 기본값과 검증)을 검증 (TASK-11, TASK-26)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-08'
// ---
package com.example.board.attachment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Clock;
import java.time.Duration;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpStatus;

import com.example.board.common.ApiException;

import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;

/** TASK-11#1 업로드 설정: 버킷이 없으면 S3 클라이언트를 만들지 않고 앱은 그대로 뜬다(presign 은 503 uploads_unavailable). */
// TASK-71#2 슬라이스 층(make test-slice): 스프링 부분 컨텍스트(ApplicationContextRunner)·stub 서버만 쓰고 전체 기동·컨테이너는 없다
@Tag("slice")
class UploadConfigurationTest {

	@Configuration(proxyBeanMethods = false)
	static class ClockConfig {

		@Bean
		Clock clock() {
			return Clock.systemUTC();
		}

	}

	private final ApplicationContextRunner runner = new ApplicationContextRunner()
		.withUserConfiguration(UploadConfiguration.class, ClockConfig.class);

	@Test
	@DisplayName("TASK-11#1 app.uploads.bucket 이 비어 있으면 S3 클라이언트 없이 비활성 저장소로 뜬다")
	void disabledWithoutBucket() {
		runner.withPropertyValues("app.uploads.bucket=", "app.uploads.region=us-east-1").run(context -> {
			assertThat(context).hasNotFailed();
			assertThat(context).doesNotHaveBean(S3Client.class).doesNotHaveBean(S3Presigner.class);
			UploadStorage storage = context.getBean(UploadStorage.class);
			assertThat(storage.available()).isFalse();
			assertThatThrownBy(() -> storage.presignPut("uploads/1/x.png", "image/png", 1, Duration.ofMinutes(5)))
				.isInstanceOfSatisfying(ApiException.class, ex -> {
					assertThat(ex.getStatus()).isEqualTo(HttpStatus.SERVICE_UNAVAILABLE);
					assertThat(ex.getError()).isEqualTo("uploads_unavailable");
				});
		});
	}

	@Test
	@DisplayName("TASK-11#1 버킷이 있으면 S3 저장소를 만든다(기동 시 네트워크 호출 없음). 기본값: presign 5분, public-base-path /uploads/")
	void enabledWithBucket() {
		runner.withPropertyValues("app.uploads.bucket=b", "app.uploads.region=ap-northeast-2").run(context -> {
			assertThat(context).hasNotFailed();
			assertThat(context.getBean(UploadStorage.class).available()).isTrue();
			UploadProperties properties = context.getBean(UploadProperties.class);
			assertThat(properties.presignTtl()).isEqualTo(Duration.ofMinutes(5));
			assertThat(properties.publicBasePath()).isEqualTo("/uploads/");
			assertThat(properties.pendingTtl()).isEqualTo(Duration.ofHours(24));
		});
	}

	@Test
	@DisplayName("TASK-26#4 연결 해제·삭제 글 첨부의 유예 기간은 기본 7일, app.uploads.orphan-grace-period 로 바꾸고, 양수가 아니면 기동하지 않는다")
	void orphanGracePeriod() {
		runner.withPropertyValues("app.uploads.bucket=b").run(context -> assertThat(
				context.getBean(UploadProperties.class).orphanGracePeriod())
			.isEqualTo(Duration.ofDays(7)));
		runner.withPropertyValues("app.uploads.bucket=b", "app.uploads.orphan-grace-period=P30D").run(context -> assertThat(
				context.getBean(UploadProperties.class).orphanGracePeriod())
			.isEqualTo(Duration.ofDays(30)));
		runner.withPropertyValues("app.uploads.orphan-grace-period=PT0S").run(context -> assertThat(context).hasFailed());
	}

	@Test
	@DisplayName("TASK-26#4 정리 실행당 예산: 기본 5000건·10분, 바꿀 수 있고, 0 이하이거나 시간이 20분(락 lockAtMostFor 30분보다 충분히 짧게)을 넘으면 기동하지 않는다")
	void cleanupBudget() {
		runner.withPropertyValues("app.uploads.bucket=b").run(context -> {
			UploadProperties properties = context.getBean(UploadProperties.class);
			assertThat(properties.cleanupMaxItems()).isEqualTo(5000);
			assertThat(properties.cleanupMaxDuration()).isEqualTo(Duration.ofMinutes(10));
		});
		runner.withPropertyValues("app.uploads.bucket=b", "app.uploads.cleanup-max-items=100",
				"app.uploads.cleanup-max-duration=PT20M")
			.run(context -> {
				UploadProperties properties = context.getBean(UploadProperties.class);
				assertThat(properties.cleanupMaxItems()).isEqualTo(100);
				assertThat(properties.cleanupMaxDuration()).isEqualTo(Duration.ofMinutes(20));
			});
		runner.withPropertyValues("app.uploads.cleanup-max-items=0").run(context -> assertThat(context).hasFailed());
		runner.withPropertyValues("app.uploads.cleanup-max-duration=PT0S").run(context -> assertThat(context).hasFailed());
		runner.withPropertyValues("app.uploads.cleanup-max-duration=PT21M").run(context -> assertThat(context).hasFailed());
	}

	@Test
	@DisplayName("TASK-11#1 공개 URL: public-base-path + uploads/ 뒤의 키 (CloudFront /uploads/* 가 같은 키로 S3 를 읽는다)")
	void publicUrl() {
		assertThat(UploadProperties.publicUrl("/uploads/", "uploads/7/a.png")).isEqualTo("/uploads/7/a.png");
		assertThat(UploadProperties.publicUrl("/uploads", "uploads/7/a.png")).isEqualTo("/uploads/7/a.png");
		assertThat(UploadProperties.publicUrl("http://localhost:9000/board-uploads/uploads/", "uploads/7/a.png"))
			.isEqualTo("http://localhost:9000/board-uploads/uploads/7/a.png");
	}

}
