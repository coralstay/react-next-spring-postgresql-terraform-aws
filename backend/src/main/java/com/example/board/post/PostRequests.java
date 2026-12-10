// ---
// title: PostRequests
// description: 게시글 작성·부분 수정 요청 레코드와 제목·본문·태그·첨부 수 Bean Validation 규칙
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-12-10'
// ---
// [왜] 게시글 쓰기 요청(TASK-8#3)의 모양과 검증 규칙을 한곳에 둔다. 관리자 카테고리 요청도 Create·Update 라 계약 스펙(OpenAPI)에서
//   스키마 이름이 겹친다 — 이름을 따로 붙인다(TASK-73#1).
// [동작] 요청 본문 JSON → Create(작성)·Update(부분 수정) 레코드 → Bean Validation(제목·본문 길이, 공백만 금지, 태그·첨부 수 상한).
//   @Schema(name) 은 스펙의 스키마 이름(PostCreateRequest·PostUpdateRequest)만 정한다 — 동작은 바뀌지 않는다(운영 클래스패스에는 없다).
// [확인] PostWriteTest·PostControllerSliceTest(검증), OpenApiContractTest(스키마 이름이 겹치지 않는다).
// [한계] Bean Validation 메시지 문장은 스펙에 들어가지 않는다(상한·패턴만 maxLength·pattern 으로 나간다).
package com.example.board.post;

import java.util.List;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import io.swagger.v3.oas.annotations.media.Schema;

import com.example.board.attachment.AttachmentService;

public final class PostRequests {

	/** 글당 첨부 수 상한 (TASK-11). */
	static final int MAX_ATTACHMENTS = AttachmentService.MAX_PER_POST;

	/** 공백만으로 된 값은 안 된다. */
	static final String NOT_BLANK = "(?s).*\\S.*";

	/** 정규화 전 태그 입력 개수 상한(남용 방지). 실제 한도는 중복 제거 후 5개(B3). */
	static final int MAX_RAW_TAGS = 20;

	private PostRequests() {
	}

	/**
	 * 작성. {@code categorySlug} 생략 시 카테고리 없음. 태그는 정규화·중복 제거 후 최대 5개(B3). {@code attachmentIds}: 본인이
	 * 올려 확정한 첨부(TASK-11 B2).
	 */
	@Schema(name = "PostCreateRequest")
	public record Create(
			@NotNull(message = "제목을 입력하세요") @Size(min = 1, max = 100, message = "제목은 1~100자입니다")
			@Pattern(regexp = NOT_BLANK, message = "제목을 입력하세요") String title,
			@NotNull(message = "본문을 입력하세요") @Size(min = 1, max = 20000, message = "본문은 1~20000자입니다")
			@Pattern(regexp = NOT_BLANK, message = "본문을 입력하세요") String content,
			String categorySlug,
			@Size(max = MAX_RAW_TAGS, message = "태그가 너무 많습니다") List<String> tags,
			@Size(max = MAX_ATTACHMENTS, message = "첨부는 " + MAX_ATTACHMENTS + "개까지입니다") List<@NotNull(message = "첨부 id 가 비었습니다") Long> attachmentIds) {
	}

	/**
	 * 부분 수정. null(생략)인 필드는 그대로 둔다. {@code categorySlug: ""} 는 카테고리를 빼고, {@code tags: []} 는 태그를 비운다.
	 * {@code attachmentIds} 는 첨부 목록을 통째로 바꾼다({@code []} 는 모두 해제, TASK-11).
	 */
	@Schema(name = "PostUpdateRequest")
	public record Update(
			@Size(min = 1, max = 100, message = "제목은 1~100자입니다") @Pattern(regexp = NOT_BLANK, message = "제목을 입력하세요") String title,
			@Size(min = 1, max = 20000, message = "본문은 1~20000자입니다") @Pattern(regexp = NOT_BLANK, message = "본문을 입력하세요") String content,
			String categorySlug,
			@Size(max = MAX_RAW_TAGS, message = "태그가 너무 많습니다") List<String> tags,
			@Size(max = MAX_ATTACHMENTS, message = "첨부는 " + MAX_ATTACHMENTS + "개까지입니다") List<@NotNull(message = "첨부 id 가 비었습니다") Long> attachmentIds) {
	}

}
