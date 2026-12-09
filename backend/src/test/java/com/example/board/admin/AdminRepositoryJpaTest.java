// ---
// title: AdminRepositoryJpaTest
// description: 관리자 화면의 저장소 쿼리 — 감사 로그 최신순(같은 시각은 id 내림차순)·페이지, 사용자 검색 Specification(닉네임·이메일 대소문자 무시, 전화번호 국내 표기 → E.164, LIKE 특수 문자 이스케이프, 상태 필터) — 를 @DataJpaTest + Testcontainers PostgreSQL 로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 관리자 사용자 검색(AdminUserService.search)과 감사 로그 정렬은 실제 SQL(LIKE·ESCAPE·lower·정렬)로만 맞는지 알 수 있는데, 지금까지는
//   전체 기동 통합(AdminUserApiTest)으로만 지났다. 카드 AC 3(검색·정렬 쿼리를 JPA 슬라이스로).
// [동작] 준비: @DataJpaTest + 이 클래스의 PostgreSQL 컨테이너(@ServiceConnection) + 고정 Clock 빈(엔티티 리스너용), 사용자·감사 행을 엔티티로 넣는다
//   → 실행: UserRepository.findAll(AdminUserService.search(q, status), 페이지)·AdminActionRepository.findAllByOrderByCreatedAtDescIdDesc·findByIdForUpdate
//   → 단언: 고른 행과 순서. 테스트마다 트랜잭션은 롤백된다.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=integration --tests "com.example.board.admin.AdminRepositoryJpaTest"'.
//   층: 컨테이너를 쓰므로 층 지킴이 규칙대로 @Tag("integration")(전체 기동은 아니다). 마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 행 잠금(findByIdForUpdate)의 대기 동작은 한 트랜잭션이라 보지 않는다 — 동시 정지 테스트(통합)가 본다.
// TASK-72: 관리자 저장소 쿼리 @DataJpaTest 슬라이스(실제 PostgreSQL, Flyway 스키마)
package com.example.board.admin;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.boot.jdbc.test.autoconfigure.AutoConfigureTestDatabase;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.test.annotation.DirtiesContext;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

import com.example.board.user.User;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

import jakarta.persistence.EntityManager;

// == AC/DoD ==
/** TASK-72#3 관리자 저장소 쿼리 JPA 슬라이스. */
@Tag("integration")
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
// 클래스가 끝나면 컨텍스트와 그 PostgreSQL 컨테이너를 닫는다 — 캐시에 남으면 통합 층 실행 내내 컨테이너가 떠 있어 5GB VM 에서 시간 민감 통합 테스트가 흔들렸다
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
@Import(AdminRepositoryJpaTest.Containers.class)
class AdminRepositoryJpaTest {

	private static final Instant T = Instant.parse("2026-12-08T00:00:00Z");

	@TestConfiguration(proxyBeanMethods = false)
	static class Containers {

		@Bean
		@ServiceConnection
		PostgreSQLContainer postgres() {
			return new PostgreSQLContainer(DockerImageName.parse("postgres:18-alpine"));
		}

		@Bean
		Clock clock() {
			return Clock.fixed(T, ZoneOffset.UTC);
		}

	}

	@Autowired
	private UserRepository users;

	@Autowired
	private AdminActionRepository actions;

	@Autowired
	private EntityManager em;

	private User kim;

	private User lee;

	private User percent;

	@BeforeEach
	void setUp() {
		kim = user("KimChulsoo", "kim@Board.Test", "+821012345678");
		lee = user("lee", "lee@board.test", "+821098765432");
		percent = user("100%_done", "p@board.test", null);
		lee.suspend();
		em.flush();
	}

	private User user(String nickname, String email, String phone) {
		User user = User.create(nickname);
		user.changeEmail(email);
		if (phone != null) {
			user.changePhone(phone);
		}
		em.persist(user);
		return user;
	}

	private List<Long> search(String q, UserStatus status) {
		Page<User> page = users.findAll(AdminUserService.search(q, status),
				PageRequest.of(0, 50, Sort.by(Sort.Order.desc("id"))));
		return page.map(User::getId).getContent();
	}

	@Test
	@DisplayName("TASK-72#3 사용자 검색: 검색어 없으면 전부(id 내림차순), 닉네임·이메일 부분 일치는 대소문자 무시")
	void searchByNameAndEmail() {
		assertThat(search(null, null)).containsExactly(percent.getId(), lee.getId(), kim.getId());
		assertThat(search("  ", null)).hasSize(3);
		assertThat(search("kimchul", null)).containsExactly(kim.getId());
		assertThat(search("BOARD.TEST", null)).containsExactly(percent.getId(), lee.getId(), kim.getId());
	}

	@Test
	@DisplayName("TASK-72#3 사용자 검색: 전화번호는 국내 표기(010-1234-5678)·숫자만·E.164 일부로 찾는다")
	void searchByPhone() {
		assertThat(search("010-1234-5678", null)).containsExactly(kim.getId());
		assertThat(search("9876", null)).containsExactly(lee.getId());
		assertThat(search("+8210123", null)).containsExactly(kim.getId());
	}

	@Test
	@DisplayName("TASK-72#3 사용자 검색: LIKE 특수 문자(%·_)는 글자 그대로 찾고, 상태 필터와 함께 쓰면 둘 다 만족하는 것만")
	void searchEscapesAndFilters() {
		assertThat(search("%", null)).containsExactly(percent.getId());
		assertThat(search("0%_", null)).containsExactly(percent.getId());
		assertThat(search(null, UserStatus.SUSPENDED)).containsExactly(lee.getId());
		assertThat(search("kim", UserStatus.SUSPENDED)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 행 잠금 조회 findByIdForUpdate: 있으면 그 사용자, 없으면 empty")
	void findByIdForUpdate() {
		assertThat(users.findByIdForUpdate(kim.getId())).map(User::getNickname).contains("KimChulsoo");
		assertThat(users.findByIdForUpdate(9_999_999L)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 감사 로그: 최신순, 같은 시각이면 id 내림차순, 페이지 크기·전체 수")
	void actionsNewestFirst() {
		AdminAction older = AdminAction.of(kim.getId(), AdminAction.Type.POST_HIDE, 1L, null, T.minusSeconds(60));
		AdminAction tieA = AdminAction.of(kim.getId(), AdminAction.Type.USER_SUSPEND, lee.getId(), "스팸", T);
		AdminAction tieB = AdminAction.of(kim.getId(), AdminAction.Type.CATEGORY_DELETE, 3L, "slug=x", T);
		actions.saveAllAndFlush(List.of(older, tieA, tieB));

		Page<AdminAction> first = actions.findAllByOrderByCreatedAtDescIdDesc(PageRequest.of(0, 2));
		assertThat(first.getContent()).extracting(AdminAction::getId).containsExactly(tieB.getId(), tieA.getId());
		assertThat(first.getTotalElements()).isEqualTo(3);
		Page<AdminAction> second = actions.findAllByOrderByCreatedAtDescIdDesc(PageRequest.of(1, 2));
		assertThat(second.getContent()).extracting(AdminAction::getId).containsExactly(older.getId());
		assertThat(second.getContent().get(0).getTargetType()).isEqualTo(AdminAction.Target.POST);
	}

	// == Coverage ==

}
