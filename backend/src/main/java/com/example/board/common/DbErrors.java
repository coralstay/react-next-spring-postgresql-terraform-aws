// ---
// title: DbErrors
// description: DB 장애·락·타임아웃 예외를 SQLState·연결 예외 타입으로 분류해 409 lock_timeout·503 db_timeout·503 db_unavailable API 오류로 바꾸는 분류기
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] DB 장애·락·타임아웃 예외를 API 오류로 바꾼다 (TASK-23#1, BE-3). `ApiExceptionHandler`(MVC 안)와 `DbFailureFilter`
// (필터·Spring Session 등 MVC 밖)가 같이 쓴다. 원인 사슬의 SQLState 를 먼저 보고, 없으면 연결 실패 예외 타입을 본다.
// - 55P03(lock_not_available: lock_timeout)·40P01(교착): 409 `lock_timeout` — 경쟁이라 다시 시도하면 된다.
// - 57014(query_canceled: statement_timeout)·25P04(transaction_timeout — 서버가 세션을 끝낸다): 503 `db_timeout`. 25P04 뒤의
//   롤백이 끊긴 커넥션에서 실패해 원래 오류가 가려져도(`DbSessionTimeoutOverride` 가 이 요청에 표시해 둔다) `db_timeout`.
// - 08xxx(연결)·57P01~03(서버 종료·기동 중)·53xxx(자원 부족), 커넥션 풀 대기 초과, 트랜잭션 시작 실패, 끊긴 커넥션의 롤백·커밋
//   실패: 503 `db_unavailable`.
package com.example.board.common;

import java.sql.SQLException;
import java.sql.SQLNonTransientConnectionException;
import java.sql.SQLRecoverableException;
import java.sql.SQLTransientConnectionException;

import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.CannotGetJdbcConnectionException;
import org.springframework.transaction.CannotCreateTransactionException;
import org.springframework.transaction.TransactionSystemException;

public final class DbErrors {

	public static final String DB_UNAVAILABLE = "db_unavailable";

	public static final String DB_TIMEOUT = "db_timeout";

	public static final String LOCK_TIMEOUT = "lock_timeout";

	/** 이 스레드(요청)에서 transaction_timeout 으로 세션이 끝났다 ({@link DbSessionTimeoutOverride}). */
	private static final ThreadLocal<Boolean> SESSION_TIMED_OUT = new ThreadLocal<>();

	private DbErrors() {
	}

	static void markSessionTimedOut() {
		SESSION_TIMED_OUT.set(Boolean.TRUE);
	}

	/** 요청이 끝날 때 ({@link DbFailureFilter}). */
	static void clearSessionTimedOut() {
		SESSION_TIMED_OUT.remove();
	}

	/** DB 탓 오류면 그 응답, 아니면 null. */
	public static ApiException classify(Throwable ex) {
		ApiException classified = classifyCause(ex);
		if (classified != null && DB_UNAVAILABLE.equals(classified.getError())
				&& Boolean.TRUE.equals(SESSION_TIMED_OUT.get())) {
			return timeout();  // ---- 1
		}
		return classified;
	}

	private static ApiException classifyCause(Throwable ex) {
		String sqlState = SqlErrors.sqlState(ex);
		if (sqlState != null) {
			if ("55P03".equals(sqlState) || "40P01".equals(sqlState)) {
				return lockTimeout();
			}
			if ("57014".equals(sqlState) || DbSessionTimeoutOverride.TRANSACTION_TIMEOUT.equals(sqlState)) {
				return timeout();
			}
			if (sqlState.startsWith("08") || sqlState.startsWith("53") || sqlState.startsWith("57P")) {
				return unavailable();
			}
		}
		for (Throwable cause = ex; cause != null; cause = cause.getCause() == cause ? null : cause.getCause()) {
			if (cause instanceof SQLTransientConnectionException || cause instanceof SQLNonTransientConnectionException
					|| cause instanceof SQLRecoverableException || cause instanceof CannotCreateTransactionException
					|| cause instanceof CannotGetJdbcConnectionException
					|| cause instanceof DataAccessResourceFailureException) {
				return unavailable();
			}
			if ((cause instanceof org.hibernate.TransactionException || cause instanceof TransactionSystemException)  // ---- 2
					&& cause.getCause() instanceof SQLException) {
				return unavailable();
			}
			if (cause instanceof SQLException) {
				break;  // ---- 3
			}
		}
		return null;
	}

	static ApiException timeout() {
		return new ApiException(HttpStatus.SERVICE_UNAVAILABLE, DB_TIMEOUT,
				"요청 처리 시간이 너무 오래 걸려 중단했습니다. 잠시 후 다시 시도하세요");
	}

	static ApiException lockTimeout() {
		return new ApiException(HttpStatus.CONFLICT, LOCK_TIMEOUT, "다른 요청이 같은 데이터를 쓰고 있습니다. 잠시 후 다시 시도하세요");
	}

	static ApiException unavailable() {
		return new ApiException(HttpStatus.SERVICE_UNAVAILABLE, DB_UNAVAILABLE,
				"데이터베이스에 연결할 수 없습니다. 잠시 후 다시 시도하세요");
	}

}

// ======== 노트 ========
// 1 세션 타임아웃 표시가 연결 실패를 덮어씀
//   설명: 25P04 로 끊긴 커넥션의 롤백 실패가 원래 오류를 가렸다. 이 요청에 세션 타임아웃 표시가 있으면 db_unavailable 대신 db_timeout 으로 낸다.
//   관련: TASK-23#1, DbSessionTimeoutOverride
//   개념: ThreadLocal
// 2 트랜잭션 끝의 예외 덮어쓰기
//   설명: 트랜잭션 끝(롤백·커밋)에서 커넥션이 이미 끊겨 있으면 원래 예외(소켓 타임아웃 등)가 이 예외로 덮인다. 그래서 db_unavailable 로 본다.
// 3 다른 SQL 오류는 다루지 않음
//   설명: SQLState 가 있는 다른 SQL 오류(제약 위반 등)는 여기서 다루지 않는다(무결성 위반은 ApiExceptionHandler 가 따로 처리).
