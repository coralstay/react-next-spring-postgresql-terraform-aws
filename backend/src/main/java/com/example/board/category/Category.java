// ---
// title: Category
// description: 게시판 카테고리 엔티티로, slug·이름·정렬 순서와 ADMIN 만 글을 쓸 수 있는 adminOnly 여부를 담는다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 게시판 카테고리 (TASK-8#1). `adminOnly` 카테고리(기본 시드: `notice` 공지)는 ADMIN 만 글을 쓰거나 글을 옮겨 올 수 있다.
// 관리 API(생성·수정·삭제)는 `AdminCategoryController` (TASK-12#3).
package com.example.board.category;

import java.time.Instant;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EntityListeners;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import com.example.board.common.ClockEntityListener;
import com.example.board.common.Timestamped;

@Entity
@EntityListeners(ClockEntityListener.class)
@Table(name = "categories")
public class Category implements Timestamped {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(nullable = false, length = 40, unique = true)
	private String slug;

	@Column(nullable = false, length = 50)
	private String name;

	@Column(name = "sort_order", nullable = false)
	private int sortOrder;

	@Column(name = "admin_only", nullable = false)
	private boolean adminOnly;

	@Column(name = "created_at", nullable = false, updatable = false)
	private Instant createdAt;

	protected Category() {
	}

	private Category(String slug, String name, int sortOrder, boolean adminOnly) {
		this.slug = slug;
		this.name = name;
		this.sortOrder = sortOrder;
		this.adminOnly = adminOnly;
	}

	public static Category create(String slug, String name, int sortOrder, boolean adminOnly) {
		return new Category(slug, name, sortOrder, adminOnly);
	}

	/** 관리자 수정 (TASK-12#3). null 인 값은 그대로 둔다. */
	public void update(String slug, String name, Integer sortOrder, Boolean adminOnly) {
		if (slug != null) {
			this.slug = slug;
		}
		if (name != null) {
			this.name = name;
		}
		if (sortOrder != null) {
			this.sortOrder = sortOrder;
		}
		if (adminOnly != null) {
			this.adminOnly = adminOnly;
		}
	}

	@Override
	public void onCreate(Instant now) {
		this.createdAt = now;
	}

	public Long getId() {
		return id;
	}

	public String getSlug() {
		return slug;
	}

	public String getName() {
		return name;
	}

	public int getSortOrder() {
		return sortOrder;
	}

	public boolean isAdminOnly() {
		return adminOnly;
	}

	public Instant getCreatedAt() {
		return createdAt;
	}

}
