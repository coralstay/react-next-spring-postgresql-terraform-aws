// ---
// title: IdentityResolverUnitTest
// description: IdentityResolver 의 로그인(찾기·새 계정)과 연결(내 것·남의 것·새 identity·휴대폰 번호 채우기) 분기를 가짜 저장소로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 로그인 수단 → 계정 규칙(decision-4·8, TASK-4 B1·B2, TASK-7 휴대폰)은 IdentityResolverTest(통합)로만 덮였다.
//   이메일 검증 여부·PHONE 여부·연결 대상 계정 같은 분기를 컨테이너 없이 빠르게 고정한다.
// [동작] 준비: UserRepository·UserIdentityRepository 를 Mockito 목으로, User id 는 리플렉션으로 넣는다 → 실행: resolveForLogin·link →
//   단언: 돌려준 계정, 저장한 identity, users.email/phone 변화, IdentityInUseException.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] UNIQUE(provider, subject) 경쟁(DataIntegrityViolationException)과 실제 저장은 보지 않는다 — 통합 IdentityResolverTest 와
//   저장소 슬라이스 AccountRepositoriesJpaTest 가 맡는다.
// TASK-72: IdentityResolver 분기 단위 테스트(로그인 찾기·새 계정, 연결 규칙)
package com.example.board.auth.identity;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.oauth.OAuth2UserInfo;
import com.example.board.user.AuthProvider;
import com.example.board.user.User;
import com.example.board.user.UserIdentity;
import com.example.board.user.UserIdentityRepository;
import com.example.board.user.UserRepository;

// == AC/DoD ==
/** TASK-72#1 IdentityResolver 분기 단위 테스트. */
class IdentityResolverUnitTest {

	UserRepository users;

	UserIdentityRepository identities;

	IdentityResolver resolver;

	@BeforeEach
	void setUp() {
		users = mock(UserRepository.class);
		identities = mock(UserIdentityRepository.class);
		when(identities.saveAndFlush(any(UserIdentity.class))).thenAnswer(inv -> inv.getArgument(0));
		resolver = new IdentityResolver(users, identities);
	}

	static User user(long id, String nickname) {
		User user = User.create(nickname);
		ReflectionTestUtils.setField(user, "id", id);
		return user;
	}

	@Test
	@DisplayName("TASK-72#1 이미 있는 (provider, subject) 면 그 계정을 돌려주고 아무것도 저장하지 않는다")
	void existingIdentityReturnsItsUser() {
		User owner = user(7L, "owner");
		when(identities.findWithUserByProviderAndSubject(AuthProvider.GOOGLE, "g-1"))
			.thenReturn(Optional.of(UserIdentity.link(owner, AuthProvider.GOOGLE, "g-1", null)));

		User result = resolver.resolveForLogin(new OAuth2UserInfo(AuthProvider.GOOGLE, "g-1", "a@b.c", true, "Kim"));

		assertThat(result).isSameAs(owner);
		verify(users, never()).save(any());
		verify(identities, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 새 identity: 검증된 이메일은 users.email 에, identity 에는 받은 이메일 그대로")
	void newAccountWithVerifiedEmail() {
		when(identities.findWithUserByProviderAndSubject(any(), any())).thenReturn(Optional.empty());

		User created = resolver
			.resolveForLogin(new OAuth2UserInfo(AuthProvider.GOOGLE, "g-2", "kim@ex.com", true, "Kim Lee"));

		assertThat(created.getEmail()).isEqualTo("kim@ex.com");
		assertThat(created.getPhone()).isNull();
		assertThat(created.getNickname()).isEqualTo("Kim Lee");
		verify(users).save(created);
		ArgumentCaptor<UserIdentity> saved = ArgumentCaptor.forClass(UserIdentity.class);
		verify(identities).saveAndFlush(saved.capture());
		assertThat(saved.getValue().getUser()).isSameAs(created);
		assertThat(saved.getValue().getProvider()).isEqualTo(AuthProvider.GOOGLE);
		assertThat(saved.getValue().getSubject()).isEqualTo("g-2");
		assertThat(saved.getValue().getEmail()).isEqualTo("kim@ex.com");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4#B1 새 identity: 검증되지 않은 이메일·이메일 없음은 users.email 을 비워 둔다")
	void unverifiedOrMissingEmailNotCopied() {
		when(identities.findWithUserByProviderAndSubject(any(), any())).thenReturn(Optional.empty());

		User unverified = resolver
			.resolveForLogin(new OAuth2UserInfo(AuthProvider.KAKAO, "k-1", "x@ex.com", false, "Lee"));
		User verifiedButNull = resolver
			.resolveForLogin(new OAuth2UserInfo(AuthProvider.GITHUB, "gh-1", null, true, "Park"));

		assertThat(unverified.getEmail()).isNull();
		assertThat(verifiedButNull.getEmail()).isNull();
	}

	@Test
	@DisplayName("TASK-72#1 새 PHONE identity: subject(E.164) 가 연락용 번호가 되고, 이름이 없으면 userNNNN 닉네임")
	void newPhoneAccountUsesSubjectAsPhone() {
		when(identities.findWithUserByProviderAndSubject(any(), any())).thenReturn(Optional.empty());

		User created = resolver
			.resolveForLogin(new OAuth2UserInfo(AuthProvider.PHONE, "+821012345678", null, false, null));

		assertThat(created.getPhone()).isEqualTo("+821012345678");
		assertThat(created.getNickname()).matches("user\\d{4}");
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4#B2 연결: 이미 내 identity 면 false, 저장하지 않는다")
	void linkOwnIdentityIsNoop() {
		User me = user(1L, "me");
		when(identities.findWithUserByProviderAndSubject(AuthProvider.GITHUB, "gh-9"))
			.thenReturn(Optional.of(UserIdentity.link(me, AuthProvider.GITHUB, "gh-9", null)));

		assertThat(resolver.link(1L, new OAuth2UserInfo(AuthProvider.GITHUB, "gh-9", null, false, null))).isFalse();
		verify(identities, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 TASK-4#B2 연결: 다른 계정의 identity 면 409 identity_in_use")
	void linkOthersIdentityConflicts() {
		User other = user(2L, "other");
		when(identities.findWithUserByProviderAndSubject(AuthProvider.GITHUB, "gh-9"))
			.thenReturn(Optional.of(UserIdentity.link(other, AuthProvider.GITHUB, "gh-9", null)));

		assertThatThrownBy(() -> resolver.link(1L, new OAuth2UserInfo(AuthProvider.GITHUB, "gh-9", null, false, null)))
			.isInstanceOfSatisfying(IdentityInUseException.class, ex -> {
				assertThat(ex.getStatus().value()).isEqualTo(409);
				assertThat(ex.getError()).isEqualTo(IdentityInUseException.CODE);
			});
		verify(identities, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 연결: 새 identity 는 현재 계정에 붙이고 true, 소셜이면 이메일·닉네임·번호를 바꾸지 않는다")
	void linkNewSocialIdentity() {
		User me = user(1L, "me");
		me.changeEmail("keep@ex.com");
		when(identities.findWithUserByProviderAndSubject(any(), any())).thenReturn(Optional.empty());
		when(users.getReferenceById(1L)).thenReturn(me);

		assertThat(resolver.link(1L, new OAuth2UserInfo(AuthProvider.GOOGLE, "g-5", "new@ex.com", true, "New Name")))
			.isTrue();

		ArgumentCaptor<UserIdentity> saved = ArgumentCaptor.forClass(UserIdentity.class);
		verify(identities).saveAndFlush(saved.capture());
		assertThat(saved.getValue().getUser()).isSameAs(me);
		assertThat(saved.getValue().getEmail()).isEqualTo("new@ex.com");
		assertThat(me.getEmail()).isEqualTo("keep@ex.com");
		assertThat(me.getNickname()).isEqualTo("me");
		assertThat(me.getPhone()).isNull();
	}

	@Test
	@DisplayName("TASK-72#1 PHONE 연결: 연락용 번호가 비어 있으면 채우고, 이미 있으면 바꾸지 않는다")
	void linkPhoneFillsOnlyEmptyPhone() {
		User empty = user(1L, "a");
		User filled = user(2L, "b");
		filled.changePhone("+821000000000");
		when(identities.findWithUserByProviderAndSubject(any(), any())).thenReturn(Optional.empty());
		when(users.getReferenceById(1L)).thenReturn(empty);
		when(users.getReferenceById(2L)).thenReturn(filled);

		resolver.link(1L, new OAuth2UserInfo(AuthProvider.PHONE, "+821011112222", null, false, null));
		resolver.link(2L, new OAuth2UserInfo(AuthProvider.PHONE, "+821033334444", null, false, null));

		assertThat(empty.getPhone()).isEqualTo("+821011112222");
		assertThat(filled.getPhone()).isEqualTo("+821000000000");
	}

	// == Coverage ==

}
