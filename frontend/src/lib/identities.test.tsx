// ---
// title: identities.test
// description: '연결된 로그인 수단 훅 단위 테스트 — 목록 조회, 해제(DELETE) 성공 뒤 목록·me 다시 받기, 마지막 수단 409 last_identity 는 오류로 남고 무효화하지 않음'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] 로그인 수단 해제 뒤 목록·me 를 다시 받지 않으면 계정 화면이 지운 수단을 계속 보인다. 지금까지 계정 화면 테스트로만 간접 확인됐다(TASK-74 AC 1).
// [동작] 준비: MSW 로 GET·DELETE /api/me/identities(계약 스펙에 맞춤), 캐시에 목록·me → 실행: renderHook → 단언: 받은 목록, 보낸 요청, 무효화 여부.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit). 화면 흐름은 account.test.tsx.
// [한계] 마지막 수단 판정은 서버 몫이라 409 응답을 흉내 낸다.
// TASK-74: 로그인 수단 조회·해제 훅 단위
import { QueryClientProvider } from "@tanstack/react-query";
import { act, renderHook, waitFor } from "@testing-library/react";
import { http, HttpResponse } from "msw";
import type { ReactNode } from "react";
import { describe, expect, it } from "vitest";

import { isApiError } from "@/lib/api";
import { type Identity, useIdentities, useUnlinkIdentity } from "@/lib/identities";
import { createQueryClient, queryKeys } from "@/lib/query";
import { apiError, csrfHandler, server } from "@/test/server";
import { makeMe } from "@/test/utils";

const GOOGLE: Identity = { id: 3, provider: "GOOGLE", email: "g@x.com", linkedAt: "2026-10-01T00:00:00Z" };

function setup() {
  const client = createQueryClient();
  client.setQueryData(queryKeys.me, makeMe());
  const wrapper = ({ children }: { children: ReactNode }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>;
  const stale = (key: readonly unknown[]) => client.getQueryCache().find({ queryKey: key, exact: true })?.state.isInvalidated;
  return { client, wrapper, stale };
}

// == AC/DoD ==

describe("TASK-74#1 로그인 수단 훅", () => {
  it("TASK-74#1 목록을 받는다", async () => {
    const { wrapper } = setup();
    server.use(http.get("*/api/me/identities", () => HttpResponse.json([GOOGLE])));
    const { result } = renderHook(() => useIdentities(), { wrapper });
    await waitFor(() => expect(result.current.data).toEqual([GOOGLE]));
  });

  it("TASK-74#1 해제는 그 id 로 DELETE 하고, 성공하면 목록과 me 를 모두 무효화한다", async () => {
    const { client, wrapper, stale } = setup();
    client.setQueryData(queryKeys.identities, [GOOGLE]);
    const deleted: string[] = [];
    server.use(
      csrfHandler(),
      http.delete("*/api/me/identities/:id", ({ params }) => {
        deleted.push(String(params.id));
        return new HttpResponse(null, { status: 204 });
      }),
      http.get("*/api/me/identities", () => HttpResponse.json([])),
      http.get("*/api/auth/me", () => HttpResponse.json(makeMe())),
    );
    const { result } = renderHook(() => useUnlinkIdentity(), { wrapper });
    act(() => result.current.mutate(GOOGLE));
    await waitFor(() => expect(result.current.isSuccess).toBe(true));
    expect(deleted).toEqual(["3"]);
    expect(stale(queryKeys.identities)).toBe(true);
    expect(stale(queryKeys.me)).toBe(true);
  });

  it("TASK-74#1 마지막 수단(409 last_identity)이면 오류로 남고 아무것도 무효화하지 않는다", async () => {
    const { client, wrapper, stale } = setup();
    client.setQueryData(queryKeys.identities, [GOOGLE]);
    server.use(csrfHandler(), http.delete("*/api/me/identities/3", () => apiError(409, "last_identity")));
    const { result } = renderHook(() => useUnlinkIdentity(), { wrapper });
    act(() => result.current.mutate(GOOGLE));
    await waitFor(() => expect(result.current.isError).toBe(true));
    expect(isApiError(result.current.error) && result.current.error.code).toBe("last_identity");
    expect(stale(queryKeys.identities)).toBe(false);
    expect(stale(queryKeys.me)).toBe(false);
  });
});

// == Coverage ==
