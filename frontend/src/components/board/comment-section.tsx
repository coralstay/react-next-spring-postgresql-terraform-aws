// ---
// title: comment-section
// description: '글 상세의 댓글 목록·작성·삭제 — editable 일 때만 삭제, 세션이 끝나도 폼·입력 유지, 초안 저장, 제한 세션 차단(TASK-14#2, TASK-29#4, TASK-32#3)'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
"use client";

import Link from "next/link";
import { useId, useRef, useState, type FormEvent } from "react";

import { ApiErrorAlert, RefetchErrorAlert } from "@/components/board/api-error-alert";
import { StepUpNotice } from "@/components/step-up-notice";
import { Button } from "@/components/ui/button";
import { useCurrentPath } from "@/hooks/use-current-path";
import { useDraftAutosave } from "@/hooks/use-draft-autosave";
import { loginHref, useMe, useSessionUser, type Me } from "@/lib/auth";
import {
  COMMENT_PAGE_SIZE,
  formatDate,
  useComments,
  useCreateComment,
  useDeleteComment,
  type Comment,
} from "@/lib/board";
import { COMMENT_MAX, validateComment } from "@/lib/board-validation";
import { draftKeys, loadDraft } from "@/lib/drafts";

/**
 * 댓글 목록·작성·삭제 (TASK-14#2). 목록은 오래된 순이고 삭제된 댓글은 자리표시(`deleted:true`)로 남는다.
 * 삭제 버튼은 서버가 준 `editable`(작성자 또는 ADMIN)일 때만 보인다.
 */
export function CommentSection({ postId }: { postId: number }) {
  const [page, setPage] = useState(0);
  const comments = useComments(postId, page);
  const remove = useDeleteComment(postId);
  const { data: me } = useMe();
  // 제한 세션에서 삭제를 누르면 확인 창 대신 본인 확인 안내를 보인다(TASK-32#3). 서버도 403 step_up_required 로 막는다.
  const [stepUpShown, setStepUpShown] = useState(false);
  const total = comments.data?.totalElements ?? 0;
  const totalPages = comments.data?.totalPages ?? 0;

  const onDelete = (comment: Comment) => {
    if (me?.stepUpRequired) {
      setStepUpShown(true);
      return;
    }
    if (!window.confirm("댓글을 삭제할까요?")) return;
    remove.mutate(comment.id);
  };

  return (
    <section aria-labelledby="comments-heading" className="flex flex-col gap-4 border-t pt-6">
      <h2 id="comments-heading" className="text-lg font-semibold">
        댓글 {comments.data ? <span className="text-muted-foreground">{total}</span> : null}
      </h2>

      {comments.isError && comments.data && (
        <RefetchErrorAlert
          error={comments.error}
          retrying={comments.isFetching}
          onRetry={() => void comments.refetch()}
          testId="comments-refetch-error"
        />
      )}
      {comments.isError && !comments.data ? (
        <ApiErrorAlert error={comments.error} testId="comments-error" />
      ) : comments.isPending ? (
        <p role="status" className="text-muted-foreground text-sm">
          불러오는 중…
        </p>
      ) : comments.data.items.length === 0 ? (
        <p className="text-muted-foreground text-sm">첫 댓글을 남겨 보세요.</p>
      ) : (
        <ul className="flex flex-col divide-y" data-testid="comment-list">
          {comments.data.items.map((comment) => (
            <CommentItem
              key={comment.id}
              comment={comment}
              deleting={remove.isPending && remove.variables === comment.id}
              onDelete={() => onDelete(comment)}
            />
          ))}
        </ul>
      )}

      {stepUpShown && me?.stepUpRequired && (
        <StepUpNotice testId="comment-delete-step-up">다시 인증한 뒤에 댓글을 삭제할 수 있습니다.</StepUpNotice>
      )}
      {remove.isError && <ApiErrorAlert error={remove.error} testId="comment-error" />}

      {totalPages > 1 && (
        <nav aria-label="댓글 페이지" className="flex items-center gap-3 text-sm">
          <Button variant="outline" size="sm" disabled={page === 0} onClick={() => setPage(page - 1)}>
            이전
          </Button>
          <span>
            {page + 1} / {totalPages}
          </span>
          <Button variant="outline" size="sm" disabled={page + 1 >= totalPages} onClick={() => setPage(page + 1)}>
            다음
          </Button>
        </nav>
      )}

      <CommentForm postId={postId} onCreated={() => setPage(Math.floor(total / COMMENT_PAGE_SIZE))} />{/* ---- 1 */}
    </section>
  );
}

function CommentItem({ comment, deleting, onDelete }: { comment: Comment; deleting: boolean; onDelete: () => void }) {
  if (comment.deleted) {
    return (
      <li className="text-muted-foreground py-3 text-sm italic" data-testid="comment-item">
        삭제된 댓글입니다
      </li>
    );
  }
  return (
    <li className="flex flex-col gap-1 py-3" data-testid="comment-item">
      <div className="text-muted-foreground flex items-center gap-2 text-xs">
        <span className="text-foreground font-medium">{comment.author?.nickname}</span>
        <time dateTime={comment.createdAt}>{formatDate(comment.createdAt)}</time>
        {comment.editable && (
          <Button
            variant="ghost"
            size="xs"
            className="ml-auto"
            aria-label="댓글 삭제"
            data-testid="comment-delete"
            disabled={deleting}
            onClick={onDelete}
          >
            삭제
          </Button>
        )}
      </div>
      <p className="text-sm break-words whitespace-pre-wrap">{comment.content}</p>
    </li>
  );
}

/**
 * 댓글 쓰기. 처음부터 익명이면 로그인 링크, 로그인했으면 폼이다. 폼을 연 뒤 세션이 끝나도(401, 정지로 세션 삭제 — TASK-18 이슈)
 * 폼을 로그인 링크로 바꾸지 않는다(TASK-29#4, FE-15): 입력·오류(로그인 링크 포함)가 남고 입력은 초안으로도 저장된다(B1).
 */
function CommentForm({ postId, onCreated }: { postId: number; onCreated: () => void }) {
  const { data: me, user } = useSessionUser();
  const current = useCurrentPath();

  if (me === undefined) return null;
  if (!user) {
    return (
      <p className="text-sm">
        <Link href={loginHref(current)} className="font-medium underline underline-offset-4">
          로그인하고 댓글 쓰기
        </Link>
      </p>
    );
  }
  // 계정이 A→B 로 바뀌면 다시 마운트해 A 의 입력을 버린다(TASK-29#1·#3).
  return <CommentEditor key={user.id} postId={postId} user={user} onCreated={onCreated} />;
}

function readCommentDraft(postId: number, userId: number): string {
  const draft = loadDraft<{ content?: unknown }>(draftKeys.comment(postId), userId);
  return draft && typeof draft.content === "string" ? draft.content.slice(0, COMMENT_MAX) : "";
}

function CommentEditor({ postId, user, onCreated }: { postId: number; user: Me; onCreated: () => void }) {
  const create = useCreateComment(postId);
  const draftKey = draftKeys.comment(postId);
  const [content, setContent] = useState(() => readCommentDraft(postId, user.id));
  const [error, setError] = useState<string | null>(null);
  const errorId = `${useId()}-error`;
  const submitting = useRef(false);  // ---- 2

  // 초안(TASK-29#3·#4, B1): 입력이 있으면 (멈춘 뒤) 저장, 비면 지운다.
  const autosave = useDraftAutosave({ key: draftKey, ownerId: user.id, data: { content }, empty: !content });

  // 제한 세션(TASK-32#3): 서버가 403 step_up_required 로 막으므로 등록을 미리 막는다. 입력은 그대로 되고 초안으로 남는다.
  const restricted = user.stepUpRequired;

  const submit = (event: FormEvent) => {
    event.preventDefault();
    if (submitting.current || restricted) return;
    const invalid = validateComment(content);
    setError(invalid);
    if (invalid) return;
    submitting.current = true;
    autosave.flush();
    create.mutate(content, {
      onSuccess: () => {
        autosave.discard();
        setContent("");
        onCreated();
      },
      onSettled: () => {
        submitting.current = false;
      },
    });
  };
  return (
    <form onSubmit={submit} className="flex flex-col gap-2" aria-label="댓글 쓰기">
      <textarea
        aria-label="댓글"
        data-testid="comment-input"
        className="border-input min-h-20 rounded-lg border bg-transparent px-2.5 py-2 text-sm"
        maxLength={COMMENT_MAX}
        value={content}
        onChange={(e) => setContent(e.target.value)}
        aria-invalid={error ? true : undefined}
        aria-describedby={error ? errorId : undefined}
      />
      {error && (
        <p id={errorId} className="text-destructive text-sm" data-testid="comment-input-error">
          {error}
        </p>
      )}
      {create.isError && <ApiErrorAlert error={create.error} testId="comment-create-error" />}
      {restricted && (
        <StepUpNotice inline testId="comment-step-up">
          등록하려면 본인 확인이 필요합니다 · 작성 내용은 임시 저장됩니다
        </StepUpNotice>
      )}
      <div>
        <Button type="submit" data-testid="comment-submit" disabled={create.isPending || restricted}>
          댓글 등록
        </Button>
      </div>
    </form>
  );
}

// ======== 노트 ========
// 1 작성 뒤 마지막 쪽
//   설명: 새 댓글은 맨 뒤에 붙으므로 작성 뒤 마지막 쪽으로 간다.
// 2 이중 제출 ref
//   설명: 같은 틱의 두 번째 제출(더블 클릭·Enter 연타)은 isPending 이 화면에 반영되기 전이라 ref 로 막는다.
