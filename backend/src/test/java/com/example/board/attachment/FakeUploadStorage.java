// ---
// title: FakeUploadStorage
// description: 첨부 서비스·정리 작업 단위 테스트용 메모리 객체 저장소 — S3·MinIO 없이 presign·HeadObject·태그 제거·삭제 호출을 기록하고 작업별 실패를 흉내 낸다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 서비스 단위 테스트는 저장소 클라이언트를 가짜로 둔다(카드 AC 1). S3 SDK 를 목으로 흉내 내면 서명·예외 사슬까지 다시 만들어야 해서,
//   서비스가 실제로 기대는 경계(UploadStorage 인터페이스)를 메모리로 구현했다.
// [동작] objects 맵이 버킷이다. put 으로 "업로드된" 객체를 넣고, 서비스가 부른 작업은 calls 에 "op:key" 로 남는다.
//   failOn(op) 이면 그 작업이 StorageUnavailableException(503 storage_unavailable)을 던진다 — S3UploadStorage 가 SDK 오류를 바꾸는 것과 같은 꼴.
// [확인] AttachmentServiceUnitTest·AttachmentCleanupUnitTest 가 쓴다.
// [한계] 서명 헤더·만료·If-None-Match 같은 S3 프로토콜 규칙은 없다 — 그것은 MinIO 통합 테스트(AttachmentFlowTest 등)가 본다.
// TASK-72: 첨부 단위 테스트용 가짜 객체 저장소(테스트 도우미, 테스트 메서드 없음)
package com.example.board.attachment;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 메모리 {@link UploadStorage}. 단위 테스트 전용. */
final class FakeUploadStorage implements UploadStorage {

	enum Op {
		PRESIGN, HEAD, CLEAR_TAG, DELETE
	}

	static final Instant URL_EXPIRES_AT = Instant.parse("2026-12-08T00:05:00Z");

	final Map<String, StoredObject> objects = new LinkedHashMap<>();

	final List<String> calls = new ArrayList<>();

	private final Set<Op> failing = EnumSet.noneOf(Op.class);

	private boolean available = true;

	/** 운영 기본값과 같은 업로드 설정(버킷만 채움). presign 5분·pending 24시간·유예 7일·예산 5000건·10분. */
	static UploadProperties properties() {
		return new UploadProperties("bucket", "us-east-1", "", false, "", "", "/uploads/", Duration.ofMinutes(5),
				Duration.ofHours(24), Duration.ofSeconds(5), Duration.ofSeconds(2), Duration.ofDays(7), 5000,
				Duration.ofMinutes(10));
	}

	FakeUploadStorage disabled() {
		this.available = false;
		return this;
	}

	FakeUploadStorage failOn(Op op) {
		failing.add(op);
		return this;
	}

	void put(String key, long size, String contentType) {
		objects.put(key, new StoredObject(size, contentType));
	}

	@Override
	public boolean available() {
		return available;
	}

	@Override
	public PresignedUpload presignPut(String key, String contentType, long size, Duration ttl) {
		record(Op.PRESIGN, key);
		return new PresignedUpload("https://storage.test/" + key + "?sig", Map.of("Content-Type", contentType),
				URL_EXPIRES_AT);
	}

	@Override
	public Optional<StoredObject> head(String key) {
		record(Op.HEAD, key);
		return Optional.ofNullable(objects.get(key));
	}

	@Override
	public void clearPendingTag(String key) {
		record(Op.CLEAR_TAG, key);
	}

	@Override
	public void delete(String key) {
		record(Op.DELETE, key);
		objects.remove(key);
	}

	private void record(Op op, String key) {
		calls.add(op.name() + ":" + key);
		if (failing.contains(op)) {
			throw new StorageUnavailableException(new IllegalStateException("fake " + op));
		}
	}

}
