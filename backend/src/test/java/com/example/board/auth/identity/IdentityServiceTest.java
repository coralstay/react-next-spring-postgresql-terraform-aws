// ---
// title: IdentityServiceTest
// description: IdentityService 의 로그인 수단 목록·해제 분기(계정 없음·남의 것·없는 id 404, 마지막 하나 409, LOCAL 비밀번호 같이 삭제)를 가짜 저장소로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 해제 규칙(TASK-4 B3: 마지막 로그인 수단은 해제 불가, 남의 것은 존재를 드러내지 않는 404)은 IdentitiesApiTest(통합)로만 덮였다.
// [동작] 준비: UserRepository·UserIdentityRepository·LocalCredentialRepository 목, User·UserIdentity id 는 리플렉션 →
//   실행: list·unlink → 단언: 오류 상태·코드, 잠금 조회가 먼저 불렸는지, 삭제 호출(identity·LOCAL 비밀번호).
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 동시 해제 두 건의 직렬화(FOR UPDATE)는 목이라 보지 않는다 — 잠금 쿼리 자체는 AccountRepositoriesJpaTest, 경합은 통합 테스트.
// TASK-72: IdentityService 분기 단위 테스트(목록·해제·마지막 수단 보호)
package com.example.board.auth.identity;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.InOrder;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.local.LocalCredential;
import com.example.board.auth.local.LocalCredentialRepository;
import com.example.board.common.ApiException;
import com.example.board.user.AuthProvider;
import com.example.board.user.User;
import com.example.board.user.UserIdentity;
import com.example.board.user.UserIdentityRepository;
import com.example.board.user.UserRepository;

// == AC/DoD ==
/** TASK-72#1 IdentityService 분기 단위 테스트. */
class IdentityServiceTest {

	static final Instant LINKED = Instant.parse("2026-12-08T00:00:00Z");

	UserRepository users;

	UserIdentityRepository identities;

	LocalCredentialRepository credentials;

	IdentityService service;

	User me;

	@BeforeEach
	void setUp() {
		users = mock(UserRepository.class);
		identities = mock(UserIdentityRepository.class);
		credentials = mock(LocalCredentialRepository.class);
		service = new IdentityService(users, identities, credentials);
		me = user(1L);
		when(users.findByIdForUpdate(1L)).thenReturn(Optional.of(me));
	}

	static User user(long id) {
		User user = User.create("u" + id);
		ReflectionTestUtils.setField(user, "id", id);
		return user;
	}

	static UserIdentity identity(long id, User owner, AuthProvider provider) {
		UserIdentity identity = UserIdentity.link(owner, provider, provider + "-" + id, "e" + id + "@ex.com");
		ReflectionTestUtils.setField(identity, "id", id);
		identity.onCreate(LINKED);
		return identity;
	}

	static void assertError(Throwable ex, int status, String code) {
		assertThat(ex).isInstanceOfSatisfying(ApiException.class, api -> {
			assertThat(api.getStatus().value()).isEqualTo(status);
			assertThat(api.getError()).isEqualTo(code);
		});
	}

	@Test
	@DisplayName("TASK-72#1 목록은 저장소의 연결 순서 그대로 id·제공자·이메일·연결 시각을 낸다")
	void listMapsInRepositoryOrder() {
		when(identities.findByUserIdOrderByLinkedAtAscIdAsc(1L))
			.thenReturn(List.of(identity(10L, me, AuthProvider.LOCAL), identity(11L, me, AuthProvider.GOOGLE)));

		assertThat(service.list(1L)).containsExactly(
				new IdentityResponse(10L, AuthProvider.LOCAL, "e10@ex.com", LINKED),
				new IdentityResponse(11L, AuthProvider.GOOGLE, "e11@ex.com", LINKED));
	}

	@Test
	@DisplayName("TASK-72#1 계정 행이 없으면(잠금 조회 empty) 404 identity_not_found, identity 는 보지 않는다")
	void missingAccountIs404() {
		when(users.findByIdForUpdate(9L)).thenReturn(Optional.empty());

		assertError(catchThrowable(() -> service.unlink(9L, 10L)), 404,
				IdentityService.NOT_FOUND);
		verifyNoInteractions(identities, credentials);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4#B3 없는 id·남의 identity 는 똑같이 404 identity_not_found(존재를 드러내지 않는다)")
	void unknownOrForeignIdentityIs404() {
		when(identities.findById(10L)).thenReturn(Optional.empty());
		when(identities.findById(20L)).thenReturn(Optional.of(identity(20L, user(2L), AuthProvider.GOOGLE)));

		assertThatThrownBy(() -> service.unlink(1L, 10L)).satisfies(ex -> assertError(ex, 404, IdentityService.NOT_FOUND));
		assertThatThrownBy(() -> service.unlink(1L, 20L)).satisfies(ex -> assertError(ex, 404, IdentityService.NOT_FOUND));
		verify(identities, never()).delete(any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4#B3 마지막 하나(개수 1)는 409 last_identity, 지우지 않는다 — 계정 행을 잠근 뒤 센다")
	void lastIdentityIs409() {
		UserIdentity only = identity(10L, me, AuthProvider.GOOGLE);
		when(identities.findById(10L)).thenReturn(Optional.of(only));
		when(identities.countByUserId(1L)).thenReturn(1L);

		assertThatThrownBy(() -> service.unlink(1L, 10L))
			.satisfies(ex -> assertError(ex, 409, IdentityService.LAST_IDENTITY));
		InOrder order = inOrder(users, identities);
		order.verify(users).findByIdForUpdate(1L);
		order.verify(identities).countByUserId(1L);
		verify(identities, never()).delete(any());
	}

	@Test
	@DisplayName("TASK-72#1 둘 이상이면 해제한다: 소셜은 identity 만 지우고 비밀번호 저장소는 건드리지 않는다")
	void unlinkSocialDeletesOnlyIdentity() {
		UserIdentity google = identity(10L, me, AuthProvider.GOOGLE);
		when(identities.findById(10L)).thenReturn(Optional.of(google));
		when(identities.countByUserId(1L)).thenReturn(2L);

		service.unlink(1L, 10L);

		verify(identities).delete(google);
		verifyNoInteractions(credentials);
	}

	@Test
	@DisplayName("TASK-72#1 LOCAL 해제는 비밀번호(local_credentials)도 지운다, 비밀번호 행이 없어도 identity 는 지운다")
	void unlinkLocalAlsoDeletesCredential() {
		UserIdentity local = identity(10L, me, AuthProvider.LOCAL);
		UserIdentity localWithoutPassword = identity(11L, me, AuthProvider.LOCAL);
		LocalCredential credential = LocalCredential.of(10L, "{bcrypt}x");
		when(identities.findById(10L)).thenReturn(Optional.of(local));
		when(identities.findById(11L)).thenReturn(Optional.of(localWithoutPassword));
		when(identities.countByUserId(1L)).thenReturn(3L);
		when(credentials.findById(10L)).thenReturn(Optional.of(credential));
		when(credentials.findById(11L)).thenReturn(Optional.empty());

		service.unlink(1L, 10L);
		service.unlink(1L, 11L);

		verify(credentials).delete(credential);
		verify(identities).delete(local);
		verify(identities).delete(localWithoutPassword);
	}

	// == Coverage ==

}
