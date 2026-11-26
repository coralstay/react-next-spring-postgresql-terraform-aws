// ---
// title: PostSort
// description: 게시글 목록 정렬(latest·popular) enum과 부분 인덱스 순서에 맞춘 Sort, 잘못된 값 400 파싱
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 목록 정렬: `latest`(기본), `popular`(TASK-9#4). 대소문자 무시, 그 밖의 값은 400.
package com.example.board.post;

import java.util.Locale;

import org.springframework.data.domain.Sort;

import com.example.board.common.ApiErrors;

public enum PostSort {

	/** 최신순: (created_at DESC, id DESC). 부분 인덱스 posts_visible_latest_ix 와 같은 순서. */
	LATEST(Sort.by(Sort.Order.desc("createdAt"), Sort.Order.desc("id"))),

	/** 인기순: (like_count DESC, created_at DESC, id DESC). 부분 인덱스 posts_visible_popular_ix 와 같은 순서. */
	POPULAR(Sort.by(Sort.Order.desc("likeCount"), Sort.Order.desc("createdAt"), Sort.Order.desc("id")));

	private final Sort sort;

	PostSort(Sort sort) {
		this.sort = sort;
	}

	public Sort sort() {
		return sort;
	}

	public static PostSort parse(String value) {
		if (value == null || value.isBlank()) {
			return LATEST;
		}
		try {
			return valueOf(value.strip().toUpperCase(Locale.ROOT));
		}
		catch (IllegalArgumentException ex) {
			throw ApiErrors.invalidParam("sort", "지원하지 않는 정렬입니다: " + value);
		}
	}

}
