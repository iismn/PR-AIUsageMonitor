# PR-AIUsageMonitor

**TokenDot for MacBook**은 카메라 노치에서 Codex, Claude Code, Antigravity의 남은 한도와 예상 비용을 보여 주는 맥북 전용 위젯입니다. 한국어와 영어를 지원합니다.

[맥북용 앱 다운로드](https://github.com/iismn/PR-AIUsageMonitor/releases/latest/download/TokenDot-MacBook.zip) · [동작 영상](https://github.com/iismn/PR-AIUsageMonitor/releases/latest/download/TokenDot-Demo.mp4) · [릴리스 목록](https://github.com/iismn/PR-AIUsageMonitor/releases)

<img src="docs/notch.png" width="400" alt="맥북 노치에 세 서비스의 한도와 Antigravity의 주간 및 5시간 잔여 비율이 펼쳐진 예시">

*이미지와 영상의 수치는 모두 예시입니다.*

## 설치

1. macOS 14 이상을 사용하는 MacBook에서 `TokenDot-MacBook.zip`을 내려받아 압축을 풉니다. Apple Silicon과 Intel을 모두 지원합니다.
2. `TokenDot.app`을 응용 프로그램 폴더로 옮겨 실행합니다. 이 빌드는 로컬 임시 서명을 사용하며 Apple 공증을 받지 않아 처음 실행할 때 macOS가 경고를 표시할 수 있습니다.
3. 카메라에 포인터를 잠깐 올려 위젯을 엽니다. 로그인할 때마다 열려면 위젯을 우클릭해 **로그인 시 열기**를 선택합니다.

## 개인정보와 연결

TokenDot은 앱에 API 키나 OAuth 토큰을 입력할 필요가 없습니다. 사용량은 이 Mac의 로컬 기록에서 집계합니다. 대화 원문을 앱 설정에 저장하거나 별도 서버로 전송하지 않습니다.

- 최근 사용량 합계와 잔여 한도는 빠른 시작을 위해 로컬에 저장하고 5분 이내의 값만 재사용합니다. Claude Code 상태 표시줄을 연결하면 한도와 시각 정보가 별도 로컬 파일에 저장됩니다.
- Antigravity 한도 조회는 이 Mac에 설치된 공식 CLI의 기존 로그인 상태를 사용합니다. 원화 환산용 환율은 유럽중앙은행에서 조회합니다.
- 예산과 단가로 계산한 금액은 추정치입니다. 서비스별 실제 청구액은 해당 서비스에서 확인하세요.

## 사용 방법

카메라 노치에 포인터를 약 0.16초 두면 세 아이콘이 가로로 펼쳐집니다. 접혀 있을 때는 원래 노치만 보입니다. 왼쪽 위 화살표로 접고, 오른쪽 위 톱니바퀴로 설정을 엽니다. 기본 순서는 왼쪽부터 Codex, Claude Code, Antigravity입니다. 원형 아이콘 위에 포인터를 올리면 그 아래에 사용량이 표시됩니다. 링이나 핀을 클릭하면 고정하고 다시 클릭하면 고정을 해제합니다. 노치나 패널 위에 있는 동안은 열린 상태가 유지됩니다. 포인터가 다른 모니터로 넘어가거나 영역을 벗어나면 고정하지 않은 패널은 접힙니다. 바깥을 클릭하면 접힙니다.

기본 위치는 노치가 있는 MacBook 내장 디스플레이입니다. 노치가 없는 화면에서는 메뉴 막대 아래 중앙의 손잡이 위에 포인터를 올리세요.

- **순서 변경**은 아이콘을 약 0.35초간 눌러 테두리가 나타나면 좌우로 끌어서 놓으세요. 변경한 순서는 자동으로 저장됩니다.
- **톱니바퀴 → 위젯**에서 남은 한도, 원화와 달러, 토큰 수를 선택합니다. 데모에서는 예시 사용률과 금액을 확인할 수 있습니다.
- **남은 한도**에서 주간과 5시간, Antigravity의 Gemini와 Claude/GPT 그룹을 전환합니다. 선택한 주기를 서비스가 제공하지 않으면 이용 가능한 주기를 표시합니다. 0%는 소진, —는 기록 없음입니다.
- **토큰 비용 → 단가 및 토큰 비율 편집**에서 서비스별 달러 단가, 하루 토큰 예산, 환율을 설정합니다. 사용 중인 모델을 골라 집계할 수도 있습니다. 기본 단가는 예시입니다. 비용은 로컬 사용량을 설정 단가로 환산한 추정치입니다. 구독료나 실제 결제 내역은 포함하지 않습니다.
- **변경 사항 저장**으로 적용합니다. ×나 바깥 클릭은 저장하지 않고 닫습니다.
- 펼쳐진 패널을 **우클릭**하면 언어, 모니터, 로그인 시 열기, Claude Code 한도 연동, 종료를 선택할 수 있습니다.

## 데이터와 단위

| 서비스 | 사용 토큰 | 구독 한도 |
| --- | --- | --- |
| Codex | 로컬 세션·보관 세션 JSONL의 누적량 차이 | 마지막으로 기록된 유효한 rate_limits |
| Claude Code | 로컬 프로젝트 및 Claude Desktop의 호환 세션 JSONL | 호환 기록 또는 선택적 상태 표시줄 연결 |
| Antigravity | 앱과 CLI의 대화별 SQLite 생성 메타데이터 | 로그인된 [agy usage --json](https://antigravity.google/docs/cli/commands/usage/)에서 Gemini, Claude/GPT의 주간·5시간별 잔여 비율 |

한도는 계정이 제공한 남은 비율입니다. 금액 표의 예산 대비 비율은 로컬 토큰 수를 선택 기간의 개인 토큰 예산으로 나눈 값이며 100%를 초과할 수 있습니다. 예산 잔액은 기간 중 평균 단가 기준입니다. 데모는 예시 단가 10배로 계산합니다. 직접 입력은 선택한 기간에 사용할 합계입니다. 오늘·7일·30일은 현지 자정 기준으로 오늘을 포함합니다.

Claude Code는 우클릭 메뉴에서 별도로 연결할 수 있습니다. 확인을 누르면 사용자 Claude Code 설정에 [상태 표시줄](https://code.claude.com/docs/en/statusline) 명령을 추가합니다. 기존 사용자 지정 명령은 덮어쓰지 않습니다. 다음 Claude Code 세션이 한도를 보내야 표시됩니다. 해제는 같은 메뉴에서 할 수 있습니다. 앱을 다른 폴더로 옮기기 전에 해제하세요.

Antigravity CLI의 사용량 명령이 필요합니다. 앱의 계정 한도와 로컬 토큰 기록은 서로 독립적입니다. 다른 기기에서 쓴 토큰은 이 Mac에 세션이 없으면 비용에 포함되지 않습니다. Antigravity의 로컬 DB 형식은 버전에 따라 바뀔 수 있습니다.

환율은 [ECB 일일 고시](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html)의 KRW와 USD 값을 이용합니다. 시작 시와 6시간마다 확인하고 실패하면 마지막 고시값을 사용합니다. 수동으로 환율을 입력할 수도 있습니다.

실시간 모드에서는 접혀 있는 동안 약 30초, 열린 동안 약 10초마다 로컬 기록을 갱신합니다. 노치에서 패널을 열 때 마지막 확인 후 3초가 넘었으면 즉시 갱신합니다. 개별 아이콘에 마우스를 올릴 때는 미리 준비한 카드를 표시합니다. 다른 링을 누르면 선택 표시가 해당 위치로 이동합니다. 변경된 JSONL 파일은 기존 기록 뒤에 추가된 부분만 읽을 수 있습니다. Antigravity 한도는 직전 CLI 조회가 끝나고 90초가 지난 뒤 다음 갱신 때 자동으로 확인합니다. 수동 새로고침은 즉시 조회를 요청합니다.

## 빌드 및 확인

Xcode를 설치한 Mac에서 실행합니다.

```sh
./build.command
Tests/run.command
TESTING=1 ARCHS=arm64 ./build.command build/TokenDot.app
build/TokenDot.app/Contents/MacOS/TokenDot --ui-test build/previews
build/TokenDot.app/Contents/MacOS/TokenDot --ui-test build/previews --movie
```

Intel MacBook에서 테스트할 때는 `ARCHS=x86_64`를 사용합니다. 기본 빌드는 두 아키텍처를 하나의 `dist/TokenDot.app`에 담습니다.

## 제작 참고

제작 · [iismn](https://github.com/iismn)

[인터랙션 참고 영상](https://www.instagram.com/reel/DhADb9LOhX3/)의 사이드바 동작을 바탕으로 새로 구현했습니다. OpenAI·Claude 표식에는 [Simple Icons 14.15.0](https://github.com/simple-icons/simple-icons/tree/14.15.0)의 벡터 경로를 사용했습니다. 상표 권리는 각 소유자에게 있습니다. [Antigravity 기록 형식 참고](https://docs.rs/reckon-readers/latest/reckon_readers/agy/index.html).
