// ---
// title: AttachmentCleanupUnitTest
// description: 미확정·고아 첨부 정리 작업(PendingAttachmentCleanup·OrphanAttachmentCleanup)과 실행당 예산(CleanupBudget)의 분기 — 만료 기준 시각, 조건부 삭제 0행 건너뛰기, 배치 반복, 건수·시간 예산 경계, 저장소 꺼짐·삭제 실패 — 를 가짜 저장소·목 저장소·고정 시계로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 정리 작업(스케줄러)의 분기는 MinIO·PostgreSQL 통합 테스트로만 덮였고, 예산·삭제 실패처럼 만들기 어려운 경로는 통합에서 느리다.
//   카드 AC 1(서비스 분기 단위)을 정리 작업에도 적용한다.
// [동작] 준비: AttachmentRepository 목(후보 조회·조건부 삭제 결과를 정한다), FakeUploadStorage, 고정 또는 읽을 때마다 정해진 값을 내는 시계
//   → 실행: cleanUp() → 단언: 지운 수, 조건부 삭제에 넘긴 기준 시각, 객체 삭제 기록, 예산을 다 썼을 때 멈춘 위치.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.attachment.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 스케줄·ShedLock 락(run())과 조건부 DELETE 의 SQL 은 보지 않는다 — SchedulerLockTest·AttachmentRepositoryJpaTest·통합 테스트가 본다.
// TASK-72: 첨부 정리 작업·예산 분기 단위 테스트
package com.example.board.attachment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.ArrayDeque;
import java.util.Arrays;
import java.util.Deque;
import java.util.List;
import java.util.stream.LongStream;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Limit;
import org.springframework.test.util.ReflectionTestUtils;

// == AC/DoD ==
/** TASK-72#1 첨부 정리 작업 단위. */
class AttachmentCleanupUnitTest {

	private static final Instant NOW = Instant.parse("2026-12-08T00:00:00Z");

	private final Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);

	private AttachmentRepository attachments;

	private FakeUploadStorage storage;

	@BeforeEach
	void setUp() {
		attachments = mock(AttachmentRepository.class);
		storage = new FakeUploadStorage();
	}

	private static Attachment row(long id) {
		Attachment attachment = Attachment.pending(7L, "uploads/7/" + id + ".png", "image/png", 1, NOW.minusSeconds(id));
		ReflectionTestUtils.setField(attachment, "id", id);
		return attachment;
	}

	private static List<Attachment> rows(long from, long to) {
		return LongStream.rangeClosed(from, to).mapToObj(AttachmentCleanupUnitTest::row).toList();
	}

	private static UploadProperties budget(int maxItems, Duration maxDuration) {
		return CleanupBudgets.withBudget(FakeUploadStorage.properties(), maxItems, maxDuration);
	}

	/** 읽을 때마다 다음 값을 내고, 마지막 값에서 멈추는 시계. */
	private static Clock sequence(Instant... instants) {
		Deque<Instant> queue = new ArrayDeque<>(Arrays.asList(instants));
		return new Clock() {

			@Override
			public Instant instant() {
				return queue.size() > 1 ? queue.poll() : queue.peek();
			}

			@Override
			public ZoneId getZone() {
				return ZoneOffset.UTC;
			}

			@Override
			public Clock withZone(ZoneId zone) {
				return this;
			}

		};
	}

	// ---- PendingAttachmentCleanup ----

	@Test
	@DisplayName("TASK-72#1 미확정 정리: 기준 시각은 지금 - pending-ttl, 조건부 삭제가 1 인 행만 세고 그 객체만 지운다(0 = 그사이 확정)")
	void pendingDeletesOnlyStillExpired() {
		Instant cutoff = NOW.minus(Duration.ofHours(24));
		when(attachments.findPendingCreatedBefore(cutoff, Limit.of(PendingAttachmentCleanup.BATCH))).thenReturn(rows(1, 3));
		when(attachments.deleteExpiredPending(1L, cutoff)).thenReturn(1);
		when(attachments.deleteExpiredPending(2L, cutoff)).thenReturn(0);
		when(attachments.deleteExpiredPending(3L, cutoff)).thenReturn(1);

		int removed = new PendingAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp();

		assertThat(removed).isEqualTo(2);
		assertThat(storage.calls).containsExactly("DELETE:uploads/7/1.png", "DELETE:uploads/7/3.png");
	}

	@Test
	@DisplayName("TASK-72#1 미확정 정리: 후보가 없으면 0 이고 저장소를 부르지 않는다")
	void pendingNothingToDo() {
		when(attachments.findPendingCreatedBefore(any(), any())).thenReturn(List.of());
		assertThat(new PendingAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp())
			.isZero();
		assertThat(storage.calls).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 미확정 정리: 업로드가 꺼져 있어도 만료 행은 지우고(객체는 S3 lifecycle 몫) 객체 삭제는 부르지 않는다")
	void pendingWithStorageDisabled() {
		storage.disabled();
		when(attachments.findPendingCreatedBefore(any(), any())).thenReturn(rows(1, 1));
		when(attachments.deleteExpiredPending(eq(1L), any())).thenReturn(1);
		assertThat(new PendingAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp())
			.isEqualTo(1);
		assertThat(storage.calls).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#1 미확정 정리: 객체 삭제가 실패해도 행 삭제는 센 채로 다음 행을 계속 정리한다")
	void pendingContinuesAfterObjectDeleteFailure() {
		storage.failOn(FakeUploadStorage.Op.DELETE);
		when(attachments.findPendingCreatedBefore(any(), any())).thenReturn(rows(1, 2));
		when(attachments.deleteExpiredPending(anyLong(), any())).thenReturn(1);
		assertThat(new PendingAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp())
			.isEqualTo(2);
		assertThat(storage.calls).hasSize(2);
	}

	@Test
	@DisplayName("TASK-72#1 미확정 정리: 배치가 가득 차면(500건) 다시 읽고, 덜 찬 배치에서 멈춘다")
	void pendingReadsNextBatchWhenFull() {
		when(attachments.findPendingCreatedBefore(any(), any())).thenReturn(rows(1, PendingAttachmentCleanup.BATCH),
				rows(1001, 1001));
		when(attachments.deleteExpiredPending(anyLong(), any())).thenReturn(1);
		assertThat(new PendingAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp())
			.isEqualTo(PendingAttachmentCleanup.BATCH + 1);
		verify(attachments, times(2)).findPendingCreatedBefore(any(), any());
	}

	@Test
	@DisplayName("TASK-72#1 미확정 정리 건수 예산 경계: 최대 2건이면 세 번째 후보는 손대지 않고 멈춘다")
	void pendingStopsAtItemBudget() {
		when(attachments.findPendingCreatedBefore(any(), any())).thenReturn(rows(1, 3));
		when(attachments.deleteExpiredPending(anyLong(), any())).thenReturn(1);
		int removed = new PendingAttachmentCleanup(attachments, storage, budget(2, Duration.ofMinutes(10)), clock)
			.cleanUp();
		assertThat(removed).isEqualTo(2);
		verify(attachments, never()).deleteExpiredPending(eq(3L), any());
	}

	@Test
	@DisplayName("TASK-72#1 미확정 정리 시간 예산 경계: 시계가 시작 + 최대 시간에 닿으면(같은 시각 포함) 더 지우지 않는다")
	void pendingStopsAtTimeBudget() {
		Clock reachesDeadline = sequence(NOW, NOW, NOW.plus(Duration.ofMinutes(10)));
		when(attachments.findPendingCreatedBefore(any(), any())).thenReturn(rows(1, 3));
		when(attachments.deleteExpiredPending(anyLong(), any())).thenReturn(1);
		assertThat(new PendingAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), reachesDeadline)
			.cleanUp()).isEqualTo(1);
	}

	// ---- OrphanAttachmentCleanup ----

	@Test
	@DisplayName("TASK-72#1 고아 정리: 업로드가 꺼져 있으면 아무것도 하지 않는다(행만 지우면 객체가 영구 고아)")
	void orphanSkipsWhenStorageDisabled() {
		storage.disabled();
		assertThat(new OrphanAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp())
			.isZero();
		verifyNoInteractions(attachments);
	}

	@Test
	@DisplayName("TASK-72#1 고아 정리: 기준 시각은 지금 - 유예 기간, 연결 해제 첨부 다음 삭제 글 첨부 순서로 비우고 조건부 삭제 0(다시 붙임)은 건너뛴다")
	void orphanDrainsBothSources() {
		Instant cutoff = NOW.minus(Duration.ofDays(7));
		when(attachments.findUnlinkedBefore(cutoff, OrphanAttachmentCleanup.BATCH)).thenReturn(rows(1, 2));
		when(attachments.findOfPostsDeletedBefore(cutoff, OrphanAttachmentCleanup.BATCH)).thenReturn(rows(3, 3));
		when(attachments.deleteIfOrphanedBefore(1L, cutoff)).thenReturn(1);
		when(attachments.deleteIfOrphanedBefore(2L, cutoff)).thenReturn(0);
		when(attachments.deleteIfOrphanedBefore(3L, cutoff)).thenReturn(1);

		int removed = new OrphanAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp();

		assertThat(removed).isEqualTo(2);
		assertThat(storage.calls).containsExactly("DELETE:uploads/7/1.png", "DELETE:uploads/7/3.png");
	}

	@Test
	@DisplayName("TASK-72#1 고아 정리: 객체 삭제가 실패하면 이번 실행을 통째로 멈춘다(다음 후보·다음 원천 모두)")
	void orphanStopsOnStorageFailure() {
		storage.failOn(FakeUploadStorage.Op.DELETE);
		when(attachments.findUnlinkedBefore(any(), anyInt())).thenReturn(rows(1, 2));
		when(attachments.deleteIfOrphanedBefore(anyLong(), any())).thenReturn(1);

		int removed = new OrphanAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp();

		assertThat(removed).isEqualTo(1);
		verify(attachments, never()).deleteIfOrphanedBefore(eq(2L), any());
		verify(attachments, never()).findOfPostsDeletedBefore(any(), anyInt());
	}

	@Test
	@DisplayName("TASK-72#1 고아 정리 건수 예산: 다 쓰면 남은 후보와 다음 원천을 건너뛴다")
	void orphanStopsAtBudget() {
		when(attachments.findUnlinkedBefore(any(), anyInt())).thenReturn(rows(1, 3));
		when(attachments.deleteIfOrphanedBefore(anyLong(), any())).thenReturn(1);

		int removed = new OrphanAttachmentCleanup(attachments, storage, budget(2, Duration.ofMinutes(10)), clock)
			.cleanUp();

		assertThat(removed).isEqualTo(2);
		verify(attachments, never()).findOfPostsDeletedBefore(any(), anyInt());
	}

	@Test
	@DisplayName("TASK-72#1 고아 정리: 배치가 가득 차면 같은 원천을 다시 읽는다")
	void orphanReadsNextBatchWhenFull() {
		when(attachments.findUnlinkedBefore(any(), anyInt())).thenReturn(rows(1, OrphanAttachmentCleanup.BATCH),
				List.of());
		when(attachments.findOfPostsDeletedBefore(any(), anyInt())).thenReturn(List.of());
		when(attachments.deleteIfOrphanedBefore(anyLong(), any())).thenReturn(1);
		assertThat(new OrphanAttachmentCleanup(attachments, storage, FakeUploadStorage.properties(), clock).cleanUp())
			.isEqualTo(OrphanAttachmentCleanup.BATCH);
		verify(attachments, times(2)).findUnlinkedBefore(any(), anyInt());
	}

	// ---- CleanupBudget ----

	@Test
	@DisplayName("TASK-72#1 CleanupBudget: 건수를 다 쓰면 false 이고 그 뒤로도 계속 false(exhausted)")
	void budgetCountsItems() {
		CleanupBudget budget = new CleanupBudget(clock, NOW, budget(1, Duration.ofMinutes(1)));
		assertThat(budget.exhausted()).isFalse();
		assertThat(budget.tryUse()).isTrue();
		assertThat(budget.tryUse()).isFalse();
		assertThat(budget.exhausted()).isTrue();
		assertThat(budget.tryUse()).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 CleanupBudget 시간 경계: 마감 1ns 전은 쓸 수 있고, 마감 시각에는 못 쓴다")
	void budgetDeadline() {
		Instant deadline = NOW.plus(Duration.ofMinutes(1));
		CleanupBudget budget = new CleanupBudget(sequence(deadline.minusNanos(1), deadline), NOW,
				budget(100, Duration.ofMinutes(1)));
		assertThat(budget.tryUse()).isTrue();
		assertThat(budget.tryUse()).isFalse();
		assertThat(budget.exhausted()).isTrue();
	}

	// == Coverage ==

}
