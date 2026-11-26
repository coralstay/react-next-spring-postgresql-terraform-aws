// ---
// title: frontend/src/app/auth/callback/page
// description: '/auth/callback/ 라우트 — 메타데이터를 두고 AuthCallbackView 를 Suspense 로 감싼다'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import type { Metadata } from "next";
import { Suspense } from "react";

import { AuthCallbackView } from "./callback-view";

export const metadata: Metadata = { title: "로그인 처리 | 게시판" };

export default function AuthCallbackPage() {
  return (
    <main className="mx-auto flex w-full max-w-5xl flex-1 justify-center px-4 py-12">
      <Suspense fallback={<p role="status">로그인 처리 중…</p>}>
        <AuthCallbackView />
      </Suspense>
    </main>
  );
}
