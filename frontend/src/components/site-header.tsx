// ---
// title: site-header
// description: '사이트 헤더 — 로그인 상태에 따라 로그인·가입 또는 닉네임·내 계정·관리자 링크·로그아웃, me 오류 다시 시도(TASK-13#2, TASK-29#5·#6)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";

import { Button, buttonVariants } from "@/components/ui/button";
import { useLogout, useMe } from "@/lib/auth";
import { errorMessage } from "@/lib/errors";

export function SiteHeader() {
  const { data: me, isError, isFetching, refetch } = useMe();
  const logout = useLogout();
  const router = useRouter();

  return (
    <header className="border-b">
      <nav aria-label="주 메뉴" className="mx-auto flex h-14 w-full max-w-5xl items-center gap-4 px-4">
        <Link href="/" className="font-semibold tracking-tight">
          게시판
        </Link>
        <div className="ml-auto flex items-center gap-2 text-sm">
          {me === undefined ? (
            // me 를 못 받으면(네트워크·5xx) 로그아웃 상태로 보이지 않고 오류와 다시 시도를 보인다(TASK-29#6, FE-11).
            isError ? (
              <span className="flex items-center gap-2" data-testid="me-error">
                <span role="alert" className="text-destructive text-xs">
                  사용자 정보를 불러오지 못했습니다
                </span>
                <Button variant="outline" size="sm" disabled={isFetching} onClick={() => void refetch()}>
                  다시 시도
                </Button>
              </span>
            ) : null
          ) : me ? (
            <>
              <span className="text-muted-foreground" aria-label="로그인한 사용자">
                {me.nickname}
              </span>
              {me.role === "ADMIN" && (
                <Link href="/admin/" className={buttonVariants({ variant: "ghost", size: "sm" })}>
                  관리자
                </Link>
              )}
              <Link href="/account/" className={buttonVariants({ variant: "ghost", size: "sm" })}>
                내 계정
              </Link>
              <Button
                variant="outline"
                size="sm"
                disabled={logout.isPending}
                onClick={() => logout.mutate(undefined, { onSuccess: () => router.push("/") })}
              >
                로그아웃
              </Button>
              {/* 실패하면 로그인 상태를 그대로 두고 알린다(TASK-29#5). 다시 누를 수 있다. */}
              {logout.isError && (
                <span role="alert" className="text-destructive text-xs" data-testid="logout-error">
                  로그아웃하지 못했습니다. {errorMessage(logout.error)}
                </span>
              )}
            </>
          ) : (
            <>
              <Link href="/login/" className={buttonVariants({ variant: "ghost", size: "sm" })}>
                로그인
              </Link>
              <Link href="/signup/" className={buttonVariants({ variant: "outline", size: "sm" })}>
                가입
              </Link>
            </>
          )}
        </div>
      </nav>
    </header>
  );
}
