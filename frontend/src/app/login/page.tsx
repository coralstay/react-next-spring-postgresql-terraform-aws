// ---
// title: frontend/src/app/login/page
// description: '/login/ 라우트 — 메타데이터를 두고 LoginView 를 Suspense 로 감싼다'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import type { Metadata } from "next";
import { Suspense } from "react";

import { LoginView } from "./login-view";

export const metadata: Metadata = { title: "로그인 | 게시판" };

export default function LoginPage() {  // ---- 1
  return (
    <main className="mx-auto flex w-full max-w-5xl flex-1 justify-center px-4 py-12">
      <Suspense fallback={<p role="status">불러오는 중…</p>}>
        <LoginView />
      </Suspense>
    </main>
  );
}

// ======== 노트 ========
// 1 Suspense 경계
//   설명: 정적 export: 검색 파라미터(next, error)는 클라이언트에서 읽으므로 Suspense 경계 안에 둔다.
//   개념: 정적 export, useSearchParams
