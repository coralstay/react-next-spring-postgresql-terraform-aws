// ---
// title: OwnedResource
// description: 소유자(작성자) id 를 돌려주는 리소스 인터페이스 — OwnershipChecker 의 수정·삭제 인가 대상
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 소유자(작성자)가 있는 리소스. OwnedResource)(`OwnershipChecker#canModify(org.springframework.security.core.Authentication,`) 에 넘긴다.
package com.example.board.security;

@FunctionalInterface
public interface OwnedResource {

	/** 소유자 user id. 탈퇴 등으로 없으면 null. */
	Long getOwnerId();

}
