// ---
// title: ContextConfigTest
// description: TASK-71#2 층 태그 지킴이(test_layers_test.sh tags_guard) 픽스처 — 태그 없는 @ContextConfiguration — 잡혀야 한다. 컴파일하지 않는다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-12-08'
// updated_date: '2026-12-08'
// ---
@ContextConfiguration
class ContextConfigTest {
	@Test
	void x() {}
}
