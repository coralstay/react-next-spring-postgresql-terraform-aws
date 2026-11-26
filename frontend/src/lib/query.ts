// ---
// title: query
// description: React Query 키 모음과 QueryClient 생성 — 세션 만료 감지·재시도 정책·오프라인 뮤테이션 정책
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
import { hashKey, MutationCache, QueryCache, QueryClient } from "@tanstack/react-query";

import { isApiError } from "@/lib/api";
import { clearDraftsOf } from "@/lib/drafts";

/**
 * 쿼리 키 규약: `[도메인, ...세부]` 배열. 무효화는 앞부분으로 한다(예: `["posts"]` 면 모든 글 목록·상세).
 * TASK-14(게시판)·TASK-15(관리자)는 여기에 키를 더한다.
 */
export const queryKeys = {
  me: ["auth", "me"] as const,
  identities: ["me", "identities"] as const,
  posts: ["posts"] as const,  // ---- 1
  postLists: ["posts", "list"] as const,
  postList: (query: object) => ["posts", "list", query] as const,
  post: (id: number) => ["posts", "detail", id] as const,
  comments: (postId: number) => ["posts", "comments", postId] as const,
  commentPage: (postId: number, page: number) => ["posts", "comments", postId, page] as const,
  categories: ["categories"] as const,
  tags: (q: string) => ["tags", q] as const,
  admin: ["admin"] as const,  // ---- 2
  adminUsers: ["admin", "users"] as const,
  adminUserList: (query: object) => ["admin", "users", query] as const,
  adminActions: ["admin", "actions"] as const,
  adminActionPage: (page: number) => ["admin", "actions", page] as const,
};

/** 세션 만료 전역 안내 플래그(true 면 안내). `["auth", …]` 라 만료 리셋에서 빠진다. */
export const SESSION_EXPIRED_KEY = ["auth", "sessionExpired"] as const;

/**
 * 지금 화면에 떠 있는 작성 화면 안내(RequireAuth 의 `SessionLostNotice`) 수. 1 이상이면 상단 `SessionExpiredBanner` 를 숨긴다
 * (작성 화면에서는 안내를 하나만 보인다, TASK-29#3 리뷰 결정).
 */
export const SESSION_LOST_NOTICES_KEY = ["auth", "sessionLostNotices"] as const;

/**
 * 명시적 로그아웃 중 플래그(TASK-29#5). 로그아웃 성공 때 true, 다시 로그인하면(me 가 사용자) false.
 * 작성 화면은 이 동안 "로그인이 끊겼습니다(임시 저장됨)" 안내를 띄우지 않고, 언마운트돼도 초안을 다시 만들지 않는다.
 */
export const LOGGED_OUT_KEY = ["auth", "loggedOut"] as const;

const MAX_RETRIES = 2;

/** 4xx 는 다시 해도 같으므로 재시도하지 않는다. 네트워크 오류·5xx 만 최대 2번. */
export function shouldRetry(failureCount: number, error: unknown): boolean {
  if (failureCount >= MAX_RETRIES) return false;
  if (isApiError(error)) return error.status === 0 || error.status >= 500;
  return false;
}

/** 로그인 사용자(me 데이터)인가. 익명은 null, 아직 모르면 undefined. */
function isUser(value: unknown): value is { id: number } {
  return value !== null && typeof value === "object";
}

/**
 * 세션 만료(TASK-29#1, FE-5). "로그인 상태였는데 세션이 끝났다"를 두 곳에서 알아챈다.
 *
 * 1. me 가 아닌 쿼리·뮤테이션의 401 `unauthorized`(`isSessionExpired`). 401 `invalid_credentials`·`invalid_otp`(틀린 비밀번호·인증번호)와
 *    계약 밖 401(`http_401`)은 세션과 무관하므로 건드리지 않는다.
 * 2. me 재조회(포커스·주기, TASK-29#2)가 사용자 → null 로 바뀐 것. me 자체는 401 을 null(익명)로 돌려주므로 오류가 아니다.
 *    로그인·로그아웃이 `setQueryData` 로 바꾼 것(수동 갱신)은 만료가 아니다.
 *
 * 직전 me 가 사용자였을 때만 만료로 처리한다: me=null, `["auth", …]` 밖의 모든 쿼리를 reset(데이터를 버리고 화면에 떠 있는 것은
 * 익명으로 다시 받는다 — 서버 `editable` 이 false 가 되어 수정·삭제 버튼이 사라진다, B2), 전역 안내 플래그 {@link SESSION_EXPIRED_KEY}.
 * 리셋 뒤 다시 받은 쿼리가 또 401 이어도 me 가 이미 null 이라 되풀이하지 않는다. 다시 로그인하면(me 가 사용자) 플래그를 내린다.
 *
 * 계정 전환(리뷰 결정): me 가 마지막으로 본 사용자(A, 그사이 null 이었어도)와 다른 사용자(B)가 되면 — 다른 탭에서 B 로 로그인한 뒤 이 탭이
 * me 를 다시 받은 경우 — 안내 없이 `["auth", …]` 밖의 쿼리를 reset 하고(A 의 editable·계정 캐시를 버린다) 이 탭의 A 초안을 지운다.
 * 작성 화면은 RequireAuth·댓글 폼이 사용자 id 를 key 로 다시 마운트해 빈 상태로 연다. 로그인 성공(`useSessionChanged`)은 그쪽이 이미
 * reset 하므로 초안만 지운다.
 */
export function createQueryClient(): QueryClient {
  let lastMe: unknown = undefined;
  let lastUserId: number | null = null;

  const resetOthers = () => client.resetQueries({ predicate: (query) => query.queryKey[0] !== queryKeys.me[0] });

  const expire = () => {
    client.setQueryData(SESSION_EXPIRED_KEY, true);
    void resetOthers();
  };

  const onSessionError = (error: unknown) => {
    if (!isApiError(error) || !error.isSessionExpired) return;
    const wasUser = isUser(client.getQueryData(queryKeys.me));
    client.setQueryData(queryKeys.me, null);
    if (wasUser) expire();
  };

  const queryCache = new QueryCache({ onError: onSessionError });
  const client: QueryClient = new QueryClient({
    queryCache,
    mutationCache: new MutationCache({ onError: onSessionError }),
    defaultOptions: {
      queries: { retry: shouldRetry, staleTime: 30_000, refetchOnWindowFocus: false },
      mutations: { retry: false, networkMode: "always" },  // ---- 3
    },
  });

  queryCache.subscribe((event) => {
    if (event.type !== "updated" || event.action.type !== "success") return;
    if (event.query.queryHash !== meHash) return;
    const data = event.query.state.data;
    const previous = lastMe;
    lastMe = data;
    if (isUser(data)) {
      if (lastUserId !== null && lastUserId !== data.id) {
        clearDraftsOf(lastUserId);
        if (!event.action.manual) void resetOthers();
      }
      lastUserId = data.id;
      if (client.getQueryData(SESSION_EXPIRED_KEY)) client.setQueryData(SESSION_EXPIRED_KEY, false);
      if (client.getQueryData(LOGGED_OUT_KEY)) client.setQueryData(LOGGED_OUT_KEY, false);
    } else if (data === null && isUser(previous) && !event.action.manual) {
      expire();
    }
  });

  return client;
}

const meHash = hashKey(queryKeys.me);

// ======== 노트 ========
// 1 게시판 쿼리 키
//   설명: 게시판(TASK-14). ["posts"] 로 무효화하면 목록·상세·댓글이 모두 해당한다.
//   관련: TASK-14
// 2 관리자 쿼리 키
//   설명: 관리자(TASK-15). 관리 쓰기 뒤에는 ["admin", "actions"](감사 로그)도 무효화한다.
//   관련: TASK-15
// 3 오프라인 뮤테이션 즉시 실패
//   설명: 오프라인이어도 뮤테이션을 일시정지하지 않는다. 기본 'online' 은 오프라인 제출을 멈춰 두었다가 복귀 때
//   사용자 모르게 보낸다 — 'always' 는 바로 fetch 해서 network 오류로 끝낸다(B1). 쿼리는 기본 'online'(멈췄다가 복귀 때 다시 받음).
//   관련: TASK-30#1, FE-4
//   개념: networkMode
