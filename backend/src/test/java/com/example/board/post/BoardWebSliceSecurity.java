// ---
// title: BoardWebSliceSecurity
// description: 게시판 컨트롤러 @WebMvcTest 슬라이스용 최소 보안 설정 — 운영 SecurityConfig 의 공개 GET·CSRF(spa, 쿠키 저장소)·JSON 401/403·메서드 보안(@ownership)만 옮겨 둔다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-72
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
// [왜] 운영 SecurityConfig 는 JwtTokenService·UserRepository·OAuth2 로그인·Spring Session 필터를 같이 요구해 @WebMvcTest 슬라이스에 그대로
//   올리면 슬라이스가 사실상 전체 기동이 된다(카드 AC 2). 컨트롤러 슬라이스가 확인할 것은 HTTP 계약 — 공개 GET 은 익명 허용, 쓰기는 인증 + CSRF,
//   401/403 은 같은 JSON 오류 모양, @PreAuthorize("@ownership...") 는 404 → 403 순서 — 뿐이라 그 부분만 옮겼다.
// [동작] SecurityFilterChain: CSRF spa() + CookieCsrfTokenRepository, 공개 GET(/posts, /posts/*, /posts/*/comments, /categories, /tags) permitAll,
//   나머지 authenticated, 401/403 은 운영 JsonSecurityErrorHandler. @EnableMethodSecurity + 운영 OwnershipChecker(@ownership) 를 등록한다.
// [확인] PostControllerSliceTest·CommentControllerSliceTest·TagControllerSliceTest·CategoryControllerSliceTest 가 @Import 해서 쓴다.
// [한계] 운영 체인의 CurrentUserFilter(DB 최신 역할·상태)·정지/제한 세션 쓰기 필터·Bearer JWT·세션 저장소는 없다 — 그것은 통합 테스트
//   (보안 매트릭스·AdminSecurityMatrixTest)가 계속 맡는다. 공개 GET 목록은 SecurityConfig.PUBLIC_GETS(패키지 전용)를 손으로 옮긴 것이라,
//   거기에 경로가 늘면 이 파일도 같이 고쳐야 한다.
// TASK-72: 게시판 컨트롤러 슬라이스용 최소 보안 설정(테스트 도우미, 테스트 메서드 없음)
package com.example.board.post;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.csrf.CookieCsrfTokenRepository;

import com.example.board.security.JsonSecurityErrorHandler;
import com.example.board.security.OwnershipChecker;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 게시판 컨트롤러 슬라이스 공용 보안 설정. 다른 게시판 패키지(comment·tag·category)의 슬라이스도 @Import 한다. */
@TestConfiguration(proxyBeanMethods = false)
@EnableWebSecurity
@EnableMethodSecurity
@Import(OwnershipChecker.class)
public class BoardWebSliceSecurity {

	@Bean
	SecurityFilterChain boardSliceSecurityFilterChain(HttpSecurity http) throws Exception {
		JsonSecurityErrorHandler errors = new JsonSecurityErrorHandler();
		http.csrf(csrf -> csrf.spa().csrfTokenRepository(CookieCsrfTokenRepository.withHttpOnlyFalse()))
			.requestCache(cache -> cache.disable())
			.formLogin(AbstractHttpConfigurer::disable)
			.httpBasic(AbstractHttpConfigurer::disable)
			.logout(AbstractHttpConfigurer::disable)
			.exceptionHandling(exceptions -> exceptions.authenticationEntryPoint(errors).accessDeniedHandler(errors))
			.authorizeHttpRequests(authorize -> authorize
				.requestMatchers(HttpMethod.GET, "/posts", "/posts/*", "/categories", "/tags", "/posts/*/comments")
				.permitAll()
				.requestMatchers("/error")
				.permitAll()
				.anyRequest()
				.authenticated());
		return http.build();
	}

}
