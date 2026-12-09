// ---
// title: TokenServiceTest
// description: TokenService 의 로그인 발급(정지 재확인), 로그아웃 family 폐기(내 것만), refresh 로테이션(재사용 감지·폐기·만료 경계·정지·계정 없음·제한 family 유지)을 고정 시계와 가짜 저장소로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. refresh 로테이션 규칙(decision-5, TASK-3 규칙 B3 재사용 감지 시 family 폐기, TASK-24 AC 3 정지 재확인, TASK-7 규칙 B4 제한
//   family 유지)은 RefreshTest·SuspendedSessionLoginFamilyTest(통합)로만 덮였다. 결과값(ROTATED·INVALID·SUSPENDED)과 폐기 호출을 분기마다 고정한다.
// [동작] 준비: RefreshTokenRepository·UserRepository 목, 실제 JwtTokenService(고정 Clock), RefreshToken·User id 는 리플렉션 →
//   실행: issueForLogin·revokeFamilyOf·rotate → 단언: 결과, 발급한 access 토큰의 클레임, 저장한 refresh(해시·family·만료·제한), 폐기 호출 시각.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] FOR SHARE·FOR UPDATE 잠금 순서와 동시 refresh 의 직렬화는 목이라 보지 않는다 — 잠금 쿼리는 AccountRepositoriesJpaTest,
//   경합은 통합 RefreshTest·LoginSuspensionRaceTest 가 맡는다.
// TASK-72: TokenService 분기 단위 테스트(발급·family 폐기·refresh 로테이션)
package com.example.board.auth.token;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicLong;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.AuthErrors;
import com.example.board.auth.AuthUser;
import com.example.board.auth.jwt.JwtProperties;
import com.example.board.auth.jwt.JwtTokenService;
import com.example.board.auth.token.TokenService.Rotation;
import com.example.board.common.ApiException;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#1 TokenService 분기 단위 테스트. */
class TokenServiceTest {

	static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	static final Duration REFRESH_TTL = Duration.ofDays(14);

	static final String RAW = "raw-refresh-token";

	final Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);

	RefreshTokenRepository refreshTokens;

	UserRepository users;

	JwtTokenService jwt;

	TokenService service;

	User alice;

	final AtomicLong ids = new AtomicLong(100);

	@BeforeEach
	void setUp() {
		refreshTokens = mock(RefreshTokenRepository.class);
		users = mock(UserRepository.class);
		jwt = new JwtTokenService(new JwtProperties("unit-test-secret-0123456789abcdef0123456789", "board",
				Duration.ofMinutes(15), REFRESH_TTL), clock);
		service = new TokenService(jwt, refreshTokens, users, clock);
		alice = User.create("alice");
		ReflectionTestUtils.setField(alice, "id", 1L);
		when(refreshTokens.saveAndFlush(any(RefreshToken.class))).thenAnswer(inv -> {
			RefreshToken token = inv.getArgument(0);
			ReflectionTestUtils.setField(token, "id", ids.incrementAndGet());
			return token;
		});
	}

	RefreshToken stored(UUID family, Instant expiresAt, boolean stepUp) {
		RefreshToken token = RefreshToken.issue(1L, TokenService.hash(RAW), family, expiresAt, stepUp);
		ReflectionTestUtils.setField(token, "id", 1L);
		when(refreshTokens.findUserIdByTokenHash(TokenService.hash(RAW))).thenReturn(Optional.of(1L));
		when(refreshTokens.findForUpdateByTokenHash(TokenService.hash(RAW))).thenReturn(Optional.of(token));
		return token;
	}

	void status(UserStatus status) {
		when(users.lockStatusForShare(1L)).thenReturn(Optional.of(status.name()));
	}

	@Test
	@DisplayName("TASK-72#1 로그인 발급: ACTIVE 면 새 family 의 refresh(해시만 저장, 만료 = 지금 + TTL)와 access 를 준다")
	void issueForLoginActive() {
		status(UserStatus.ACTIVE);

		TokenResponse response = service.issueForLogin(alice);

		ArgumentCaptor<RefreshToken> saved = ArgumentCaptor.forClass(RefreshToken.class);
		verify(refreshTokens).saveAndFlush(saved.capture());
		assertThat(saved.getValue().getTokenHash()).isEqualTo(TokenService.hash(response.refreshToken()))
			.isNotEqualTo(response.refreshToken());
		assertThat(saved.getValue().getExpiresAt()).isEqualTo(NOW.plus(REFRESH_TTL));
		assertThat(saved.getValue().isStepUpRequired()).isFalse();
		assertThat(response.tokenType()).isEqualTo("Bearer");
		assertThat(response.expiresIn()).isEqualTo(900);
		AuthUser principal = jwt.toAuthUser(jwt.decode(response.accessToken()));
		assertThat(principal).isEqualTo(new AuthUser(1L, Role.USER, UserStatus.ACTIVE, false));
	}

	@Test
	@DisplayName("TASK-72#1 TASK-24#3 로그인 발급: 잠금 조회의 status 가 SUSPENDED 거나 계정이 없으면 403 suspended, refresh 를 저장하지 않는다")
	void issueForLoginSuspendedOrMissing() {
		status(UserStatus.SUSPENDED);
		assertThatThrownBy(() -> service.issueForLogin(alice)).isInstanceOfSatisfying(ApiException.class,
				ex -> assertThat(ex.getError()).isEqualTo(AuthErrors.SUSPENDED));

		when(users.lockStatusForShare(1L)).thenReturn(Optional.empty());
		assertThatThrownBy(() -> service.issueForLogin(alice, true)).isInstanceOf(ApiException.class);
		verify(refreshTokens, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B4 제한 로그인(stepUpRequired)은 refresh 행과 access 토큰 모두 제한이다")
	void issueForLoginStepUp() {
		status(UserStatus.ACTIVE);

		TokenResponse response = service.issueForLogin(alice, true);

		ArgumentCaptor<RefreshToken> saved = ArgumentCaptor.forClass(RefreshToken.class);
		verify(refreshTokens).saveAndFlush(saved.capture());
		assertThat(saved.getValue().isStepUpRequired()).isTrue();
		assertThat(jwt.toAuthUser(jwt.decode(response.accessToken())).stepUpRequired()).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 로그아웃: 내 refresh 면 그 family 를 지금 시각으로 폐기, 남의 것·모르는 토큰은 조용히 무시")
	void revokeFamilyOnlyOwnToken() {
		UUID family = UUID.randomUUID();
		RefreshToken mine = RefreshToken.issue(1L, TokenService.hash("mine"), family, NOW.plusSeconds(60));
		RefreshToken theirs = RefreshToken.issue(2L, TokenService.hash("theirs"), UUID.randomUUID(),
				NOW.plusSeconds(60));
		when(refreshTokens.findByTokenHash(TokenService.hash("mine"))).thenReturn(Optional.of(mine));
		when(refreshTokens.findByTokenHash(TokenService.hash("theirs"))).thenReturn(Optional.of(theirs));
		when(refreshTokens.findByTokenHash(TokenService.hash("unknown"))).thenReturn(Optional.empty());

		service.revokeFamilyOf(1L, "theirs");
		service.revokeFamilyOf(1L, "unknown");
		verify(refreshTokens, never()).revokeFamily(any(), any());

		service.revokeFamilyOf(1L, "mine");
		verify(refreshTokens).revokeFamily(family, NOW);
	}

	@Test
	@DisplayName("TASK-72#1 로테이션: 모르는 토큰(주인 없음)은 INVALID, 사용자 행을 잠그지 않는다")
	void rotateUnknownToken() {
		when(refreshTokens.findUserIdByTokenHash(any())).thenReturn(Optional.empty());

		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.INVALID);
		verify(users, never()).lockStatusForShare(anyLong());
	}

	@Test
	@DisplayName("TASK-72#1 로테이션: 주인 계정이 사라졌거나(잠금 status 없음) 토큰 행이 그 사이 사라졌으면 INVALID")
	void rotateVanishedUserOrToken() {
		stored(UUID.randomUUID(), NOW.plusSeconds(60), false);
		when(users.lockStatusForShare(1L)).thenReturn(Optional.empty());
		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.INVALID);

		status(UserStatus.ACTIVE);
		when(refreshTokens.findForUpdateByTokenHash(any())).thenReturn(Optional.empty());
		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.INVALID);
		verify(refreshTokens, never()).revokeFamily(any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-3#B3 로테이션: 이미 로테이션된 토큰(재사용)은 family 전체를 폐기하고 INVALID — 정지 여부보다 먼저")
	void rotateReusedTokenRevokesFamily() {
		UUID family = UUID.randomUUID();
		RefreshToken token = stored(family, NOW.plusSeconds(60), false);
		RefreshToken next = RefreshToken.issue(1L, "h2", family, NOW.plusSeconds(60));
		ReflectionTestUtils.setField(next, "id", 2L);
		token.rotatedTo(next, NOW.minusSeconds(5));
		status(UserStatus.SUSPENDED);

		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.INVALID);
		verify(refreshTokens).revokeFamily(family, NOW);
		verify(refreshTokens, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 로테이션: 폐기된 토큰과 만료 시각이 지금과 같은 토큰(경계)은 INVALID, family 는 건드리지 않는다")
	void rotateRevokedOrExpiredAtBoundary() {
		status(UserStatus.ACTIVE);
		stored(UUID.randomUUID(), NOW, false);
		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.INVALID);

		RefreshToken revoked = stored(UUID.randomUUID(), NOW.plusSeconds(60), false);
		ReflectionTestUtils.setField(revoked, "revokedAt", NOW.minusSeconds(1));
		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.INVALID);

		verify(refreshTokens, never()).revokeFamily(any(), any());
		verify(refreshTokens, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 로테이션: 만료 1ns 전이면 아직 유효해 새 토큰을 준다(경계 반대쪽)")
	void rotateJustBeforeExpiry() {
		status(UserStatus.ACTIVE);
		stored(UUID.randomUUID(), NOW.plusNanos(1), false);
		when(users.findById(1L)).thenReturn(Optional.of(alice));

		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.ROTATED);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-24#3 로테이션: 계정이 ACTIVE 가 아니면 family 를 폐기하고 SUSPENDED")
	void rotateSuspendedRevokesFamily() {
		UUID family = UUID.randomUUID();
		stored(family, NOW.plusSeconds(60), false);
		status(UserStatus.SUSPENDED);

		Rotation rotation = service.rotate(RAW);

		assertThat(rotation.outcome()).isEqualTo(Rotation.Outcome.SUSPENDED);
		assertThat(rotation.tokens()).isNull();
		verify(refreshTokens).revokeFamily(family, NOW);
	}

	@Test
	@DisplayName("TASK-72#1 로테이션: status 는 있으나 엔티티 조회가 비면 INVALID")
	void rotateUserEntityMissing() {
		stored(UUID.randomUUID(), NOW.plusSeconds(60), false);
		status(UserStatus.ACTIVE);
		when(users.findById(1L)).thenReturn(Optional.empty());

		assertThat(service.rotate(RAW).outcome()).isEqualTo(Rotation.Outcome.INVALID);
		verify(refreshTokens, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B4 로테이션 성공: 같은 family·같은 제한으로 새 토큰, 이전 토큰은 replaced_by·revoked_at=지금")
	void rotateSuccessKeepsFamilyAndStepUp() {
		UUID family = UUID.randomUUID();
		RefreshToken old = stored(family, NOW.plusSeconds(60), true);
		status(UserStatus.ACTIVE);
		alice.changeRole(Role.ADMIN);
		when(users.findById(1L)).thenReturn(Optional.of(alice));

		Rotation rotation = service.rotate(RAW);

		assertThat(rotation.outcome()).isEqualTo(Rotation.Outcome.ROTATED);
		ArgumentCaptor<RefreshToken> saved = ArgumentCaptor.forClass(RefreshToken.class);
		verify(refreshTokens).saveAndFlush(saved.capture());
		RefreshToken next = saved.getValue();
		assertThat(next.getFamilyId()).isEqualTo(family);
		assertThat(next.isStepUpRequired()).isTrue();
		assertThat(next.getExpiresAt()).isEqualTo(NOW.plus(REFRESH_TTL));
		assertThat(next.getTokenHash()).isEqualTo(TokenService.hash(rotation.tokens().refreshToken()));
		assertThat(old.getReplacedBy()).isEqualTo(next.getId());
		assertThat(old.getRevokedAt()).isEqualTo(NOW);
		AuthUser principal = jwt.toAuthUser(jwt.decode(rotation.tokens().accessToken()));
		assertThat(principal.role()).isEqualTo(Role.ADMIN);
		assertThat(principal.stepUpRequired()).isTrue();
		verify(refreshTokens, never()).revokeFamily(any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 refresh 해시는 SHA-256 hex(64자)이고 같은 원문이면 같다")
	void hashIsDeterministicSha256() {
		assertThat(TokenService.hash("abc"))
			.isEqualTo("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
			.isEqualTo(TokenService.hash("abc"));
	}

	// == Coverage ==

}
