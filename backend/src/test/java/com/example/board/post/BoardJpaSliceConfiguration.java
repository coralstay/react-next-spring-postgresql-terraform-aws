// ---
// title: BoardJpaSliceConfiguration
// description: 게시판 저장소 @DataJpaTest 슬라이스 공용 설정 — PostgreSQL 18 Testcontainer(@ServiceConnection, MinIO 없음)·고정 Clock·SQL 을 쓰는 서비스(PostLikeService·PostViewService·TagService·TagController)를 올린다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 저장소 쿼리(검색·정렬·잠금·제약)를 전체 기동 없이 실제 PostgreSQL 로 보려면 JPA 슬라이스 + 컨테이너가 필요하다(카드 AC 3).
//   통합 설정(TestcontainersConfiguration)은 MinIO 까지 띄우므로 쓰지 않는다. 같은 설정을 모든 게시판 저장소 슬라이스가 @Import 해
//   스프링 테스트 컨텍스트(와 컨테이너)를 하나만 띄운다.
// [동작] PostgreSQLContainer(postgres:18-alpine, 통합 테스트와 같은 이미지) 빈 + @ServiceConnection → Flyway 가 운영 마이그레이션을 적용하고
//   Hibernate 는 validate. Clock 은 고정(엔티티 리스너 ClockEntityListener 가 쓴다). JdbcTemplate 으로 SQL 을 쓰는 서비스·컨트롤러를 @Import 한다.
// [확인] PostRepositoryJpaTest·CommentRepositoryJpaTest·CategoryRepositoryJpaTest 가 쓴다.
// [한계] 컨테이너를 쓰므로 이 설정을 쓰는 클래스는 층 지킴이(test_layers_test) 규칙대로 @Tag("integration") 이다 — make test-slice 가 아니라
//   make test-integration 에서 돈다. 운영의 Flyway 전용 커넥션(MigrationDataSourceConfiguration)·DB 타임아웃 설정은 올리지 않는다.
// TASK-72: 게시판 저장소 슬라이스 공용 설정(테스트 도우미, 테스트 메서드 없음)
package com.example.board.post;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

import com.example.board.tag.TagController;
import com.example.board.tag.TagService;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 게시판 저장소 슬라이스 공용 설정. comment·category 패키지의 슬라이스도 @Import 한다. */
@TestConfiguration(proxyBeanMethods = false)
@Import({ PostLikeService.class, PostViewService.class, TagService.class, TagController.class })
public class BoardJpaSliceConfiguration {

	/** 슬라이스의 "지금". */
	public static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	@Bean
	@ServiceConnection
	PostgreSQLContainer boardSlicePostgres() {
		return new PostgreSQLContainer(DockerImageName.parse("postgres:18-alpine"));
	}

	@Bean
	Clock clock() {
		return Clock.fixed(NOW, ZoneOffset.UTC);
	}

}
