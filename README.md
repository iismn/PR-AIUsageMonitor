<div align="center">

# TokenDot

Codex · Claude Code · Antigravity

<img src="docs/images/hero.gif" alt="맥북 노치에서 Codex, Claude Code, Antigravity의 주간 한도와 5시간 한도를 차례로 확인하는 모습" width="1224">

<br><br>

**맥북 노치에 포인터를 올려 남은 한도와 예상 비용을 확인하세요.**

<a href="https://github.com/iismn/PR-AIUsageMonitor/releases/download/v1.0.10/TokenDot-MacBook.zip"><img src="docs/images/download-macbook.svg" alt="MacBook용 TokenDot 1.0.10 다운로드" width="260" height="56"></a>

**1.0.10 · macOS 14 이상 · Apple Silicon / Intel · 한국어 / English**

[릴리스 노트](https://github.com/iismn/PR-AIUsageMonitor/releases/tag/v1.0.10) · [시연 영상](https://github.com/iismn/PR-AIUsageMonitor/releases/download/v1.0.10/TokenDot-Demo.mp4) · [설치 방법](#설치) · [Issues](https://github.com/iismn/PR-AIUsageMonitor/issues)

[노치 위젯](#노치-위젯) · [남은 한도와 토큰 비용](#남은-한도와-토큰-비용) · [서비스 연결](#서비스-연결)

</div>

<br>

## 노치 위젯

카메라 노치에 포인터를 잠깐 두면 세 아이콘이 펼쳐집니다. 원형 아이콘 위에 올리면 해당 서비스의 사용량 카드가 아래로 열립니다. 포인터가 노치와 카드 영역을 벗어나면 고정하지 않은 위젯은 접힙니다.

| 동작 | 조작 |
| --- | --- |
| 카드 고정 또는 해제 | 원형 아이콘이나 핀을 클릭합니다. |
| 순서 변경 | 아이콘을 약 0.35초간 누른 뒤 좌우로 끕니다. 순서는 자동으로 저장됩니다. |
| 표시 항목 변경 | **톱니바퀴 → 위젯**에서 남은 한도, 원화·달러, 토큰 수 중 하나를 고릅니다. |
| 언어와 디스플레이 변경 | 위젯을 우클릭해 언어나 표시할 화면을 선택합니다. |
| 위젯 접기 | 왼쪽 위 화살표나 위젯 바깥을 클릭합니다. |

<sub>MacBook 내장 화면의 노치가 기본 위치입니다. 노치가 없는 화면에서는 메뉴 막대 아래 중앙의 손잡이에 포인터를 올리세요.</sub>

<br>

## 남은 한도와 토큰 비용

| 남은 한도 | 토큰 비용 |
| :---: | :---: |
| ![서비스별 주간 및 5시간 잔여 한도와 초기화 시간](docs/images/limits.png) | ![토큰 예산 대비 사용률과 원화 및 달러로 환산한 사용액과 잔액](docs/images/costs.png) |

<sub>화면과 영상은 가상 사용량으로 앱을 실행해 만들었습니다. [정지 화면 보기](docs/notch.png)</sub>

**남은 한도**는 서비스에서 제공하는 잔여 비율입니다. 위 예시에서 Codex는 주간 한도가 **72%**, 5시간 한도가 **91%** 남았습니다. 아이콘에 표시할 주기를 고를 수 있고, Antigravity는 Gemini와 Claude/GPT 그룹을 전환할 수 있습니다. `0%`는 소진, `—`는 기록 없음을 뜻합니다.

**토큰 비용**의 예산 대비 비율은 직접 설정한 토큰 예산 중 사용한 비율입니다. 같은 예시에서 Codex는 예산의 **76%**를 사용했고 예상 비용은 **₩3,308 · $2.45**입니다. **단가 및 토큰 비율 편집**에서 하루 예산과 단가, 환율을 바꿀 수 있습니다. 기본 단가는 예시이며 구독료와 실제 결제 내역은 포함하지 않습니다.

<br>

## 서비스 연결

| 서비스 | 토큰 사용량 | 한도 확인 방법 |
| --- | --- | --- |
| **Codex** | 로컬 세션과 보관 세션의 토큰 증가분 | 최근 세션에 기록된 유효한 한도를 표시합니다. |
| **Claude Code** | 로컬 프로젝트와 호환되는 Claude Desktop 세션 | 한도 기록이 없다면 위젯을 우클릭해 **Claude Code 한도 연동**을 선택합니다. |
| **Antigravity** | 앱과 CLI의 대화별 생성 기록 | 이 Mac에서 로그인한 공식 CLI의 [사용량 명령](https://antigravity.google/docs/cli/commands/usage/)으로 조회합니다. |

Claude Code 연동은 확인 후 [상태 표시줄](https://code.claude.com/docs/en/statusline)에 TokenDot 명령을 추가합니다. 기존 사용자 지정 명령은 유지됩니다. 다음 세션에서 한도 정보가 전달되면 위젯에 표시됩니다. 앱 위치를 바꾸기 전에는 같은 메뉴에서 연동을 해제하세요.

<br>

## 설치

1. [MacBook용 ZIP 파일](https://github.com/iismn/PR-AIUsageMonitor/releases/download/v1.0.10/TokenDot-MacBook.zip)을 내려받아 압축을 풉니다.
2. `TokenDot.app`을 **응용 프로그램** 폴더로 옮겨 실행합니다.
3. 자동으로 시작하려면 위젯을 우클릭하고 **로그인 시 열기**를 선택합니다.

<sub>이 빌드는 임시 서명을 사용하며 Apple 공증을 받지 않아 처음 실행할 때 macOS가 경고를 표시할 수 있습니다.</sub>

<br>

<details>
<summary><strong>개인정보와 새로고침 주기</strong></summary>

TokenDot에 API 키나 OAuth 토큰을 입력할 필요가 없습니다. 이 Mac의 사용 기록에서 토큰 수를 집계하며, 대화 원문을 앱 설정에 저장하거나 별도 서버로 보내지 않습니다.

- 위젯이 펼쳐져 있으면 약 10초, 접혀 있으면 약 30초마다 로컬 기록을 확인합니다. 마지막 확인 후 3초가 지났다면 위젯을 열 때 갱신합니다. 아이콘 사이를 이동할 때는 미리 준비한 카드를 표시합니다.
- 다시 실행할 때는 5분 이내에 저장된 당일 사용량 합계와 유효한 한도를 먼저 표시합니다. Claude Code 상태 표시줄을 연동하면 한도와 시각 정보가 별도 로컬 파일에 저장됩니다.
- Antigravity 한도는 직전 CLI 조회가 끝나고 90초가 지난 뒤 다음 갱신 때 확인합니다. **새로고침**을 누르면 즉시 조회를 요청합니다.
- 환율은 시작할 때와 이후 6시간마다 [유럽중앙은행의 일일 고시](https://www.ecb.europa.eu/stats/policy_and_exchange_rates/euro_reference_exchange_rates/html/index.en.html)를 확인합니다. 조회에 실패하면 마지막 고시값을 사용합니다.

</details>

<details>
<summary><strong>집계 기준과 표시 단위</strong></summary>

오늘, 최근 7일, 최근 30일은 현지 자정을 기준으로 오늘을 포함합니다. 다른 기기에서 사용한 토큰은 이 Mac에 해당 기록이 있어야 집계됩니다. Antigravity의 로컬 데이터베이스 형식은 버전에 따라 달라질 수 있습니다.

서비스에서 선택한 한도 주기를 제공하지 않으면 확인 가능한 다른 주기를 표시합니다. 토큰 예산 대비 사용률은 100%를 넘을 수 있습니다. 잔액은 선택한 기간의 평균 단가로 계산합니다.

**직접 입력**에서는 해당 기간의 총사용량을 입력합니다. **데모**에서는 예시 단가의 10배를 적용합니다. 설정을 적용하려면 **변경 사항 저장**을 누르세요.

</details>

<details>
<summary><strong>Mac에서 빌드하고 테스트하기</strong></summary>

Xcode가 설치된 Mac에서 실행합니다. 기본 빌드는 Apple Silicon과 Intel을 지원하는 `dist/TokenDot.app`을 만듭니다.

```sh
git clone https://github.com/iismn/PR-AIUsageMonitor.git
cd PR-AIUsageMonitor
./build.command
Tests/run.command
```

아래 명령으로 현재 Mac에 맞는 테스트 앱을 빌드하고 가상 사용량으로 화면과 동작 영상을 생성합니다.

```sh
TESTING=1 ARCHS="$(uname -m)" ./build.command build/TokenDot.app
build/TokenDot.app/Contents/MacOS/TokenDot --ui-test build/previews
build/TokenDot.app/Contents/MacOS/TokenDot --ui-test build/previews --movie
```

</details>

<details>
<summary><strong>제작 참고와 아이콘</strong></summary>

[사이드바 인터랙션 영상](https://www.instagram.com/reel/DhADb9LOhX3/)을 참고해 맥북 노치에 맞춰 구현했습니다. OpenAI와 Claude 아이콘에는 [Simple Icons 14.15.0](https://github.com/simple-icons/simple-icons/tree/14.15.0)의 벡터 경로를 사용했습니다. 상표 권리는 각 소유자에게 있습니다. [Antigravity 기록 형식 참고](https://docs.rs/reckon-readers/latest/reckon_readers/agy/index.html)

</details>

<br>

---

<div align="center">

[TokenDot 다운로드](https://github.com/iismn/PR-AIUsageMonitor/releases/latest) · [문제 신고](https://github.com/iismn/PR-AIUsageMonitor/issues) · [iismn](https://github.com/iismn)

</div>
