// ---
// title: TestBoardApplication
// description: Testcontainers(PostgreSQL·MinIO)를 붙여 로컬 DB 설치 없이 백엔드를 띄우는 개발용 main 진입점
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
package com.example.board;

import org.springframework.boot.SpringApplication;

public class TestBoardApplication {

	public static void main(String[] args) {
		SpringApplication.from(BoardApplication::main).with(TestcontainersConfiguration.class).run(args);
	}

}
