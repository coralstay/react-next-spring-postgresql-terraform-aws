// ---
// title: PageResponse
// description: Spring Data Page 를 {items, page, size, totalElements, totalPages} 모양으로 옮기는 공용 오프셋 페이지 응답 레코드
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 오프셋 페이지 응답 `{items, page, size, totalElements, totalPages}` (TASK-8#2).
package com.example.board.common;

import java.util.List;
import java.util.function.Function;

import org.springframework.data.domain.Page;

public record PageResponse<T>(List<T> items, int page, int size, long totalElements, int totalPages) {

	public static <S, T> PageResponse<T> of(Page<S> page, Function<S, T> mapper) {
		return new PageResponse<>(page.getContent().stream().map(mapper).toList(), page.getNumber(), page.getSize(),
				page.getTotalElements(), page.getTotalPages());
	}

}
