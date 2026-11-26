// ---
// title: AttachmentRequests
// description: 첨부 presign 요청 레코드(contentType·size·선택 filename)와 기본 검증
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 첨부 요청 (TASK-11).
package com.example.board.attachment;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

public final class AttachmentRequests {

	private AttachmentRequests() {
	}

	/**
	 * presign 요청. 타입·크기 허용 여부(B1)는 서비스가 고유 오류 코드로 판단한다. {@code filename} 은 선택이고 키에 쓰지 않는다.
	 */
	public record Presign(@NotNull(message = "contentType 을 입력하세요") String contentType,
			@NotNull(message = "size 를 입력하세요") @Positive(message = "size 는 1 이상이어야 합니다") Long size,
			@Size(max = 255, message = "filename 은 255자 이하입니다") String filename) {
	}

}
