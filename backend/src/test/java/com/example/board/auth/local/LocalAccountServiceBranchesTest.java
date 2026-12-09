// ---
// title: LocalAccountServiceBranchesTest
// description: LocalAccountService 의 가입(이메일 중복 409·정규화·비밀번호 해시 저장)과 인증·step-up 비밀번호 확인(틀림·72바이트 초과·비밀번호 없음·LOCAL 없음) 분기를 가짜 저장소로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 기존 LocalAccountServiceTest(단위)는 더미 BCrypt 타이밍만 본다. 가입 중복(TASK-3 규칙 B1), 모든 실패가 같은 401(B2),
//   BCrypt 72바이트 상한, step-up 의 "LOCAL 없음 = false / 틀림 = 401"(TASK-7 규칙 B4) 분기는 통합 테스트로만 덮였다.
// [동작] 준비: UserRepository·UserIdentityRepository·LocalCredentialRepository 목, 실제 DelegatingPasswordEncoder →
//   실행: signup·authenticate·verifyPassword → 단언: 저장한 엔티티(소문자 이메일·{bcrypt} 해시), ApiException 상태·코드, 반환값.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 동시 가입의 UNIQUE 위반 → 409 변환은 AuthController 몫이라 여기서 보지 않는다(AuthControllerWebMvcTest·통합 SignupTest).
// TASK-72: LocalAccountService 분기 단위 테스트(가입·인증·step-up 비밀번호)
package com.example.board.auth.local;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.security.crypto.factory.PasswordEncoderFactories;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.common.ApiException;
import com.example.board.user.AuthProvider;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserIdentity;
import com.example.board.user.UserIdentityRepository;
import com.example.board.user.UserRepository;

// == AC/DoD ==
/** TASK-72#1 LocalAccountService 분기 단위 테스트. */
class LocalAccountServiceBranchesTest {

	static final String PASSWORD = "passw0rd!";

	/** 한글 23자(69바이트) + "1a" = 71바이트. 한 바이트를 더하면 정확히 72바이트(경계). */
	static final String KOREAN_71 = "가".repeat(23) + "1a";

	final PasswordEncoder encoder = PasswordEncoderFactories.createDelegatingPasswordEncoder();

	UserRepository users;

	UserIdentityRepository identities;

	LocalCredentialRepository credentials;

	LocalAccountService service;

	User alice;

	UserIdentity aliceLocal;

	@BeforeEach
	void setUp() {
		users = mock(UserRepository.class);
		identities = mock(UserIdentityRepository.class);
		credentials = mock(LocalCredentialRepository.class);
		service = new LocalAccountService(users, identities, credentials, encoder);
		alice = User.create("alice");
		ReflectionTestUtils.setField(alice, "id", 1L);
		aliceLocal = identity(10L, AuthProvider.LOCAL);
	}

	UserIdentity identity(long id, AuthProvider provider) {
		UserIdentity identity = UserIdentity.link(alice, provider, "alice@example.com", "alice@example.com");
		ReflectionTestUtils.setField(identity, "id", id);
		return identity;
	}

	void withPassword(String raw) {
		when(identities.findWithUserByProviderAndSubject(AuthProvider.LOCAL, "alice@example.com"))
			.thenReturn(Optional.of(aliceLocal));
		when(credentials.findById(10L)).thenReturn(Optional.of(LocalCredential.of(10L, encoder.encode(raw))));
	}

	static void assertInvalid(Throwable ex) {
		assertThat(ex).isInstanceOfSatisfying(ApiException.class, api -> {
			assertThat(api.getStatus().value()).isEqualTo(401);
			assertThat(api.getError()).isEqualTo(LocalAccountService.INVALID_CREDENTIALS);
		});
	}

	@Test
	@DisplayName("TASK-72#1 TASK-3#B1 가입: 같은 소문자 이메일의 LOCAL 이 있으면 409 email_taken, 아무것도 저장하지 않는다")
	void signupDuplicateEmail() {
		when(identities.findByProviderAndSubject(AuthProvider.LOCAL, "alice@example.com"))
			.thenReturn(Optional.of(aliceLocal));

		assertThatThrownBy(() -> service.signup(new SignupRequest(" Alice@Example.COM ", PASSWORD, "alice")))
			.isInstanceOfSatisfying(ApiException.class, ex -> {
				assertThat(ex.getStatus().value()).isEqualTo(409);
				assertThat(ex.getError()).isEqualTo(LocalAccountService.EMAIL_TAKEN);
			});
		verify(users, never()).save(any());
	}

	@Test
	@DisplayName("TASK-72#1 가입: users(USER, 소문자 이메일) + LOCAL identity + {bcrypt} 비밀번호를 저장한다")
	void signupStoresAccount() {
		when(identities.findByProviderAndSubject(any(), any())).thenReturn(Optional.empty());
		when(identities.saveAndFlush(any(UserIdentity.class))).thenAnswer(inv -> {
			UserIdentity saved = inv.getArgument(0);
			ReflectionTestUtils.setField(saved, "id", 55L);
			return saved;
		});

		User created = service.signup(new SignupRequest("Bob@Example.com", PASSWORD, " bob "));

		assertThat(created.getEmail()).isEqualTo("bob@example.com");
		assertThat(created.getNickname()).isEqualTo("bob");
		assertThat(created.getRole()).isEqualTo(Role.USER);
		ArgumentCaptor<UserIdentity> identity = ArgumentCaptor.forClass(UserIdentity.class);
		verify(identities).saveAndFlush(identity.capture());
		assertThat(identity.getValue().getProvider()).isEqualTo(AuthProvider.LOCAL);
		assertThat(identity.getValue().getSubject()).isEqualTo("bob@example.com");
		ArgumentCaptor<LocalCredential> credential = ArgumentCaptor.forClass(LocalCredential.class);
		verify(credentials).saveAndFlush(credential.capture());
		assertThat(credential.getValue().getIdentityId()).isEqualTo(55L);
		assertThat(credential.getValue().getPasswordHash()).startsWith("{bcrypt}");
		assertThat(encoder.matches(PASSWORD, credential.getValue().getPasswordHash())).isTrue();
	}

	@Test
	@DisplayName("TASK-72#1 인증 성공: 맞는 비밀번호면 그 identity 의 계정(대소문자 무시 이메일)")
	void authenticateSuccess() {
		withPassword(PASSWORD);

		assertThat(service.authenticate("ALICE@example.com", PASSWORD)).isSameAs(alice);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-3#B2 인증: 틀린 비밀번호·null 비밀번호·비밀번호 행 없음은 모두 같은 401")
	void authenticateFailuresAreSame401() {
		withPassword(PASSWORD);
		assertThatThrownBy(() -> service.authenticate("alice@example.com", "wrong0000")).satisfies(
				LocalAccountServiceBranchesTest::assertInvalid);
		assertThatThrownBy(() -> service.authenticate("alice@example.com", null)).satisfies(
				LocalAccountServiceBranchesTest::assertInvalid);

		when(credentials.findById(10L)).thenReturn(Optional.empty());
		assertThatThrownBy(() -> service.authenticate("alice@example.com", PASSWORD)).satisfies(
				LocalAccountServiceBranchesTest::assertInvalid);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-3#B2 인증 경계: 72바이트 비밀번호는 통과, 73바이트 이상은 앞 72바이트가 맞아도 401")
	void authenticateByteLimit() {
		assertThat(KOREAN_71.getBytes(StandardCharsets.UTF_8)).hasSize(71);
		String exactly72 = KOREAN_71 + "b";
		withPassword(exactly72);
		assertThat(service.authenticate("alice@example.com", exactly72)).isSameAs(alice);

		assertThatThrownBy(() -> service.authenticate("alice@example.com", exactly72 + "c")).satisfies(
				LocalAccountServiceBranchesTest::assertInvalid);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B4 step-up: LOCAL 이 없으면 false(400 은 호출자), 비밀번호 행이 없어도 false")
	void verifyPasswordWithoutLocal() {
		when(identities.findByUserId(1L)).thenReturn(List.of(identity(11L, AuthProvider.PHONE)));
		assertThat(service.verifyPassword(1L, PASSWORD)).isFalse();

		when(identities.findByUserId(1L)).thenReturn(List.of(aliceLocal));
		when(credentials.findById(10L)).thenReturn(Optional.empty());
		assertThat(service.verifyPassword(1L, PASSWORD)).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-7#B4 step-up: 맞으면 true, 틀림·null·72바이트 초과는 401 invalid_credentials")
	void verifyPasswordBranches() {
		String exactly72 = KOREAN_71 + "b";
		when(identities.findByUserId(1L)).thenReturn(List.of(identity(11L, AuthProvider.PHONE), aliceLocal));
		when(credentials.findById(10L)).thenReturn(Optional.of(LocalCredential.of(10L, encoder.encode(exactly72))));

		assertThat(service.verifyPassword(1L, exactly72)).isTrue();
		assertThatThrownBy(() -> service.verifyPassword(1L, "wrong0000")).satisfies(
				LocalAccountServiceBranchesTest::assertInvalid);
		assertThatThrownBy(() -> service.verifyPassword(1L, null)).satisfies(
				LocalAccountServiceBranchesTest::assertInvalid);
		assertThatThrownBy(() -> service.verifyPassword(1L, exactly72 + "c")).satisfies(
				LocalAccountServiceBranchesTest::assertInvalid);
	}

	// == Coverage ==

}
