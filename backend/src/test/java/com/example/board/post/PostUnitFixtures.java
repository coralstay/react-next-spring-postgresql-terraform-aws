// ---
// title: PostUnitFixtures
// description: 게시판 단위 테스트(스프링·DB 없음)용 엔티티·인증 주체·고정 시계 픽스처 — id 는 JPA 대신 리플렉션으로 채운다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 서비스 단위 테스트(카드 AC 1)는 저장소를 가짜로 두므로 id·작성자·카테고리가 채워진 엔티티를 DB 없이 만들어야 한다.
//   엔티티 생성자는 id 를 받지 않는다(IDENTITY) — 테스트마다 리플렉션을 흩뿌리지 않게 한곳에 모았다.
// [동작] user(id, 닉네임)·post(id, 작성자, 카테고리)·category(id, slug, adminOnly)·tag(id, 이름)·AuthUser(USER/ADMIN)를 만든다.
//   숨김·삭제 상태는 엔티티의 공개 메서드(hide·softDelete)로 바꾼다. 시계는 고정 Clock(UTC) 하나다.
// [확인] 같은 패키지의 단위 테스트(PostServiceTest·PostLikeServiceTest 등)가 쓴다 — 그것들이 통과하면 픽스처도 맞다.
// [한계] like_count·view_count 는 읽기 전용 매핑이라 이 픽스처로는 0 이다(카운터 값은 저장소 슬라이스 PostRepositoryJpaTest 가 본다).
// TASK-72: 게시판 단위 테스트용 엔티티·주체·시계 픽스처(테스트 도우미, 테스트 메서드 없음)
package com.example.board.post;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;

import org.springframework.test.util.ReflectionTestUtils;

import com.example.board.auth.AuthUser;
import com.example.board.category.Category;
import com.example.board.tag.Tag;
import com.example.board.user.Role;
import com.example.board.user.User;
import com.example.board.user.UserStatus;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 단위 테스트 전용 픽스처. */
final class PostUnitFixtures {

	static final Instant NOW = Instant.parse("2026-12-08T09:00:00Z");

	static final Clock CLOCK = Clock.fixed(NOW, ZoneOffset.UTC);

	private PostUnitFixtures() {
	}

	static User user(long id, String nickname) {
		User user = User.create(nickname);
		ReflectionTestUtils.setField(user, "id", id);
		return user;
	}

	static Category category(long id, String slug, boolean adminOnly) {
		Category category = Category.create(slug, slug + " 이름", 0, adminOnly);
		ReflectionTestUtils.setField(category, "id", id);
		return category;
	}

	static Tag tag(long id, String name) {
		Tag tag = Tag.named(name);
		ReflectionTestUtils.setField(tag, "id", id);
		return tag;
	}

	static Post post(long id, User author, Category category) {
		Post post = Post.write(author, category, "제목 " + id, "본문 " + id, NOW.minusSeconds(3600));
		ReflectionTestUtils.setField(post, "id", id);
		return post;
	}

	static AuthUser member(long id) {
		return new AuthUser(id, Role.USER, UserStatus.ACTIVE);
	}

	static AuthUser admin(long id) {
		return new AuthUser(id, Role.ADMIN, UserStatus.ACTIVE);
	}

}
