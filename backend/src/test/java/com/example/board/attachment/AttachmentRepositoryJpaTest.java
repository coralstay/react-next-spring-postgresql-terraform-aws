// ---
// title: AttachmentRepositoryJpaTest
// description: AttachmentRepository 의 쿼리 — 상태별 개수, 글 첨부 순서, id 순 잠금 조회, 조건부 확정(만료 경계·멱등), 만료 PENDING 조회·조건부 삭제, 연결 해제·삭제 글 첨부 조회(정리 시작 시각 조건)·조건부 삭제, 표 제약(타입·크기·키 유일) — 를 @DataJpaTest + Testcontainers PostgreSQL 로 확인
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 첨부 정리·확정의 정확성은 저장소 쿼리의 조건(경계 시각·상태·정리 시작 시각)에 달려 있는데, 지금까지는 전체 기동 통합 테스트로만
//   지났다. 카드 AC 3(저장소 쿼리 — 검색·정렬·잠금 쿼리 — 를 JPA 슬라이스로).
// [동작] 준비: @DataJpaTest(JPA·Flyway·JdbcTemplate 만) + 이 클래스의 PostgreSQL 컨테이너(@ServiceConnection) + 고정 Clock 빈(엔티티 리스너용),
//   행은 엔티티로 넣고 시각은 고정 기준 T 에서 잰다. 정리 시작 시각(attachment_cleanup_start)은 테스트마다 JdbcTemplate 으로 정한다
//   → 실행: 저장소 메서드 → 단언: 돌려준 행·순서·영향 행 수, 다시 읽은 상태. 테스트마다 트랜잭션은 롤백된다.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=integration --tests "com.example.board.attachment.AttachmentRepositoryJpaTest"'.
//   층: 컨테이너를 쓰므로 층 지킴이(test_layers_test) 규칙대로 @Tag("integration") 이다(전체 기동은 아니다). 마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 한 트랜잭션 안이라 FOR UPDATE·FOR SHARE 의 동시성(대기·재확인)은 보지 않는다 — *RaceTest(통합)가 본다.
// TASK-72: AttachmentRepository @DataJpaTest 슬라이스(실제 PostgreSQL, Flyway 스키마)
package com.example.board.attachment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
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
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Limit;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.annotation.DirtiesContext;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;

import com.example.board.post.Post;
import com.example.board.user.User;

import jakarta.persistence.EntityManager;

// == AC/DoD ==
/** TASK-72#3 AttachmentRepository JPA 슬라이스. */
@Tag("integration")
@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
// 클래스가 끝나면 컨텍스트와 그 PostgreSQL 컨테이너를 닫는다 — 캐시에 남으면 통합 층 실행 내내 컨테이너가 떠 있어 5GB VM 에서 시간 민감 통합 테스트가 흔들렸다
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
@Import(AttachmentRepositoryJpaTest.Containers.class)
class AttachmentRepositoryJpaTest {

	/** 기준 시각. 모든 행의 시각을 여기서 잰다. */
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
	private AttachmentRepository attachments;

	@Autowired
	private EntityManager em;

	@Autowired
	private JdbcTemplate jdbc;

	private User owner;

	private int seq;

	@BeforeEach
	void setUp() {
		owner = User.create("owner");
		em.persist(owner);
		startedAt(T.minus(Duration.ofDays(365)));
	}

	private void startedAt(Instant at) {
		jdbc.update("update attachment_cleanup_start set started_at = ?", Timestamp.from(at));
	}

	private Attachment pending(Instant createdAt) {
		Attachment row = Attachment.pending(owner.getId(), "uploads/" + owner.getId() + "/" + (++seq) + ".png", "image/png",
				10, createdAt);
		return attachments.saveAndFlush(row);
	}

	private Attachment confirmed(Instant confirmedAt) {
		Attachment row = Attachment.pending(owner.getId(), "uploads/" + owner.getId() + "/" + (++seq) + ".png", "image/png",
				10, confirmedAt.minusSeconds(1));
		row.confirm(confirmedAt);
		return attachments.saveAndFlush(row);
	}

	private Post post(Instant deletedAt) {
		Post post = Post.write(owner, null, "제목", "본문", T.minus(Duration.ofDays(30)));
		if (deletedAt != null) {
			post.softDelete(deletedAt);
		}
		em.persist(post);
		em.flush();
		return post;
	}

	private Attachment attached(Post post) {
		Attachment row = confirmed(T.minus(Duration.ofDays(20)));
		row.attachTo(post.getId());
		return attachments.saveAndFlush(row);
	}

	@Test
	@DisplayName("TASK-72#3 사용자별 상태 개수(미확정 한도용)와 글 첨부의 올린 순서")
	void countAndPostOrder() {
		pending(T);
		pending(T);
		confirmed(T);
		assertThat(attachments.countByOwnerIdAndStatus(owner.getId(), AttachmentStatus.PENDING)).isEqualTo(2);
		assertThat(attachments.countByOwnerIdAndStatus(owner.getId(), AttachmentStatus.CONFIRMED)).isEqualTo(1);

		Post post = post(null);
		Attachment a = attached(post);
		Attachment b = attached(post);
		assertThat(attachments.findByPostIdOrderByIdAsc(post.getId())).extracting(Attachment::getId)
			.containsExactly(a.getId(), b.getId());
	}

	@Test
	@DisplayName("TASK-72#3 잠금 조회 findAllForUpdate: 요청한 id 만, 요청 순서와 상관없이 id 오름차순(교착 방지)")
	void findAllForUpdateOrdered() {
		Attachment a = confirmed(T);
		Attachment b = confirmed(T);
		confirmed(T);
		assertThat(attachments.findAllForUpdate(List.of(b.getId(), a.getId(), 999_999L))).extracting(Attachment::getId)
			.containsExactly(a.getId(), b.getId());
	}

	@Test
	@DisplayName("TASK-72#3 조건부 확정 경계: 만든 시각 > cutoff 인 PENDING 만 1, 정확히 cutoff 이거나 이미 확정이면 0")
	void markConfirmedBoundary() {
		Instant cutoff = T.minus(Duration.ofHours(24));
		Attachment fresh = pending(cutoff.plusNanos(1000));
		Attachment atCutoff = pending(cutoff);

		assertThat(attachments.markConfirmed(fresh.getId(), T, cutoff)).isEqualTo(1);
		assertThat(attachments.markConfirmed(fresh.getId(), T, cutoff)).isZero();
		assertThat(attachments.markConfirmed(atCutoff.getId(), T, cutoff)).isZero();

		Attachment reread = attachments.findById(fresh.getId()).orElseThrow();
		assertThat(reread.getStatus()).isEqualTo(AttachmentStatus.CONFIRMED);
		assertThat(reread.getConfirmedAt()).isEqualTo(T);
		assertThat(attachments.findById(atCutoff.getId()).orElseThrow().isConfirmed()).isFalse();
	}

	@Test
	@DisplayName("TASK-72#3 만료 PENDING 조회: cutoff 보다 엄격히 이전, id 순, Limit 적용 / 조건부 삭제는 그사이 확정된 행을 남긴다")
	void pendingCleanupQueries() {
		Instant cutoff = T.minus(Duration.ofHours(24));
		Attachment old1 = pending(cutoff.minusSeconds(10));
		Attachment old2 = pending(cutoff.minusSeconds(5));
		pending(cutoff);
		confirmed(cutoff.minusSeconds(100));

		assertThat(attachments.findPendingCreatedBefore(cutoff, Limit.of(10))).extracting(Attachment::getId)
			.containsExactly(old1.getId(), old2.getId());
		assertThat(attachments.findPendingCreatedBefore(cutoff, Limit.of(1))).hasSize(1);

		assertThat(attachments.markConfirmed(old2.getId(), T, cutoff.minusSeconds(60))).isEqualTo(1);
		assertThat(attachments.deleteExpiredPending(old2.getId(), cutoff)).isZero();
		assertThat(attachments.deleteExpiredPending(old1.getId(), cutoff)).isEqualTo(1);
		assertThat(attachments.findById(old1.getId())).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 연결 해제 첨부 조회: 확정·글 없음·(뗀 시각, 없으면 확정 시각) < cutoff 만, 최근에 뗀 것·붙은 것·PENDING 은 빼고 limit 적용")
	void findUnlinkedBefore() {
		Instant cutoff = T.minus(Duration.ofDays(7));
		Attachment neverLinked = confirmed(cutoff.minusSeconds(10));
		Attachment detachedLong = confirmed(T.minus(Duration.ofDays(20)));
		detachedLong.detach(cutoff.minusSeconds(1));
		attachments.saveAndFlush(detachedLong);
		Attachment detachedRecently = confirmed(T.minus(Duration.ofDays(20)));
		detachedRecently.detach(cutoff.plusSeconds(1));
		attachments.saveAndFlush(detachedRecently);
		attached(post(null));
		pending(cutoff.minusSeconds(100));

		assertThat(attachments.findUnlinkedBefore(cutoff, 10)).extracting(Attachment::getId)
			.containsExactly(neverLinked.getId(), detachedLong.getId());
		assertThat(attachments.findUnlinkedBefore(cutoff, 1)).hasSize(1);
	}

	@Test
	@DisplayName("TASK-72#3 삭제 글 첨부 조회: cutoff 전에 삭제된 글의 첨부만, 정리 시작 시각이 cutoff 이후면(배포 직후) 하나도 없다")
	void findOfPostsDeletedBefore() {
		Instant cutoff = T.minus(Duration.ofDays(7));
		Attachment ofOldDeleted = attached(post(cutoff.minusSeconds(1)));
		attached(post(cutoff.plusSeconds(1)));
		attached(post(null));

		assertThat(attachments.findOfPostsDeletedBefore(cutoff, 10)).extracting(Attachment::getId)
			.containsExactly(ofOldDeleted.getId());

		startedAt(cutoff);
		assertThat(attachments.findOfPostsDeletedBefore(cutoff, 10)).isEmpty();
	}

	@Test
	@DisplayName("TASK-72#3 고아 조건부 삭제: 아직 고아(연결 해제·오래 삭제된 글)면 1, 다시 붙였거나 글이 살아 있으면 0")
	void deleteIfOrphanedBefore() {
		Instant cutoff = T.minus(Duration.ofDays(7));
		Attachment orphan = confirmed(cutoff.minusSeconds(10));
		Attachment relinked = confirmed(cutoff.minusSeconds(10));
		Post live = post(null);
		relinked.attachTo(live.getId());
		attachments.saveAndFlush(relinked);
		Attachment ofDeleted = attached(post(cutoff.minusSeconds(1)));

		assertThat(attachments.deleteIfOrphanedBefore(orphan.getId(), cutoff)).isEqualTo(1);
		assertThat(attachments.deleteIfOrphanedBefore(relinked.getId(), cutoff)).isZero();
		assertThat(attachments.deleteIfOrphanedBefore(ofDeleted.getId(), cutoff)).isEqualTo(1);

		startedAt(cutoff.plusSeconds(1));
		Attachment ofDeleted2 = attached(post(cutoff.minusSeconds(1)));
		assertThat(attachments.deleteIfOrphanedBefore(ofDeleted2.getId(), cutoff)).isZero();
	}

	@Test
	@DisplayName("TASK-72#3 표 제약: 허용 밖 타입·5MB 초과 크기·같은 키는 저장 때 무결성 위반")
	void tableConstraints() {
		assertThatThrownBy(() -> attachments
			.saveAndFlush(Attachment.pending(owner.getId(), "uploads/x/svg.svg", "image/svg+xml", 10, T)))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	@Test
	@DisplayName("TASK-72#3 표 제약: 5MB(5242880) 는 저장되고 1 바이트 넘으면 무결성 위반")
	void sizeConstraint() {
		attachments.saveAndFlush(Attachment.pending(owner.getId(), "uploads/x/max.png", "image/png", ImageTypes.MAX_SIZE, T));
		assertThatThrownBy(() -> attachments.saveAndFlush(
				Attachment.pending(owner.getId(), "uploads/x/big.png", "image/png", ImageTypes.MAX_SIZE + 1, T)))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	@Test
	@DisplayName("TASK-72#3 표 제약: 같은 s3 키(attachments_s3_key_uq)는 무결성 위반")
	void keyUnique() {
		attachments.saveAndFlush(Attachment.pending(owner.getId(), "uploads/x/dup.png", "image/png", 1, T));
		assertThatThrownBy(() -> attachments
			.saveAndFlush(Attachment.pending(owner.getId(), "uploads/x/dup.png", "image/png", 1, T)))
			.isInstanceOf(DataIntegrityViolationException.class);
	}

	// == Coverage ==

}
