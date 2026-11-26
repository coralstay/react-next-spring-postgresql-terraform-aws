// ---
// title: ConsoleSmsSender
// description: 로컬 개발용 SMS 발송기 — 실제로 보내지 않고 마스킹한 번호와(운영 모드가 아닐 때만) 인증번호 본문을 로그에 남긴다
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
// [설계 메모] 로컬 개발용: 보내지 않고 로그로 남긴다. 운영에서 쓰면 안 된다 — 운영은 `SMS_PROVIDER=aws` 이고, 운영 모드에서 console 이면 기동하지 않는다(TASK-21#4, `security.ProductionSafetyCheck`).
// 번호는 항상 마스킹한다(`PhoneNumbers#mask`). 메시지(인증번호) 원문은 `revealMessage` 일 때만 남긴다 — 로컬(http)은 true 라서 개발자·E2E 가 로그에서 인증번호를 읽고, 운영 모드면 어떤 경우에도 false 다(B3).
package com.example.board.sms;

import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;

public class ConsoleSmsSender implements SmsSender {

	private static final Log log = LogFactory.getLog(ConsoleSmsSender.class);

	private final boolean revealMessage;

	public ConsoleSmsSender(boolean revealMessage) {
		this.revealMessage = revealMessage;
	}

	@Override
	public void send(String e164, String message) {
		String body = revealMessage ? message : "(운영 모드라 본문 숨김, " + (message == null ? 0 : message.length()) + "자)";
		log.info("[SMS console] to=" + PhoneNumbers.mask(e164) + " message=" + body);
	}

}
