// ---
// title: AttachmentServiceUnitTest
// description: AttachmentService 의 presign·confirm·글 연결 교체 분기(허용 타입·크기 경계, 저장소 꺼짐·실패, 미확정 한도, 본인 확인, 만료 경계, 크기·타입 불일치, 확정 경쟁, 연결 오류 위치)를 스프링·컨테이너 없이 가짜 저장소·목 저장소·고정 시계로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 첨부 서비스의 분기는 지금까지 MinIO·PostgreSQL 전체 기동 통합 테스트로만 덮였다. 카드 AC 1(서비스 분기 단위)을 지킨다:
//   presign 의 타입·크기 경계(5MB)와 미확정 한도, confirm 의 본인·만료 경계·불일치·확정 경쟁, replaceLinks 의 오류 코드와 fields 위치.
// [동작] 준비: AttachmentRepository·RateLimiter·PlatformTransactionManager 는 Mockito 목, 저장소는 FakeUploadStorage, 시계는 고정 Clock
//   → 실행: 서비스 메서드 호출 → 단언: ApiException 의 상태·코드·fields, 가짜 저장소 호출 기록, 저장소 목 호출(저장·확정·잠금·flush).
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.attachment.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 트랜잭션은 목 매니저라 실제 롤백·행 잠금·조건부 UPDATE 의 SQL 은 보지 않는다(그것은 AttachmentRepositoryJpaTest·통합 테스트).
//   레이트리밋 계산은 RateLimiter 목이 대신한다.
// TASK-72: AttachmentService 분기 단위 테스트(권한·상태·경계값·오류)
package com.example.board.attachment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicLong;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpStatus;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.PlatformTransactionManager;

import com.example.board.attachment.AttachmentResponses.AttachmentView;
import com.example.board.attachment.AttachmentResponses.Presigned;
import com.example.board.auth.AuthUser;
import com.example.board.common.ApiException;
import com.example.board.common.RateLimitProperties;
import com.example.board.common.RateLimitedException;
import com.example.board.common.RateLimiter;
import com.example.board.user.Role;
import com.example.board.user.UserStatus;

// == AC/DoD ==
/** TASK-72#1 AttachmentService 단위. */
class AttachmentServiceUnitTest {

	private static final Instant NOW = Instant.parse("2026-12-08T00:00:00Z");

	private static final AuthUser OWNER = new AuthUser(7L, Role.USER, UserStatus.ACTIVE);

	private static final AuthUser OTHER = new AuthUser(8L, Role.USER, UserStatus.ACTIVE);

	private static final AuthUser ADMIN = new AuthUser(1L, Role.ADMIN, UserStatus.ACTIVE);

	private final Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);

	private final UploadProperties properties = FakeUploadStorage.properties();

	private final RateLimitProperties rateLimits = new RateLimitProperties(null, null, null, null, null, null, null,
			null, 3);

	private AttachmentRepository attachments;

	private RateLimiter rateLimiter;

	private PlatformTransactionManager tm;

	private FakeUploadStorage storage;

	private final AtomicLong ids = new AtomicLong(100);

	@BeforeEach
	void setUp() {
		attachments = mock(AttachmentRepository.class);
		rateLimiter = mock(RateLimiter.class);
		tm = mock(PlatformTransactionManager.class);
		storage = new FakeUploadStorage();
		when(attachments.saveAndFlush(any(Attachment.class))).thenAnswer(call -> {
			Attachment saved = call.getArgument(0);
			ReflectionTestUtils.setField(saved, "id", ids.incrementAndGet());
			return saved;
		});
	}

	private AttachmentService service() {
		return new AttachmentService(attachments, storage, properties, clock, rateLimiter, rateLimits, tm);
	}

	private static Attachment pending(long id, Long owner, String key, long size, String type, Instant createdAt) {
		Attachment attachment = Attachment.pending(owner, key, type, size, createdAt);
		ReflectionTestUtils.setField(attachment, "id", id);
		return attachment;
	}

	private static Attachment confirmed(long id, Long owner, Long postId) {
		Attachment attachment = pending(id, owner, "uploads/" + owner + "/a" + id + ".png", 10, "image/png",
				NOW.minusSeconds(60));
		attachment.confirm(NOW.minusSeconds(30));
		if (postId != null) {
			attachment.attachTo(postId);
		}
		return attachment;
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

	// ---- presign ----

	@ParameterizedTest(name = "TASK-72#1 presign 은 허용 목록 밖 타입 [{0}] 을 400 attachment_type_not_allowed 로 거절하고 저장소를 부르지 않는다")
	@ValueSource(strings = { "image/svg+xml", "text/plain", "image/png; charset=utf-8", "" })
	void presignRejectsType(String type) {
		ApiException ex = apiError(() -> service().presign(OWNER, new AttachmentRequests.Presign(type, 10L, null)));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.BAD_REQUEST);
		assertThat(ex.getError()).isEqualTo(AttachmentService.TYPE_NOT_ALLOWED);
		assertThat(storage.calls).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 presign 크기 경계: 정확히 5MB 는 받고 5MB+1 바이트는 400 attachment_too_large")
	void presignSizeBoundary() {
		Presigned ok = service().presign(OWNER, new AttachmentRequests.Presign("image/png", ImageTypes.MAX_SIZE, null));
		assertThat(ok.attachmentId()).isNotNull();
		ApiException ex = apiError(() -> service().presign(OWNER,
				new AttachmentRequests.Presign("image/png", ImageTypes.MAX_SIZE + 1, null)));
		assertThat(ex.getError()).isEqualTo(AttachmentService.TOO_LARGE);
	}

	@Test
	@DisplayName("TASK-72#1 presign 은 타입을 정규화(공백·대소문자)하고 키를 uploads/{사용자}/{uuid}.{확장자} 로 정해 PENDING 행을 고정 시계 시각으로 남긴다")
	void presignSuccess() {
		Presigned presigned = service().presign(OWNER, new AttachmentRequests.Presign("  IMAGE/JPEG ", 1234L, "cat.gif"));

		assertThat(presigned.key()).matches("uploads/7/[0-9a-f-]{36}\\.jpg");
		assertThat(presigned.method()).isEqualTo("PUT");
		assertThat(presigned.uploadUrl()).startsWith("https://storage.test/" + presigned.key());
		assertThat(presigned.headers()).containsEntry("Content-Type", "image/jpeg");
		assertThat(presigned.expiresAt()).isEqualTo(FakeUploadStorage.URL_EXPIRES_AT);
		assertThat(storage.calls).containsExactly("PRESIGN:" + presigned.key());
		var saved = org.mockito.ArgumentCaptor.forClass(Attachment.class);
		verify(attachments).saveAndFlush(saved.capture());
		assertThat(saved.getValue().getContentType()).isEqualTo("image/jpeg");
		assertThat(saved.getValue().getCreatedAt()).isEqualTo(NOW);
		assertThat(saved.getValue().getStatus()).isEqualTo(AttachmentStatus.PENDING);
		assertThat(saved.getValue().getOwnerId()).isEqualTo(7L);
		verify(rateLimiter).hit(any(RateLimiter.Rule.class));
	}

	@Test
	@DisplayName("TASK-72#1 업로드가 꺼져 있으면 presign 은 503 uploads_unavailable 이고 행·한도를 쓰지 않는다")
	void presignStorageDisabled() {
		storage.disabled();
		ApiException ex = apiError(() -> service().presign(OWNER, new AttachmentRequests.Presign("image/png", 1L, null)));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.SERVICE_UNAVAILABLE);
		assertThat(ex.getError()).isEqualTo(DisabledUploadStorage.UNAVAILABLE);
		verify(attachments, never()).saveAndFlush(any());
		verify(rateLimiter, never()).hit(any(RateLimiter.Rule.class));
	}

	@Test
	@DisplayName("TASK-72#1 presign 서명이 실패하면 503 storage_unavailable 이고 트랜잭션을 열지 않는다(서명은 트랜잭션 밖)")
	void presignSigningFailsBeforeTransaction() {
		storage.failOn(FakeUploadStorage.Op.PRESIGN);
		ApiException ex = apiError(() -> service().presign(OWNER, new AttachmentRequests.Presign("image/png", 1L, null)));
		assertThat(ex.getError()).isEqualTo(StorageUnavailableException.CODE);
		verify(tm, never()).getTransaction(any());
		verify(attachments, never()).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 미확정 한도 경계: 한도-1 개면 발급하고, 한도에 이르면 409 too_many_pending_attachments 로 롤백한다")
	void presignPendingLimit() {
		when(attachments.countByOwnerIdAndStatus(7L, AttachmentStatus.PENDING)).thenReturn(2L);
		assertThat(service().presign(OWNER, new AttachmentRequests.Presign("image/gif", 1L, null)).attachmentId())
			.isNotNull();

		when(attachments.countByOwnerIdAndStatus(7L, AttachmentStatus.PENDING)).thenReturn(3L);
		ApiException ex = apiError(() -> service().presign(OWNER, new AttachmentRequests.Presign("image/gif", 1L, null)));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.CONFLICT);
		assertThat(ex.getError()).isEqualTo(AttachmentService.TOO_MANY_PENDING);
		verify(tm).rollback(any());
		verify(attachments).saveAndFlush(any());
	}

	@Test
	@DisplayName("TASK-72#1 시간당 presign 한도를 넘으면 429 rate_limited 가 그대로 나가고 행을 저장하지 않는다")
	void presignRateLimited() {
		doThrow(new RateLimitedException(30, "많다")).when(rateLimiter).hit(any(RateLimiter.Rule.class));
		ApiException ex = apiError(() -> service().presign(OWNER, new AttachmentRequests.Presign("image/webp", 1L, null)));
		assertThat(ex).isInstanceOf(RateLimitedException.class);
		verify(attachments, never()).saveAndFlush(any());
	}

	// ---- confirm ----

	@Test
	@DisplayName("TASK-72#1 confirm: 없는 첨부는 404 attachment_not_found")
	void confirmNotFound() {
		when(attachments.findById(1L)).thenReturn(Optional.empty());
		ApiException ex = apiError(() -> service().confirm(1L, OWNER));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
		assertThat(ex.getError()).isEqualTo(AttachmentService.NOT_FOUND);
	}

	@Test
	@DisplayName("TASK-72#1 confirm: 남의 첨부는 다른 사용자도 ADMIN 도 403 attachment_forbidden 이고 저장소를 부르지 않는다")
	void confirmForbidden() {
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5))));
		assertThat(apiError(() -> service().confirm(1L, OTHER)).getError()).isEqualTo(AttachmentService.FORBIDDEN);
		assertThat(apiError(() -> service().confirm(1L, ADMIN)).getStatus()).isEqualTo(HttpStatus.FORBIDDEN);
		assertThat(storage.calls).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 confirm 은 멱등: 이미 확정된 첨부는 저장소를 부르지 않고 그대로 돌려준다")
	void confirmIdempotent() {
		when(attachments.findById(5L)).thenReturn(Optional.of(confirmed(5L, 7L, null)));
		AttachmentView view = service().confirm(5L, OWNER);
		assertThat(view.status()).isEqualTo("CONFIRMED");
		assertThat(view.url()).isEqualTo("/uploads/7/a5.png");
		assertThat(storage.calls).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 confirm 만료 경계: 만든 지 정확히 pending-ttl 이면 410 attachment_expired, 1ns 덜 지났으면 확정을 진행한다")
	void confirmExpiryBoundary() {
		Instant cutoff = NOW.minus(properties.pendingTtl());
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", 10, "image/png", cutoff)));
		ApiException ex = apiError(() -> service().confirm(1L, OWNER));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.GONE);
		assertThat(ex.getError()).isEqualTo(AttachmentService.EXPIRED);
		assertThat(storage.calls).isEmpty();

		Attachment fresh = pending(2L, 7L, "uploads/7/b.png", 10, "image/png", cutoff.plusNanos(1));
		when(attachments.findById(2L)).thenReturn(Optional.of(fresh));
		assertThat(apiError(() -> service().confirm(2L, OWNER)).getError()).isEqualTo(AttachmentService.NOT_UPLOADED);
	}

	@Test
	@DisplayName("TASK-72#1 confirm: 업로드가 꺼져 있으면 503 uploads_unavailable")
	void confirmStorageDisabled() {
		storage.disabled();
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5))));
		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(DisabledUploadStorage.UNAVAILABLE);
	}

	@Test
	@DisplayName("TASK-72#1 confirm: 객체가 없으면 400 attachment_not_uploaded 이고 행은 PENDING 그대로(확정 UPDATE 없음)")
	void confirmNotUploaded() {
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5))));
		ApiException ex = apiError(() -> service().confirm(1L, OWNER));
		assertThat(ex.getError()).isEqualTo(AttachmentService.NOT_UPLOADED);
		verify(attachments, never()).markConfirmed(anyLong(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 confirm: HeadObject 가 실패하면 503 storage_unavailable 이고 객체를 지우지 않는다")
	void confirmHeadFails() {
		storage.failOn(FakeUploadStorage.Op.HEAD);
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5))));
		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(StorageUnavailableException.CODE);
		assertThat(storage.calls).containsExactly("HEAD:uploads/7/a.png");
	}

	@Test
	@DisplayName("TASK-72#1 confirm 불일치: 크기·타입이 발급 때와 다르면 객체를 지우고 400 attachment_mismatch(삭제 실패도 같은 400)")
	void confirmMismatch() {
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5))));
		storage.put("uploads/7/a.png", 11, "image/png");
		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(AttachmentService.MISMATCH);
		assertThat(storage.calls).containsExactly("HEAD:uploads/7/a.png", "DELETE:uploads/7/a.png");
		assertThat(storage.objects).isEmpty();

		storage.put("uploads/7/a.png", 10, "image/gif");
		storage.failOn(FakeUploadStorage.Op.DELETE);
		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(AttachmentService.MISMATCH);
		verify(attachments, never()).markConfirmed(anyLong(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 confirm 불일치 경계: 크기가 같아도 5MB 를 넘는 객체는 400 attachment_mismatch")
	void confirmOversizeObject() {
		long big = ImageTypes.MAX_SIZE + 1;
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", big, "image/png", NOW.minusSeconds(5))));
		storage.put("uploads/7/a.png", big, "image/png");
		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(AttachmentService.MISMATCH);
	}

	@Test
	@DisplayName("TASK-72#1 confirm 성공: 저장된 타입의 대소문자는 무시하고, pending 태그를 지운 뒤 고정 시각·만료 기준으로 조건부 확정한다")
	void confirmSuccess() {
		Attachment row = pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5));
		Attachment after = pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5));
		after.confirm(NOW);
		when(attachments.findById(1L)).thenReturn(Optional.of(row), Optional.of(after));
		when(attachments.markConfirmed(1L, NOW, NOW.minus(properties.pendingTtl()))).thenReturn(1);
		storage.put("uploads/7/a.png", 10, " IMAGE/PNG");

		AttachmentView view = service().confirm(1L, OWNER);

		assertThat(view.status()).isEqualTo("CONFIRMED");
		assertThat(storage.calls).containsExactly("HEAD:uploads/7/a.png", "CLEAR_TAG:uploads/7/a.png");
	}

	@Test
	@DisplayName("TASK-72#1 confirm: 태그 제거가 실패하면 503 storage_unavailable 이고 확정하지 않는다")
	void confirmClearTagFails() {
		when(attachments.findById(1L))
			.thenReturn(Optional.of(pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5))));
		storage.put("uploads/7/a.png", 10, "image/png");
		storage.failOn(FakeUploadStorage.Op.CLEAR_TAG);
		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(StorageUnavailableException.CODE);
		verify(attachments, never()).markConfirmed(anyLong(), any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 confirm 경쟁: 확정 UPDATE 가 0행이어도 동시 confirm 이 먼저 확정했으면 200 이고 객체를 지우지 않는다")
	void confirmRaceLostToConfirm() {
		Attachment row = pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5));
		when(attachments.findById(1L)).thenReturn(Optional.of(row), Optional.of(confirmed(1L, 7L, null)));
		when(attachments.markConfirmed(eq(1L), any(), any())).thenReturn(0);
		storage.put("uploads/7/a.png", 10, "image/png");

		assertThat(service().confirm(1L, OWNER).status()).isEqualTo("CONFIRMED");
		assertThat(storage.calls).doesNotContain("DELETE:uploads/7/a.png");
	}

	@Test
	@DisplayName("TASK-72#1 confirm 경쟁: 확정 UPDATE 가 0행이고 행이 사라졌으면(정리 작업) 태그 없는 객체를 지우고 410 attachment_expired")
	void confirmRaceLostToCleanup() {
		Attachment row = pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5));
		when(attachments.findById(1L)).thenReturn(Optional.of(row), Optional.empty());
		when(attachments.markConfirmed(eq(1L), any(), any())).thenReturn(0);
		storage.put("uploads/7/a.png", 10, "image/png");

		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(AttachmentService.EXPIRED);
		assertThat(storage.calls).last().isEqualTo("DELETE:uploads/7/a.png");
	}

	@Test
	@DisplayName("TASK-72#1 confirm: 확정 직후 행이 사라졌으면 404 attachment_not_found")
	void confirmRowVanishedAfterUpdate() {
		Attachment row = pending(1L, 7L, "uploads/7/a.png", 10, "image/png", NOW.minusSeconds(5));
		when(attachments.findById(1L)).thenReturn(Optional.of(row), Optional.empty());
		when(attachments.markConfirmed(eq(1L), any(), any())).thenReturn(1);
		storage.put("uploads/7/a.png", 10, "image/png");
		assertThat(apiError(() -> service().confirm(1L, OWNER)).getError()).isEqualTo(AttachmentService.NOT_FOUND);
	}

	// ---- replaceLinks ----

	@Test
	@DisplayName("TASK-72#1 replaceLinks: 빈 목록이면 잠금 조회 없이 지금 붙은 첨부를 모두 떼고 그 시각(고정 시계)을 남긴다")
	void replaceWithEmptyDetachesAll() {
		Attachment linked = confirmed(3L, 7L, 50L);
		when(attachments.findByPostIdOrderByIdAsc(50L)).thenReturn(List.of(linked));

		service().replaceLinks(50L, 7L, OWNER, List.of());

		verify(attachments, never()).findAllForUpdate(any());
		assertThat(linked.getPostId()).isNull();
		assertThat(linked.getDetachedAt()).isEqualTo(NOW);
		verify(attachments).flush();
	}

	@Test
	@DisplayName("TASK-72#1 replaceLinks: 새로 붙이고, 이미 이 글에 붙은 것은 남의 첨부여도(ADMIN 편집) 그대로, 빠진 것은 뗀다")
	void replaceLinksSuccess() {
		Attachment kept = confirmed(1L, 9L, 50L);
		Attachment added = confirmed(2L, 7L, null);
		Attachment dropped = confirmed(3L, 7L, 50L);
		when(attachments.findAllForUpdate(any())).thenReturn(List.of(kept, added));
		when(attachments.findByPostIdOrderByIdAsc(50L)).thenReturn(List.of(kept, dropped));

		service().replaceLinks(50L, 7L, OWNER, List.of(1L, 2L, 2L));

		assertThat(kept.getPostId()).isEqualTo(50L);
		assertThat(added.getPostId()).isEqualTo(50L);
		assertThat(added.getDetachedAt()).isNull();
		assertThat(dropped.getPostId()).isNull();
		assertThat(dropped.getDetachedAt()).isEqualTo(NOW);
	}

	@Test
	@DisplayName("TASK-72#1 replaceLinks: 없는 id 는 400 unknown_attachment, fields 키는 요청 배열에서 처음 나온 위치, 메시지 끝에 id")
	void replaceUnknown() {
		when(attachments.findAllForUpdate(any())).thenReturn(List.of(confirmed(1L, 7L, null)));
		ApiException ex = apiError(() -> service().replaceLinks(50L, 7L, OWNER, List.of(1L, 99L, 99L)));
		assertThat(ex.getStatus()).isEqualTo(HttpStatus.BAD_REQUEST);
		assertThat(ex.getError()).isEqualTo(AttachmentService.UNKNOWN);
		assertThat(ex.getFields()).isEqualTo(Map.of("attachmentIds[1]", "없는 첨부입니다"));
		assertThat(ex.getMessage()).endsWith(": 99");
	}

	@Test
	@DisplayName("TASK-72#1 replaceLinks 권한: 편집자가 올린 게 아니거나 글 작성자의 것이 아니면 403 attachment_forbidden(메시지에 id 없음)")
	void replaceForbidden() {
		when(attachments.findAllForUpdate(any())).thenReturn(List.of(confirmed(2L, 8L, null)));
		ApiException byEditor = apiError(() -> service().replaceLinks(50L, 7L, OWNER, List.of(2L)));
		assertThat(byEditor.getStatus()).isEqualTo(HttpStatus.FORBIDDEN);
		assertThat(byEditor.getError()).isEqualTo(AttachmentService.FORBIDDEN);
		assertThat(byEditor.getFields()).containsOnlyKeys("attachmentIds[0]");
		assertThat(byEditor.getMessage()).doesNotContain("2");

		// ADMIN 이 자기 첨부를 남의 글(작성자 7)에 붙이려 해도 403
		when(attachments.findAllForUpdate(any())).thenReturn(List.of(confirmed(4L, 1L, null)));
		assertThat(apiError(() -> service().replaceLinks(50L, 7L, ADMIN, List.of(4L))).getError())
			.isEqualTo(AttachmentService.FORBIDDEN);
	}

	@Test
	@DisplayName("TASK-72#1 replaceLinks 상태: 확정 전 첨부는 400 attachment_not_confirmed, 다른 글에 붙은 첨부는 400 attachment_in_use")
	void replaceStateErrors() {
		Attachment notConfirmed = pending(2L, 7L, "uploads/7/p.png", 1, "image/png", NOW);
		when(attachments.findAllForUpdate(any())).thenReturn(List.of(notConfirmed));
		ApiException pendingError = apiError(() -> service().replaceLinks(50L, 7L, OWNER, List.of(2L)));
		assertThat(pendingError.getError()).isEqualTo(AttachmentService.NOT_CONFIRMED);
		assertThat(pendingError.getMessage()).endsWith(": 2");

		when(attachments.findAllForUpdate(any())).thenReturn(List.of(confirmed(3L, 7L, 60L)));
		ApiException inUse = apiError(() -> service().replaceLinks(50L, 7L, OWNER, List.of(3L)));
		assertThat(inUse.getError()).isEqualTo(AttachmentService.IN_USE);
		assertThat(inUse.getFields()).containsEntry("attachmentIds[0]", "다른 글에 붙은 첨부입니다");
		verify(attachments, never()).flush();
	}

	@Test
	@DisplayName("TASK-72#1 forPost: 글의 첨부를 올린 순서대로 공개 URL(키의 uploads/ 뒤)과 함께 돌려준다")
	void forPost() {
		when(attachments.findByPostIdOrderByIdAsc(50L)).thenReturn(List.of(confirmed(1L, 7L, 50L), confirmed(2L, 7L, 50L)));
		assertThat(service().forPost(50L)).extracting(AttachmentView::url)
			.containsExactly("/uploads/7/a1.png", "/uploads/7/a2.png");
	}

	@Test
	@DisplayName("TASK-72#1 Attachment.attachTo 는 확정 전 첨부를 거부한다(서비스 검사 뒤 마지막 방어선)")
	void attachToRequiresConfirmed() {
		Attachment row = pending(1L, 7L, "k", 1, "image/png", NOW);
		assertThatThrownBy(() -> row.attachTo(5L)).isInstanceOf(IllegalStateException.class);
		row.confirm(NOW);
		Instant firstConfirm = row.getConfirmedAt();
		row.confirm(NOW.plusSeconds(1));
		assertThat(row.getConfirmedAt()).isEqualTo(firstConfirm);
	}

	// == Coverage ==

}
