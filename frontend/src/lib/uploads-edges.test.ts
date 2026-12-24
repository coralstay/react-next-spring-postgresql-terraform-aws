// ---
// title: uploads-edges.test
// description: '업로드 경계 단위 테스트 — 선검증 오류 코드(크기·형식)는 서버 요청 전, 대문자 MIME·빈 파일 이름, presign 뒤 취소, confirm 취소는 AbortError 그대로, 진행률(길이 모름·0 바이트), 재시도 가능 판정 표'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// task: TASK-74
// created_date: '2026-12-10'
// updated_date: '2026-12-10'
// ---
// [왜] uploads.test.ts 는 정상·정체·상한·confirm 실패 흐름을 보지만 선검증 오류 코드, 파일 이름 없는 업로드, presign 직후 취소 같은 분기가 비어 있었다(분기 81%, TASK-74 AC 1).
// [동작] 준비: presign·confirm MSW 핸들러(계약 스펙에 맞춤), S3 PUT 은 FakeXhr → 실행: uploadImage·isRetryableConfirmFailure → 단언: ApiError code·요청 본문·진행률·오류 종류.
// [확인] 이 파일(vitest unit 프로젝트, make test-unit), 변이 점수(make test-mutation).
// [한계] 실제 S3 의 서명 검증·CORS 는 통합(MinIO)·배포 후 확인 몫이다.
// TASK-74: 이미지 업로드 경계 단위
import { http, HttpResponse } from "msw";
import { afterEach, describe, expect, it, vi } from "vitest";

import { ApiError, isApiError } from "@/lib/api";
import { isRetryableConfirmError, isRetryableConfirmFailure, MAX_IMAGE_BYTES, uploadImage, UploadConfirmError } from "@/lib/uploads";
import { presignHandlers } from "@/test/board";
import { csrfHandler, server } from "@/test/server";
import { installFakeXhr } from "@/test/xhr";

function file(bytes: number, name: string, type: string) {
  return new File([new Uint8Array(bytes)], name, { type });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

// == AC/DoD ==

describe("TASK-74#1 선검증 오류 코드", () => {
  it("TASK-74#1 너무 크면 attachment_too_large, 형식이 틀리면 attachment_type_not_allowed — presign 을 보내지 않는다", async () => {
    const calls = presignHandlers();
    server.use(csrfHandler(), ...calls.handlers);
    const big = await uploadImage(file(MAX_IMAGE_BYTES + 1, "a.png", "image/png")).catch((e: unknown) => e);
    expect(big).toMatchObject({ status: 400, code: "attachment_too_large" });
    const svg = await uploadImage(file(8, "a.svg", "image/svg+xml")).catch((e: unknown) => e);
    expect(svg).toMatchObject({ status: 400, code: "attachment_type_not_allowed" });
    const empty = await uploadImage(file(0, "a.png", "image/png")).catch((e: unknown) => e);
    expect(empty).toMatchObject({ status: 400, code: "attachment_type_not_allowed", message: "빈 파일은 올릴 수 없습니다." });
    expect(calls.presignBody).toBeUndefined();
  });

  it("TASK-74#1 이미 취소된 signal 이면 presign 도 보내지 않는다", async () => {
    const calls = presignHandlers();
    server.use(csrfHandler(), ...calls.handlers);
    const controller = new AbortController();
    controller.abort();
    await expect(uploadImage(file(8, "a.png", "image/png"), { signal: controller.signal })).rejects.toMatchObject({ name: "AbortError" });
    expect(calls.presignBody).toBeUndefined();
  });
});

describe("TASK-74#1 presign 본문", () => {
  it("TASK-74#1 MIME 은 소문자로, 이름이 비면 filename 을 빼고, 255자로 자른다", async () => {
    const Xhr = installFakeXhr();
    const calls = presignHandlers();
    server.use(csrfHandler(), ...calls.handlers);

    const first = uploadImage(file(8, "", "IMAGE/PNG"));
    await vi.waitFor(() => expect(Xhr.instances).toHaveLength(1));
    expect(calls.presignBody).toEqual({ contentType: "image/png", size: 8 });
    Xhr.instances[0].respond(200);
    await first;

    const second = uploadImage(file(8, `${"a".repeat(300)}.png`, "image/png"));
    await vi.waitFor(() => expect(Xhr.instances).toHaveLength(2));
    expect((calls.presignBody as { filename: string }).filename).toHaveLength(255);
    Xhr.instances[1].respond(204);
    await expect(second).resolves.toMatchObject({ status: "CONFIRMED" });
  });
});

describe("TASK-74#1 PUT 진행과 취소", () => {
  it("TASK-74#1 길이를 모르거나 0 바이트인 진행 이벤트는 퍼센트를 알리지 않는다(정체 타이머만 다시 건다)", async () => {
    const Xhr = installFakeXhr();
    const calls = presignHandlers();
    server.use(csrfHandler(), ...calls.handlers);
    const progress: number[] = [];
    const pending = uploadImage(file(8, "a.png", "image/png"), { onProgress: (p) => progress.push(p) });
    await vi.waitFor(() => expect(Xhr.instances).toHaveLength(1));
    const xhr = Xhr.instances[0];
    xhr.upload.onprogress?.({ lengthComputable: false, loaded: 4, total: 8 } as ProgressEvent);
    xhr.upload.onprogress?.({ lengthComputable: true, loaded: 0, total: 0 } as ProgressEvent);
    xhr.progress(3, 8);
    xhr.respond(200);
    await pending;
    expect(progress).toEqual([38, 100]);
    expect(xhr.method).toBe("PUT");
  });

  it("TASK-74#1 presign 응답을 기다리는 중 취소되면 PUT 을 시작하지 않고 그 사유로 끝난다", async () => {
    const Xhr = installFakeXhr();
    const controller = new AbortController();
    const reason = new DOMException("그만", "AbortError");
    server.use(
      csrfHandler(),
      http.post("*/api/attachments/presign", () => {
        controller.abort(reason);
        return HttpResponse.json({
          attachmentId: 1,
          key: "uploads/1/1.png",
          uploadUrl: "http://storage.test/bucket/uploads/1/1.png",
          method: "PUT",
          headers: {},
          expiresAt: "2026-10-12T00:05:00Z",
        });
      }),
    );
    await expect(uploadImage(file(8, "a.png", "image/png"), { signal: controller.signal })).rejects.toBe(reason);
    expect(Xhr.instances).toHaveLength(0);
  });

  it("TASK-74#1 confirm 중 취소는 UploadConfirmError 가 아니라 AbortError 그대로", async () => {
    const Xhr = installFakeXhr();
    const controller = new AbortController();
    const calls = presignHandlers();
    server.use(csrfHandler(), ...calls.handlers);
    server.use(http.post("*/api/attachments/:id/confirm", () => new Promise<Response>(() => undefined)));
    const pending = uploadImage(file(8, "a.png", "image/png"), { signal: controller.signal });
    await vi.waitFor(() => expect(Xhr.instances).toHaveLength(1));
    Xhr.instances[0].respond(200);
    await new Promise((r) => setTimeout(r, 20));
    controller.abort();
    const error = await pending.catch((e: unknown) => e);
    expect(error).not.toBeInstanceOf(UploadConfirmError);
    expect((error as DOMException).name).toBe("AbortError");
  });
});

describe("TASK-74#1 confirm 재시도 판정", () => {
  it.each([
    [0, true],
    [429, true],
    [500, true],
    [503, true],
    [499, false],
    [410, false],
    [404, false],
    [400, false],
  ])("TASK-74#1 상태 %i → 재시도 %s", (status, retryable) => {
    expect(isRetryableConfirmFailure(new ApiError(status, "x", "m"))).toBe(retryable);
    const wrapped = new UploadConfirmError(new ApiError(status, "x", "m", { retryAfter: 2 }), 9);
    expect([wrapped.retryable, wrapped.attachmentId, wrapped.retryAfter, wrapped.name]).toEqual([retryable, 9, 2, "UploadConfirmError"]);
    expect(isRetryableConfirmError(wrapped)).toBe(retryable);
    expect(isApiError(wrapped)).toBe(true);
  });

  it("TASK-74#1 ApiError 가 아니면 재시도 대상이 아니다", () => {
    expect(isRetryableConfirmFailure(new Error("x"))).toBe(false);
    expect(isRetryableConfirmError(new ApiError(503, "x", "m"))).toBe(false);
  });
});

// == Coverage ==
