// ---
// title: PhoneIdentityServiceTest
// description: PhoneIdentityService 가 검증된 번호를 (PHONE, E.164) 로그인 정보로 넘기고, UNIQUE 경쟁에서 진 로그인은 다시 찾고 연결은 409 로 바꾸는지 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1. 같은 새 번호로 동시에 들어와 UNIQUE(provider, subject) 에 진 쪽 처리(로그인은 재조회, 연결은 409 identity_in_use)는
//   경합을 재현해야 하는 통합 테스트로만 볼 수 있었다. 예외 → 분기 변환을 목으로 고정한다.
// [동작] 준비: IdentityResolver 목(첫 호출은 DataIntegrityViolationException) → 실행: resolveForLogin·link →
//   단언: 두 번째 조회 결과, IdentityInUseException, 넘긴 OAuth2UserInfo(PHONE, 번호, 이메일·이름 없음).
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 실제 UNIQUE 위반은 만들지 않는다(AccountRepositoriesJpaTest 가 제약 이름을, 통합 테스트가 경합을 본다).
// TASK-72: PhoneIdentityService 분기 단위 테스트(경쟁 재조회·연결 충돌)
package com.example.board.auth.phone;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataIntegrityViolationException;

import com.example.board.auth.identity.IdentityInUseException;
import com.example.board.auth.identity.IdentityResolver;
import com.example.board.auth.oauth.OAuth2UserInfo;
import com.example.board.user.AuthProvider;
import com.example.board.user.User;

// == AC/DoD ==
/** TASK-72#1 PhoneIdentityService 단위 테스트. */
class PhoneIdentityServiceTest {

	static final String PHONE = "+821012345678";

	final IdentityResolver resolver = mock(IdentityResolver.class);

	final PhoneIdentityService service = new PhoneIdentityService(resolver);

	@Test
	@DisplayName("TASK-72#1 로그인: (PHONE, 번호) 로 찾고, 이메일·이름은 넘기지 않는다(닉네임에 번호가 드러나지 않게)")
	void resolvePassesPhoneInfo() {
		User user = User.create("user1234");
		when(resolver.resolveForLogin(any())).thenReturn(user);

		assertThat(service.resolveForLogin(PHONE)).isSameAs(user);

		ArgumentCaptor<OAuth2UserInfo> info = ArgumentCaptor.forClass(OAuth2UserInfo.class);
		verify(resolver).resolveForLogin(info.capture());
		assertThat(info.getValue()).isEqualTo(new OAuth2UserInfo(AuthProvider.PHONE, PHONE, null, false, null));
	}

	@Test
	@DisplayName("TASK-72#1 로그인: UNIQUE 경쟁에서 지면 한 번 더 찾아 이긴 쪽 계정으로 로그인한다")
	void resolveRetriesAfterUniqueRace() {
		User winner = User.create("winner");
		when(resolver.resolveForLogin(any())).thenThrow(new DataIntegrityViolationException("uk"))
			.thenReturn(winner);

		assertThat(service.resolveForLogin(PHONE)).isSameAs(winner);
		verify(resolver, times(2)).resolveForLogin(any());
	}

	@Test
	@DisplayName("TASK-72#1 연결: (PHONE, 번호) 를 현재 계정에 붙이고, UNIQUE 경쟁에서 지면 409 identity_in_use")
	void linkMapsUniqueRaceTo409() {
		service.link(1L, PHONE);
		verify(resolver).link(eq(1L), eq(new OAuth2UserInfo(AuthProvider.PHONE, PHONE, null, false, null)));

		doThrow(new DataIntegrityViolationException("uk")).when(resolver).link(eq(2L), any());
		assertThatThrownBy(() -> service.link(2L, PHONE)).isInstanceOf(IdentityInUseException.class);
	}

	// == Coverage ==

}
