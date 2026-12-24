plugins {
	java
	id("org.springframework.boot") version "4.1.1"
	id("io.spring.dependency-management") version "1.1.7"
	// 코드 품질 (TASK-67#4): make sonar-scan 이 ./gradlew -Pcoverage test jacocoTestReport sonar 로 부른다
	jacoco
	id("org.sonarqube") version "7.5.0.8588"
	// TASK-74#3 변이 테스트(make test-mutation 만 부른다 — make test 의 gradle test 에는 걸리지 않는다). 1.19.0 은 Gradle 9 를 지원하는 줄
	id("info.solidsoft.pitest") version "1.19.0"
}

group = "com.example"
version = "0.0.1-SNAPSHOT"

java {
	toolchain {
		languageVersion = JavaLanguageVersion.of(25)
	}
}

repositories {
	mavenCentral()
}

dependencies {
	implementation("org.springframework.boot:spring-boot-starter-actuator")
	implementation("org.springframework.boot:spring-boot-starter-data-jpa")
	implementation("org.springframework.boot:spring-boot-starter-flyway")
	implementation("org.springframework.boot:spring-boot-starter-security")
	implementation("org.springframework.boot:spring-boot-starter-security-oauth2-client")
	implementation("org.springframework.boot:spring-boot-starter-security-oauth2-resource-server")
	implementation("org.springframework.boot:spring-boot-starter-session-jdbc")
	implementation("org.springframework.boot:spring-boot-starter-validation")
	implementation("org.springframework.boot:spring-boot-starter-webmvc")
	implementation("org.flywaydb:flyway-database-postgresql")
	// 휴대폰 번호 E.164 정규화 (TASK-7#1)
	implementation("com.googlecode.libphonenumber:libphonenumber:9.0.41")
	// AWS End User Messaging SMS (pinpoint-sms-voice-v2) SendTextMessage (TASK-7#1). HTTP 클라이언트는 JDK 내장(url-connection)만 쓴다.
	implementation(platform("software.amazon.awssdk:bom:2.55.14"))
	implementation("software.amazon.awssdk:pinpointsmsvoicev2") {
		exclude(group = "software.amazon.awssdk", module = "apache-client")
		exclude(group = "software.amazon.awssdk", module = "netty-nio-client")
	}
	// 첨부 이미지 S3 presigned PUT·HeadObject·태그 (TASK-11#1). 위와 같이 url-connection 클라이언트만 쓴다.
	implementation("software.amazon.awssdk:s3") {
		exclude(group = "software.amazon.awssdk", module = "apache-client")
		exclude(group = "software.amazon.awssdk", module = "netty-nio-client")
	}
	implementation("software.amazon.awssdk:url-connection-client")
	// 스케줄 작업 분산 락 (TASK-26#5, BE-37). 락은 같은 PostgreSQL 의 shedlock 테이블(V14)에 둔다.
	implementation("net.javacrumbs.shedlock:shedlock-spring:7.10.1")
	implementation("net.javacrumbs.shedlock:shedlock-provider-jdbc-template:7.10.1")
	runtimeOnly("org.postgresql:postgresql")
	// TASK-73#1 계약 스펙의 스키마 이름(@Schema(name))만 — 컴파일 때만 쓰고 운영 jar 에는 넣지 않는다(애너테이션이 없어도 동작은 같다).
	// 버전은 springdoc 3.2.0 이 쓰는 swagger-core 와 같다
	compileOnly("io.swagger.core.v3:swagger-annotations-jakarta:2.2.55")
	testImplementation("org.springframework.boot:spring-boot-starter-actuator-test")
	testImplementation("org.springframework.boot:spring-boot-starter-data-jpa-test")
	testImplementation("org.springframework.boot:spring-boot-starter-flyway-test")
	testImplementation("org.springframework.boot:spring-boot-starter-security-test")
	testImplementation("org.springframework.boot:spring-boot-starter-validation-test")
	testImplementation("org.springframework.boot:spring-boot-starter-webmvc-test")
	testImplementation("org.springframework.boot:spring-boot-testcontainers")
	testImplementation("org.testcontainers:testcontainers-junit-jupiter")
	testImplementation("org.testcontainers:testcontainers-postgresql")
	// 첨부 업로드용 S3 호환 저장소 (TASK-11#3)
	testImplementation("org.testcontainers:testcontainers-minio")
	// OAuth 제공자(토큰·userinfo·JWKS) stub (TASK-4#5). standalone 은 Jetty·Jackson 을 shade 해 앱 의존성과 충돌하지 않는다.
	testImplementation("org.wiremock:wiremock-standalone:3.13.2")
	// TASK-73#1 API 계약(OpenAPI) 스펙 생성 — 테스트에만 둔다(운영 앱에 /v3/api-docs 를 열지 않는다). 3.2.x 는 Boot 4.1.x 로 빌드된 마지막 줄
	// (3.2.0 의 parent 4.1.2, 3.2.1 부터 4.2.0). 계약 테스트가 contract/openapi.json 으로 고정한다(docs/test-boundaries.md B6).
	testImplementation("org.springdoc:springdoc-openapi-starter-webmvc-api:3.2.0")
	// TASK-73 통합 테스트의 실제 응답을 contract/openapi.json(JSON Schema 2020-12)으로 검사한다. 3.x 는 Jackson 3(tools.jackson) 줄 — 앱과 같다
	testImplementation("com.networknt:json-schema-validator:3.0.9")
	testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.withType<Test> {
	useJUnitPlatform()
}

// TASK-71#2 테스트 피라미드 층: -PtestLayer=unit|slice|integration|contract (없거나 all 이면 전체 — make test 는 그대로 전체다, TASK-71#B1).
// 층은 JUnit 태그로 나눈다: integration = @IntegrationTest 메타 애너테이션(전체 기동 + Testcontainers), slice = 클래스의 @Tag("slice")
// (ApplicationContextRunner 부분 컨텍스트·stub 서버), unit = 둘 다 아닌 클래스(스프링·컨테이너 없음). 기준은 docs/test-boundaries.md.
val testLayer: String = providers.gradleProperty("testLayer").getOrElse("all")
tasks.test {
	inputs.property("testLayer", testLayer)
	useJUnitPlatform {
		when (testLayer) {
			"all" -> {}
			"unit" -> excludeTags("slice", "integration")
			"slice" -> includeTags("slice")
			"integration" -> includeTags("integration")
			// TASK-73 계약 층: @Tag("contract") — 스펙 생성(통합 컨텍스트)·오류 코드 스캔 규칙(단위). 다른 층 필터와 겹친다(태그를 더 단 것뿐이다)
			"contract" -> includeTags("contract")
			else -> throw GradleException("알 수 없는 testLayer=$testLayer (unit|slice|integration|contract|all)")
		}
	}
}

// TASK-73#1 API 계약 스펙: OpenApiContractTest 가 저장소 루트 contract/openapi.json 과 비교한다. -PcontractUpdate 면(make contract-update) 비교 대신 다시 쓴다.
// 커밋 파일과 main 소스(오류 코드 스캔)를 입력으로 둬서, 파일만 바뀌어도 테스트가 UP-TO-DATE 로 건너뛰지 않는다.
val contractDir = layout.projectDirectory.dir("../contract")
val contractUpdate: Boolean = providers.gradleProperty("contractUpdate").map { it != "false" }.getOrElse(false)
tasks.test {
	systemProperty("contract.dir", contractDir.asFile.path)
	systemProperty("contract.update", contractUpdate.toString())
	inputs.property("contractUpdate", contractUpdate)
	inputs.files(contractDir.file("openapi.json")).withPropertyName("contractSpec")
	inputs.dir("src/main/java").withPropertyName("mainSources")
	if (contractUpdate) {
		outputs.upToDateWhen { false }
	}
}

// TASK-67#4 커버리지(JaCoCo XML)는 분석 때만(-Pcoverage) — 평소 make test 에는 에이전트를 붙이지 않는다
jacoco {
	toolVersion = "0.8.16"
}

tasks.test {
	extensions.configure<JacocoTaskExtension> {
		isEnabled = providers.gradleProperty("coverage").map { it != "false" }.getOrElse(false)
	}
}

tasks.jacocoTestReport {
	reports {
		xml.required = true
		html.required = false
	}
}

// TASK-71#3 커버리지 하한 — Sonar CI 게이트(scripts/_sonar.sh: board-ci-backend coverage LT 88)와 같은 값을 LINE·BRANCH 에 건다.
// make test-coverage 가 ./gradlew -Pcoverage test jacocoTestReport jacocoTestCoverageVerification 으로 부르고, 미만이면 실패한다.
// 카운터별 floor — 규칙: 실측(%)에서 0.5%p 여유를 빼고 정수 %로 내린다(동시성 테스트의 분기 흔들림으로 CI coverage job 이 빨개지지 않게,
// test_layers_test 가 검사). 게이트 미만 floor 는 빈틈(TASK-71: BRANCH 83.25% → 0.82), 게이트 이상 floor 는 래칫(TASK-72: 단위·슬라이스 확대 뒤
// BRANCH 91.53%(2026-12-09, 1404/1534) → 0.91 — 다시 떨어지지 않게 묶는다). Sonar 게이트는 그대로다. 표는 docs/test-boundaries.md 커버리지 하한 절.
// -PcoverageMinimum=<0~1> 은 하한을 올리기만 한다(일부러 실패시켜 검사가 살아 있는지 확인할 때) — 낮출 수 없다.
val coverageGate = "0.88"
val coverageFloor = mapOf("BRANCH" to "0.91")
val coverageRaise = providers.gradleProperty("coverageMinimum").orNull
fun coverageMinimum(counter: String): java.math.BigDecimal =
	listOfNotNull(coverageFloor[counter] ?: coverageGate, coverageRaise).maxOf { it.toBigDecimal() }
tasks.jacocoTestCoverageVerification {
	violationRules {
		for (c in listOf("LINE", "BRANCH")) {
			rule {
				limit {
					counter = c
					value = "COVEREDRATIO"
					minimum = coverageMinimum(c)
				}
			}
		}
	}
}

// TASK-74#3 변이 테스트(PIT): make test-mutation(scripts/test-layer.sh mutation)이 ./gradlew pitest 로 부른다. make test 에는 없다(무겁다, TASK-71#B1).
// 대상은 핵심 패키지만 — 인증(auth)·보안 필터(security)·글 서비스·첨부 서비스. 설정·컨트롤러·요청/응답 레코드·저장소·예외 클래스는 뺀다(로직이 없거나
// 슬라이스·통합 테스트 몫이라 단위 테스트로 죽일 변이가 아니다). 테스트는 단위 층만 돈다(slice·integration 태그 제외 — 변이마다 컨테이너·스프링을 띄우지 않는다).
// 5GB VM 에서 돌리므로 threads 2·자식 JVM 힙 512MB. 하한(mutationThreshold)은 실측 점수를 내린 뒤 2점 뺀 값 — docs/test-boundaries.md '변이 테스트' 절,
// test_layers_test 가 문서 값과 같은지 본다. pitest 1.30.2 가 Java 25 바이트코드를 읽는지는 VM 실측으로 확인했다(TASK-74 노트).
pitest {
	pitestVersion = "1.30.2"
	junit5PluginVersion = "1.2.3"
	targetClasses = setOf(
		"com.example.board.auth.*",
		"com.example.board.security.*",
		"com.example.board.post.PostService*",
		"com.example.board.attachment.AttachmentService*",
	)
	excludedClasses = setOf(
		"*Controller", "*Config", "*Configuration", "*Properties", "*Request", "*Response", "*Repository", "*Exception",
	)
	targetTests = setOf(
		"com.example.board.auth.*",
		"com.example.board.security.*",
		"com.example.board.post.*",
		"com.example.board.attachment.*",
	)
	excludedGroups = setOf("slice", "integration")
	threads = 2
	jvmArgs = listOf("-Xmx512m")
	outputFormats = setOf("XML", "HTML")
	timestampedReports = false
	exportLineCoverage = false
	mutationThreshold = 82
}

// 서버 주소·토큰은 환경변수(SONAR_HOST_URL·SONAR_TOKEN)로만 받는다 — 여기·gradle.properties 에 두지 않는다(B2)
sonar {
	properties {
		property("sonar.projectKey", "board-backend")
		property("sonar.projectName", "board backend")
	}
}
