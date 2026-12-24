// ---
// title: a11y
// description: 자동 접근성 검사 도우미 — 렌더된 화면을 axe-core 로 검사해 위반이 0 인지 단언하고, jsdom 에서 볼 수 없어 끈 규칙과 이유 있는 예외(허용 목록)를 한곳에 둔다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-24'
// ---
// [왜] 접근성은 손으로 쓴 역할 단언(a11y-roles.test.tsx)뿐이라 새 화면에서 빠졌다. 모든 페이지·주요 컴포넌트 렌더 테스트가 같은 규칙으로 axe 를 돌려야 한다(TASK-74 AC 2).
// [동작] 입력: 렌더된 컨테이너(기본 document.body — 포털로 body 에 붙는 대화상자까지) → axe-core 로 WCAG 2.0~2.2 A·AA + 모범 사례 규칙을 돌린다
//   (jsdom 이 못 보는 규칙은 끈다) → 허용 목록(규칙 id + 대상 선택자 + 이유 + 카드)에 든 위반은 뺀다 → 남은 위반이 있으면 규칙·영향도·대상·도움말을 담은 메시지로 실패.
// [확인] src/components/a11y-axe.test.tsx(일부러 위반을 넣으면 실패, 꺼 둔 규칙·허용 목록 고정). 모든 slice 테스트 파일이 이 도우미를 부르는지는
//   scripts/test/test_layers_test.sh 가 본다.
// [한계] jsdom 에는 레이아웃·계산된 색이 없어 색 대비(color-contrast)·확대·초점 표시·실제 화면 낭독기 읽기는 보지 못한다(실제 브라우저 몫 — TASK-75·77).
//   검사는 렌더된 그 순간의 DOM 하나다 — 테스트가 열지 않은 대화상자·상태는 보지 않는다. axe 는 한 번에 하나만 돌므로 await 없이 겹쳐 부르면 실패한다.
//   axe 가 판정하지 못한 결과(incomplete — jsdom 에서 확인할 수 없는 aria 값 등)는 보지 않는다(violations 만 센다). test_layers_test 의 지킴이는
//   파일 단위 문자열 검사라, 페이지를 import 한 파일의 다른 it 에서만 axe 를 돌려도 통과한다(TASK-74 리뷰).
import axe from "axe-core";
import { expect } from "vitest";

/** jsdom 에서 결과를 믿을 수 없어 끄는 규칙과 그 이유. */
export const DISABLED_RULES: Record<string, string> = {  // ---- 1
  "color-contrast": "jsdom 에 레이아웃·계산된 색이 없다 — 대비는 실제 브라우저에서만 잴 수 있다",
  "color-contrast-enhanced": "위와 같다(AAA)",
  region: "페이지를 레이아웃(layout.tsx 의 header·main) 없이 렌더한다 — 랜드마크 밖 내용 검사는 레이아웃이 없으면 모두 위반이 된다",
};

/** 이유 있는 예외. 규칙 id 와 대상 선택자(axe target 문자열에 포함)로 좁히고, 고칠 카드를 적는다. 비어 있는 것이 정상이다. */
export const A11Y_ALLOWLIST: { rule: string; target: string; reason: string; card: string }[] = [];  // ---- 2

export interface A11yViolation {
  rule: string;
  impact: string | null | undefined;
  help: string;
  targets: string[];
}

const TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa", "best-practice"];

/** 컨테이너를 axe 로 검사해 허용 목록 밖 위반을 돌려준다. */
export async function a11yViolations(container: Element = document.body): Promise<A11yViolation[]> {
  const rules = Object.fromEntries(Object.keys(DISABLED_RULES).map((id) => [id, { enabled: false }]));
  const results = await axe.run(container, { runOnly: { type: "tag", values: TAGS }, rules, resultTypes: ["violations"] });
  const out: A11yViolation[] = [];
  for (const v of results.violations) {
    const targets = v.nodes
      .map((n) => n.target.join(" "))
      .filter((t) => !A11Y_ALLOWLIST.some((a) => a.rule === v.id && t.includes(a.target)));
    if (targets.length) out.push({ rule: v.id, impact: v.impact, help: v.help, targets });
  }
  return out;
}

/** 위반이 하나도 없어야 한다. 실패 메시지에 규칙·영향도·대상·도움말을 담는다. */
export async function expectNoA11yViolations(container: Element = document.body): Promise<void> {
  const violations = await a11yViolations(container);
  const report = violations.map((v) => `${v.rule}(${v.impact}): ${v.help} — ${v.targets.join(", ")}`).join("\n  ");
  expect(violations, `axe 접근성 위반:\n  ${report}`).toEqual([]);
}

// ======== 노트 ========
// 1 꺼 둔 규칙
//   설명: color-contrast 는 jsdom 에서 '판정 불가(incomplete)'로만 나와 의미가 없고, region 은 레이아웃 없이 렌더한 페이지 조각을 모두 위반으로 본다.
//   나머지 규칙(이름·역할·레이블·aria 속성·중복 id·목록 구조·제목 순서 등)은 모두 켠다. 이 목록은 a11y-axe.test.tsx 가 고정한다.
//   관련: TASK-74#2
// 2 허용 목록
//   설명: 작고 안전하게 고칠 수 없는 실제 위반만 이유·카드와 함께 넣는다(고친 것은 카드 노트에 남긴다). 규칙을 통째로 끄지 않고 대상을 좁힌다.
//   관련: TASK-74#2
