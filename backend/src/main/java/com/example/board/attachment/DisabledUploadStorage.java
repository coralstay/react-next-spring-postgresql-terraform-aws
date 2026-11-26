// ---
// title: DisabledUploadStorage
// description: 업로드 버킷이 설정되지 않았을 때 앱은 띄우고 업로드 작업만 503 uploads_unavailable 로 거절하는 저장소
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 버킷이 설정되지 않았을 때(TASK-11#1). 앱은 뜨고, 업로드 작업은 503 `uploads_unavailable`.
package com.example.board.attachment;

import java.time.Duration;
import java.util.Optional;

import org.springframework.http.HttpStatus;

import com.example.board.common.ApiException;

final class DisabledUploadStorage implements UploadStorage {

	static final String UNAVAILABLE = "uploads_unavailable";

	@Override
	public boolean available() {
		return false;
	}

	@Override
	public PresignedUpload presignPut(String key, String contentType, long size, Duration ttl) {
		throw unavailable();
	}

	@Override
	public Optional<StoredObject> head(String key) {
		throw unavailable();
	}

	@Override
	public void clearPendingTag(String key) {
		throw unavailable();
	}

	@Override
	public void delete(String key) {
		throw unavailable();
	}

	static ApiException unavailable() {
		return new ApiException(HttpStatus.SERVICE_UNAVAILABLE, UNAVAILABLE, "첨부 업로드를 사용할 수 없습니다");
	}

}
