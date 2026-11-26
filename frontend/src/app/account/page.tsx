// ---
// title: frontend/src/app/account/page
// description: '/account/ 라우트 — 메타데이터를 두고 AccountView 를 RequireAuth·Suspense 로 감싼다'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import type { Metadata } from "next";
import { Suspense } from "react";

import { RequireAuth } from "@/components/guards";

import { AccountView } from "./account-view";

export const metadata: Metadata = { title: "내 계정 | 게시판" };

export default function AccountPage() {
  return (
    <main className="mx-auto flex w-full max-w-5xl flex-1 justify-center px-4 py-12">
      <Suspense fallback={<p role="status">불러오는 중…</p>}>
        <RequireAuth>
          <AccountView />
        </RequireAuth>
      </Suspense>
    </main>
  );
}
