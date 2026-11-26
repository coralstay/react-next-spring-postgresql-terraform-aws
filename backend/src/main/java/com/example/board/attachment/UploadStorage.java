// ---
// title: UploadStorage
// description: 첨부 객체 저장소 인터페이스로, presigned PUT·HeadObject·pending 태그 제거·삭제를 정의하며 운영은 S3, 로컬·테스트는 MinIO
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 첨부 객체 저장소 (TASK-11). 운영은 S3, 로컬·테스트는 MinIO. `UploadConfiguration` 이 고른다.
package com.example.board.attachment;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.Optional;

public interface UploadStorage {

	/** presign 때 객체에 강제하는 태그. S3 lifecycle 이 이 태그가 남은 객체를 1일 뒤 지운다. confirm 때 지운다. */
	String PENDING_TAG = "status=pending";

	/** 업로드가 켜져 있는지(버킷 설정). */
	boolean available();

	/**
	 * PUT URL 을 발급한다. Content-Type·Content-Length·{@code x-amz-tagging: status=pending}·{@code If-None-Match: *} 를 서명에 넣어,
	 * 클라이언트가 다른 값을 보내거나 빼면 저장소가 서명 불일치로 거부한다. {@code If-None-Match: *} 는 덮어쓰기 금지다(TASK-26#2 B1):
	 * 이미 올린 키에 같은 URL 로 다시 PUT 하면 412 — 확정한 객체에 pending 태그가 다시 붙어 lifecycle 이 지우는 일이 없다.
	 */
	PresignedUpload presignPut(String key, String contentType, long size, Duration ttl);

	/** HeadObject. 없으면 empty. */
	Optional<StoredObject> head(String key);

	/** 미확정 태그(status=pending)를 지운다(DeleteObjectTagging) → lifecycle 대상에서 빠진다. */
	void clearPendingTag(String key);

	/** 객체를 지운다(없어도 성공). */
	void delete(String key);

	/**
	 * @param url PUT 할 URL
	 * @param headers 클라이언트가 그대로 보내야 하는 헤더(Host·Content-Length 는 HTTP 클라이언트가 붙이므로 뺐다)
	 * @param expiresAt URL 만료 시각
	 */
	record PresignedUpload(String url, Map<String, String> headers, Instant expiresAt) {
	}

	record StoredObject(long size, String contentType) {
	}

}
