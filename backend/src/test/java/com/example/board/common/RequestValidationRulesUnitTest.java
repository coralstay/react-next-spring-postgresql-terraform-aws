// ---
// title: RequestValidationRulesUnitTest
// description: 요청 본문 레코드(글·댓글·가입·첨부 presign·카테고리·관리자 사유·휴대폰 인증)의 Bean Validation 경계값 — 길이 상한·하한, 공백만, 목록 크기, slug 형식, 순서 범위 — 을 스프링 없이 Hibernate Validator 로 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
// [왜] 요청 검증의 경계(제목 100자·본문 20000자·댓글 2000자·닉네임 2~20자·slug 2~30자·순서 0~10000·첨부 10개)는 400 validation 계약의 바탕인데
//   지금은 전체 기동 통합 테스트(InputIntegrityTest 등)와 컨트롤러 슬라이스가 대표값 몇 개만 지난다. 경계값 양쪽을 단위로 고정한다(카드 AC 1 경계값, AC 4 피라미드 바닥).
// [동작] 준비: Hibernate Validator(메시지 보간은 EL 없는 ParameterMessageInterpolator)와 경계값 표 → 실행: validate(레코드)
//   → 단언: 위반한 속성 경로 집합(없으면 빈 집합). 가입 레코드는 생성자에서 앞뒤 공백을 뗀 뒤 검사되는지도 본다.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.common.RequestValidationRulesUnitTest"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] 오류 본문 모양(400 validation·fields)과 @Valid 가 실제로 붙었는지는 컨트롤러 슬라이스(*SliceTest·*WebMvcTest)가, 메시지가 한국어인지는
//   ValidationMessageTest 가 본다. 서비스 단계 규칙(태그 이름·카테고리 존재)은 각 서비스 단위 테스트가 본다.
// TASK-72: 요청 본문 레코드 Bean Validation 경계값 단위 테스트
package com.example.board.common;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;

import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.validation.ValidatorFactory;

import org.hibernate.validator.messageinterpolation.ParameterMessageInterpolator;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;

import com.example.board.admin.AdminCategoryRequests;
import com.example.board.admin.AdminRequests;
import com.example.board.attachment.AttachmentRequests;
import com.example.board.auth.local.SignupRequest;
import com.example.board.auth.phone.PhoneOtpRequest;
import com.example.board.auth.phone.PhoneVerifyRequest;
import com.example.board.comment.CommentRequest;
import com.example.board.post.PostRequests;

// == AC/DoD ==
/** TASK-72#1 요청 검증 경계값 단위. */
class RequestValidationRulesUnitTest {

	private static final ValidatorFactory FACTORY = Validation.byDefaultProvider()
		.configure()
		.messageInterpolator(new ParameterMessageInterpolator())
		.buildValidatorFactory();

	private static final Validator VALIDATOR = FACTORY.getValidator();

	private static final String PASSWORD = "passw0rd!";

	@AfterAll
	static void close() {
		FACTORY.close();
	}

	/** 위반한 속성 경로(정렬). */
	static Set<String> violations(Object request) {
		return VALIDATOR.validate(request)
			.stream()
			.map(ConstraintViolation::getPropertyPath)
			.map(Object::toString)
			.collect(Collectors.toCollection(TreeSet::new));
	}

	private static final Pattern REPEAT = Pattern.compile("(.)\\*(\\d+)(.*)");

	/** 표의 "x*N뒤" 를 x 를 N 번 반복한 뒤 "뒤" 를 붙인 문자열로, "null" 은 null 로 푼다. "ws" 는 공백·줄바꿈·탭만. */
	static String text(String spec) {
		if (spec == null || spec.equals("null")) {
			return null;
		}
		if (spec.equals("ws")) {
			return " \n\t ";
		}
		Matcher repeat = REPEAT.matcher(spec);
		return repeat.matches() ? repeat.group(1).repeat(Integer.parseInt(repeat.group(2))) + repeat.group(3) : spec;
	}

	static List<Long> ids(int count) {
		List<Long> ids = new ArrayList<>();
		for (long i = 1; i <= count; i++) {
			ids.add(i);
		}
		return ids;
	}

	// 글

	@ParameterizedTest(name = "TASK-72#1 title [{0}] 위반={1}")
	@CsvSource({ "null, true", "'', true", "ws, true", "a*1, false", "가*100, false", "a*101, true", "' 제목 ', false" })
	@DisplayName("TASK-72#1 TASK-28 글 작성: 제목은 필수, 1~100자, 공백만은 안 된다")
	void postCreateTitle(String title, boolean violated) {
		Set<String> result = violations(new PostRequests.Create(text(title), "본문", null, null, null));

		assertThat(result.contains("title")).isEqualTo(violated);
		assertThat(result).doesNotContain("content");
	}

	@ParameterizedTest(name = "TASK-72#1 content [{0}] 위반={1}")
	@CsvSource({ "null, true", "'', true", "ws, true", "a*1, false", "a*20000, false", "a*20001, true" })
	@DisplayName("TASK-72#1 TASK-28 글 작성: 본문은 필수, 1~20000자, 공백만은 안 된다")
	void postCreateContent(String content, boolean violated) {
		assertThat(violations(new PostRequests.Create("제목", text(content), null, null, null)).contains("content"))
			.isEqualTo(violated);
	}

	@ParameterizedTest(name = "TASK-72#1 tags {0}개 위반={1}")
	@CsvSource({ "0, false", "20, false", "21, true" })
	@DisplayName("TASK-72#1 TASK-10 글 작성: 원본 태그 목록은 20개까지(이름 규칙·중복 제거는 서비스)")
	void postCreateRawTags(int count, boolean violated) {
		List<String> tags = Collections.nCopies(count, "t");

		assertThat(violations(new PostRequests.Create("제목", "본문", null, tags, null)).contains("tags"))
			.isEqualTo(violated);
	}

	@ParameterizedTest(name = "TASK-72#1 첨부 {0}개 위반={1}")
	@CsvSource({ "0, false", "10, false", "11, true" })
	@DisplayName("TASK-72#1 TASK-11 글 작성·수정: 첨부 id 는 글마다 10개까지")
	void postAttachmentCount(int count, boolean violated) {
		assertThat(violations(new PostRequests.Create("제목", "본문", null, null, ids(count))).contains("attachmentIds"))
			.isEqualTo(violated);
		assertThat(violations(new PostRequests.Update(null, null, null, null, ids(count))).contains("attachmentIds"))
			.isEqualTo(violated);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-11 글 작성: 첨부 id 목록 안의 null 원소는 위반이다(원소 경로)")
	void postAttachmentNullElement() {
		List<Long> withNull = new ArrayList<>(List.of(1L));
		withNull.add(null);

		assertThat(violations(new PostRequests.Create("제목", "본문", null, null, withNull)))
			.anyMatch(path -> path.startsWith("attachmentIds["));
	}

	@ParameterizedTest(name = "TASK-72#1 수정 title [{0}] content [{1}] → {2}")
	@CsvSource(nullValues = "none", value = { "null, null, none", "'', null, title", "ws, null, title",
			"null, ws, content", "a*101, a*20001, content|title", "a*100, a*20000, none" })
	@DisplayName("TASK-72#1 TASK-28 글 수정: 모든 필드가 선택(null 은 그대로 둔다), 주면 작성과 같은 길이·공백 규칙")
	void postUpdate(String title, String content, String expected) {
		Set<String> result = violations(new PostRequests.Update(text(title), text(content), null, null, null));

		assertThat(String.join("|", result)).isEqualTo(expected == null ? "" : expected);
	}

	// 댓글

	@ParameterizedTest(name = "TASK-72#1 댓글 [{0}] 위반={1}")
	@CsvSource({ "null, true", "'', true", "ws, true", "a*1, false", "가*2000, false", "a*2001, true" })
	@DisplayName("TASK-72#1 TASK-9 댓글: 필수, 1~2000자, 공백만은 안 된다")
	void comment(String content, boolean violated) {
		assertThat(violations(new CommentRequest(text(content))).contains("content")).isEqualTo(violated);
	}

	// 가입

	@ParameterizedTest(name = "TASK-72#1 email [{0}] 위반={1}")
	@CsvSource({ "null, true", "'', true", "'   ', true", "a@b.co, false", "' a@b.co ', false", "a@b, true",
			"a b@c.de, true", "a@@b.co, true", "a*64@b.co, false", "a*65@b.co, true" })
	@DisplayName("TASK-72#1 TASK-3 가입: 이메일은 필수, 공백을 뗀 뒤 x@y.z 모양, 로컬 부분은 64자까지(Hibernate @Email 규칙이 320자 상한보다 먼저 걸린다)")
	void signupEmail(String email, boolean violated) {
		assertThat(violations(new SignupRequest(text(email), PASSWORD, "alice")).contains("email")).isEqualTo(violated);
	}

	@ParameterizedTest(name = "TASK-72#1 nickname [{0}] 위반={1}")
	@CsvSource({ "null, true", "'', true", "'  ', true", "a, true", "'  a  ', true", "ab, false", "'  ab  ', false",
			"가*20, false", "a*21, true" })
	@DisplayName("TASK-72#1 TASK-3 가입: 닉네임은 공백을 뗀 뒤 2~20자")
	void signupNickname(String nickname, boolean violated) {
		assertThat(violations(new SignupRequest("a@b.co", PASSWORD, text(nickname))).contains("nickname"))
			.isEqualTo(violated);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-3 가입: 비밀번호 정책(@PasswordPolicy)도 같은 검증에서 걸린다")
	void signupPasswordPolicyWired() {
		assertThat(violations(new SignupRequest("a@b.co", "short", "alice"))).containsExactly("password");
		assertThat(violations(new SignupRequest("a@b.co", PASSWORD, "alice"))).isEmpty();
	}

	// 첨부 presign

	@ParameterizedTest(name = "TASK-72#1 presign type={0} size={1} filename={2} → {3}")
	@CsvSource(nullValues = "null", value = { "image/png, 1, a.png, ''", "null, 1, a.png, contentType",
			"image/png, null, a.png, size", "image/png, 0, a.png, size", "image/png, -1, a.png, size",
			"image/png, 1, null, ''", "image/png, 1, a*255, ''", "image/png, 1, a*256, filename" })
	@DisplayName("TASK-72#1 TASK-11 presign: contentType·size 필수, size 1 이상, 파일 이름 255자까지(형식·크기 상한은 서비스)")
	void presign(String type, Long size, String filename, String expected) {
		assertThat(String.join("|", violations(new AttachmentRequests.Presign(type, size, text(filename)))))
			.isEqualTo(expected);
	}

	// 카테고리

	@ParameterizedTest(name = "TASK-72#1 slug [{0}] 위반={1}")
	@CsvSource({ "null, true", "a, true", "ab, false", "a*30, false", "a*31, true", "Ab, true", "a_b, true",
			"a-b-9, false", "a b, true", "'', true" })
	@DisplayName("TASK-72#1 TASK-15 카테고리 생성: slug 는 필수, 소문자·숫자·하이픈 2~30자")
	void categorySlug(String slug, boolean violated) {
		assertThat(violations(new AdminCategoryRequests.Create(text(slug), "이름", null, null)).contains("slug"))
			.isEqualTo(violated);
	}

	@ParameterizedTest(name = "TASK-72#1 name [{0}] 위반={1}")
	@CsvSource({ "null, true", "'', true", "ws, true", "가, false", "가*50, false", "가*51, true" })
	@DisplayName("TASK-72#1 TASK-15 카테고리 생성: 이름은 필수, 1~50자, 공백만은 안 된다")
	void categoryName(String name, boolean violated) {
		assertThat(violations(new AdminCategoryRequests.Create("free", text(name), null, null)).contains("name"))
			.isEqualTo(violated);
	}

	@ParameterizedTest(name = "TASK-72#1 sortOrder {0} 위반={1}")
	@CsvSource({ "-1, true", "0, false", "10000, false", "10001, true", "-2147483648, true", "2147483647, true" })
	@DisplayName("TASK-72#1 TASK-15 카테고리 생성·수정: 순서는 0~10000(생략하면 서비스가 정한다)")
	void categorySortOrder(int sortOrder, boolean violated) {
		assertThat(violations(new AdminCategoryRequests.Create("free", "이름", sortOrder, null)).contains("sortOrder"))
			.isEqualTo(violated);
		assertThat(violations(new AdminCategoryRequests.Update(null, null, sortOrder, null)).contains("sortOrder"))
			.isEqualTo(violated);
	}

	@Test
	@DisplayName("TASK-72#1 TASK-15 카테고리 수정: 모두 선택이지만 준 slug·이름은 생성과 같은 규칙")
	void categoryUpdate() {
		assertThat(violations(new AdminCategoryRequests.Update(null, null, null, null))).isEmpty();
		assertThat(violations(new AdminCategoryRequests.Update("X", " ", null, true))).containsExactly("name", "slug");
	}

	// 관리자 사유

	@ParameterizedTest(name = "TASK-72#1 사유 [{0}] 위반={1}")
	@CsvSource({ "null, false", "'', false", "가*500, false", "가*501, true" })
	@DisplayName("TASK-72#1 TASK-16 관리자 조치 사유: 선택, 500자까지")
	void adminReason(String reason, boolean violated) {
		assertThat(violations(new AdminRequests.ReasonRequest(text(reason))).contains("reason")).isEqualTo(violated);
	}

	// 휴대폰 인증

	@ParameterizedTest(name = "TASK-72#1 [{0}]")
	@ValueSource(strings = { "null", "", "ws" })
	@DisplayName("TASK-72#1 TASK-7 휴대폰 OTP: 번호·challengeId·인증번호가 비거나 공백만이면 위반")
	void phoneBlank(String spec) {
		String value = text(spec);

		assertThat(violations(new PhoneOtpRequest(value))).containsExactly("phone");
		assertThat(violations(new PhoneVerifyRequest(value, value))).containsExactly("challengeId", "code");
		assertThat(violations(new PhoneVerifyRequest("c", "123456"))).isEmpty();
	}

	// == Coverage ==

}
