// ---
// title: OpenApiContract
// description: springdoc 이 만든 OpenAPI 스펙을 계약 파일(contract/openapi.json)로 다듬는 도우미 — 오류 본문 스키마·오류 코드 목록(소스 스캔)·응답 필수/널 규칙·결정적 직렬화·스키마 이름 충돌 검사
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-73
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 프론트의 MSW 모의는 손으로 써서 백엔드가 필드·오류 코드를 바꿔도 양쪽 테스트가 모두 통과했다(TASK-73). springdoc 의 기본 스펙은
//   오류 응답을 모르고, 응답 필드를 모두 선택(optional)으로 두며, 서버 주소가 들어가 커밋해 비교하기에 맞지 않다.
// [동작] 입력: springdoc /v3/api-docs JSON 바이트, src/main/java 경로 → 처리: servers 제거·info 고정, ErrorCode(소스에서 찾은 오류 코드 enum)·
//   ErrorResponse 스키마 추가, 모든 연산에 default 오류 응답, 응답 쪽 스키마는 모든 필드 필수 + 알려진 널 필드만 null 허용 + 모르는 필드 금지,
//   요청 쪽 스키마는 모르는 필드 금지 + 필수가 아닌 필드 null 허용 → 출력: 키를 정렬한 2칸 들여쓰기 JSON 문자열(끝에 줄바꿈).
// [확인] OpenApiContractRulesTest(단위 — 스캔 규칙·정렬·필수/널·변이), OpenApiContractTest(통합 — 실제 스펙과 커밋 파일 비교).
// [한계] 오류 코드는 소스 문자열 규칙(ApiException·ApiErrors·보안 핸들러·상태표)으로 찾는다 — 다른 모양으로 코드를 만들면 놓친다.
//   널 필드 목록(NULLABLE_RESPONSE_FIELDS)은 손으로 적는다 — 백엔드가 새로 null 을 내기 시작하면 이 목록을 같이 고쳐야 한다.
//   정렬 순서처럼 스키마에 없는 의미는 계약이 못 잡는다(E2E·통합 몫).
// TASK-73: 계약 스펙 다듬기·오류 코드 스캔·결정적 직렬화 도우미(테스트 도우미, 테스트 메서드 없음)
package com.example.board.contract;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.SortedMap;
import java.util.SortedSet;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Stream;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.JsonNodeFactory;
import tools.jackson.databind.node.ObjectNode;

// == AC/DoD ==
// (도우미 — 테스트 없음)
// == Coverage ==

/** 계약 스펙 다듬기·오류 코드 스캔·직렬화. 상태가 없다(모두 static). */
final class OpenApiContract {

	static final String REGENERATE_HINT = "make contract-update";

	/** 응답 본문에서 null 이 될 수 있는 필드(스키마 → 필드). 근거는 각 레코드를 만드는 코드다. */
	static final Map<String, Set<String>> NULLABLE_RESPONSE_FIELDS = Map.ofEntries(  // ---- 1
			Map.entry("PostSummary", Set.of("category")), Map.entry("PostDetail", Set.of("category")),
			Map.entry("CommentResponse", Set.of("content", "author")),
			Map.entry("AdminPostResponse", Set.of("hiddenAt", "deletedAt")),
			Map.entry("AdminUserResponse", Set.of("email", "phone")),
			Map.entry("SuspendResponse", Set.of("email", "phone")),
			Map.entry("AdminActionResponse", Set.of("adminNickname", "reason")),
			Map.entry("UserSummary", Set.of("email")), Map.entry("IdentityResponse", Set.of("email")));

	private static final JsonMapper JSON = JsonMapper.builder().build();

	private static final JsonNodeFactory NODES = JsonNodeFactory.instance;

	private static final String SCHEMAS = "#/components/schemas/";

	private OpenApiContract() {
	}

	// ---------------------------------------------------------------- 오류 코드 스캔

	private static final String TOKEN = "(\"[a-z0-9_]+\"|[A-Z][A-Za-z0-9_]*(?:\\.[A-Z][A-Z0-9_]*)?)(?= ?[,)])";

	/** 오류 코드가 두 번째 인자(상태 다음)로 들어가는 자리. 공백은 한 칸으로 접은 소스에 건다. */
	static final List<Pattern> CODE_SITES = List.of(  // ---- 2
			Pattern.compile("new ApiException\\( ?[\\w.]+(?:\\(\\))? ?, ?" + TOKEN),
			Pattern.compile("ApiErrors\\.(?:response|body)\\( ?[\\w.]+(?:\\(\\))? ?, ?" + TOKEN),
			Pattern.compile("\\b\\w+\\( ?HttpStatus\\.[A-Z_]+ ?, ?" + TOKEN),
			Pattern.compile("\\bwrite\\( ?response ?, ?HttpStatus\\.[A-Z_]+ ?, ?" + TOKEN),
			Pattern.compile("Map\\.entry\\( ?\\d+ ?, ?" + TOKEN + " ?\\)"));

	private static final Pattern CONSTANT = Pattern
		.compile("static final String ([A-Z][A-Z0-9_]*) ?= ?\"([^\"]*)\" ?;");

	private static final Pattern SNAKE = Pattern.compile("[a-z][a-z0-9]*(?:_[a-z0-9]+)*");

	/** 스캔 결과: 찾은 코드와, 상수를 풀지 못한 자리(있으면 규칙을 고쳐야 한다). */
	record ScanResult(SortedSet<String> codes, List<String> unresolved) {
	}

	/** OAuth 콜백 리다이렉트 ?error= 코드가 들어가는 자리: 리다이렉트 도우미 인자, OAuth2Error 생성(실패 핸들러가 그 코드를 그대로 넘긴다). */
	static final List<Pattern> OAUTH_SITES = List.of(Pattern.compile("\\b(?:loginFailed|linkFailed)\\( ?" + TOKEN),
			Pattern.compile("new OAuth2Error\\( ?" + TOKEN));

	/**
	 * Spring Security OAuth2 클라이언트가 클래스 안 문자열로 만드는 콜백 코드(OAuth2ErrorCodes 밖) → 그 문자열이 들어 있는 클래스. 버전이 올라 클래스에서 빠지면
	 * {@link #oauthCallbackCodes} 가 실패한다(바이트코드 상수 풀 검사).
	 */
	static final Map<String, String> OAUTH_SPRING_CODES = Map.of(  // ---- 3
			"authorization_request_not_found", "org/springframework/security/oauth2/client/web/OAuth2LoginAuthenticationFilter.class",
			"client_registration_not_found", "org/springframework/security/oauth2/client/web/OAuth2LoginAuthenticationFilter.class",
			"invalid_state_parameter",
			"org/springframework/security/oauth2/client/authentication/OAuth2AuthorizationCodeAuthenticationProvider.class",
			"invalid_id_token",
			"org/springframework/security/oauth2/client/oidc/authentication/OidcAuthorizationCodeAuthenticationProvider.class",
			"invalid_nonce",
			"org/springframework/security/oauth2/client/oidc/authentication/OidcAuthorizationCodeAuthenticationProvider.class",
			"invalid_token_response",
			"org/springframework/security/oauth2/client/endpoint/AbstractRestClientOAuth2AccessTokenResponseClient.class",
			"invalid_user_info_response", "org/springframework/security/oauth2/client/userinfo/DefaultOAuth2UserService.class");

	/**
	 * OAuth 콜백 ?error= 로 나갈 수 있는 코드: 백엔드 소스(OAUTH_SITES + 실패 핸들러 기본 코드), Spring Security OAuth2ErrorCodes 상수(리플렉션),
	 * OAUTH_SPRING_CODES(클래스에 그 문자열이 있는지 확인). 풀지 못한 자리가 있거나 Spring 클래스에서 문자열이 사라지면 IllegalStateException.
	 */
	static SortedSet<String> oauthCallbackCodes(Path mainJava) {
		ScanResult scan = scanSources(readSources(mainJava), OAUTH_SITES);
		if (!scan.unresolved().isEmpty()) {
			throw new IllegalStateException("OAuth 콜백 코드 자리의 상수를 풀지 못했다: " + scan.unresolved());
		}
		SortedSet<String> codes = new TreeSet<>(scan.codes());
		codes.add(com.example.board.auth.oauth.OAuth2LoginFailureHandler.GENERIC);
		for (java.lang.reflect.Field field : org.springframework.security.oauth2.core.OAuth2ErrorCodes.class.getFields()) {
			if (field.getType() == String.class && java.lang.reflect.Modifier.isStatic(field.getModifiers())) {
				try {
					codes.add((String) field.get(null));
				}
				catch (IllegalAccessException ex) {
					throw new IllegalStateException(ex);
				}
			}
		}
		OAUTH_SPRING_CODES.forEach((code, resource) -> {
			try (java.io.InputStream in = OpenApiContract.class.getClassLoader().getResourceAsStream(resource)) {
				if (in == null || !new String(in.readAllBytes(), java.nio.charset.StandardCharsets.ISO_8859_1).contains(code)) {
					throw new IllegalStateException(resource + " 에 OAuth 코드 " + code + " 가 없다 — Spring Security 가 바뀌었다, OAUTH_SPRING_CODES 를 고친다");
				}
			}
			catch (IOException ex) {
				throw new UncheckedIOException(ex);
			}
			codes.add(code);
		});
		return codes;
	}

	/** src/main/java 아래 .java 소스에서 오류 코드를 찾는다. */
	static ScanResult scanErrorCodes(Path mainJava) {
		return scanSources(readSources(mainJava));
	}

	private static Map<String, String> readSources(Path mainJava) {
		Map<String, String> sources = new TreeMap<>();
		try (Stream<Path> files = Files.walk(mainJava)) {
			for (Path file : files.filter(f -> f.toString().endsWith(".java")).sorted().toList()) {
				sources.put(file.getFileName().toString().replace(".java", ""), Files.readString(file));
			}
		}
		catch (IOException ex) {
			throw new UncheckedIOException(ex);
		}
		return sources;
	}

	/** 클래스 이름(파일 이름) → 소스. 테스트가 합성 소스로도 부른다. */
	static ScanResult scanSources(Map<String, String> sources) {
		return scanSources(sources, CODE_SITES);
	}

	static ScanResult scanSources(Map<String, String> sources, List<Pattern> sites) {
		Map<String, Map<String, String>> byClass = new HashMap<>();
		Map<String, Set<String>> byName = new HashMap<>();
		Map<String, String> flat = new TreeMap<>();
		sources.forEach((cls, src) -> {
			String text = flatten(src);
			flat.put(cls, text);
			Matcher m = CONSTANT.matcher(text);
			while (m.find()) {
				byClass.computeIfAbsent(cls, k -> new HashMap<>()).put(m.group(1), m.group(2));
				byName.computeIfAbsent(m.group(1), k -> new TreeSet<>()).add(m.group(2));
			}
		});
		SortedSet<String> codes = new TreeSet<>();
		Map<String, String> unresolved = new TreeMap<>();
		flat.forEach((cls, text) -> {
			for (Pattern site : sites) {
				Matcher m = site.matcher(text);
				while (m.find()) {
					String value = resolve(m.group(1), cls, byClass, byName);
					if (value == null) {
						unresolved.putIfAbsent(cls + "@" + m.start(1), cls + ": " + m.group());  // ---- 4
					}
					else if (SNAKE.matcher(value).matches()) {
						codes.add(value);
					}
				}
			}
		});
		return new ScanResult(codes, List.copyOf(unresolved.values()));
	}

	private static String resolve(String token, String cls, Map<String, Map<String, String>> byClass,
			Map<String, Set<String>> byName) {
		if (token.startsWith("\"")) {
			return token.substring(1, token.length() - 1);
		}
		int dot = token.indexOf('.');
		if (dot > 0) {
			return byClass.getOrDefault(token.substring(0, dot), Map.of()).get(token.substring(dot + 1));
		}
		String local = byClass.getOrDefault(cls, Map.of()).get(token);
		if (local != null) {
			return local;
		}
		Set<String> candidates = byName.getOrDefault(token, Set.of());
		return candidates.size() == 1 ? candidates.iterator().next() : null;  // ---- 5
	}

	/** 주석을 빼고 공백을 한 칸으로 접는다(인자가 여러 줄에 걸친 호출도 한 줄 규칙으로 잡는다). 문자열·문자 리터럴 속 주석 기호는 그대로 둔다. */
	static String flatten(String source) {  // ---- 6
		StringBuilder out = new StringBuilder();
		int n = source.length();
		int i = 0;
		while (i < n) {
			char c = source.charAt(i);
			if (c == '/' && i + 1 < n && source.charAt(i + 1) == '/') {
				while (i < n && source.charAt(i) != '\n') {
					i++;
				}
				out.append(' ');
			}
			else if (c == '/' && i + 1 < n && source.charAt(i + 1) == '*') {
				int close = source.indexOf("*/", i + 2);
				i = close < 0 ? n : close + 2;
				out.append(' ');
			}
			else if (source.startsWith("\"\"\"", i)) {
				int close = source.indexOf("\"\"\"", i + 3);
				int stop = close < 0 ? n : close + 3;
				out.append(source, i, stop);
				i = stop;
			}
			else if (c == '"' || c == '\'') {
				int j = i + 1;
				while (j < n && source.charAt(j) != c) {
					j += source.charAt(j) == '\\' ? 2 : 1;
				}
				out.append(source, i, Math.min(j + 1, n));
				i = j + 1;
			}
			else {
				out.append(c);
				i++;
			}
		}
		return out.toString().replaceAll("\\s+", " ");
	}

	// ---------------------------------------------------------------- 스펙 다듬기

	/** springdoc 원본 → 계약 스펙(정렬 전 트리). OAuth 콜백 코드 없이(단위 테스트의 합성 스펙). */
	static ObjectNode shape(byte[] raw, SortedSet<String> errorCodes) {
		return shape(raw, errorCodes, new TreeSet<>());
	}

	/** springdoc 원본 → 계약 스펙(정렬 전 트리). oauthCodes 는 OAuth 콜백 ?error= 코드(OAuthCallbackErrorCode). */
	static ObjectNode shape(byte[] raw, SortedSet<String> errorCodes, SortedSet<String> oauthCodes) {
		ObjectNode spec = (ObjectNode) JSON.readTree(raw);
		spec.remove("servers");
		ObjectNode info = spec.putObject("info");
		info.put("title", "board API");
		info.put("version", "contract");
		info.put("description", "생성 파일 — 손으로 고치지 않는다. 백엔드 OpenApiContractTest 가 만들고 " + REGENERATE_HINT
				+ " 로 다시 만든다(TASK-73).");
		ObjectNode schemas = spec.withObject("/components").withObject("/schemas");
		addErrorSchemas(schemas, errorCodes);
		if (!oauthCodes.isEmpty()) {
			ObjectNode oauth = schemas.putObject("OAuthCallbackErrorCode");
			oauth.put("type", "string");
			oauth.put("description", "OAuth 로그인·계정 연결 콜백 리다이렉트의 ?error= 코드(JSON 오류 본문이 아니다) — 백엔드 핸들러 상수, "
					+ "Spring Security OAuth2ErrorCodes, Spring 클라이언트 내부 코드(OAUTH_SPRING_CODES).");
			ArrayNode values = oauth.putArray("enum");
			oauthCodes.forEach(values::add);
		}
		ObjectNode paths = (ObjectNode) spec.get("paths");
		Set<String> responseSide = new TreeSet<>();
		Set<String> requestSide = new TreeSet<>();
		for (Map.Entry<String, JsonNode> path : paths.properties()) {
			for (Map.Entry<String, JsonNode> op : path.getValue().properties()) {
				ObjectNode operation = (ObjectNode) op.getValue();
				operation.put("operationId", operationId(op.getKey(), path.getKey()));  // ---- 7
				ObjectNode responses = operation.withObject("/responses");
				for (Map.Entry<String, JsonNode> response : responses.properties()) {
					if (response.getKey().startsWith("2")) {
						collectRefs(response.getValue(), responseSide);
						JsonNode inline = response.getValue().at("/content/application~1json/schema");
						if (inline.isObject() && inline.has("properties")) {
							tightenResponse("(인라인 " + op.getKey() + " " + path.getKey() + ")", (ObjectNode) inline);
						}
					}
				}
				responses.set("default", errorResponse());
				if (operation.has("requestBody")) {
					collectRefs(operation.get("requestBody"), requestSide);
				}
			}
		}
		closeOver(responseSide, schemas);
		closeOver(requestSide, schemas);
		for (String name : responseSide) {
			tightenResponse(name, (ObjectNode) schemas.get(name));
		}
		for (String name : requestSide) {
			tightenRequest((ObjectNode) schemas.get(name));
		}
		return spec;
	}

	/** 메서드 + 경로로 만든 operationId(예: GET /posts/{id} → getPostsById). springdoc 은 이름이 겹치면 list_1 처럼 번호를 붙여 순서에 따라 바뀐다. */
	static String operationId(String method, String path) {
		StringBuilder out = new StringBuilder(method.toLowerCase(java.util.Locale.ROOT));
		for (String segment : path.split("/")) {
			if (segment.isEmpty()) {
				continue;
			}
			boolean param = segment.startsWith("{") && segment.endsWith("}");
			String word = param ? "By-" + segment.substring(1, segment.length() - 1) : segment;
			for (String part : word.split("[-_.]")) {
				if (!part.isEmpty()) {
					out.append(Character.toUpperCase(part.charAt(0))).append(part.substring(1));
				}
			}
		}
		return out.toString();
	}

	/**
	 * 2xx JSON 응답 중 모양이 없는 스키마(properties·$ref 가 없는 object, 그런 것을 담은 배열·oneOf)의 "METHOD 경로 상태" 목록. 이런 응답은 MSW·실제 응답
	 * 검사가 아무것도 보지 못한다.
	 */
	static List<String> untypedResponses(JsonNode spec) {
		List<String> out = new ArrayList<>();
		spec.path("paths").properties().forEach(path -> path.getValue().properties().forEach(op -> op.getValue()
			.path("responses")
			.properties()
			.forEach(response -> {
				JsonNode schema = response.getValue().at("/content/application~1json/schema");
				if (response.getKey().startsWith("2") && !schema.isMissingNode() && !typed(schema)) {
					out.add(op.getKey().toUpperCase(java.util.Locale.ROOT) + " " + path.getKey() + " " + response.getKey());
				}
			})));
		return out;
	}

	private static boolean typed(JsonNode schema) {
		if (schema.has("$ref") || schema.has("properties")) {
			return true;
		}
		for (String key : new String[] { "oneOf", "anyOf" }) {
			if (schema.has(key)) {
				for (JsonNode member : schema.get(key)) {
					if (!typed(member) && !"null".equals(member.path("type").asString(""))) {
						return false;
					}
				}
				return true;
			}
		}
		if (schema.has("items")) {
			return typed(schema.get("items"));
		}
		return false;
	}

	private static void addErrorSchemas(ObjectNode schemas, SortedSet<String> errorCodes) {
		ObjectNode code = schemas.putObject("ErrorCode");
		code.put("type", "string");
		code.put("description", "백엔드가 오류 본문 error 에 싣는 코드 전부(소스 스캔, docs/api.md 오류 응답). 표에 없는 상태는 http_<상태>.");
		ArrayNode values = code.putArray("enum");
		errorCodes.forEach(values::add);
		ObjectNode body = schemas.putObject("ErrorResponse");
		body.put("type", "object");
		body.put("description", "모든 오류 응답 본문 {status, error, message, fields?} (TASK-20, common.ApiErrors).");
		body.put("additionalProperties", false);
		ArrayNode required = body.putArray("required");
		required.add("error").add("message").add("status");
		ObjectNode props = body.putObject("properties");
		props.putObject("status").put("type", "integer").put("format", "int32");
		ArrayNode anyOf = props.putObject("error").putArray("anyOf");
		anyOf.addObject().put("$ref", SCHEMAS + "ErrorCode");
		anyOf.addObject().put("type", "string").put("pattern", "^http_[0-9]{3}$");
		props.putObject("message").put("type", "string");
		ObjectNode fields = props.putObject("fields");
		fields.put("type", "object");
		fields.putObject("additionalProperties").put("type", "string");
	}

	private static ObjectNode errorResponse() {
		ObjectNode response = NODES.objectNode();
		response.put("description", "오류(docs/api.md 오류 응답)");
		response.putObject("content").putObject("application/json").putObject("schema").put("$ref",
				SCHEMAS + "ErrorResponse");
		return response;
	}

	private static void collectRefs(JsonNode node, Set<String> into) {
		if (node.isObject()) {
			JsonNode ref = node.get("$ref");
			if (ref != null && ref.isString() && ref.asString().startsWith(SCHEMAS)) {
				into.add(ref.asString().substring(SCHEMAS.length()));
			}
			for (JsonNode child : node) {
				collectRefs(child, into);
			}
		}
		else if (node.isArray()) {
			for (JsonNode child : node) {
				collectRefs(child, into);
			}
		}
	}

	private static void closeOver(Set<String> names, ObjectNode schemas) {
		Deque<String> todo = new ArrayDeque<>(names);
		while (!todo.isEmpty()) {
			Set<String> found = new TreeSet<>();
			collectRefs(schemas.path(todo.pop()), found);
			for (String name : found) {
				if (names.add(name)) {
					todo.push(name);
				}
			}
		}
	}

	/** 응답: Jackson 은 레코드 필드를 null 이어도 모두 쓴다 → 모두 필수. 알려진 널 필드만 null 허용. 모르는 필드 금지. */
	private static void tightenResponse(String name, ObjectNode schema) {
		JsonNode props = schema.get("properties");
		if (props == null) {
			return;
		}
		Set<String> nullable = NULLABLE_RESPONSE_FIELDS.getOrDefault(name, Set.of());
		ArrayNode required = schema.putArray("required");
		new TreeSet<>(props.propertyNames()).forEach(required::add);
		for (String field : new TreeSet<>(nullable)) {
			if (!props.has(field)) {
				throw new IllegalStateException(
						"NULLABLE_RESPONSE_FIELDS 의 " + name + "." + field + " 가 스펙에 없다 — 목록을 고친다");
			}
			makeNullable((ObjectNode) props, field);
		}
		schema.put("additionalProperties", false);
	}

	/** 요청: 모르는 필드는 400(InputIntegrityConfiguration) → 금지. 필수가 아닌 필드는 null 을 보내도 생략과 같다 → null 허용. */
	private static void tightenRequest(ObjectNode schema) {
		JsonNode props = schema.get("properties");
		if (props == null) {
			return;
		}
		Set<String> required = new HashSet<>();
		schema.path("required").forEach(r -> required.add(r.asString()));
		for (String field : new TreeSet<>(props.propertyNames())) {
			if (!required.contains(field)) {
				makeNullable((ObjectNode) props, field);
			}
		}
		schema.put("additionalProperties", false);
	}

	private static void makeNullable(ObjectNode props, String field) {
		ObjectNode prop = (ObjectNode) props.get(field);
		if (prop.has("$ref")) {  // ---- 8
			ObjectNode wrapped = NODES.objectNode();
			ArrayNode oneOf = wrapped.putArray("oneOf");
			oneOf.addObject().put("$ref", prop.get("$ref").asString());
			oneOf.addObject().put("type", "null");
			props.set(field, wrapped);
			return;
		}
		JsonNode type = prop.get("type");
		if (type != null && type.isString()) {
			prop.putArray("type").add(type.asString()).add("null");
		}
		else if (type != null && type.isArray()) {
			boolean hasNull = false;
			for (JsonNode t : type) {
				hasNull |= "null".equals(t.asString());
			}
			if (!hasNull) {
				((ArrayNode) type).add("null");
			}
		}
	}

	// ---------------------------------------------------------------- 직렬화·비교

	/** 키를 정렬하고 required 배열도 정렬한 2칸 들여쓰기 JSON(끝 줄바꿈). 같은 입력이면 같은 바이트다. */
	static String canonical(JsonNode node) {
		StringBuilder out = new StringBuilder();
		write(node, null, 0, out);
		return out.append('\n').toString();
	}

	private static void write(JsonNode node, String key, int depth, StringBuilder out) {
		String pad = "  ".repeat(depth + 1);
		if (node.isObject()) {
			SortedMap<String, JsonNode> sorted = new TreeMap<>();
			node.properties().forEach(e -> sorted.put(e.getKey(), e.getValue()));
			if (sorted.isEmpty()) {
				out.append("{}");
				return;
			}
			out.append("{\n");
			int i = 0;
			for (Map.Entry<String, JsonNode> e : sorted.entrySet()) {
				out.append(pad).append(JSON.writeValueAsString(e.getKey())).append(": ");
				write(e.getValue(), e.getKey(), depth + 1, out);
				out.append(++i < sorted.size() ? ",\n" : "\n");
			}
			out.append("  ".repeat(depth)).append('}');
		}
		else if (node.isArray()) {
			List<JsonNode> items = new ArrayList<>();
			node.forEach(items::add);
			if ("required".equals(key)) {  // ---- 9
				items.sort((a, b) -> a.asString().compareTo(b.asString()));
			}
			if (items.isEmpty()) {
				out.append("[]");
				return;
			}
			out.append("[\n");
			for (int i = 0; i < items.size(); i++) {
				out.append(pad);
				write(items.get(i), null, depth + 1, out);
				out.append(i + 1 < items.size() ? ",\n" : "\n");
			}
			out.append("  ".repeat(depth)).append(']');
		}
		else {
			out.append(JSON.writeValueAsString(node));
		}
	}

	/** 두 스펙 텍스트의 첫 차이 몇 줄(실패 메시지용). 같으면 빈 문자열. */
	static String firstDifferences(String expected, String actual, int max) {
		String[] a = expected.split("\n", -1);
		String[] b = actual.split("\n", -1);
		Map<Integer, String> diffs = new LinkedHashMap<>();
		for (int i = 0; i < Math.max(a.length, b.length) && diffs.size() < max; i++) {
			String left = i < a.length ? a[i] : "<없음>";
			String right = i < b.length ? b[i] : "<없음>";
			if (!left.equals(right)) {
				diffs.put(i + 1, "  " + (i + 1) + "행 커밋: " + left.strip() + "\n  " + (i + 1) + "행 생성: " + right.strip());
			}
		}
		return String.join("\n", diffs.values());
	}

	/** 스키마 이름이 겹치는 레코드(이름 → 클래스들). springdoc 은 같은 이름을 하나로 합쳐 한쪽 모양을 잃는다. */
	static Map<String, List<String>> collisions(Map<String, List<Class<?>>> recordsByName, Set<String> schemaNames) {
		Map<String, List<String>> out = new TreeMap<>();
		recordsByName.forEach((name, classes) -> {
			if (classes.size() > 1 && schemaNames.contains(name)) {
				out.put(name, classes.stream().map(Class::getName).sorted().toList());
			}
		});
		return out;
	}

}

// ======== 노트 ========
// 1 널 필드 목록
//   설명: springdoc 은 레코드 필드의 null 가능성을 모른다. 레코드를 만드는 코드에서 null 이 들어가는 필드만 적는다: 카테고리 없는 글(category),
//   삭제된 댓글(content·author, CommentResponse.of), 숨김·삭제 전 시각(AdminPostResponse), 휴대폰 전용·소셜 계정(email·phone),
//   탈퇴 등으로 이름을 못 찾은 관리자(adminNickname, AdminActionController), 사유 없는 조치(reason). 스펙에 없는 필드를 적으면 실패한다.
//   관련: frontend/src/lib/board.ts·admin.ts·auth.ts·identities.ts 의 | null 필드
// 2 오류 코드 자리
//   설명: ApiException 생성(상태, 코드, …), ApiErrors.response/body(상태, 코드, …), 상태 상수를 첫 인자로 받는 모든 호출(super·linkError 등),
//   보안 핸들러 write(response, 상태, 코드, …), 상태 → 코드 표 Map.entry(상태, 코드). 두 번째 인자가 문자열 상수면 같은 파일 → 클래스 이름 → 유일한 이름 순으로 푼다.
//   소문자 변수(error·ex.getError())는 동적 값이라 건너뛴다 — 그 값의 출처는 다른 자리에서 잡힌다.
// 3 Spring 이 만드는 OAuth 코드
//   설명: OAuth2ErrorCodes 에 없는 Spring Security 클라이언트 코드(인가 요청 없음·state 불일치·ID 토큰 검증 실패 등)는 클래스 안 문자열이라 리플렉션으로
//   꺼낼 수 없다. 코드 → 그 문자열을 담은 클래스를 적고, 클래스 바이트(상수 풀, UTF-8)에 그 문자열이 있는지 본다 — 업그레이드로 사라지면 실패한다.
//   OIDC 제공자가 직접 주는 코드(login_required·consent_required·interaction_required)는 백엔드·Spring 어디에도 없어 프론트 테스트의 수동 목록에 둔다.

// 4 같은 자리 한 번만
//   설명: new ApiException(HttpStatus.X, …) 은 첫 규칙과 '상태를 첫 인자로 받는 호출' 규칙에 모두 걸린다. 코드 인자의 위치로 묶어 한 번만 보고한다.
// 5 이름만 같은 상수
//   설명: NOT_FOUND 처럼 여러 클래스에 같은 이름이 있고 같은 파일에도 없으면 어느 값인지 모른다 → unresolved 로 돌려 테스트가 실패한다.
// 6 주석 떼기
//   설명: 정규식으로 /* */ 를 먼저 지우면 줄 주석이나 문자열 속 "/*"(예: 경로 /api/*, 미디어 타입 */*)에서 시작해 코드를 통째로 지웠다(PhoneAuthController 실측).
//   문자 하나씩 읽어 문자열·문자 리터럴 안은 그대로 두고 그 밖의 // 줄 주석과 /* */ 블록 주석만 공백 하나로 바꾼다. 텍스트 블록(""")은 빈 문자열 둘과 한 문자열로 읽힌다 — 코드 규칙에는 영향이 없다.
// 7 operationId 다시 짓기
//   설명: springdoc 은 메서드 이름을 operationId 로 쓰고 겹치면 list_1·create_2 처럼 번호를 붙인다 — 컨트롤러 등록 순서가 바뀌면 번호가 바뀌어
//   스펙·생성 타입이 의미 없이 흔들렸다(TASK-73 리뷰). 메서드 + 경로(경로 변수는 By<이름>)로 지어 같은 연산은 늘 같은 이름이다.
// 8 $ref 의 null 허용
//   설명: OpenAPI 3.1 에서 $ref 옆의 type 은 무시될 수 있어 oneOf [$ref, null] 로 감싼다. openapi-typescript 는 X | null 로 만든다.
// 9 required 정렬
//   설명: springdoc 은 required 를 리플렉션 순서로 낸다(JVM 마다 다를 수 있다). 다른 배열(enum·parameters·oneOf)은 의미 있는 순서라 그대로 둔다.
