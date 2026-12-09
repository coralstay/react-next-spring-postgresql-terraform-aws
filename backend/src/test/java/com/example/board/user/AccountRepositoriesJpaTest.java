// ---
// title: AccountRepositoriesJpaTest
// description: 계정·인증 저장소 쿼리(UserRepository 잠금·경량 조회, UserIdentityRepository 정렬·존재·UNIQUE 제약 이름, RefreshTokenRepository family·사용자 일괄 폐기, OtpChallengeRepository 소모 되돌리기)를 @DataJpaTest + Testcontainers PostgreSQL 로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 3. 인증 서비스가 기대는 쿼리 성질 — FOR SHARE 와 FOR UPDATE 가 서로 막는다(TASK-24 AC 3 로그인·정지 경쟁), 연결 순서(linked_at, id),
//   AuthController 가 문자열로 찾는 UNIQUE 제약 이름, family 폐기가 살아 있는 토큰만 바꾼다, release 가 소모된 챌린지만 되돌린다 — 는 전체 기동 통합으로만 지났다.
// [동작] 준비: @DataJpaTest + 이 클래스의 PostgreSQL 컨테이너(@ServiceConnection) + 조절 가능한 Clock 빈(엔티티 리스너) → 실행: 저장소 메서드
//   (잠금 테스트만 트랜잭션 밖에서 TransactionTemplate 두 개로 커밋·대기) → 단언: 고른 행·순서·바뀐 행 수·예외 종류.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=integration --tests "com.example.board.user.AccountRepositoriesJpaTest"'.
//   층: 컨테이너를 쓰므로 층 지킴이 규칙대로 @Tag("integration")(전체 기동은 아니다). 마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 잠금 테스트는 lock_timeout 으로 "기다린다"를 확인할 뿐 서비스의 잠금 순서(교착 방지)는 보지 않는다 — 통합 LoginSuspensionRaceTest 가 본다.
// TASK-72: 계정·인증 저장소 쿼리 @DataJpaTest 슬라이스(실제 PostgreSQL, Flyway 스키마, 잠금 쿼리 포함)
package com.example.board.user;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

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
import org.springframework.core.NestedExceptionUtils;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.test.annotation.DirtiesContext;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

import com.example.board.auth.phone.OtpChallenge;
import com.example.board.auth.phone.OtpChallengeRepository;
import com.example.board.auth.token.RefreshToken;
import com.example.board.auth.token.RefreshTokenRepository;

import jakarta.persistence.EntityManager;

// == AC/DoD ==
/** TASK-72#3 계정·인증 저장소 쿼리 슬라이스. */
@Tag("integration")
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
// 클래스가 끝나면 컨텍스트와 그 PostgreSQL 컨테이너를 닫는다 — 캐시에 남으면 통합 층 실행 내내 컨테이너가 떠 있어 5GB VM 에서 시간 민감 통합 테스트가 흔들렸다
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
@Import(AccountRepositoriesJpaTest.Containers.class)
class AccountRepositoriesJpaTest {

	static final Instant T = Instant.parse("2026-12-08T09:00:00Z");

	/** 엔티티 리스너가 읽는 시계. 테스트가 시각을 정한다(마이크로초 단위 — timestamptz 정밀도). */
	static final class SettableClock extends Clock {

		final AtomicReference<Instant> now = new AtomicReference<>(T);

		void set(Instant instant) {
			now.set(instant);
		}

		@Override
		public Instant instant() {
			return now.get();
		}

		@Override
		public ZoneId getZone() {
			return ZoneOffset.UTC;
		}

		@Override
		public Clock withZone(ZoneId zone) {
			throw new UnsupportedOperationException();
		}

	}

	@TestConfiguration(proxyBeanMethods = false)
	static class Containers {

		@Bean
		@ServiceConnection
		PostgreSQLContainer postgres() {
			return new PostgreSQLContainer(DockerImageName.parse("postgres:18-alpine"));
		}

		@Bean
		SettableClock clock() {
			return new SettableClock();
		}

	}

	@Autowired
	UserRepository users;

	@Autowired
	UserIdentityRepository identities;

	@Autowired
	RefreshTokenRepository refreshTokens;

	@Autowired
	OtpChallengeRepository challenges;

	@Autowired
	EntityManager em;

	@Autowired
	SettableClock clock;

	@Autowired
	PlatformTransactionManager transactionManager;

	@Autowired
	JdbcTemplate jdbc;

	@BeforeEach
	void resetClock() {
		clock.set(T);
	}

	User user(String nickname) {
		return users.saveAndFlush(User.create(nickname));
	}

	@Test
	@DisplayName("TASK-72#3 사용자 경량 조회: status·(role, status)·FOR SHARE status, 없는 id 는 empty, existsByRole")
	void userLightweightQueries() {
		User admin = user("admin");
		admin.changeRole(Role.ADMIN);
		admin.suspend();
		users.saveAndFlush(admin);
		em.clear();

		assertThat(users.findStatusById(admin.getId())).contains(UserStatus.SUSPENDED);
		assertThat(users.findRoleAndStatusById(admin.getId()))
			.contains(new UserRepository.RoleAndStatus(Role.ADMIN, UserStatus.SUSPENDED));
		assertThat(users.lockStatusForShare(admin.getId())).contains("SUSPENDED");
		assertThat(users.findByIdForUpdate(admin.getId())).get().extracting(User::getNickname).isEqualTo("admin");
		assertThat(users.existsByRole(Role.ADMIN)).isTrue();
		assertThat(users.findStatusById(-1L)).isEmpty();
		assertThat(users.findRoleAndStatusById(-1L)).isEmpty();
		assertThat(users.lockStatusForShare(-1L)).isEmpty();
	}

	@Test
	@Transactional(propagation = Propagation.NOT_SUPPORTED)
	@DisplayName("TASK-72#3 TASK-24#3 잠금: 정지 쪽 FOR UPDATE 가 잡은 사용자 행은 로그인 쪽 FOR SHARE 가 기다리고(lock_timeout), FOR SHARE 끼리는 같이 잡는다")
	void forUpdateBlocksForShare() throws Exception {
		TransactionTemplate tx = new TransactionTemplate(transactionManager);
		TransactionTemplate other = new TransactionTemplate(transactionManager);
		other.setPropagationBehavior(TransactionTemplate.PROPAGATION_REQUIRES_NEW);
		Long id = tx.execute(status -> users.saveAndFlush(User.create("locked")).getId());
		try {
			tx.executeWithoutResult(status -> {
				users.findByIdForUpdate(id);
				Throwable blocked = CompletableFuture.supplyAsync(() -> {
					try {
						other.executeWithoutResult(inner -> {
							jdbc.execute("set local lock_timeout = '300ms'");
							users.lockStatusForShare(id);
						});
						return null;
					}
					catch (RuntimeException ex) {
						return ex;
					}
				}).orTimeout(10, TimeUnit.SECONDS).join();
				assertThat(blocked).isInstanceOf(PessimisticLockingFailureException.class);
			});

			tx.executeWithoutResult(status -> {
				assertThat(users.lockStatusForShare(id)).contains("ACTIVE");
				String shared = CompletableFuture.supplyAsync(() -> other.execute(inner -> {
					jdbc.execute("set local lock_timeout = '300ms'");
					return users.lockStatusForShare(id).orElse(null);
				})).join();
				assertThat(shared).isEqualTo("ACTIVE");
			});
		}
		finally {
			tx.executeWithoutResult(status -> users.deleteById(id));
		}
	}

	@Test
	@DisplayName("TASK-72#3 TASK-4#B2 identity UNIQUE(provider, subject) 위반은 AuthController 가 찾는 제약 이름을 원인에 담는다")
	void identityUniqueConstraintName() {
		User a = user("a");
		User b = user("b");
		identities.saveAndFlush(UserIdentity.link(a, AuthProvider.LOCAL, "same@ex.com", "same@ex.com"));

		assertThatThrownBy(
				() -> identities.saveAndFlush(UserIdentity.link(b, AuthProvider.LOCAL, "same@ex.com", "same@ex.com")))
			.isInstanceOfSatisfying(DataIntegrityViolationException.class, ex -> assertThat(
					String.valueOf(NestedExceptionUtils.getMostSpecificCause(ex).getMessage()))
				.contains("user_identities_provider_subject_uk"));
	}

	@Test
	@DisplayName("TASK-72#3 연결 순서: linked_at 오름차순, 같은 시각이면 id 오름차순 — 목록·여러 계정 일괄 조회 모두")
	void identityOrdering() {
		User a = user("a");
		User b = user("b");
		clock.set(T.plusSeconds(10));
		UserIdentity late = identities.saveAndFlush(UserIdentity.link(a, AuthProvider.GOOGLE, "g", null));
		clock.set(T);
		UserIdentity first = identities.saveAndFlush(UserIdentity.link(a, AuthProvider.LOCAL, "a@ex.com", null));
		UserIdentity sameTime = identities.saveAndFlush(UserIdentity.link(a, AuthProvider.PHONE, "+821011112222", null));
		identities.saveAndFlush(UserIdentity.link(b, AuthProvider.KAKAO, "k", null));
		em.clear();

		assertThat(identities.findByUserIdOrderByLinkedAtAscIdAsc(a.getId())).extracting(UserIdentity::getId)
			.containsExactly(first.getId(), sameTime.getId(), late.getId());
		assertThat(identities.findProvidersByUserIdIn(List.of(a.getId(), b.getId())))
			.extracting(row -> row[1])
			.containsExactly(AuthProvider.LOCAL, AuthProvider.PHONE, AuthProvider.KAKAO, AuthProvider.GOOGLE);
		assertThat(identities.countByUserId(a.getId())).isEqualTo(3);
		assertThat(identities.findProvidersByUserId(b.getId())).containsExactly(AuthProvider.KAKAO);
	}

	@Test
	@DisplayName("TASK-72#3 TASK-7#B4 제한 판정: PHONE 말고 다른 수단이 있는지(existsByUserIdAndProviderNot), 로그인 조회는 계정을 같이 읽는다")
	void phoneOnlyAndFetchJoin() {
		User phoneOnly = user("p");
		User mixed = user("m");
		identities.saveAndFlush(UserIdentity.link(phoneOnly, AuthProvider.PHONE, "+821000000001", null));
		identities.saveAndFlush(UserIdentity.link(mixed, AuthProvider.PHONE, "+821000000002", null));
		identities.saveAndFlush(UserIdentity.link(mixed, AuthProvider.GITHUB, "gh", null));
		em.clear();

		assertThat(identities.existsByUserIdAndProviderNot(phoneOnly.getId(), AuthProvider.PHONE)).isFalse();
		assertThat(identities.existsByUserIdAndProviderNot(mixed.getId(), AuthProvider.PHONE)).isTrue();
		UserIdentity found = identities.findWithUserByProviderAndSubject(AuthProvider.GITHUB, "gh").orElseThrow();
		em.detach(found);
		assertThat(found.getUser().getNickname()).isEqualTo("m");
		assertThat(identities.findWithUserByProviderAndSubject(AuthProvider.GITHUB, "none")).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 TASK-3#B3 family 폐기: 그 family 의 살아 있는 토큰만 지금 시각으로 폐기하고 바꾼 수를 돌려준다(이미 폐기·다른 family 는 그대로)")
	void revokeFamilyOnlyLiveTokens() {
		User u = user("u");
		UUID family = UUID.randomUUID();
		RefreshToken live1 = refreshTokens.saveAndFlush(RefreshToken.issue(u.getId(), "h1", family, T.plusSeconds(600)));
		RefreshToken live2 = refreshTokens.saveAndFlush(RefreshToken.issue(u.getId(), "h2", family, T.plusSeconds(600)));
		RefreshToken old = refreshTokens.saveAndFlush(RefreshToken.issue(u.getId(), "h3", family, T.plusSeconds(600)));
		old.rotatedTo(live1, T.minusSeconds(60));
		refreshTokens.saveAndFlush(old);
		RefreshToken otherFamily = refreshTokens
			.saveAndFlush(RefreshToken.issue(u.getId(), "h4", UUID.randomUUID(), T.plusSeconds(600)));

		Instant now = T.plusSeconds(5);
		assertThat(refreshTokens.revokeFamily(family, now)).isEqualTo(2);

		assertThat(refreshTokens.findById(live1.getId())).get().extracting(RefreshToken::getRevokedAt).isEqualTo(now);
		assertThat(refreshTokens.findById(live2.getId())).get().extracting(RefreshToken::getRevokedAt).isEqualTo(now);
		assertThat(refreshTokens.findById(old.getId())).get().extracting(RefreshToken::getRevokedAt)
			.isEqualTo(T.minusSeconds(60));
		assertThat(refreshTokens.findById(otherFamily.getId())).get().extracting(RefreshToken::getRevokedAt).isNull();
		assertThat(refreshTokens.revokeFamily(family, now)).isZero();
	}

	@Test
	@DisplayName("TASK-72#3 사용자 일괄 폐기(관리자 정지): 그 사용자의 살아 있는 토큰만, 주인 조회·잠금 조회는 해시로 찾는다")
	void revokeAllOfUserAndLookups() {
		User u = user("u");
		User other = user("o");
		refreshTokens.saveAndFlush(RefreshToken.issue(u.getId(), "a1", UUID.randomUUID(), T.plusSeconds(60)));
		refreshTokens.saveAndFlush(RefreshToken.issue(u.getId(), "a2", UUID.randomUUID(), T.plusSeconds(60)));
		RefreshToken theirs = refreshTokens
			.saveAndFlush(RefreshToken.issue(other.getId(), "b1", UUID.randomUUID(), T.plusSeconds(60)));

		assertThat(refreshTokens.revokeAllOfUser(u.getId(), T)).isEqualTo(2);
		assertThat(refreshTokens.findById(theirs.getId())).get().extracting(RefreshToken::getRevokedAt).isNull();
		assertThat(refreshTokens.findUserIdByTokenHash("b1")).contains(other.getId());
		assertThat(refreshTokens.findUserIdByTokenHash("zz")).isEmpty();
		assertThat(refreshTokens.findForUpdateByTokenHash("a1")).get().extracting(RefreshToken::isRevoked)
			.isEqualTo(true);
		assertThat(refreshTokens.findByTokenHash("a2")).isPresent();
	}

	@Test
	@DisplayName("TASK-72#3 refresh token_hash 는 UNIQUE 다")
	void tokenHashUnique() {
		User u = user("u");
		refreshTokens.saveAndFlush(RefreshToken.issue(u.getId(), "dup", UUID.randomUUID(), T.plusSeconds(60)));

		assertThatThrownBy(() -> refreshTokens
			.saveAndFlush(RefreshToken.issue(u.getId(), "dup", UUID.randomUUID(), T.plusSeconds(60))))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	@Test
	@DisplayName("TASK-72#3 TASK-25#5 OTP 되돌리기: 소모된 챌린지만 consumed_at 을 비우고(1), 소모 전·없는 챌린지는 0")
	void otpRelease() {
		UUID consumedId = UUID.randomUUID();
		UUID freshId = UUID.randomUUID();
		OtpChallenge consumed = OtpChallenge.issue(consumedId, "+821012345678", "hash", T, T.plus(Duration.ofMinutes(3)),
				"203.0.113.1");
		consumed.consume(T.plusSeconds(10));
		challenges.saveAndFlush(consumed);
		challenges.saveAndFlush(OtpChallenge.issue(freshId, "+821012345678", "hash", T, T.plusSeconds(180), null));
		em.clear();

		assertThat(challenges.release(consumedId)).isEqualTo(1);
		assertThat(challenges.release(consumedId)).isZero();
		assertThat(challenges.release(freshId)).isZero();
		assertThat(challenges.release(UUID.randomUUID())).isZero();
		em.clear();
		OtpChallenge reloaded = challenges.findForUpdateById(consumedId).orElseThrow();
		assertThat(reloaded.getConsumedAt()).isNull();
		assertThat(reloaded.isNew()).isFalse();
		assertThat(reloaded.getAttempts()).isZero();
	}

	// == Coverage ==

}
