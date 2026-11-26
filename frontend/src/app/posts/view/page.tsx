// ---
// title: frontend/src/app/posts/view/page
// description: '/posts/view/?id= 라우트 — 메타데이터를 두고 PostDetailView 를 Suspense 로 감싼다(TASK-14#2)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import type { Metadata } from "next";
import { Suspense } from "react";

import { PostDetailView } from "./post-detail-view";

export const metadata: Metadata = { title: "글 | 게시판" };

/** `/posts/view/?id=<글 id>` (TASK-14#2). 정적 export 는 동적 세그먼트를 미리 만들 수 없어 쿼리 파라미터로 받는다. */
export default function PostViewPage() {
  return (
    <main className="mx-auto flex w-full max-w-3xl flex-1 px-4 py-8">
      <Suspense fallback={<p role="status">불러오는 중…</p>}>
        <PostDetailView />
      </Suspense>
    </main>
  );
}
