// ---
// title: frontend/src/app/signup/page
// description: '/signup/ 라우트 — 메타데이터를 두고 SignupView 를 Suspense 로 감싼다'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import type { Metadata } from "next";
import { Suspense } from "react";

import { SignupView } from "./signup-view";

export const metadata: Metadata = { title: "가입 | 게시판" };

export default function SignupPage() {
  return (
    <main className="mx-auto flex w-full max-w-5xl flex-1 justify-center px-4 py-12">
      <Suspense fallback={<p role="status">불러오는 중…</p>}>
        <SignupView />
      </Suspense>
    </main>
  );
}
