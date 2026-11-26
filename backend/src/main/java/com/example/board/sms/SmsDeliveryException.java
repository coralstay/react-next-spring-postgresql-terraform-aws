// ---
// title: SmsDeliveryException
// description: SMS 발송 요청 실패 예외(메시지에 번호·인증번호를 싣지 않음, 503 sms_unavailable 로 이어짐)
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] SMS 발송 요청 실패. 메시지에 번호·본문(인증번호)을 싣지 않는다.
package com.example.board.sms;

public class SmsDeliveryException extends RuntimeException {

	private static final long serialVersionUID = 1L;

	public SmsDeliveryException(String message, Throwable cause) {
		super(message, cause);
	}

}
