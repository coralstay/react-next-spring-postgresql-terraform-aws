// ---
// title: PasswordPolicyTest
// description: 비밀번호 정책 검증기(8자 이상·UTF-8 72바이트 이하·문자와 숫자 포함)의 경계값과 Emails 정규화를 확인하는 단위 테스트
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 카드 AC 1(경계값). 비밀번호 정책은 글자 수가 아니라 바이트로 상한을 잰다(BCrypt 72바이트). 한글처럼 멀티바이트가 섞인 경계와
//   7·8자 경계는 SignupTest(통합)의 몇 가지 값으로만 확인됐다.
// [동작] 준비: PasswordPolicy.Validator 직접 생성 → 실행: isValid(값, null) → 단언: 참·거짓. Emails.normalize 는 공백·대소문자·null.
// [확인] 이 파일. 실행: ./scripts/vm.sh run 'cd backend && ./gradlew test -PtestLayer=unit --tests "com.example.board.auth.*"'.
//   마지막 실행 결과는 TASK-72 카드 노트.
// [한계] Bean Validation 이 요청 본문에 이 검증기를 붙이는 것(400 validation + fields)은 AuthControllerWebMvcTest 가 본다.
// TASK-72: 비밀번호 정책 경계값·이메일 정규화 단위 테스트
package com.example.board.auth.local;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

// == AC/DoD ==
/** TASK-72#1 비밀번호 정책 경계값. */
class PasswordPolicyTest {

	final PasswordPolicy.Validator validator = new PasswordPolicy.Validator();

	@ParameterizedTest(name = "TASK-72#1 통과: {0}")
	@ValueSource(strings = { "abcdefg1", "1234567a", "비밀번호는여덟자1", "pass word 1" })
	@DisplayName("TASK-72#1 8자 이상·문자와 숫자 포함이면 통과(한글 문자도 문자다)")
	void valid(String value) {
		assertThat(validator.isValid(value, null)).isTrue();
	}

	@ParameterizedTest(name = "TASK-72#1 거절: [{0}]")
	@ValueSource(strings = { "abcdef1", "abcdefgh", "12345678", "", "        " })
	@DisplayName("TASK-72#1 7자, 숫자 없음, 문자 없음, 빈 값은 거절")
	void invalid(String value) {
		assertThat(validator.isValid(value, null)).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 null 은 거절")
	void nullIsInvalid() {
		assertThat(validator.isValid(null, null)).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 바이트 경계: ASCII 72바이트는 통과·73바이트는 거절, 한글 24자(72바이트)+숫자는 거절")
	void byteBoundary() {
		String ascii72 = "a".repeat(71) + "1";
		assertThat(validator.isValid(ascii72, null)).isTrue();
		assertThat(validator.isValid(ascii72 + "b", null)).isFalse();
		assertThat(validator.isValid("가".repeat(23) + "1a", null)).isTrue();
		assertThat(validator.isValid("가".repeat(24) + "1", null)).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 글자 수는 코드 포인트로 센다: 이모지 6개 + a1 = 8자(7자면 거절)")
	void lengthCountsCodePoints() {
		assertThat(validator.isValid("😀😀😀😀😀😀a1", null)).isTrue();
		assertThat(validator.isValid("😀😀😀😀😀a1", null)).isFalse();
	}

	@Test
	@DisplayName("TASK-72#1 TASK-3#B1 이메일 정규화: 앞뒤 공백 제거·소문자, null 은 null")
	void emailNormalize() {
		assertThat(Emails.normalize("  Mixed.Case@Example.COM \t")).isEqualTo("mixed.case@example.com");
		assertThat(Emails.normalize(null)).isNull();
		assertThat("a@b.co").matches(Emails.SHAPE);
		assertThat("a@b").doesNotMatch(Emails.SHAPE);
		assertThat("a b@c.d").doesNotMatch(Emails.SHAPE);
	}

	// == Coverage ==

}
