// ---
// title: RepositoryJpaTest
// description: TASK-72 층 태그 지킴이(test_layers_test.sh tags_guard) 픽스처 — integration 태그를 단 @DataJpaTest(컨테이너는 @Import 한 설정) — 통과해야 한다. 컴파일하지 않는다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
@Tag("integration")
@DataJpaTest
@Import(SharedJpaSliceConfiguration.class)
class RepositoryJpaTest {
	@Test
	void x() {}
}
