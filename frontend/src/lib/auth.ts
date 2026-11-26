// ---
// title: auth
// description: 인증 상태 훅 — me 조회, 세션 만료 뒤에도 마지막 사용자 유지, 로그인 계열 성공 뒤 캐시 초기화
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
"use client";

import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useCallback, useState } from "react";

import { api, ApiError } from "@/lib/api";
import { clearAllDrafts } from "@/lib/drafts";
import { LOGGED_OUT_KEY, queryKeys } from "@/lib/query";

export type Provider = "LOCAL" | "GOOGLE" | "GITHUB" | "NAVER" | "KAKAO" | "COGNITO" | "PHONE";

/** `GET /api/auth/me` 와 로그인·가입·OTP 검증 응답(UserSummary). */
export interface Me {
  id: number;
  nickname: string;
  email: string | null;
  role: "USER" | "ADMIN";
  status: "ACTIVE" | "SUSPENDED";
  providers: Provider[];
  /** 제한 세션(재활용 번호 보호). 쓰기는 403 step_up_required. */
  stepUpRequired: boolean;
  /** 다시 인증할 수 있는 수단(PHONE 제외). */
  stepUpProviders: Provider[];
}

/** 익명이면 null(401 은 오류가 아니라 "로그인 안 함"). */
export async function fetchMe(): Promise<Me | null> {
  try {
    return await api<Me>("/auth/me");
  } catch (error) {
    if (error instanceof ApiError && error.isUnauthorized) return null;
    throw error;
  }
}

/** me 주기 재조회 간격(TASK-29#2, 유저 결정: 탭이 보일 때 5분마다). */
export const ME_REFETCH_INTERVAL = 5 * 60_000;

/**
 * 현재 사용자. `data` 가 undefined 면 아직 모름(로딩), null 이면 익명.
 * 세션 만료를 쓰기 전에 알아채도록(TASK-29#2, FE-6) 창 포커스 때와 탭이 보이는 동안 5분마다 다시 받는다. 포커스 재조회는 기본
 * staleTime(30초) 안이면 건너뛴다. 사용자 → null 로 바뀌면 query.ts 가 만료로 처리한다(TASK-29#1).
 */
export function useMe() {
  return useQuery({
    queryKey: queryKeys.me,
    queryFn: fetchMe,
    refetchOnWindowFocus: true,
    refetchInterval: ME_REFETCH_INTERVAL,
    refetchIntervalInBackground: false,
  });
}

/**
 * 이 컴포넌트가 본 마지막 사용자(TASK-29#3). 세션이 끝나 me 가 null 이 되어도 `user` 는 마지막 사용자로 남고 `expired` 가 true 다.
 * 작성 화면이 세션 만료로 언마운트되지 않게(입력 보존) 하려고 쓴다. 처음부터 익명이면 `user` 는 null, `expired` 는 false.
 */
export function useSessionUser() {
  const query = useMe();
  const me = query.data;
  const [last, setLast] = useState<Me | null>(me ?? null);
  if (me && me !== last) setLast(me);  // ---- 1
  const user = me ?? (me === null ? last : null);
  return { ...query, user, expired: me === null && last !== null };
}

/**
 * 클라이언트만 쓰는 `["auth", …]` 플래그(만료 안내·명시적 로그아웃 등). 서버에서 받지 않고 `setQueryData` 로만 바뀐다.
 */
export function useAuthFlag(queryKey: readonly unknown[]): boolean {
  const { data } = useQuery({ queryKey, queryFn: () => false, enabled: false, staleTime: Infinity });
  return data === true;
}

/**
 * 로그인 계열(LOCAL 로그인, OTP 검증, step-up) 성공 뒤 호출: 세션이 바뀌었으니 me 를 응답으로 채우고 다른 캐시는 초기화한다.
 * CSRF 토큰은 응답 쿠키로 회전했고, api() 가 요청마다 쿠키를 다시 읽는다.
 */
export function useSessionChanged() {
  const client = useQueryClient();
  return useCallback(
    (me: Me | null) => {
      client.setQueryData(queryKeys.me, me);
      void client.resetQueries({ predicate: (query) => query.queryKey[0] !== queryKeys.me[0] });  // ---- 2
    },
    [client],
  );
}

/**
 * 로그아웃(TASK-29#5, FE-10). 성공(204)이거나 401 `unauthorized`(이미 세션이 없음)일 때만 로그아웃 상태로 바꾸고 초안을 모두 지운다
 * (같은 탭의 다음 사용자에게 남기지 않는다). 그 밖의 실패(네트워크·5xx·403)는 오류로 남기고 me·캐시·초안을 그대로 둔다 —
 * 서버 세션이 살아 있는데 로그아웃된 것처럼 보이면 안 된다. 401 을 여기서 성공으로 바꾸므로 전역 만료 안내도 뜨지 않는다.
 * 성공 때 {@link LOGGED_OUT_KEY} 를 먼저 세워, 작성 화면이 "로그인이 끊겼습니다(임시 저장됨)" 안내를 띄우거나 언마운트 저장으로 초안을
 * 되살리지 않게 한다(다시 로그인하면 query.ts 가 내린다).
 */
export function useLogout() {
  const client = useQueryClient();
  const sessionChanged = useSessionChanged();
  return useMutation({
    mutationFn: async () => {
      try {
        await api<void>("/auth/logout", { method: "POST" });
      } catch (error) {
        if (error instanceof ApiError && error.isSessionExpired) return;
        throw error;
      }
    },
    onSuccess: () => {
      client.setQueryData(LOGGED_OUT_KEY, true);
      clearAllDrafts();
      sessionChanged(null);
    },
  });
}

/** 제어 문자(탭·개행 포함, URL 파서가 지워 버린다)·역슬래시(브라우저가 `/` 로 바꾼다)·공백. */
const UNSAFE_NEXT_CHARS = /[\u0000- \u007F\\]/;

/**
 * `?next=` 로 받은 이동 경로(오픈 리다이렉트 방지, TASK-28#1). 로그인 후 이동은 언제나 같은 오리진이다(B1).
 *
 * - 원문에 제어 문자·역슬래시·공백이 있으면 거부한다(`/\t/evil.com`, `/\evil.com` 처럼 파서마다 해석이 갈리는 값).
 * - `/` 로 시작하는 경로이거나 현재 오리진의 절대 URL 이어야 한다. `new URL(next, origin)` 으로 해석해 오리진을 비교한다.
 * - 쓰는 값은 해석한 `pathname + search + hash` 뿐이다(사용자 정보·호스트는 버린다).
 * - 결과가 `//` 로 시작하거나, 경로를 한 번 디코드했을 때 역슬래시·제어 문자·`//` 시작이 나오면(`/%2F/evil.com`,
 *   `/%5Cevil.com`) 거부한다. 같은 오리진이라도 다음 단계(라우터·프록시)가 디코드하면 외부 주소가 될 수 있다.
 */
export function safeNext(next: string | null | undefined, fallback = "/"): string {
  if (!next || UNSAFE_NEXT_CHARS.test(next)) return fallback;
  const origin = typeof window === "undefined" ? "http://localhost" : window.location.origin;
  if (!next.startsWith("/") && !next.startsWith(`${origin}/`)) return fallback;
  let url: URL;
  try {
    url = new URL(next, origin);
  } catch {
    return fallback;
  }
  if (url.origin !== origin) return fallback;
  const path = `${url.pathname}${url.search}${url.hash}`;
  if (!path.startsWith("/") || path.startsWith("//")) return fallback;
  let decoded: string;
  try {
    decoded = decodeURIComponent(url.pathname);
  } catch {
    return fallback;
  }
  if (UNSAFE_NEXT_CHARS.test(decoded.replaceAll(" ", "")) || decoded.startsWith("//")) return fallback;
  return path;
}

export function loginHref(next?: string): string {
  return next ? `/login/?next=${encodeURIComponent(next)}` : "/login/";
}

// ======== 노트 ========
// 1 렌더 중 마지막 사용자 기억
//   설명: 렌더 중 상태 맞추기(React 권장 패턴): 새 사용자를 보면 기억한다.
//   관련: TASK-29#3
//   개념: 렌더 중 상태 조정
// 2 다른 쿼리 초기화
//   설명: 사용자·권한이 바뀌었을 수 있다: me 외 다른 쿼리는 데이터를 버리고(화면에 떠 있는 것은 바로) 다시 받는다.
