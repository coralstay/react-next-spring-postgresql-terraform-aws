// ---
// title: JpaSliceTaggedTest
// description: TASK-72 층 태그 지킴이(test_layers_test.sh tags_guard) 픽스처 — 컨테이너를 @Import 한 설정에서 받는 @DataJpaTest 에 slice 태그 — 잡혀야 한다. 컴파일하지 않는다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-12-09'
// updated_date: '2026-12-09'
// ---
@Tag("slice")
@DataJpaTest
@Import(SharedJpaSliceConfiguration.class)
class JpaSliceTaggedTest {
	@Test
	void x() {}
}
