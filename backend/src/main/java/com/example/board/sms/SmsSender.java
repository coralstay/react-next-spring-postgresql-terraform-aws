// ---
// title: SmsSender
// description: SMS 발송 추상화 인터페이스 — console(로컬)·memory(테스트)·aws(운영) 구현을 설정으로 고른다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] SMS 발송 (decision-7). 구현은 `app.sms.provider` 로 고른다(`SmsConfiguration`).
// - `console`(로컬 기본): 메시지를 로그로 남긴다. 실제로 보내지 않는다.
// - `memory`(테스트): 번호별 수신함에 쌓는다.
// - `aws`(운영): AWS End User Messaging SMS `SendTextMessage`.
package com.example.board.sms;

public interface SmsSender {

	/**
	 * @param e164 E.164 형식 번호({@link PhoneNumbers#normalize})
	 * @param message 본문
	 * @throws SmsDeliveryException 발송 요청이 실패했을 때
	 */
	void send(String e164, String message);

}
