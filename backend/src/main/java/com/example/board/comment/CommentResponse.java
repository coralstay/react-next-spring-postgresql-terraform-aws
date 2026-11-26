// ---
// title: CommentResponse
// description: 댓글 응답 레코드로, 삭제된 댓글은 내용·작성자 없는 자리표시로, editable 은 보는 사람이 지울 수 있는지를 나타낸다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 댓글 응답 (TASK-9#1). 삭제된 댓글은 자리표시: `deleted=true`, `content`·`author` 는 null.
// `editable`: 보는 사람이 지울 수 있는지(작성자 또는 ADMIN, 삭제되지 않은 댓글).
package com.example.board.comment;

import java.time.Instant;

import com.example.board.post.PostResponses.AuthorRef;

public record CommentResponse(Long id, Long postId, String content, AuthorRef author, Instant createdAt,
		Instant updatedAt, boolean deleted, boolean editable) {

	static CommentResponse of(Comment comment, Long postId, boolean editable) {
		if (comment.isDeleted()) {
			return new CommentResponse(comment.getId(), postId, null, null, comment.getCreatedAt(),
					comment.getUpdatedAt(), true, false);
		}
		return new CommentResponse(comment.getId(), postId, comment.getContent(),
				new AuthorRef(comment.getAuthor().getId(), comment.getAuthor().getNickname()), comment.getCreatedAt(),
				comment.getUpdatedAt(), false, editable);
	}

}
