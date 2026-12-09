// ---
// title: AdminUserServiceUnitTest
// description: AdminUserService 의 정지·정지 해제·세션 끊기·목록 분기(자기 자신·다른 ADMIN 거절, 없는 사용자, refresh 폐기·감사 기록, 커밋 뒤 세션 삭제 실패 경고, 로그인 수단 묶기, 전화번호 검색어 변환)를 스프링·컨테이너 없이 목 저장소·고정 시계로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-09'
// ---
// [왜] 관리자 사용자 관리의 분기는 전체 기동 통합(AdminUserApiTest·AdminSuspendSessionFailureTest 등)으로만 덮였다. 카드 AC 1:
//   자기 자신·ADMIN 거절, 없는 사용자 404, 정지 뒤 세션 삭제 실패의 200 + warnings, 목록의 로그인 수단 묶기, 검색어 변환 경계.
// [동작] 준비: UserRepository·UserIdentityRepository·RefreshTokenRepository·UserSessions·AdminAudit·PlatformTransactionManager 목, 고정 Clock
//   → 실행: suspend·unsuspend·revokeSessions·list → 단언: ApiException 상태·코드, 사용자 상태, revokeAllOfUser 의 시각, 감사 기록 인자, warnings.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.admin.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 행 잠금(findByIdForUpdate)·검색 Specification 의 SQL 은 보지 않는다 — AdminRepositoryJpaTest·통합 테스트가 본다.
// TASK-72: AdminUserService 분기 단위 테스트(권한·상태·경계값·오류)
package com.example.board.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.http.HttpStatus;
import org.springframework.test.util.ReflectionTestUtils;
import org.mockito.InOrder;
import org.springframework.transaction.PlatformTransactionManager;

import com.example.board.auth.AuthUser;
import com.example.board.auth.UserSessions;
import com.example.board.auth.token.RefreshTokenRepository;
import com.example.board.common.ApiException;
import com.example.board.common.PageResponse;
import com.example.board.user.AuthProvider;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserIdentityRepository;
import com.example.board.user.UserRepository;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#1 AdminUserService 단위. */
class AdminUserServiceUnitTest {

	private static final Instant NOW = Instant.parse("2026-12-08T00:00:00Z");

	private static final AuthUser ADMIN = new AuthUser(1L, Role.ADMIN, UserStatus.ACTIVE);

	private UserRepository users;

	private UserIdentityRepository identities;

	private RefreshTokenRepository refreshTokens;

	private UserSessions sessions;

	private AdminAudit audit;

	private PlatformTransactionManager transactions;

	private AdminUserService service;

	@BeforeEach
	void setUp() {
		users = mock(UserRepository.class);
		identities = mock(UserIdentityRepository.class);
		refreshTokens = mock(RefreshTokenRepository.class);
		sessions = mock(UserSessions.class);
		audit = mock(AdminAudit.class);
		transactions = mock(PlatformTransactionManager.class);
		service = new AdminUserService(users, identities, refreshTokens, sessions, audit,
				transactions, Clock.fixed(NOW, ZoneOffset.UTC));
		when(users.saveAndFlush(any(User.class))).thenAnswer(call -> call.getArgument(0));
	}

	private static User user(long id, Role role) {
		User user = User.create("user" + id);
		ReflectionTestUtils.setField(user, "id", id);
		user.changeRole(role);
		return user;
	}

	private static ApiException apiError(Runnable call) {
		try {
			call.run();
		}
		catch (ApiException ex) {
			return ex;
		}
		throw new AssertionError("ApiException 이 나지 않았다");
	}

	@Test
	@DisplayName("TASK-72#1 정지: 자기 자신은 409 cannot_suspend_self 이고 저장소를 건드리지 않는다")
	void suspendSelf() {
		ApiException ex = apiError(() -> service.suspend(ADMIN, 1L, null));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.CONFLICT);
		assertThat(ex.getError()).isEqualTo(AdminUserService.CANNOT_SUSPEND_SELF);
		verifyNoInteractions(users, refreshTokens, sessions, audit);
	}

	@Test
	@DisplayName("TASK-72#1 정지: 없는 사용자는 404 user_not_found, 다른 ADMIN 은 409 cannot_suspend_admin(토큰·감사·세션 그대로)")
	void suspendMissingOrAdmin() {
		when(users.findByIdForUpdate(9L)).thenReturn(Optional.empty());
		ApiException missing = apiError(() -> service.suspend(ADMIN, 9L, null));
		assertThat(missing.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
		assertThat(missing.getError()).isEqualTo("user_not_found");

		User other = user(2L, Role.ADMIN);
		when(users.findByIdForUpdate(2L)).thenReturn(Optional.of(other));
		assertThat(apiError(() -> service.suspend(ADMIN, 2L, null)).getError())
			.isEqualTo(AdminUserService.CANNOT_SUSPEND_ADMIN);
		assertThat(other.getStatus()).isEqualTo(UserStatus.ACTIVE);
		verifyNoInteractions(refreshTokens, sessions, audit);
	}

	@Test
	@DisplayName("TASK-72#1 정지 성공: SUSPENDED + refresh 전부 폐기(고정 시각) + 감사 USER_SUSPEND(사유) + 트랜잭션 커밋(목 트랜잭션 관리자의 commit) 뒤에 세션 삭제(InOrder), warnings 빈 배열")
	void suspendSuccess() {
		User target = user(5L, Role.USER);
		when(users.findByIdForUpdate(5L)).thenReturn(Optional.of(target));
		when(identities.findProvidersByUserId(5L)).thenReturn(List.of(AuthProvider.LOCAL, AuthProvider.GOOGLE));

		AdminUserService.SuspendResponse response = service.suspend(ADMIN, 5L, "스팸");

		assertThat(target.getStatus()).isEqualTo(UserStatus.SUSPENDED);
		assertThat(response.user().status()).isEqualTo("SUSPENDED");
		assertThat(response.user().providers()).containsExactly(AuthProvider.LOCAL, AuthProvider.GOOGLE);
		assertThat(response.warnings()).isEmpty();
		InOrder order = inOrder(transactions, refreshTokens, audit, sessions);
		order.verify(transactions).getTransaction(any());
		order.verify(refreshTokens).revokeAllOfUser(5L, NOW);
		order.verify(audit).record(1L, AdminAction.Type.USER_SUSPEND, 5L, "스팸");
		order.verify(transactions).commit(any());
		order.verify(sessions).deleteAll(5L);
		verify(sessions).deleteAll(anyLong());
	}

	@Test
	@DisplayName("TASK-72#1 정지 뒤 세션 삭제가 실패하면 정지는 그대로 두고 200 + warnings [session_revoke_failed]")
	void suspendSessionDeleteFails() {
		User target = user(5L, Role.USER);
		when(users.findByIdForUpdate(5L)).thenReturn(Optional.of(target));
		when(sessions.deleteAll(5L)).thenThrow(new DataAccessResourceFailureException("db down"));

		AdminUserService.SuspendResponse response = service.suspend(ADMIN, 5L, null);

		assertThat(response.warnings()).containsExactly(AdminUserService.SESSION_REVOKE_FAILED);
		assertThat(target.getStatus()).isEqualTo(UserStatus.SUSPENDED);
	}

	@Test
	@DisplayName("TASK-72#1 정지 해제: ACTIVE 로 되돌리고 감사 USER_UNSUSPEND, 없는 사용자는 404")
	void unsuspend() {
		User target = user(5L, Role.USER);
		target.suspend();
		when(users.findByIdForUpdate(5L)).thenReturn(Optional.of(target));
		assertThat(service.unsuspend(ADMIN, 5L, "해제").status()).isEqualTo("ACTIVE");
		verify(audit).record(1L, AdminAction.Type.USER_UNSUSPEND, 5L, "해제");

		when(users.findByIdForUpdate(6L)).thenReturn(Optional.empty());
		assertThat(apiError(() -> service.unsuspend(ADMIN, 6L, null)).getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
	}

	@Test
	@DisplayName("TASK-72#1 세션 끊기: 자기 자신 409 cannot_revoke_self, 다른 ADMIN 409 cannot_revoke_admin, 없는 사용자 404")
	void revokeRejections() {
		assertThat(apiError(() -> service.revokeSessions(ADMIN, 1L, null)).getError())
			.isEqualTo(AdminUserService.CANNOT_REVOKE_SELF);
		when(users.findByIdForUpdate(2L)).thenReturn(Optional.of(user(2L, Role.ADMIN)));
		assertThat(apiError(() -> service.revokeSessions(ADMIN, 2L, null)).getError())
			.isEqualTo(AdminUserService.CANNOT_REVOKE_ADMIN);
		when(users.findByIdForUpdate(3L)).thenReturn(Optional.empty());
		assertThat(apiError(() -> service.revokeSessions(ADMIN, 3L, null)).getError()).isEqualTo("user_not_found");
		verify(refreshTokens, never()).revokeAllOfUser(anyLong(), any());
		verifyNoInteractions(sessions);
	}

	@Test
	@DisplayName("TASK-72#1 세션 끊기 성공: 상태는 그대로, refresh 폐기 + 감사 USER_SESSIONS_REVOKE + 세션 삭제, 삭제 실패면 warnings")
	void revokeSessions() {
		User target = user(5L, Role.USER);
		target.suspend();
		when(users.findByIdForUpdate(5L)).thenReturn(Optional.of(target));

		assertThat(service.revokeSessions(ADMIN, 5L, "재시도").warnings()).isEmpty();
		assertThat(target.getStatus()).isEqualTo(UserStatus.SUSPENDED);
		verify(refreshTokens).revokeAllOfUser(5L, NOW);
		verify(audit).record(1L, AdminAction.Type.USER_SESSIONS_REVOKE, 5L, "재시도");

		doThrow(new IllegalStateException("redis")).when(sessions).deleteAll(5L);
		assertThat(service.revokeSessions(ADMIN, 5L, null).warnings())
			.containsExactly(AdminUserService.SESSION_REVOKE_FAILED);
	}

	@Test
	@SuppressWarnings("unchecked")
	@DisplayName("TASK-72#1 목록: id 내림차순 페이지를 읽고 로그인 수단을 페이지 사용자 id 로 한 번에 묶는다(수단 없는 사용자는 빈 목록)")
	void listGroupsProviders() {
		User a = user(10L, Role.USER);
		User b = user(11L, Role.ADMIN);
		Pageable pageable = PageRequest.of(0, 20, Sort.by(Sort.Order.desc("id")));
		Page<User> page = new PageImpl<>(List.of(b, a), pageable, 2);
		when(users.findAll(any(Specification.class), any(Pageable.class))).thenReturn(page);
		when(identities.findProvidersByUserIdIn(any())).thenReturn(List.of(new Object[] { 10L, AuthProvider.KAKAO },
				new Object[] { 10L, AuthProvider.PHONE }));

		PageResponse<AdminUserService.AdminUserResponse> result = service.list("kim", UserStatus.ACTIVE, 0, 20);

		assertThat(result.items()).extracting(AdminUserService.AdminUserResponse::id).containsExactly(11L, 10L);
		assertThat(result.items().get(0).providers()).isEmpty();
		assertThat(result.items().get(1).providers()).containsExactly(AuthProvider.KAKAO, AuthProvider.PHONE);
		assertThat(result.items().get(0).role()).isEqualTo("ADMIN");
		assertThat(result.totalElements()).isEqualTo(2);
		var captor = org.mockito.ArgumentCaptor.forClass(Pageable.class);
		verify(users).findAll(any(Specification.class), captor.capture());
		assertThat(captor.getValue().getSort().getOrderFor("id").isDescending()).isTrue();
	}

	@Test
	@SuppressWarnings("unchecked")
	@DisplayName("TASK-72#1 목록: 빈 페이지면 로그인 수단을 조회하지 않는다")
	void listEmptySkipsIdentities() {
		when(users.findAll(any(Specification.class), any(Pageable.class))).thenReturn(Page.empty());
		assertThat(service.list(null, null, 0, 20).items()).isEmpty();
		verifyNoInteractions(identities);
	}

	@Test
	@DisplayName("TASK-72#1 전화번호 검색어 경계: 숫자 2자리 이상만, 0 으로 시작하고 3자리 이상이면 0 을 뗀 값도")
	void phoneDigits() {
		assertThat(AdminUserService.phoneDigits("010-1234-5678")).containsExactly("01012345678", "1012345678");
		assertThat(AdminUserService.phoneDigits("a1")).isEmpty();
		assertThat(AdminUserService.phoneDigits("12")).containsExactly("12");
		assertThat(AdminUserService.phoneDigits("01")).containsExactly("01");
		assertThat(AdminUserService.phoneDigits("012")).containsExactly("012", "12");
		assertThat(AdminUserService.phoneDigits("kim")).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 LIKE 이스케이프: 역슬래시·%·_ 를 글자 그대로 찾게 바꾼다(역슬래시를 먼저)")
	void escapeLike() {
		assertThat(AdminUserService.escapeLike("50%_a\\b")).isEqualTo("50\\%\\_a\\\\b");
		assertThat(AdminUserService.escapeLike("plain")).isEqualTo("plain");
	}

	// == Coverage ==

}
